//! Moves network PTZ cameras with VISCA. Mirrors Sources/AetherCast/Engine/PTZ.swift.

use std::{
    collections::HashMap,
    io::{ErrorKind, Read, Write},
    net::{SocketAddr, TcpStream, ToSocketAddrs, UdpSocket},
    sync::{Arc, Mutex},
    time::Duration,
};

use serde::Deserialize;

#[derive(Deserialize, Clone, Copy, Debug, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum Wire {
    /// Sony's VISCA over IP: each command in an 8-byte header.
    Sony,
    /// Plain VISCA over UDP, as PTZOptics, BirdDog, Marshall and most others accept.
    Udp,
    Tcp,
}

impl Wire {
    fn default_port(self) -> u16 {
        match self {
            Wire::Sony => 52381,
            Wire::Udp => 1259,
            Wire::Tcp => 5678,
        }
    }
}

/// `pan` is -1 left, 1 right; `tilt` is -1 down, 1 up; `speed` is 0 to 1.
#[derive(Deserialize, Debug)]
#[serde(tag = "do", rename_all = "lowercase")]
pub enum Action {
    Drive { pan: i8, tilt: i8, speed: f64 },
    Stop,
    Zoom { direction: i8, speed: f64 },
    Home,
    Recall { preset: u8 },
    Store { preset: u8 },
}

fn speed(value: f64, max: f64) -> u8 {
    (value * max).round().clamp(1.0, max) as u8
}

/// The VISCA bytes for camera address 1.
pub fn bytes(action: &Action) -> Vec<u8> {
    match *action {
        Action::Drive { pan, tilt, speed: s } => {
            let p = match pan.signum() {
                -1 => 1,
                1 => 2,
                _ => 3,
            };
            let t = match tilt.signum() {
                1 => 1,
                -1 => 2,
                _ => 3,
            };
            vec![0x81, 0x01, 0x06, 0x01, speed(s, 24.0), speed(s, 20.0), p, t, 0xFF]
        }
        Action::Stop => vec![0x81, 0x01, 0x06, 0x01, 0x01, 0x01, 0x03, 0x03, 0xFF],
        Action::Zoom { direction, speed: s } => {
            let z = match direction.signum() {
                1 => 0x20 | speed(s, 7.0),
                -1 => 0x30 | speed(s, 7.0),
                _ => 0x00,
            };
            vec![0x81, 0x01, 0x04, 0x07, z, 0xFF]
        }
        Action::Home => vec![0x81, 0x01, 0x06, 0x04, 0xFF],
        // Presets are numbered from 1 here; VISCA counts from 0.
        Action::Recall { preset } => vec![0x81, 0x01, 0x04, 0x3F, 0x02, preset.saturating_sub(1), 0xFF],
        Action::Store { preset } => vec![0x81, 0x01, 0x04, 0x3F, 0x01, preset.saturating_sub(1), 0xFF],
    }
}

/// Sony's header: type 01 00 (command), payload length, sequence number.
fn sony_packet(payload: &[u8], sequence: u32) -> Vec<u8> {
    let mut out = vec![0x01, 0x00];
    out.extend((payload.len() as u16).to_be_bytes());
    out.extend(sequence.to_be_bytes());
    out.extend(payload);
    out
}

/// Sony's "reset sequence number" message, sent once on connecting.
const SONY_RESET: [u8; 9] = [0x02, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01];

enum Socket {
    Udp(UdpSocket),
    Tcp(TcpStream),
}

struct Link {
    socket: Socket,
    sequence: u32,
}

impl Link {
    fn open(address: SocketAddr, wire: Wire) -> std::io::Result<Link> {
        let socket = if wire == Wire::Tcp {
            let stream = TcpStream::connect_timeout(&address, Duration::from_secs(3))?;
            stream.set_nodelay(true)?;
            stream.set_write_timeout(Some(Duration::from_secs(2)))?;
            Socket::Tcp(stream)
        } else {
            let any = if address.is_ipv4() { "0.0.0.0:0" } else { "[::]:0" };
            let socket = UdpSocket::bind(any)?;
            socket.connect(address)?;
            if wire == Wire::Sony {
                socket.send(&SONY_RESET)?;
            }
            Socket::Udp(socket)
        };
        Ok(Link { socket, sequence: 0 })
    }

    fn send(&mut self, command: &[u8], wire: Wire) -> std::io::Result<()> {
        match &mut self.socket {
            Socket::Udp(socket) => {
                if wire == Wire::Sony {
                    self.sequence = self.sequence.wrapping_add(1);
                    socket.send(&sony_packet(command, self.sequence))?;
                } else {
                    socket.send(command)?;
                }
            }
            Socket::Tcp(stream) => {
                // Throw away the camera's replies, so they never fill up.
                stream.set_nonblocking(true)?;
                let mut reply = [0u8; 256];
                loop {
                    match stream.read(&mut reply) {
                        Ok(0) => return Err(ErrorKind::ConnectionReset.into()),
                        Ok(_) => continue,
                        Err(e) if e.kind() == ErrorKind::WouldBlock => break,
                        Err(e) => return Err(e),
                    }
                }
                stream.set_nonblocking(false)?;
                stream.write_all(command)?;
            }
        }
        Ok(())
    }
}

type Key = (String, u16, Wire);

#[derive(Default, Clone)]
pub struct Ptz(Arc<Mutex<HashMap<Key, Link>>>);

impl std::hash::Hash for Wire {
    fn hash<H: std::hash::Hasher>(&self, state: &mut H) {
        (*self as u8).hash(state);
    }
}

impl Ptz {
    fn send(&self, host: &str, port: Option<u16>, wire: Wire, action: &Action) -> Result<(), String> {
        let host = host.trim();
        let port = port.filter(|p| *p > 0).unwrap_or(wire.default_port());
        let unreachable = |e: std::io::Error| format!("The camera at {host} can't be reached ({e}).");
        let key = (host.to_string(), port, wire);
        let command = bytes(action);
        let mut links = self.0.lock().map_err(|e| e.to_string())?;
        // A connection the camera has dropped is opened again once.
        if let Some(link) = links.get_mut(&key) {
            if link.send(&command, wire).is_ok() {
                return Ok(());
            }
            links.remove(&key);
        }
        let address = (host, port)
            .to_socket_addrs()
            .map_err(unreachable)?
            .next()
            .ok_or_else(|| format!("“{host}” isn't an address AetherCast can find."))?;
        let mut link = Link::open(address, wire).map_err(unreachable)?;
        link.send(&command, wire).map_err(unreachable)?;
        links.insert(key, link);
        Ok(())
    }
}

/// The web UI sends one at a time, in order, so a Stop can't overtake a move.
#[tauri::command]
pub async fn ptz_send(
    ptz: tauri::State<'_, Ptz>,
    host: String,
    port: Option<u16>,
    wire: Wire,
    action: Action,
) -> Result<(), String> {
    let ptz = ptz.inner().clone();
    tauri::async_runtime::spawn_blocking(move || ptz.send(&host, port, wire, &action))
        .await
        .map_err(|e| e.to_string())?
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The same bytes the Mac app's tests expect.
    #[test]
    fn commands_match_the_protocol() {
        let drive = |pan, tilt, speed| bytes(&Action::Drive { pan, tilt, speed });
        assert_eq!(drive(-1, 0, 1.0), [0x81, 0x01, 0x06, 0x01, 0x18, 0x14, 0x01, 0x03, 0xFF]);
        assert_eq!(drive(1, -1, 0.5), [0x81, 0x01, 0x06, 0x01, 0x0C, 0x0A, 0x02, 0x02, 0xFF]);
        assert_eq!(drive(0, 1, 0.0)[4], 1); // never speed 0
        assert_eq!(bytes(&Action::Zoom { direction: 1, speed: 1.0 }), [0x81, 0x01, 0x04, 0x07, 0x27, 0xFF]);
        assert_eq!(bytes(&Action::Zoom { direction: -1, speed: 0.5 })[4], 0x34);
        assert_eq!(bytes(&Action::Zoom { direction: 0, speed: 1.0 })[4], 0x00);
        assert_eq!(bytes(&Action::Recall { preset: 1 }), [0x81, 0x01, 0x04, 0x3F, 0x02, 0x00, 0xFF]);
        assert_eq!(bytes(&Action::Store { preset: 6 }), [0x81, 0x01, 0x04, 0x3F, 0x01, 0x05, 0xFF]);
        assert_eq!(
            sony_packet(&bytes(&Action::Home), 0x0102_0304),
            [0x01, 0x00, 0x00, 0x05, 0x01, 0x02, 0x03, 0x04, 0x81, 0x01, 0x06, 0x04, 0xFF]
        );
    }

    #[test]
    fn actions_read_what_the_page_sends() {
        let a: Action = serde_json::from_str(r#"{"do":"drive","pan":-1,"tilt":0,"speed":0.5}"#).unwrap();
        assert!(matches!(a, Action::Drive { pan: -1, tilt: 0, .. }));
        let w: Wire = serde_json::from_str(r#""sony""#).unwrap();
        assert_eq!(w, Wire::Sony);
    }

    #[test]
    fn reaches_a_camera_over_udp_and_sony() {
        let camera = UdpSocket::bind("127.0.0.1:0").unwrap();
        camera.set_read_timeout(Some(Duration::from_secs(5))).unwrap();
        let port = camera.local_addr().unwrap().port();
        let receive = || {
            let mut b = [0u8; 64];
            let n = camera.recv(&mut b).unwrap();
            b[..n].to_vec()
        };
        let ptz = Ptz::default();
        ptz.send("127.0.0.1", Some(port), Wire::Udp, &Action::Stop).unwrap();
        assert_eq!(receive(), bytes(&Action::Stop));
        ptz.send("127.0.0.1", Some(port), Wire::Sony, &Action::Home).unwrap();
        ptz.send("127.0.0.1", Some(port), Wire::Sony, &Action::Stop).unwrap();
        assert_eq!(receive(), SONY_RESET);
        assert_eq!(receive(), sony_packet(&bytes(&Action::Home), 1));
        assert_eq!(receive(), sony_packet(&bytes(&Action::Stop), 2));
    }

    #[test]
    fn reconnects_over_tcp_and_names_a_camera_that_is_gone() {
        let camera = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let port = camera.local_addr().unwrap().port();
        let ptz = Ptz::default();
        let read = |stream: &mut TcpStream| {
            let mut b = [0u8; 9];
            stream.read_exact(&mut b).unwrap();
            b.to_vec()
        };
        ptz.send("127.0.0.1", Some(port), Wire::Tcp, &Action::Stop).unwrap();
        let (mut first, _) = camera.accept().unwrap();
        assert_eq!(read(&mut first), bytes(&Action::Stop));
        drop(first); // the camera restarts
        std::thread::sleep(Duration::from_millis(50));
        ptz.send("127.0.0.1", Some(port), Wire::Tcp, &Action::Stop).unwrap();
        let (mut second, _) = camera.accept().unwrap();
        assert_eq!(read(&mut second), bytes(&Action::Stop));
        drop((second, camera));
        std::thread::sleep(Duration::from_millis(50));
        let error = ptz.send("127.0.0.1", Some(port), Wire::Tcp, &Action::Stop).unwrap_err();
        assert!(error.contains("127.0.0.1"), "{error}");
    }
}
