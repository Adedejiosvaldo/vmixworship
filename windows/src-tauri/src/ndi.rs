//! NDI® network video, loaded at runtime from NDI's free runtime
//! (Processing.NDI.Lib.x64.dll, which the NDI Runtime installer puts on the PATH
//! and names in NDI_RUNTIME_DIR_V6). The app runs normally without it; NDI features
//! just stay unavailable. Port of the Mac app's NDI.swift.
//!
//! Receiving covers NDI|HX as well as full NDI: the library decodes H.264 / H.265 and
//! hands over ordinary frames. Sending is full NDI only (HX needs NDI's paid SDK).
//!
//! The page can't take raw video fast enough through IPC, so a received picture is
//! encoded as JPEG and served as an MJPEG stream on 127.0.0.1, which an <img> plays
//! natively. Sound goes to the page through a Tauri channel. Program goes the other
//! way as raw RGBA frames.
//!
//! NDI® is a registered trademark of Vizrt NDI AB.

use std::{
    collections::HashMap,
    ffi::{c_char, c_void, CStr, CString},
    sync::{
        atomic::{AtomicBool, AtomicU64, Ordering},
        Arc, Mutex, OnceLock,
    },
    thread,
    time::{Duration, Instant},
};

use axum::{
    body::{Body, Bytes},
    extract::{Path, State as AxState},
    http::{header, HeaderValue, StatusCode},
    response::{IntoResponse, Response},
    routing::get,
    Router,
};
use serde::Serialize;
use tauri::{
    ipc::{Channel, InvokeBody, InvokeResponseBody, Request},
    State,
};
use tokio::sync::watch;


// ---------------------------------------------------------------- C layout (NDI SDK 5/6, 64-bit)

#[repr(C)]
struct SourceT {
    p_ndi_name: *const c_char,
    p_url_address: *const c_char,
}

#[repr(C)]
struct SendCreateT {
    p_ndi_name: *const c_char,
    p_groups: *const c_char,
    clock_video: bool,
    clock_audio: bool,
}

#[repr(C)]
struct FindCreateT {
    show_local_sources: bool,
    p_groups: *const c_char,
    p_extra_ips: *const c_char,
}

#[repr(C)]
struct RecvCreateV3T {
    source_to_connect_to: SourceT,
    color_format: i32,
    bandwidth: i32,
    allow_video_fields: bool,
    p_ndi_recv_name: *const c_char,
}

#[repr(C)]
struct VideoFrameV2T {
    xres: i32,
    yres: i32,
    four_cc: u32,
    frame_rate_n: i32,
    frame_rate_d: i32,
    picture_aspect_ratio: f32,
    frame_format_type: i32,
    timecode: i64,
    p_data: *mut u8,
    line_stride_in_bytes: i32,
    p_metadata: *const c_char,
    timestamp: i64,
}

#[repr(C)]
struct AudioFrameV2T {
    sample_rate: i32,
    no_channels: i32,
    no_samples: i32,
    timecode: i64,
    p_data: *mut f32,
    channel_stride_in_bytes: i32,
    p_metadata: *const c_char,
    timestamp: i64,
}

const fn four_cc(s: &[u8; 4]) -> u32 {
    (s[0] as u32) | (s[1] as u32) << 8 | (s[2] as u32) << 16 | (s[3] as u32) << 24
}
const FOURCC_BGRA: u32 = four_cc(b"BGRA");
const FOURCC_BGRX: u32 = four_cc(b"BGRX");
const FOURCC_RGBA: u32 = four_cc(b"RGBA");
const FRAME_FORMAT_PROGRESSIVE: i32 = 1;
const TIMECODE_SYNTHESIZE: i64 = i64::MAX;
const FRAME_TYPE_VIDEO: i32 = 1;
const FRAME_TYPE_AUDIO: i32 = 2;
const COLOR_FORMAT_BGRX_BGRA: i32 = 0;
const BANDWIDTH_HIGHEST: i32 = 100;

type InitFn = unsafe extern "C" fn() -> bool;
type VersionFn = unsafe extern "C" fn() -> *const c_char;
type SendCreateFn = unsafe extern "C" fn(*const SendCreateT) -> *mut c_void;
type SendVideoFn = unsafe extern "C" fn(*mut c_void, *const VideoFrameV2T);
type SendAudioFn = unsafe extern "C" fn(*mut c_void, *const AudioFrameV2T);
type DestroyFn = unsafe extern "C" fn(*mut c_void);
type FindCreateFn = unsafe extern "C" fn(*const FindCreateT) -> *mut c_void;
type FindSourcesFn = unsafe extern "C" fn(*mut c_void, *mut u32) -> *const SourceT;
type RecvCreateFn = unsafe extern "C" fn(*const RecvCreateV3T) -> *mut c_void;
type RecvCaptureFn = unsafe extern "C" fn(*mut c_void, *mut VideoFrameV2T, *mut AudioFrameV2T, *mut c_void, u32) -> i32;
type RecvFreeVideoFn = unsafe extern "C" fn(*mut c_void, *const VideoFrameV2T);
type RecvFreeAudioFn = unsafe extern "C" fn(*mut c_void, *const AudioFrameV2T);
type ConnectionsFn = unsafe extern "C" fn(*mut c_void) -> i32;

struct Runtime {
    _lib: libloading::Library,
    path: String,
    version: Option<String>,
    send_create: SendCreateFn,
    send_video: SendVideoFn,
    send_audio: SendAudioFn,
    send_destroy: DestroyFn,
    find_create: FindCreateFn,
    find_sources: FindSourcesFn,
    find_destroy: DestroyFn,
    recv_create: RecvCreateFn,
    recv_capture: RecvCaptureFn,
    recv_free_video: RecvFreeVideoFn,
    recv_free_audio: RecvFreeAudioFn,
    recv_connections: ConnectionsFn,
    recv_destroy: DestroyFn,
}

/// Where NDI's runtime may be, most specific first.
fn candidates() -> Vec<String> {
    let mut out = vec![];
    #[cfg(windows)]
    let file = "Processing.NDI.Lib.x64.dll";
    #[cfg(target_os = "macos")]
    let file = "libndi.dylib";
    #[cfg(all(unix, not(target_os = "macos")))]
    let file = "libndi.so.6";
    for key in ["NDI_RUNTIME_DIR_V6", "NDI_RUNTIME_DIR_V5"] {
        if let Ok(dir) = std::env::var(key) {
            out.push(std::path::Path::new(&dir).join(file).to_string_lossy().into_owned());
        }
    }
    #[cfg(windows)]
    {
        if let Ok(pf) = std::env::var("ProgramFiles") {
            out.push(format!("{pf}\\NDI\\NDI 6 Runtime\\v6\\{file}"));
            out.push(format!("{pf}\\NDI\\NDI 5 Runtime\\v5\\{file}"));
        }
    }
    #[cfg(all(unix, not(target_os = "macos")))]
    out.push("libndi.so.5".into());
    #[cfg(target_os = "macos")]
    out.push("/usr/local/lib/libndi.dylib".into());
    out.push(file.into());
    out
}

fn runtime() -> Option<&'static Runtime> {
    static RT: OnceLock<Option<Runtime>> = OnceLock::new();
    RT.get_or_init(|| {
        for path in candidates() {
            // SAFETY: loading NDI's own library, which has no unusual initialisers.
            let Ok(lib) = (unsafe { libloading::Library::new(&path) }) else { continue };
            // SAFETY: the symbol types match Processing.NDI.Lib.h.
            let rt = unsafe {
                let sym = |name: &[u8]| lib.get::<*const c_void>(name).ok().map(|s| *s);
                macro_rules! f {
                    ($name:literal, $t:ty) => {
                        match sym($name) {
                            Some(p) if !p.is_null() => std::mem::transmute::<*const c_void, $t>(p),
                            _ => continue,
                        }
                    };
                }
                let init: InitFn = f!(b"NDIlib_initialize\0", InitFn);
                if !init() {
                    continue;
                }
                let version = sym(b"NDIlib_version\0").filter(|p| !p.is_null()).and_then(|p| {
                    let v: VersionFn = std::mem::transmute::<*const c_void, VersionFn>(p);
                    let s = v();
                    // "NDI SDK WIN64 12:49:04 Apr 13 2026 6.3.2.0" -> "6.3.2.0"
                    (!s.is_null()).then(|| CStr::from_ptr(s).to_string_lossy().split(' ').next_back().unwrap_or("").to_string())
                });
                Runtime {
                    send_create: f!(b"NDIlib_send_create\0", SendCreateFn),
                    send_video: f!(b"NDIlib_send_send_video_v2\0", SendVideoFn),
                    send_audio: f!(b"NDIlib_send_send_audio_v2\0", SendAudioFn),
                    send_destroy: f!(b"NDIlib_send_destroy\0", DestroyFn),
                    find_create: f!(b"NDIlib_find_create_v2\0", FindCreateFn),
                    find_sources: f!(b"NDIlib_find_get_current_sources\0", FindSourcesFn),
                    find_destroy: f!(b"NDIlib_find_destroy\0", DestroyFn),
                    recv_create: f!(b"NDIlib_recv_create_v3\0", RecvCreateFn),
                    recv_capture: f!(b"NDIlib_recv_capture_v2\0", RecvCaptureFn),
                    recv_free_video: f!(b"NDIlib_recv_free_video_v2\0", RecvFreeVideoFn),
                    recv_free_audio: f!(b"NDIlib_recv_free_audio_v2\0", RecvFreeAudioFn),
                    recv_connections: f!(b"NDIlib_recv_get_no_connections\0", ConnectionsFn),
                    recv_destroy: f!(b"NDIlib_recv_destroy\0", DestroyFn),
                    version,
                    path: path.clone(),
                    _lib: lib,
                }
            };
            return Some(rt);
        }
        None
    })
    .as_ref()
}

/// A raw NDI instance handed between threads. NDI's instances are thread-safe.
#[derive(Clone, Copy)]
struct Handle(*mut c_void);
unsafe impl Send for Handle {}
unsafe impl Sync for Handle {}

// ---------------------------------------------------------------- state

#[derive(Default, Clone, Serialize)]
pub struct ReceiverStatus {
    connected: bool,
    width: i32,
    height: i32,
    fps: i32,
    has_audio: bool,
}

struct Receiver {
    running: Arc<AtomicBool>,
    status: Arc<Mutex<ReceiverStatus>>,
    frames: watch::Receiver<Bytes>,
}

struct Sender {
    handle: Handle,
    fps: i32,
    flip: Vec<u8>,
}

struct Server {
    port: u16,
    token: String,
}

#[derive(Default)]
pub struct Ndi {
    sources: Arc<Mutex<Vec<String>>>,
    finder: Mutex<Option<Arc<AtomicBool>>>,
    addresses: Mutex<String>,
    receivers: Arc<Mutex<HashMap<u64, Receiver>>>,
    next_id: AtomicU64,
    sender: Mutex<Option<Sender>>,
    server: tokio::sync::Mutex<Option<Server>>,
}

impl Ndi {
    pub fn shutdown(&self) {
        if let Some(stop) = self.finder.lock().unwrap().take() {
            stop.store(false, Ordering::SeqCst);
        }
        for (_, r) in self.receivers.lock().unwrap().drain() {
            r.running.store(false, Ordering::SeqCst);
        }
        if let (Some(rt), Some(s)) = (runtime(), self.sender.lock().unwrap().take()) {
            unsafe { (rt.send_destroy)(s.handle.0) };
        }
    }
}

// ---------------------------------------------------------------- info and discovery

#[derive(Serialize)]
pub struct NdiInfo {
    available: bool,
    version: Option<String>,
    path: Option<String>,
}

#[tauri::command]
pub fn ndi_info() -> NdiInfo {
    match runtime() {
        Some(rt) => NdiInfo { available: true, version: rt.version.clone(), path: Some(rt.path.clone()) },
        None => NdiInfo { available: false, version: None, path: None },
    }
}

/// Starts (or restarts, after the addresses change) polling the network every 2 s.
fn start_finder(ndi: &Ndi) {
    let Some(rt) = runtime() else { return };
    if let Some(old) = ndi.finder.lock().unwrap().take() {
        old.store(false, Ordering::SeqCst);
    }
    let running = Arc::new(AtomicBool::new(true));
    *ndi.finder.lock().unwrap() = Some(running.clone());
    let addresses = clean_addresses(&ndi.addresses.lock().unwrap());
    let sources = ndi.sources.clone();
    thread::Builder::new()
        .name("aethercast.ndi.find".into())
        .spawn(move || {
            let extra = CString::new(addresses).unwrap_or_default();
            let create = FindCreateT {
                show_local_sources: true,
                p_groups: std::ptr::null(),
                p_extra_ips: if extra.as_bytes().is_empty() { std::ptr::null() } else { extra.as_ptr() },
            };
            let finder = unsafe { (rt.find_create)(&create) };
            if finder.is_null() {
                return;
            }
            while running.load(Ordering::SeqCst) {
                let mut count = 0u32;
                let list = unsafe { (rt.find_sources)(finder, &mut count) };
                let mut names = vec![];
                if !list.is_null() {
                    for i in 0..count as usize {
                        let s = unsafe { &*list.add(i) };
                        if !s.p_ndi_name.is_null() {
                            names.push(unsafe { CStr::from_ptr(s.p_ndi_name) }.to_string_lossy().into_owned());
                        }
                    }
                }
                names.sort();
                *sources.lock().unwrap() = names;
                for _ in 0..20 {
                    if !running.load(Ordering::SeqCst) {
                        break;
                    }
                    thread::sleep(Duration::from_millis(100));
                }
            }
            unsafe { (rt.find_destroy)(finder) };
        })
        .ok();
}

/// "192.168.1.50, 10.0.0.2;x" -> "192.168.1.50,10.0.0.2"
fn clean_addresses(text: &str) -> String {
    text.split([',', ';', ' ', '\n'])
        .map(str::trim)
        .filter(|s| !s.is_empty() && s.chars().all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | ':' | '-')))
        .collect::<Vec<_>>()
        .join(",")
}

/// The NDI sources on the network (cameras, other apps). Starts looking on first use.
/// Opens NDI's download page or website in the browser. Only these two addresses.
#[tauri::command]
pub fn ndi_open_link(which: String) -> Result<(), String> {
    let url = match which.as_str() {
        "download" => "http://ndi.link/NDIRedistV6",
        _ => "https://ndi.video",
    };
    #[cfg(target_os = "windows")]
    let mut cmd = std::process::Command::new("explorer");
    #[cfg(target_os = "macos")]
    let mut cmd = std::process::Command::new("open");
    #[cfg(all(not(target_os = "windows"), not(target_os = "macos")))]
    let mut cmd = std::process::Command::new("xdg-open");
    cmd.arg(url).spawn().map(|_| ()).map_err(|e| e.to_string())
}

#[tauri::command]
pub fn ndi_sources(ndi: State<Ndi>) -> Vec<String> {
    if runtime().is_none() {
        return vec![];
    }
    if ndi.finder.lock().unwrap().is_none() {
        start_finder(&ndi);
    }
    ndi.sources.lock().unwrap().clone()
}

/// Camera addresses to ask directly, for networks that block discovery.
#[tauri::command]
pub fn ndi_set_addresses(ndi: State<Ndi>, addresses: String) {
    *ndi.addresses.lock().unwrap() = addresses;
    if runtime().is_some() {
        start_finder(&ndi);
    }
}

// ---------------------------------------------------------------- receiving

/// The local MJPEG server the page's <img> elements play from.
async fn ensure_server(ndi: &Ndi) -> Result<(u16, String), String> {
    let mut server = ndi.server.lock().await;
    if let Some(s) = server.as_ref() {
        return Ok((s.port, s.token.clone()));
    }
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", 0)).await.map_err(|e| e.to_string())?;
    let port = listener.local_addr().map_err(|e| e.to_string())?.port();
    // A random path part, so other programs on this PC can't guess the stream address.
    let seed = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_nanos() as u64
        ^ (std::process::id() as u64) << 32
        ^ (&port as *const u16 as u64);
    let token = format!("{:016x}", seed.wrapping_mul(0x9E37_79B9_7F4A_7C15).rotate_left(29) ^ 0xBF58_476D_1CE4_E5B9);
    let app = Router::new()
        .route("/ndi/{token}/{id}", get(mjpeg))
        .with_state((ndi.receivers.clone(), token.clone()));
    tauri::async_runtime::spawn(async move {
        let _ = axum::serve(listener, app).await;
    });
    *server = Some(Server { port, token: token.clone() });
    Ok((port, token))
}

type Receivers = Arc<Mutex<HashMap<u64, Receiver>>>;

async fn mjpeg(AxState((receivers, token)): AxState<(Receivers, String)>, Path((t, id)): Path<(String, u64)>) -> Response {
    if t != token {
        return StatusCode::NOT_FOUND.into_response();
    }
    let Some(rx) = receivers.lock().unwrap().get(&id).map(|r| r.frames.clone()) else {
        return StatusCode::NOT_FOUND.into_response();
    };
    // One part per new picture; the stream ends when the receiver stops.
    let stream = futures_util::stream::unfold(rx, |mut rx| async move {
        loop {
            rx.changed().await.ok()?;
            let jpeg = rx.borrow_and_update().clone();
            if jpeg.is_empty() {
                continue;
            }
            let head = format!("--frame\r\nContent-Type: image/jpeg\r\nContent-Length: {}\r\n\r\n", jpeg.len());
            let mut part = Vec::with_capacity(head.len() + jpeg.len() + 2);
            part.extend_from_slice(head.as_bytes());
            part.extend_from_slice(&jpeg);
            part.extend_from_slice(b"\r\n");
            return Some((Ok::<_, std::convert::Infallible>(Bytes::from(part)), rx));
        }
    });
    let mut res = Response::new(Body::from_stream(stream));
    let h = res.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_static("multipart/x-mixed-replace; boundary=frame"));
    h.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    // The page draws these pictures into Program, which is recorded, so they must be CORS-clean.
    h.insert(header::ACCESS_CONTROL_ALLOW_ORIGIN, HeaderValue::from_static("*"));
    res
}

#[derive(Serialize)]
pub struct Receiving {
    id: u64,
    url: String,
}

/// Connects to an NDI source. Pictures come from `url` (MJPEG); sound arrives on
/// `audio` as raw bytes: u32 sample rate, u32 channels, then interleaved f32 samples.
#[tauri::command]
pub async fn ndi_receive_start(ndi: State<'_, Ndi>, source: String, audio: Channel<InvokeResponseBody>) -> Result<Receiving, String> {
    let rt = runtime().ok_or("NDI's runtime isn't installed")?;
    let (port, token) = ensure_server(&ndi).await?;
    let id = ndi.next_id.fetch_add(1, Ordering::SeqCst) + 1;
    let running = Arc::new(AtomicBool::new(true));
    let status = Arc::new(Mutex::new(ReceiverStatus::default()));
    let (tx, rx) = watch::channel(Bytes::new());
    ndi.receivers.lock().unwrap().insert(id, Receiver { running: running.clone(), status: status.clone(), frames: rx });

    thread::Builder::new()
        .name(format!("aethercast.ndi.{source}"))
        .spawn(move || {
            let name = CString::new(source).unwrap_or_default();
            let recv_name = CString::new("AetherCast").unwrap();
            let create = RecvCreateV3T {
                source_to_connect_to: SourceT { p_ndi_name: name.as_ptr(), p_url_address: std::ptr::null() },
                color_format: COLOR_FORMAT_BGRX_BGRA,
                bandwidth: BANDWIDTH_HIGHEST,
                allow_video_fields: false,
                p_ndi_recv_name: recv_name.as_ptr(),
            };
            let receiver = unsafe { (rt.recv_create)(&create) };
            if receiver.is_null() {
                return;
            }
            let (mut frames, mut has_audio, mut size, mut window) = (0, false, (0, 0), Instant::now());
            while running.load(Ordering::SeqCst) {
                let mut video: VideoFrameV2T = unsafe { std::mem::zeroed() };
                let mut sound: AudioFrameV2T = unsafe { std::mem::zeroed() };
                let kind = unsafe { (rt.recv_capture)(receiver, &mut video, &mut sound, std::ptr::null_mut(), 500) };
                if kind == FRAME_TYPE_VIDEO {
                    if let Some(jpeg) = encode_video(&video) {
                        let _ = tx.send(jpeg);
                        frames += 1;
                        size = (video.xres, video.yres);
                    }
                    unsafe { (rt.recv_free_video)(receiver, &video) };
                } else if kind == FRAME_TYPE_AUDIO {
                    has_audio = true;
                    if let Some(bytes) = interleave_audio(&sound) {
                        let _ = audio.send(InvokeResponseBody::Raw(bytes));
                    }
                    unsafe { (rt.recv_free_audio)(receiver, &sound) };
                }
                let elapsed = window.elapsed().as_secs_f64();
                if elapsed >= 1.0 {
                    *status.lock().unwrap() = ReceiverStatus {
                        connected: unsafe { (rt.recv_connections)(receiver) } > 0,
                        width: size.0,
                        height: size.1,
                        fps: (frames as f64 / elapsed).round() as i32,
                        has_audio,
                    };
                    frames = 0;
                    has_audio = false;
                    window = Instant::now();
                }
            }
            unsafe { (rt.recv_destroy)(receiver) };
        })
        .map_err(|e| e.to_string())?;

    Ok(Receiving { id, url: format!("http://127.0.0.1:{port}/ndi/{token}/{id}") })
}

fn encode_video(v: &VideoFrameV2T) -> Option<Bytes> {
    if v.p_data.is_null() || v.xres <= 0 || v.yres <= 0 || !(v.four_cc == FOURCC_BGRA || v.four_cc == FOURCC_BGRX) {
        return None;
    }
    let (w, h, stride) = (v.xres as usize, v.yres as usize, v.line_stride_in_bytes as usize);
    if w > u16::MAX as usize || h > u16::MAX as usize || stride < w * 4 {
        return None;
    }
    // SAFETY: NDI owns the frame until recv_free_video; we copy out of it here.
    let data = unsafe { std::slice::from_raw_parts(v.p_data, stride * h) };
    let packed;
    let pixels = if stride == w * 4 {
        data
    } else {
        packed = data.chunks(stride).flat_map(|row| &row[..w * 4]).copied().collect::<Vec<u8>>();
        &packed[..]
    };
    let mut out = Vec::with_capacity(w * h / 4);
    let mut enc = jpeg_encoder::Encoder::new(&mut out, 85);
    enc.set_sampling_factor(jpeg_encoder::SamplingFactor::R_4_2_0);
    enc.encode(pixels, w as u16, h as u16, jpeg_encoder::ColorType::Bgra).ok()?;
    Some(Bytes::from(out))
}

fn interleave_audio(a: &AudioFrameV2T) -> Option<Vec<u8>> {
    if a.p_data.is_null() || a.no_channels <= 0 || a.no_samples <= 0 || a.sample_rate <= 0 {
        return None;
    }
    let (ch, n) = (a.no_channels as usize, a.no_samples as usize);
    let stride = a.channel_stride_in_bytes as usize / 4;
    if stride < n {
        return None;
    }
    // SAFETY: planar floats, one block per channel, valid until recv_free_audio.
    let planar = unsafe { std::slice::from_raw_parts(a.p_data, stride * ch) };
    let out_ch = ch.min(2);
    let mut bytes = Vec::with_capacity(8 + n * out_ch * 4);
    bytes.extend_from_slice(&(a.sample_rate as u32).to_le_bytes());
    bytes.extend_from_slice(&(out_ch as u32).to_le_bytes());
    for i in 0..n {
        for c in 0..out_ch {
            bytes.extend_from_slice(&planar[c * stride + i].to_le_bytes());
        }
    }
    Some(bytes)
}

#[tauri::command]
pub fn ndi_receive_stop(ndi: State<Ndi>, id: u64) {
    if let Some(r) = ndi.receivers.lock().unwrap().remove(&id) {
        r.running.store(false, Ordering::SeqCst);
    }
}

#[tauri::command]
pub fn ndi_receive_status(ndi: State<Ndi>, id: u64) -> Option<ReceiverStatus> {
    ndi.receivers.lock().unwrap().get(&id).map(|r| r.status.lock().unwrap().clone())
}

// ---------------------------------------------------------------- sending Program

#[tauri::command]
pub fn ndi_send_start(ndi: State<Ndi>, name: String, fps: i32) -> Result<(), String> {
    let rt = runtime().ok_or("NDI's runtime isn't installed")?;
    let mut sender = ndi.sender.lock().unwrap();
    if let Some(old) = sender.take() {
        unsafe { (rt.send_destroy)(old.handle.0) };
    }
    let cname = CString::new(if name.trim().is_empty() { "AetherCast-PGM".to_string() } else { name.trim().to_string() })
        .map_err(|e| e.to_string())?;
    // Our compositor sets the pace, so NDI doesn't clock the frames.
    let create = SendCreateT { p_ndi_name: cname.as_ptr(), p_groups: std::ptr::null(), clock_video: false, clock_audio: false };
    let handle = unsafe { (rt.send_create)(&create) };
    if handle.is_null() {
        return Err("NDI couldn't start sending".into());
    }
    *sender = Some(Sender { handle: Handle(handle), fps: fps.max(1), flip: vec![] });
    Ok(())
}

#[tauri::command]
pub fn ndi_send_stop(ndi: State<Ndi>) {
    if let (Some(rt), Some(s)) = (runtime(), ndi.sender.lock().unwrap().take()) {
        unsafe { (rt.send_destroy)(s.handle.0) };
    }
}

fn header_num(request: &Request, name: &str) -> Option<i64> {
    request.headers().get(name)?.to_str().ok()?.parse().ok()
}

/// One Program frame: raw RGBA, x-width × x-height; x-flip: 1 when rows are bottom-up (WebGL).
#[tauri::command]
pub async fn ndi_send_video(ndi: State<'_, Ndi>, request: Request<'_>) -> Result<(), String> {
    let rt = runtime().ok_or("NDI isn't installed")?;
    let InvokeBody::Raw(bytes) = request.body() else { return Err("expected raw bytes".into()) };
    let w = header_num(&request, "x-width").ok_or("missing width")? as usize;
    let h = header_num(&request, "x-height").ok_or("missing height")? as usize;
    let flip = header_num(&request, "x-flip") == Some(1);
    if w == 0 || h == 0 || bytes.len() < w * h * 4 {
        return Err("bad frame".into());
    }
    let mut guard = ndi.sender.lock().unwrap();
    let Some(sender) = guard.as_mut() else { return Ok(()) };
    let row = w * 4;
    let data: *const u8 = if flip {
        sender.flip.resize(row * h, 0);
        for y in 0..h {
            sender.flip[y * row..(y + 1) * row].copy_from_slice(&bytes[(h - 1 - y) * row..(h - y) * row]);
        }
        sender.flip.as_ptr()
    } else {
        bytes.as_ptr()
    };
    let frame = VideoFrameV2T {
        xres: w as i32,
        yres: h as i32,
        four_cc: FOURCC_RGBA,
        frame_rate_n: sender.fps,
        frame_rate_d: 1,
        picture_aspect_ratio: w as f32 / h as f32,
        frame_format_type: FRAME_FORMAT_PROGRESSIVE,
        timecode: TIMECODE_SYNTHESIZE,
        p_data: data as *mut u8,
        line_stride_in_bytes: row as i32,
        p_metadata: std::ptr::null(),
        timestamp: 0,
    };
    // Synchronous: NDI is done with the pixels when this returns.
    unsafe { (rt.send_video)(sender.handle.0, &frame) };
    Ok(())
}

/// Program sound: interleaved f32, x-rate Hz, x-channels.
#[tauri::command]
pub async fn ndi_send_audio(ndi: State<'_, Ndi>, request: Request<'_>) -> Result<(), String> {
    let rt = runtime().ok_or("NDI isn't installed")?;
    let InvokeBody::Raw(bytes) = request.body() else { return Err("expected raw bytes".into()) };
    let rate = header_num(&request, "x-rate").unwrap_or(48000) as i32;
    let channels = header_num(&request, "x-channels").unwrap_or(2).clamp(1, 8) as usize;
    let samples: Vec<f32> = bytes.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])).collect();
    let n = samples.len() / channels;
    if n == 0 {
        return Ok(());
    }
    // NDI wants planar floats with all channels in one block.
    let mut planar = vec![0f32; n * channels];
    for i in 0..n {
        for c in 0..channels {
            planar[c * n + i] = samples[i * channels + c];
        }
    }
    let guard = ndi.sender.lock().unwrap();
    let Some(sender) = guard.as_ref() else { return Ok(()) };
    let frame = AudioFrameV2T {
        sample_rate: rate,
        no_channels: channels as i32,
        no_samples: n as i32,
        timecode: TIMECODE_SYNTHESIZE,
        p_data: planar.as_mut_ptr(),
        channel_stride_in_bytes: (n * 4) as i32,
        p_metadata: std::ptr::null(),
        timestamp: 0,
    };
    unsafe { (rt.send_audio)(sender.handle.0, &frame) };
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn layouts_match_the_ndi_sdk() {
        assert_eq!(std::mem::size_of::<SourceT>(), 16);
        assert_eq!(std::mem::size_of::<SendCreateT>(), 24);
        assert_eq!(std::mem::size_of::<FindCreateT>(), 24);
        assert_eq!(std::mem::size_of::<RecvCreateV3T>(), 40);
        assert_eq!(std::mem::size_of::<VideoFrameV2T>(), 72);
        assert_eq!(std::mem::size_of::<AudioFrameV2T>(), 56);
        assert_eq!(std::mem::offset_of!(VideoFrameV2T, p_data), 40);
        assert_eq!(std::mem::offset_of!(VideoFrameV2T, line_stride_in_bytes), 48);
        assert_eq!(std::mem::offset_of!(AudioFrameV2T, p_data), 24);
        assert_eq!(std::mem::offset_of!(AudioFrameV2T, channel_stride_in_bytes), 32);
        assert_eq!(std::mem::offset_of!(RecvCreateV3T, color_format), 16);
        assert_eq!(std::mem::offset_of!(RecvCreateV3T, allow_video_fields), 24);
        assert_eq!(std::mem::offset_of!(RecvCreateV3T, p_ndi_recv_name), 32);
        assert_eq!(FOURCC_BGRA, 0x4152_4742);
    }

    #[test]
    fn camera_addresses_are_cleaned() {
        assert_eq!(clean_addresses(" 192.168.1.50, 10.0.0.2;bad/x "), "192.168.1.50,10.0.0.2");
    }

    #[test]
    fn audio_is_interleaved_with_a_header() {
        let mut planar = [1.0f32, 2.0, 3.0, 10.0, 20.0, 30.0];
        let frame = AudioFrameV2T {
            sample_rate: 48000, no_channels: 2, no_samples: 3, timecode: 0, p_data: planar.as_mut_ptr(),
            channel_stride_in_bytes: 12, p_metadata: std::ptr::null(), timestamp: 0,
        };
        let out = interleave_audio(&frame).unwrap();
        assert_eq!(u32::from_le_bytes(out[0..4].try_into().unwrap()), 48000);
        assert_eq!(u32::from_le_bytes(out[4..8].try_into().unwrap()), 2);
        let s: Vec<f32> = out[8..].chunks(4).map(|b| f32::from_le_bytes(b.try_into().unwrap())).collect();
        assert_eq!(s, vec![1.0, 10.0, 2.0, 20.0, 3.0, 30.0]);
    }

    #[test]
    fn video_encodes_to_jpeg() {
        let mut px = vec![128u8; 16 * 8 * 4];
        let frame = VideoFrameV2T {
            xres: 16, yres: 8, four_cc: FOURCC_BGRA, frame_rate_n: 30, frame_rate_d: 1, picture_aspect_ratio: 2.0,
            frame_format_type: 1, timecode: 0, p_data: px.as_mut_ptr(), line_stride_in_bytes: 64,
            p_metadata: std::ptr::null(), timestamp: 0,
        };
        let jpeg = encode_video(&frame).unwrap();
        assert_eq!(&jpeg[..2], &[0xFF, 0xD8]);
    }
}
