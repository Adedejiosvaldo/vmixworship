//! AetherLink: the local-network API shared with the Mac app (docs/AETHERLINK.md).
//!
//! - An HTTP server (default port 7420) serving the phone remote, state as JSON
//!   and Server-Sent Events, and commands. `guard.rs` decides who may use it.
//! - Bonjour/mDNS advertising and discovery of other AetherCast desks.
//! - A follower connection for linked desks.
//!
//! The web UI owns the show: commands are forwarded to it as `link-request`
//! events and it answers with `link_reply`. It pushes state with `link_publish_state`.

use std::{
    collections::HashMap,
    convert::Infallible,
    net::{IpAddr, SocketAddr},
    sync::{
        atomic::{AtomicU64, Ordering},
        Arc, Mutex, RwLock,
    },
    time::Duration,
};

use axum::{
    body::Bytes,
    extract::{Path, Query, State},
    http::{header, StatusCode},
    response::{
        sse::{Event, KeepAlive, Sse},
        IntoResponse, Response,
    },
    routing::get,
    Json, Router,
};
use futures_util::{stream, StreamExt};
use serde::Serialize;
use serde_json::{json, Value};
use tauri::{
    ipc::{InvokeBody, Request},
    AppHandle, Emitter,
};
use tokio::sync::{broadcast, oneshot};
use tokio_stream::wrappers::BroadcastStream;

use crate::guard::{protect, Access};

const SERVICE_TYPE: &str = "_aethercast._tcp.local.";
const REMOTE_PAGE: &str = include_str!("../../../Sources/AetherCast/Resources/remote.html");

pub struct Link {
    inner: Arc<Inner>,
    server: Mutex<Option<(oneshot::Sender<()>, u16)>>,
    mdns: Mutex<Option<mdns_sd::ServiceDaemon>>,
    follow: Mutex<Option<tauri::async_runtime::JoinHandle<()>>>,
}

struct Inner {
    app: AppHandle,
    access: Arc<Access>,
    name: RwLock<String>,
    state: RwLock<String>,
    image: RwLock<Option<(String, Vec<u8>)>>,
    tx: broadcast::Sender<String>,
    pending: Mutex<HashMap<u64, oneshot::Sender<Result<Value, String>>>>,
    next_id: AtomicU64,
}

impl Link {
    pub fn new(app: AppHandle) -> Self {
        let (tx, _) = broadcast::channel(64);
        let ui = app.clone();
        // The web UI keeps the list of paired phones with the other settings.
        let access = Arc::new(Access::new(move |name, token| {
            let _ = ui.emit_to("main", "link-paired", json!({ "name": name, "token": token }));
        }));
        Link {
            inner: Arc::new(Inner {
                app,
                access,
                name: RwLock::new(computer_name()),
                state: RwLock::new("{}".into()),
                image: RwLock::new(None),
                tx,
                pending: Mutex::new(HashMap::new()),
                next_id: AtomicU64::new(1),
            }),
            server: Mutex::new(None),
            mdns: Mutex::new(None),
            follow: Mutex::new(None),
        }
    }

    pub fn shutdown(&self) {
        if let Some((stop, _)) = self.server.lock().unwrap().take() {
            let _ = stop.send(());
        }
        if let Some(d) = self.mdns.lock().unwrap().take() {
            let _ = d.shutdown();
        }
        if let Some(h) = self.follow.lock().unwrap().take() {
            h.abort();
        }
    }
}

// ---------------------------------------------------------------- helpers

pub fn computer_name() -> String {
    hostname::get()
        .ok()
        .and_then(|h| h.into_string().ok())
        .filter(|h| !h.is_empty())
        .unwrap_or_else(|| "AetherCast".into())
}

/// IPv4 addresses phones can reach (no loopback / link-local).
pub fn lan_addresses() -> Vec<String> {
    let mut ips: Vec<String> = local_ip_address::list_afinet_netifas()
        .unwrap_or_default()
        .into_iter()
        .filter_map(|(_, ip)| match ip {
            IpAddr::V4(v4) if !v4.is_loopback() && !v4.is_link_local() => Some(v4.to_string()),
            _ => None,
        })
        .collect();
    ips.sort();
    ips.dedup();
    // Put the address of the default route first.
    if let Ok(IpAddr::V4(main)) = local_ip_address::local_ip() {
        let main = main.to_string();
        ips.retain(|ip| ip != &main);
        ips.insert(0, main);
    }
    ips
}

/// Asks the web UI to do something and waits for its answer.
async fn ask_ui(inner: &Inner, payload: Value, timeout: Duration) -> Result<Value, String> {
    let id = inner.next_id.fetch_add(1, Ordering::Relaxed);
    let (tx, rx) = oneshot::channel();
    inner.pending.lock().unwrap().insert(id, tx);
    let mut msg = payload;
    msg["id"] = json!(id);
    if inner.app.emit_to("main", "link-request", msg).is_err() {
        inner.pending.lock().unwrap().remove(&id);
        return Err("The control window isn't ready".into());
    }
    match tokio::time::timeout(timeout, rx).await {
        Ok(Ok(result)) => result,
        _ => {
            inner.pending.lock().unwrap().remove(&id);
            Err("The app didn't answer in time".into())
        }
    }
}

/// Query-string arguments: numbers and true/false become JSON numbers and booleans.
fn query_args(query: &HashMap<String, String>) -> Value {
    let mut args = serde_json::Map::new();
    for (k, v) in query {
        if k == "pin" || k == "token" {
            continue;
        }
        let value = if let Ok(n) = v.parse::<i64>() {
            json!(n)
        } else if let Ok(f) = v.parse::<f64>() {
            json!(f)
        } else if v == "true" || v == "false" {
            json!(v == "true")
        } else {
            json!(v)
        };
        args.insert(k.clone(), value);
    }
    Value::Object(args)
}

// ---------------------------------------------------------------- routes

type Shared = Arc<Inner>;
type Q = Query<HashMap<String, String>>;

async fn remote_page() -> impl IntoResponse {
    ([(header::CONTENT_TYPE, "text/html; charset=utf-8"), (header::CACHE_CONTROL, "no-cache")], REMOTE_PAGE)
}

async fn info(State(inner): State<Shared>) -> impl IntoResponse {
    Json(json!({
        "app": "AetherCast Studio",
        "platform": std::env::consts::OS,
        "version": inner.app.package_info().version.to_string(),
        "name": *inner.name.read().unwrap(),
        "api": 1,
    }))
}

async fn state(State(inner): State<Shared>) -> Response {
    let body = inner.state.read().unwrap().clone();
    ([(header::CONTENT_TYPE, "application/json")], body).into_response()
}

async fn events(State(inner): State<Shared>) -> Response {
    let first = inner.state.read().unwrap().clone();
    let updates = BroadcastStream::new(inner.tx.subscribe()).filter_map(|r| async move { r.ok() });
    let events = stream::once(async move { first })
        .chain(updates)
        .map(|data| Ok::<_, Infallible>(Event::default().event("state").data(data)));
    // Ends when paired phones are forgotten; anyone still allowed reconnects by themselves.
    let mut revoked = inner.access.revocations();
    let events = events.take_until(Box::pin(async move {
        let _ = revoked.recv().await;
    }));
    Sse::new(events)
        .keep_alive(KeepAlive::new().interval(Duration::from_secs(15)).text("ping"))
        .into_response()
}

async fn run_command(inner: &Inner, cmd: String, args: Value) -> Response {
    match ask_ui(inner, json!({ "kind": "command", "cmd": cmd, "args": args }), Duration::from_secs(5)).await {
        Ok(_) => Json(json!({ "ok": true })).into_response(),
        Err(e) => {
            let status = if e.starts_with("Unknown command") { StatusCode::BAD_REQUEST } else { StatusCode::UNPROCESSABLE_ENTITY };
            (status, Json(json!({ "ok": false, "error": e }))).into_response()
        }
    }
}

async fn command_post(State(inner): State<Shared>, body: Bytes) -> Response {
    let parsed: Value = serde_json::from_slice(&body).unwrap_or(Value::Null);
    let Some(cmd) = parsed.get("cmd").and_then(Value::as_str) else {
        return (StatusCode::BAD_REQUEST, Json(json!({ "ok": false, "error": "Send JSON like {\"cmd\": \"slide.next\"}" }))).into_response();
    };
    let args = parsed.get("args").cloned().unwrap_or_else(|| json!({}));
    run_command(&inner, cmd.to_string(), args).await
}

async fn command_get(State(inner): State<Shared>, Path(cmd): Path<String>, Query(q): Q) -> Response {
    let args = query_args(&q);
    run_command(&inner, cmd, args).await
}

async fn file_doc(inner: Shared, q: HashMap<String, String>, kind: &str) -> Response {
    let images = q.get("images").map(|v| v != "0").unwrap_or(true);
    match ask_ui(&inner, json!({ "kind": kind, "images": images }), Duration::from_secs(60)).await {
        Ok(doc) => Json(doc).into_response(),
        Err(e) => (StatusCode::SERVICE_UNAVAILABLE, Json(json!({ "ok": false, "error": e }))).into_response(),
    }
}

async fn service(State(inner): State<Shared>, Query(q): Q) -> Response {
    file_doc(inner, q, "service").await
}

async fn library(State(inner): State<Shared>, Query(q): Q) -> Response {
    file_doc(inner, q, "library").await
}

async fn slide_image(State(inner): State<Shared>) -> Response {
    match inner.image.read().unwrap().clone() {
        Some((kind, bytes)) => ([(header::CONTENT_TYPE, kind)], bytes).into_response(),
        None => (StatusCode::NOT_FOUND, "No image slide is live").into_response(),
    }
}

fn router(inner: Shared) -> Router {
    let access = inner.access.clone();
    let routes = Router::new()
        .route("/", get(remote_page))
        .route("/remote", get(remote_page))
        .route("/api/info", get(info))
        .route("/api/state", get(state))
        .route("/api/events", get(events))
        .route("/api/command", axum::routing::post(command_post))
        .route("/api/command/{cmd}", get(command_get).post(command_get))
        .route("/api/service", get(service))
        .route("/api/library", get(library))
        .route("/api/slide-image", get(slide_image))
        .with_state(inner);
    protect(routes, access)
}

// ---------------------------------------------------------------- commands for the web UI

#[derive(Serialize)]
pub struct LinkStatus {
    running: bool,
    port: u16,
    name: String,
    addresses: Vec<String>,
    error: Option<String>,
}

/// Starts, restarts or stops the server and Bonjour advertising.
#[tauri::command]
pub async fn link_configure(
    link: tauri::State<'_, Link>,
    enabled: bool,
    port: u16,
    pin: String,
    tokens: Vec<String>,
    name: Option<String>,
) -> Result<LinkStatus, String> {
    link.inner.access.set_pin(pin.trim());
    link.inner.access.set_tokens(tokens);
    if let Some(n) = name.filter(|n| !n.trim().is_empty()) {
        *link.inner.name.write().unwrap() = n.trim().to_string();
    }
    let display_name = link.inner.name.read().unwrap().clone();

    // Stop whatever is running.
    if let Some((stop, _)) = link.server.lock().unwrap().take() {
        let _ = stop.send(());
    }
    if let Some(d) = link.mdns.lock().unwrap().take() {
        let _ = d.shutdown();
    }
    if !enabled {
        return Ok(LinkStatus { running: false, port, name: display_name, addresses: vec![], error: None });
    }

    let listener = match tokio::net::TcpListener::bind(("0.0.0.0", port)).await {
        Ok(l) => l,
        Err(e) => {
            return Ok(LinkStatus {
                running: false,
                port,
                name: display_name,
                addresses: vec![],
                error: Some(format!("Port {port} is busy or blocked ({e}). Pick another port.")),
            })
        }
    };
    let (stop_tx, stop_rx) = oneshot::channel::<()>();
    let app = router(link.inner.clone()).into_make_service_with_connect_info::<SocketAddr>();
    tauri::async_runtime::spawn(async move {
        let _ = axum::serve(listener, app)
            .with_graceful_shutdown(async {
                let _ = stop_rx.await;
            })
            .await;
    });
    *link.server.lock().unwrap() = Some((stop_tx, port));

    let addresses = lan_addresses();
    // Advertise on the network so other desks find this one. Failure here isn't fatal.
    if let Ok(daemon) = mdns_sd::ServiceDaemon::new() {
        let host = format!("{}.local.", computer_name().replace(' ', "-"));
        let version = link.inner.app.package_info().version.to_string();
        let ip = addresses.first().cloned().unwrap_or_default();
        let port_text = port.to_string();
        let props = [
            ("port", port_text.as_str()),
            ("name", display_name.as_str()),
            ("platform", std::env::consts::OS),
            ("version", version.as_str()),
            ("ip", ip.as_str()),
            ("api", "1"),
        ];
        if let Ok(info) = mdns_sd::ServiceInfo::new(SERVICE_TYPE, &display_name, &host, "", port, &props[..]) {
            if daemon.register(info.enable_addr_auto()).is_ok() {
                *link.mdns.lock().unwrap() = Some(daemon);
            }
        }
    }
    Ok(LinkStatus { running: true, port, name: display_name, addresses, error: None })
}

/// The phones that may connect without the PIN. Removing one disconnects it.
#[tauri::command]
pub fn link_set_tokens(link: tauri::State<'_, Link>, tokens: Vec<String>) {
    link.inner.access.set_tokens(tokens);
}

/// The web UI pushes the current state; connected remotes get it if it changed.
#[tauri::command]
pub fn link_publish_state(link: tauri::State<'_, Link>, json: String) {
    let mut cur = link.inner.state.write().unwrap();
    if *cur != json {
        cur.clone_from(&json);
        let _ = link.inner.tx.send(json);
    }
}

/// The live slide's image for linked desks; an empty body clears it.
#[tauri::command]
pub fn link_publish_image(link: tauri::State<'_, Link>, request: Request<'_>) {
    let kind = request
        .headers()
        .get("x-type")
        .and_then(|v| v.to_str().ok())
        .unwrap_or("image/jpeg")
        .to_string();
    let bytes = match request.body() {
        InvokeBody::Raw(b) if !b.is_empty() => Some(b.clone()),
        _ => None,
    };
    *link.inner.image.write().unwrap() = bytes.map(|b| (kind, b));
}

#[tauri::command]
pub fn link_reply(link: tauri::State<'_, Link>, id: u64, ok: bool, value: Option<Value>, error: Option<String>) {
    if let Some(tx) = link.inner.pending.lock().unwrap().remove(&id) {
        let _ = tx.send(if ok { Ok(value.unwrap_or(Value::Null)) } else { Err(error.unwrap_or_else(|| "Failed".into())) });
    }
}

#[derive(Serialize)]
pub struct Peer {
    name: String,
    platform: String,
    version: String,
    host: String,
    port: u16,
    url: String,
}

/// Looks for other AetherCast desks on the network for about two seconds.
#[tauri::command]
pub async fn link_discover(link: tauri::State<'_, Link>) -> Result<Vec<Peer>, String> {
    let own_port = link.server.lock().unwrap().as_ref().map(|(_, p)| *p);
    let own_ips = lan_addresses();
    tauri::async_runtime::spawn_blocking(move || {
        let daemon = mdns_sd::ServiceDaemon::new().map_err(|e| e.to_string())?;
        let rx = daemon.browse(SERVICE_TYPE).map_err(|e| e.to_string())?;
        let deadline = std::time::Instant::now() + Duration::from_millis(2200);
        let mut peers: Vec<Peer> = vec![];
        while let Some(left) = deadline.checked_duration_since(std::time::Instant::now()) {
            let Ok(event) = rx.recv_timeout(left) else { break };
            if let mdns_sd::ServiceEvent::ServiceResolved(info) = event {
                let txt_ip = info.get_property_val_str("ip").unwrap_or("").to_string();
                let host = if !txt_ip.is_empty() {
                    txt_ip
                } else if let Some(v4) = info.get_addresses_v4().into_iter().next() {
                    v4.to_string()
                } else {
                    continue;
                };
                // Skip this desk itself.
                if Some(info.port) == own_port && own_ips.contains(&host) {
                    continue;
                }
                if peers.iter().any(|p| p.host == host && p.port == info.port) {
                    continue;
                }
                peers.push(Peer {
                    name: info.get_property_val_str("name").unwrap_or(&info.fullname).to_string(),
                    platform: info.get_property_val_str("platform").unwrap_or("").to_string(),
                    version: info.get_property_val_str("version").unwrap_or("").to_string(),
                    url: format!("http://{host}:{}", info.port),
                    host,
                    port: info.port,
                });
            }
        }
        let _ = daemon.shutdown();
        Ok(peers)
    })
    .await
    .map_err(|e| e.to_string())?
}

/// QR code (SVG) for the phone remote address.
#[tauri::command]
pub fn link_qr(text: String) -> Result<String, String> {
    let code = qrcode::QrCode::new(text.as_bytes()).map_err(|e| e.to_string())?;
    Ok(code
        .render::<qrcode::render::svg::Color>()
        .min_dimensions(180, 180)
        .quiet_zone(true)
        .dark_color(qrcode::render::svg::Color("#000000"))
        .light_color(qrcode::render::svg::Color("#ffffff"))
        .build())
}

#[derive(Serialize)]
pub struct QrMatrix {
    size: usize,
    /// One character per square, row by row: '1' is dark.
    squares: String,
}

/// QR code for the giving / connect-card graphic, drawn by the page at any size.
/// Level M survives a little blur or glare on a projected screen.
#[tauri::command]
pub fn qr_matrix(text: String) -> Result<QrMatrix, String> {
    let code = qrcode::QrCode::with_error_correction_level(text.trim().as_bytes(), qrcode::EcLevel::M)
        .map_err(|_| "That's too long for a QR code. Use a shorter link.".to_string())?;
    let squares = code.to_colors().iter().map(|c| if *c == qrcode::Color::Dark { '1' } else { '0' }).collect();
    Ok(QrMatrix { size: code.width(), squares })
}

// ---------------------------------------------------------------- following another desk

fn client() -> reqwest::Client {
    reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(4))
        .user_agent("AetherCast-Windows")
        .build()
        .expect("http client")
}

fn lead_url(base: &str, path: &str, pin: &str) -> String {
    let sep = if path.contains('?') { '&' } else { '?' };
    format!("{}{}{}pin={}", base.trim_end_matches('/'), path, sep, urlencode(pin))
}

fn urlencode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

/// Subscribes to a lead desk's events and re-emits them as `link-follow-state`.
/// Reconnects every few seconds if the lead goes away.
#[tauri::command]
pub fn link_follow(app: AppHandle, link: tauri::State<'_, Link>, url: String, pin: String) {
    if let Some(h) = link.follow.lock().unwrap().take() {
        h.abort();
    }
    let handle = tauri::async_runtime::spawn(async move {
        let http = client();
        loop {
            let res = http.get(lead_url(&url, "/api/events", &pin)).send().await;
            match res {
                Ok(resp) if resp.status() == reqwest::StatusCode::UNAUTHORIZED => {
                    let _ = app.emit("link-follow-status", json!({ "connected": false, "error": "The lead desk refused the PIN. Check it and press Follow again." }));
                    // Trying the same PIN again would only lock this desk out.
                    return;
                }
                Ok(resp) if resp.status() == reqwest::StatusCode::TOO_MANY_REQUESTS => {
                    let _ = app.emit("link-follow-status", json!({ "connected": false, "error": "Too many wrong PINs. The lead desk will accept this one again within 10 minutes." }));
                    tokio::time::sleep(Duration::from_secs(57)).await;
                }
                Ok(resp) if resp.status().is_success() => {
                    let _ = app.emit("link-follow-status", json!({ "connected": true }));
                    let mut body = resp.bytes_stream();
                    let mut buf = String::new();
                    let (mut event, mut data) = (String::new(), String::new());
                    while let Some(Ok(chunk)) = body.next().await {
                        buf.push_str(&String::from_utf8_lossy(&chunk));
                        while let Some(pos) = buf.find('\n') {
                            let line = buf[..pos].trim_end_matches('\r').to_string();
                            buf.drain(..=pos);
                            if line.is_empty() {
                                if event == "state" && !data.is_empty() {
                                    let _ = app.emit("link-follow-state", data.clone());
                                }
                                event.clear();
                                data.clear();
                            } else if let Some(v) = line.strip_prefix("event:") {
                                event = v.trim().to_string();
                            } else if let Some(v) = line.strip_prefix("data:") {
                                if !data.is_empty() {
                                    data.push('\n');
                                }
                                data.push_str(v.strip_prefix(' ').unwrap_or(v));
                            }
                        }
                    }
                    let _ = app.emit("link-follow-status", json!({ "connected": false, "error": "Lost the connection to the lead desk. Retrying…" }));
                }
                Ok(resp) => {
                    let _ = app.emit("link-follow-status", json!({ "connected": false, "error": format!("The lead desk answered {}", resp.status()) }));
                }
                Err(_) => {
                    let _ = app.emit("link-follow-status", json!({ "connected": false, "error": "Can't reach the lead desk. Retrying…" }));
                }
            }
            tokio::time::sleep(Duration::from_secs(3)).await;
        }
    });
    *link.follow.lock().unwrap() = Some(handle);
}

#[tauri::command]
pub fn link_unfollow(link: tauri::State<'_, Link>) {
    if let Some(h) = link.follow.lock().unwrap().take() {
        h.abort();
    }
}

/// Sends a command to the lead desk (follower's slide keys).
#[tauri::command]
pub async fn link_lead_command(url: String, pin: String, cmd: String, args: Option<Value>) -> Result<(), String> {
    let res = client()
        .post(lead_url(&url, "/api/command", &pin))
        .json(&json!({ "cmd": cmd, "args": args.unwrap_or_else(|| json!({})) }))
        .send()
        .await
        .map_err(|_| "Can't reach the lead desk".to_string())?;
    if res.status().is_success() {
        Ok(())
    } else {
        let v: Value = res.json().await.unwrap_or(Value::Null);
        Err(v.get("error").and_then(Value::as_str).unwrap_or("The lead desk refused the command").to_string())
    }
}

/// GET a JSON document from the lead desk (service, library, info).
#[tauri::command]
pub async fn link_lead_fetch(url: String, pin: String, path: String) -> Result<String, String> {
    let res = client()
        .get(lead_url(&url, &path, &pin))
        .timeout(Duration::from_secs(90))
        .send()
        .await
        .map_err(|_| "Can't reach the lead desk".to_string())?;
    if res.status() == reqwest::StatusCode::UNAUTHORIZED {
        return Err("The lead desk refused the PIN".into());
    }
    if !res.status().is_success() {
        return Err(format!("The lead desk answered {}", res.status()));
    }
    res.text().await.map_err(|e| e.to_string())
}

/// The lead desk's live slide image.
#[tauri::command]
pub async fn link_lead_image(url: String, pin: String) -> Result<tauri::ipc::Response, String> {
    let res = client()
        .get(lead_url(&url, "/api/slide-image", &pin))
        .send()
        .await
        .map_err(|_| "Can't reach the lead desk".to_string())?;
    if !res.status().is_success() {
        return Err("No image".into());
    }
    let bytes = res.bytes().await.map_err(|e| e.to_string())?;
    Ok(tauri::ipc::Response::new(bytes.to_vec()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn query_args_are_typed() {
        let mut q = HashMap::new();
        q.insert("number".to_string(), "2".to_string());
        q.insert("on".to_string(), "true".to_string());
        q.insert("text".to_string(), "Wrap up".to_string());
        q.insert("pin".to_string(), "1234".to_string());
        q.insert("token".to_string(), "abc".to_string());
        let v = query_args(&q);
        assert_eq!(v["number"], json!(2));
        assert_eq!(v["on"], json!(true));
        assert_eq!(v["text"], json!("Wrap up"));
        assert!(v.get("pin").is_none() && v.get("token").is_none());
    }

    #[test]
    fn lead_urls_carry_the_pin() {
        assert_eq!(lead_url("http://10.0.0.2:7420/", "/api/events", "12 34"), "http://10.0.0.2:7420/api/events?pin=12%2034");
        assert_eq!(lead_url("http://h:1", "/api/service?images=0", "1"), "http://h:1/api/service?images=0&pin=1");
    }

    #[test]
    fn qr_squares() {
        let m = qr_matrix(" https://example.church/give ".into()).unwrap();
        assert_eq!(m.squares.len(), m.size * m.size);
        assert!(m.squares.starts_with("11111110")); // a finder square's top edge, then its gap
        assert!(qr_matrix("x".repeat(4000)).is_err());
    }

    #[test]
    fn qr_is_svg() {
        assert!(link_qr("http://192.168.1.20:7420/?pin=1234".into()).unwrap().contains("<svg"));
    }
}
