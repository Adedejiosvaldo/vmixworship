//! Who may use the phone remote. Mirrors `LinkGuard` in the Mac app
//! (Sources/AetherCast/Engine/AetherLink.swift); keep the two in step.
//!
//! Paired phones use a long random token; Companion and linked desks use the PIN.
//! Wrong guesses lock an address out, and pages on other websites are refused.

use std::{
    collections::{HashMap, HashSet},
    net::SocketAddr,
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

use axum::{
    body::Bytes,
    extract::{ConnectInfo, Query, Request, State},
    http::{header, HeaderMap, HeaderValue, Method, StatusCode},
    middleware::Next,
    response::{IntoResponse, Response},
    Json, Router,
};
use serde_json::{json, Value};
use tokio::sync::broadcast;

/// Wrong PINs one address may send before it's locked out, and for how long.
const PER_ADDRESS_LIMIT: usize = 5;
const LOCKOUT: Duration = Duration::from_secs(600);
/// Wrong PINs from everyone together before PINs are refused for a while.
const OVERALL_LIMIT: usize = 20;
const OVERALL_LOCKOUT: Duration = Duration::from_secs(300);
const WINDOW: Duration = Duration::from_secs(600);

#[derive(Debug, PartialEq, Eq)]
pub enum Decision {
    Allowed,
    WrongCredentials,
    LockedOut { seconds: u64 },
    ForeignSite,
}

#[derive(Default)]
pub struct LinkGuard {
    pub pin: String,
    pub tokens: HashSet<String>,
    failures: HashMap<String, Vec<Instant>>,
    all_failures: Vec<Instant>,
    locked_until: HashMap<String, Instant>,
    pins_locked_until: Option<Instant>,
}

/// What a request says about itself.
#[derive(Default, Clone, Copy)]
pub struct Caller<'a> {
    pub pin: Option<&'a str>,
    pub token: Option<&'a str>,
    pub address: &'a str,
    pub origin: Option<&'a str>,
    pub host: Option<&'a str>,
}

impl LinkGuard {
    pub fn check(&mut self, caller: Caller, now: Instant) -> Decision {
        if is_foreign(caller.origin, caller.host) {
            return Decision::ForeignSite;
        }
        let pin = caller.pin.unwrap_or("");
        let token = caller.token.unwrap_or("");
        if !token.is_empty() && self.tokens.contains(token) {
            return Decision::Allowed;
        }
        self.locked_until.retain(|_, until| *until > now);
        let locked = self.locked_until.get(caller.address).copied().or(self.pins_locked_until.filter(|u| *u > now));
        if let Some(until) = locked {
            return Decision::LockedOut { seconds: (until - now).as_secs_f64().ceil() as u64 };
        }
        if !self.pin.is_empty() && same(pin, &self.pin) {
            self.failures.remove(caller.address);
            return Decision::Allowed;
        }
        if pin.is_empty() && token.is_empty() {
            return Decision::WrongCredentials;
        }
        // Count the wrong guess.
        let recent = |t: &Instant| now.duration_since(*t) < WINDOW;
        self.failures.retain(|_, times| {
            times.retain(recent);
            !times.is_empty()
        });
        self.all_failures.retain(recent);
        self.all_failures.push(now);
        let mine = self.failures.entry(caller.address.to_string()).or_default();
        mine.push(now);
        if mine.len() >= PER_ADDRESS_LIMIT {
            self.failures.remove(caller.address);
            self.locked_until.insert(caller.address.to_string(), now + LOCKOUT);
        }
        if self.all_failures.len() >= OVERALL_LIMIT {
            self.all_failures.clear();
            self.pins_locked_until = Some(now + OVERALL_LOCKOUT);
        }
        Decision::WrongCredentials
    }
}

/// Browsers send the page's Origin; this server's own page sends this host, and
/// apps like Companion send none.
fn is_foreign(origin: Option<&str>, host: Option<&str>) -> bool {
    let Some(origin) = origin.filter(|o| !o.is_empty()) else { return false };
    let Some((_, rest)) = origin.split_once("://") else { return true };
    let Some(host) = host else { return true };
    !rest.trim_end_matches('/').eq_ignore_ascii_case(host)
}

/// Compares without stopping at the first difference, so timing doesn't reveal the PIN.
fn same(a: &str, b: &str) -> bool {
    a.len() == b.len() && a.bytes().zip(b.bytes()).fold(0, |acc, (x, y)| acc | (x ^ y)) == 0
}

pub fn new_token() -> Result<String, String> {
    let mut bytes = [0u8; 32];
    getrandom::fill(&mut bytes).map_err(|e| e.to_string())?;
    Ok(bytes.iter().map(|b| format!("{b:02x}")).collect())
}

type OnPair = dyn Fn(&str, &str) + Send + Sync;

/// The guard as the server uses it.
pub struct Access {
    guard: Mutex<LinkGuard>,
    /// Sent when paired phones are forgotten, so their open connections close.
    revoked: broadcast::Sender<()>,
    on_pair: Box<OnPair>,
}

impl Access {
    /// `on_pair` gets each new device's name and token, to save them.
    pub fn new(on_pair: impl Fn(&str, &str) + Send + Sync + 'static) -> Self {
        Access { guard: Mutex::default(), revoked: broadcast::channel(4).0, on_pair: Box::new(on_pair) }
    }

    pub fn set_pin(&self, pin: &str) {
        self.guard.lock().unwrap().pin = pin.to_string();
    }

    pub fn set_tokens(&self, tokens: Vec<String>) {
        let tokens: HashSet<String> = tokens.into_iter().filter(|t| !t.is_empty()).collect();
        let mut guard = self.guard.lock().unwrap();
        let lost_some = !guard.tokens.is_subset(&tokens);
        guard.tokens = tokens;
        drop(guard);
        if lost_some {
            let _ = self.revoked.send(());
        }
    }

    pub fn revocations(&self) -> broadcast::Receiver<()> {
        self.revoked.subscribe()
    }

    fn check(&self, query: &HashMap<String, String>, headers: &HeaderMap, address: &str) -> Decision {
        let head = |name: &str| headers.get(name).and_then(|v| v.to_str().ok());
        let caller = Caller {
            pin: query.get("pin").map(String::as_str).or_else(|| head("x-aethercast-pin")),
            token: query.get("token").map(String::as_str).or_else(|| head("x-aethercast-token")),
            address,
            // A header that isn't plain text can't be this server's own page.
            origin: headers.get(header::ORIGIN).map(|v| v.to_str().unwrap_or("null")),
            host: head("host"),
        };
        self.guard.lock().unwrap().check(caller, Instant::now())
    }
}

fn refuse(status: StatusCode, message: impl Into<String>) -> Response {
    (status, Json(json!({ "ok": false, "error": message.into() }))).into_response()
}

/// `POST /api/pair`: swaps the PIN for a token this device keeps.
async fn pair(State(access): State<Arc<Access>>, body: Bytes) -> Response {
    let name = serde_json::from_slice::<Value>(&body)
        .ok()
        .and_then(|v| v.get("name").and_then(Value::as_str).map(|n| n.chars().take(60).collect::<String>()))
        .filter(|n| !n.trim().is_empty())
        .unwrap_or_else(|| "Phone".into());
    let token = match new_token() {
        Ok(t) => t,
        Err(e) => return refuse(StatusCode::SERVICE_UNAVAILABLE, e),
    };
    access.guard.lock().unwrap().tokens.insert(token.clone());
    (access.on_pair)(&name, &token);
    Json(json!({ "ok": true, "token": token })).into_response()
}

async fn gate(
    State(access): State<Arc<Access>>,
    ConnectInfo(peer): ConnectInfo<SocketAddr>,
    Query(query): Query<HashMap<String, String>>,
    request: Request,
    next: Next,
) -> Response {
    let mut response = if request.method() == Method::OPTIONS {
        // No cross-site access: other websites can't call this, even with a guessed PIN.
        refuse(StatusCode::FORBIDDEN, "Not allowed")
    } else if matches!(request.uri().path(), "/" | "/remote" | "/api/info") {
        next.run(request).await
    } else {
        match access.check(&query, request.headers(), &peer.ip().to_string()) {
            Decision::Allowed => next.run(request).await,
            Decision::ForeignSite => refuse(StatusCode::FORBIDDEN, "Requests from other websites aren't allowed"),
            Decision::LockedOut { seconds } => refuse(
                StatusCode::TOO_MANY_REQUESTS,
                format!("Too many wrong PINs. Try again in {} minutes.", seconds.div_ceil(60).max(1)),
            ),
            Decision::WrongCredentials => refuse(StatusCode::UNAUTHORIZED, "Wrong or missing PIN"),
        }
    };
    let h = response.headers_mut();
    h.insert(header::X_CONTENT_TYPE_OPTIONS, HeaderValue::from_static("nosniff"));
    h.insert(header::REFERRER_POLICY, HeaderValue::from_static("no-referrer"));
    h.insert(header::X_FRAME_OPTIONS, HeaderValue::from_static("DENY"));
    response
}

/// Adds pairing to `routes` and puts every route but the page and /api/info behind the guard.
/// Serve it with connect info, so lockouts know who is calling.
pub fn protect(routes: Router, access: Arc<Access>) -> Router {
    let pairing = Router::new().route("/api/pair", axum::routing::post(pair)).with_state(access.clone());
    routes.merge(pairing).layer(axum::middleware::from_fn_with_state(access, gate))
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::routing::get;

    fn guard() -> LinkGuard {
        LinkGuard { pin: "482913".into(), tokens: HashSet::from(["tok".to_string()]), ..Default::default() }
    }
    fn pin<'a>(pin: &'a str, address: &'a str) -> Caller<'a> {
        Caller { pin: Some(pin), address, ..Default::default() }
    }
    fn token(token: &str) -> Caller<'_> {
        Caller { token: Some(token), address: "a", ..Default::default() }
    }

    #[test]
    fn pin_or_token_works_and_nothing_else() {
        let (mut g, now) = (guard(), Instant::now());
        assert_eq!(g.check(pin("482913", "a"), now), Decision::Allowed);
        assert_eq!(g.check(token("tok"), now), Decision::Allowed);
        assert_eq!(g.check(pin("000000", "a"), now), Decision::WrongCredentials);
        assert_eq!(g.check(token("nope"), now), Decision::WrongCredentials);
        // With no PIN set, an empty PIN doesn't get in.
        assert_eq!(LinkGuard::default().check(pin("", "a"), now), Decision::WrongCredentials);
    }

    #[test]
    fn five_wrong_pins_lock_one_address_for_ten_minutes() {
        let (mut g, now) = (guard(), Instant::now());
        // Asking without a PIN isn't a guess.
        for _ in 0..10 {
            g.check(Caller { address: "a", ..Default::default() }, now);
        }
        for _ in 0..5 {
            assert_eq!(g.check(pin("1", "a"), now), Decision::WrongCredentials);
        }
        assert_eq!(g.check(pin("482913", "a"), now), Decision::LockedOut { seconds: 600 });
        assert_eq!(g.check(token("tok"), now), Decision::Allowed);
        assert_eq!(g.check(pin("482913", "b"), now), Decision::Allowed);
        assert_eq!(g.check(pin("482913", "a"), now + Duration::from_secs(601)), Decision::Allowed);
    }

    #[test]
    fn many_addresses_pause_pins_for_everyone_but_paired_phones() {
        let (mut g, now) = (guard(), Instant::now());
        for i in 0..20 {
            g.check(pin("1", &format!("10.0.0.{i}")), now);
        }
        assert_eq!(g.check(pin("482913", "new"), now), Decision::LockedOut { seconds: 300 });
        assert_eq!(g.check(token("tok"), now), Decision::Allowed);
        assert_eq!(g.check(pin("482913", "new"), now + Duration::from_secs(301)), Decision::Allowed);
    }

    #[test]
    fn other_websites_are_foreign() {
        let host = Some("192.168.1.20:7420");
        assert!(!is_foreign(None, host));
        assert!(!is_foreign(Some("http://192.168.1.20:7420"), host));
        assert!(is_foreign(Some("https://evil.example"), host));
        assert!(is_foreign(Some("http://192.168.1.20:8080"), host));
        assert!(is_foreign(Some("null"), host));
    }

    #[test]
    fn tokens_are_long_and_random() {
        let (a, b) = (new_token().unwrap(), new_token().unwrap());
        assert!(a.len() == 64 && a != b);
    }

    /// The same checks as the Mac app's server test, over a real connection.
    #[tokio::test]
    async fn over_the_network() {
        let saved = Arc::new(Mutex::new(Vec::new()));
        let sink = saved.clone();
        let access = Arc::new(Access::new(move |name, token| sink.lock().unwrap().push((name.to_string(), token.to_string()))));
        access.set_pin("482913");
        let routes = Router::new().route("/", get(|| async { "page" })).route("/api/state", get(|| async { "{}" }));
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let base = format!("http://{}", listener.local_addr().unwrap());
        let app = protect(routes, access.clone()).into_make_service_with_connect_info::<SocketAddr>();
        tokio::spawn(async move { axum::serve(listener, app).await });

        let http = reqwest::Client::new();
        let get = |path: String| http.get(format!("{base}{path}")).send();
        assert_eq!(get("/".into()).await.unwrap().status(), 200);
        assert_eq!(get("/api/state".into()).await.unwrap().status(), 401);
        let foreign = http.get(format!("{base}/api/state?pin=482913")).header("Origin", "https://evil.example");
        let foreign = foreign.send().await.unwrap();
        assert_eq!(foreign.status(), 403);
        assert!(foreign.headers().get("access-control-allow-origin").is_none());
        assert_eq!(http.post(format!("{base}/api/pair?pin=1")).send().await.unwrap().status(), 401);

        // The phone page sends its own Origin.
        let paired = http.post(format!("{base}/api/pair?pin=482913")).header("Origin", &base).body(r#"{"name":"iPhone"}"#);
        let body: Value = paired.send().await.unwrap().json().await.unwrap();
        let token = body["token"].as_str().unwrap().to_string();
        assert_eq!(*saved.lock().unwrap(), vec![("iPhone".to_string(), token.clone())]);
        assert_eq!(get(format!("/api/state?token={token}")).await.unwrap().status(), 200);

        for _ in 0..5 {
            get("/api/state?pin=000000".into()).await.unwrap();
        }
        assert_eq!(get("/api/state?pin=482913".into()).await.unwrap().status(), 429);
        assert_eq!(get(format!("/api/state?token={token}")).await.unwrap().status(), 200);

        // Forgetting phones cancels the token and tells open connections to close.
        let mut revoked = access.revocations();
        access.set_tokens(vec![]);
        assert!(revoked.try_recv().is_ok());
        assert_ne!(get(format!("/api/state?token={token}")).await.unwrap().status(), 200);
    }
}
