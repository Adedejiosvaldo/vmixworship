//! Decides the stream's video bitrate once a second: down quickly when sending falls behind,
//! up slowly once it has kept up for a while. The same rules as the Mac (StreamQuality.swift);
//! both are checked against Support/stream-quality-cases.json.
//! Also the upload speed test in Settings › Streaming.

use std::{collections::VecDeque, time::{Duration, Instant}};

const FLOOR: u32 = 600;
const AUDIO: f64 = 160.0;
/// Seconds a change is given to work before the next one down.
const SETTLE: u32 = 6;
/// Seconds of keeping up before trying higher. Doubles each time that turns out too high.
const FIRST_WAIT: u32 = 20;
const LONGEST_WAIT: u32 = 240;
/// Seconds behind after which starting again is better than catching up.
pub const TOO_FAR_BEHIND: f64 = 15.0;

pub struct Rules {
    pub max: u32,
    floor: u32,
    automatic: bool,
    pub kbps: u32,
    pub health: &'static str,
    sent: VecDeque<f64>,
    last_behind: f64,
    trouble: u32,
    calm: u32,
    since_change: u32,
    since_raise: u32,
    wait: u32,
}

impl Rules {
    pub fn new(max: u32, automatic: bool) -> Self {
        Rules {
            max,
            floor: max.min(FLOOR),
            automatic,
            kbps: max,
            health: "good",
            sent: VecDeque::new(),
            last_behind: 0.0,
            trouble: 0,
            calm: 0,
            since_change: 0,
            since_raise: 1000,
            wait: FIRST_WAIT,
        }
    }

    /// One second's readings. Returns the new bitrate when it should change.
    pub fn tick(&mut self, sent_kbps: f64, behind: f64) -> Option<u32> {
        self.sent.push_back(sent_kbps);
        if self.sent.len() > 3 {
            self.sent.pop_front();
        }
        self.since_change += 1;
        self.since_raise += 1;
        if behind <= 1.0 {
            self.trouble = 0;
        } else if behind > self.last_behind + 0.05 {
            self.trouble += 1;
        }
        self.calm = if behind < 0.5 { self.calm + 1 } else { 0 };
        self.last_behind = behind;

        let before = self.kbps;
        let now = f64::from(self.kbps);
        if self.automatic && self.since_change >= SETTLE && self.trouble >= 2 && self.kbps > self.floor {
            let through = self.sent.iter().sum::<f64>() / self.sent.len() as f64;
            self.wait = if self.since_raise <= 30 { (self.wait * 2).min(LONGEST_WAIT) } else { FIRST_WAIT };
            self.set((now * 0.7).min(through * 0.85 - AUDIO).max(now * 0.3));
        } else if self.automatic && self.calm >= self.wait && self.kbps < self.max {
            self.set(now * 1.25);
            self.since_raise = 0;
        }
        self.health = if behind >= 3.0 {
            "struggling"
        } else if behind >= 1.0 || self.kbps < self.max {
            "weak"
        } else {
            "good"
        };
        (self.kbps != before).then_some(self.kbps)
    }

    /// Also for putting it back when a change couldn't be made.
    pub fn set(&mut self, kbps: f64) {
        self.kbps = ((kbps / 10.0) as u32 * 10).clamp(self.floor, self.max);
        self.trouble = 0;
        self.calm = 0;
        self.since_change = 0;
    }
}

/// Upload speed in kbps, by sending made-up data to Cloudflare's public speed test.
/// Only runs when asked.
#[tauri::command]
pub async fn upload_speed() -> Result<f64, String> {
    let failed = |_| "The test didn't finish. Check your internet connection.".to_string();
    let client = reqwest::Client::builder().timeout(Duration::from_secs(60)).build().map_err(failed)?;
    // Bigger each time, until one takes long enough to trust.
    let mut size = 500_000usize;
    loop {
        let start = Instant::now();
        client.post("https://speed.cloudflare.com/__up").body(vec![0u8; size]).send().await.and_then(|r| r.error_for_status()).map_err(failed)?;
        let seconds = start.elapsed().as_secs_f64();
        if seconds >= 3.0 || size >= 32_000_000 {
            return Ok(size as f64 * 8.0 / 1000.0 / seconds);
        }
        size *= 2;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decides_the_same_as_the_mac() {
        let file: serde_json::Value = serde_json::from_str(include_str!("../../../Support/stream-quality-cases.json")).unwrap();
        let cases = file["cases"].as_array().unwrap();
        assert!(cases.len() >= 7);
        for case in cases {
            let mut rules = Rules::new(case["max"].as_u64().unwrap() as u32, case["automatic"].as_bool().unwrap());
            for (i, step) in case["steps"].as_array().unwrap().iter().enumerate() {
                for _ in 0..step["seconds"].as_u64().unwrap() {
                    rules.tick(step["sent"].as_f64().unwrap(), step["behind"].as_f64().unwrap());
                }
                let at = format!("{}, step {}", case["name"], i + 1);
                assert_eq!(u64::from(rules.kbps), step["kbps"].as_u64().unwrap(), "{at}");
                assert_eq!(rules.health, step["health"].as_str().unwrap(), "{at}");
            }
        }
    }
}
