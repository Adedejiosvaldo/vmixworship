//! Songs from other places: lyrics online (LRCLIB), files from other worship
//! software, and Planning Center. The Mac's SongImport.swift, SongLibrary.swift
//! and PlanningCenter.swift; the rules for reading each format are the same.

use std::{
    collections::HashMap,
    path::{Path, PathBuf},
    time::Duration,
};

use roxmltree::{Document, Node};
use rusqlite::{Connection, OpenFlags};
use serde::Serialize;
use serde_json::Value;

/// A song as the page keeps it: the words as text, each part under its name.
#[derive(Serialize, Debug, PartialEq, Clone)]
pub struct Song {
    pub title: String,
    pub author: String,
    pub ccli: String,
    pub lyrics: String,
}

/// A line holding only this starts the second language.
const LANGUAGE_BREAK: &str = "//";

// ---------------------------------------------------------------- parts of a song

/// "Verse 2", "V2", "[Chorus]", "Pre-Chorus 1", "Refrain", "Ending" → ("Verse", 2).
fn heading(line: &str) -> Option<(&'static str, u32)> {
    let text = line.trim().trim_matches(|c: char| "[]():".contains(c)).trim().to_lowercase();
    if text.is_empty() || text.chars().count() > 20 {
        return None;
    }
    let word = text.trim_end_matches(|c: char| c.is_ascii_digit());
    let number = text[word.len()..].parse().ok();
    let kind = match word.trim() {
        "verse" | "v" => "Verse",
        "chorus" | "c" | "refrain" => "Chorus",
        "pre-chorus" | "pre chorus" | "prechorus" | "pc" => "Pre-Chorus",
        "bridge" | "b" => "Bridge",
        "tag" | "coda" => "Tag",
        "intro" => "Intro",
        "outro" | "ending" => "Outro",
        _ => return None,
    };
    Some((kind, number.unwrap_or(1)))
}

fn name(kind: &str, number: u32) -> String {
    if number > 1 || kind == "Verse" {
        format!("{kind} {number}")
    } else {
        kind.to_string()
    }
}

/// A heading line starts a part; otherwise blank lines do, numbered as verses.
pub fn tidy(text: &str) -> String {
    let mut parts: Vec<String> = vec![];
    let mut current: Option<(&'static str, u32)> = None;
    let mut lines: Vec<&str> = vec![];
    let mut verse = 0;
    let mut flush = |current: Option<(&'static str, u32)>, lines: &mut Vec<&str>, verse: &mut u32| {
        if lines.is_empty() {
            return;
        }
        let (kind, n) = current.unwrap_or_else(|| {
            *verse += 1;
            ("Verse", *verse)
        });
        parts.push(format!("{}\n{}", name(kind, n), lines.join("\n")));
        lines.clear();
    };
    let text = text.replace("\r\n", "\n").replace('\r', "\n");
    for line in text.split('\n').map(str::trim) {
        if let Some(h) = heading(line) {
            flush(current, &mut lines, &mut verse);
            current = Some(h);
            if h.0 == "Verse" {
                verse = h.1;
            }
        } else if line.is_empty() {
            flush(current, &mut lines, &mut verse);
            current = None;
        } else {
            lines.push(line);
        }
    }
    flush(current, &mut lines, &mut verse);
    parts.join("\n\n")
}

// ---------------------------------------------------------------- files

/// Song files come as UTF-8, UTF-16 or Windows-1252.
fn decode(bytes: &[u8]) -> String {
    let wide = |le: bool| {
        let units: Vec<u16> = bytes[2..]
            .chunks_exact(2)
            .map(|p| if le { u16::from_le_bytes([p[0], p[1]]) } else { u16::from_be_bytes([p[0], p[1]]) })
            .collect();
        String::from_utf16_lossy(&units)
    };
    match bytes {
        [0xFF, 0xFE, ..] => wide(true),
        [0xFE, 0xFF, ..] => wide(false),
        _ => match std::str::from_utf8(bytes) {
            Ok(t) => t.trim_start_matches('\u{feff}').to_string(),
            Err(_) => bytes.iter().map(|b| cp1252(*b)).collect(),
        },
    }
}

fn cp1252(b: u8) -> char {
    const HIGH: [char; 32] = [
        '€', '\u{81}', '‚', 'ƒ', '„', '…', '†', '‡', 'ˆ', '‰', 'Š', '‹', 'Œ', '\u{8d}', 'Ž', '\u{8f}', '\u{90}', '‘', '’', '“', '”', '•', '–',
        '—', '˜', '™', 'š', '›', 'œ', '\u{9d}', 'ž', 'Ÿ',
    ];
    if (0x80..0xA0).contains(&b) {
        HIGH[(b - 0x80) as usize]
    } else {
        b as char
    }
}

fn unreadable(path: &Path) -> String {
    format!("{} isn't a song file AetherCast can read.", file_name(path))
}

fn file_name(path: &Path) -> String {
    path.file_name().unwrap_or_default().to_string_lossy().into_owned()
}

/// The songs in one file (or an EasyWorship library folder).
fn read(path: &Path) -> Result<Vec<Song>, String> {
    let ext = path.extension().unwrap_or_default().to_string_lossy().to_lowercase();
    if path.is_dir() || ext == "db" {
        let songs = easyworship(path)?;
        return if songs.is_empty() { Err(format!("{} has no songs in it.", file_name(path))) } else { Ok(songs) };
    }
    let text = decode(&std::fs::read(path).map_err(|e| format!("Couldn't read {}: {e}", file_name(path)))?);
    let song = match ext.as_str() {
        "xml" => openlyrics(&text),
        "usr" => usr(&text),
        _ if text.contains("<song") && text.contains("<lyrics") => openlyrics(&text),
        _ if text.contains("[File]") && text.contains("Words=") => usr(&text),
        _ => plain(&text, &path.file_stem().unwrap_or_default().to_string_lossy()),
    };
    song.filter(|s| !s.lyrics.is_empty()).map(|s| vec![s]).ok_or_else(|| unreadable(path))
}

fn openlyrics(xml: &str) -> Option<Song> {
    let doc = Document::parse(xml).ok()?;
    let all = |tag: &'static str| doc.descendants().filter(move |n| n.tag_name().name() == tag);
    let text = |n: Node| n.descendants().filter(|d| d.is_text()).filter_map(|d| d.text()).collect::<String>().trim().to_string();
    let title = all("title").map(text).next().filter(|t| !t.is_empty())?;
    let author = all("author").map(text).filter(|a| !a.is_empty()).collect::<Vec<_>>().join(", ");
    let ccli = all("ccliNo").map(text).next().unwrap_or_default();
    // In order; a verse given in two languages becomes one two-language slide.
    let mut order: Vec<String> = vec![];
    let mut versions: HashMap<String, Vec<String>> = HashMap::new();
    for verse in all("verse") {
        let id = verse.attribute("name").unwrap_or("v1").to_string();
        let mut words = String::new();
        for lines in verse.descendants().filter(|n| n.tag_name().name() == "lines") {
            for n in lines.descendants() {
                if n.tag_name().name() == "br" {
                    words.push('\n');
                } else if n.is_text() && !n.ancestors().take_while(|a| *a != lines).any(|a| a.tag_name().name() == "comment") {
                    words.push_str(&n.text().unwrap_or("").replace('\n', " "));
                }
            }
            words.push('\n');
        }
        let words = words.lines().map(|l| l.split_whitespace().collect::<Vec<_>>().join(" ")).filter(|l| !l.is_empty()).collect::<Vec<_>>().join("\n");
        if words.is_empty() {
            continue;
        }
        if !versions.contains_key(&id) {
            order.push(id.clone());
        }
        versions.entry(id).or_default().push(words);
    }
    let lyrics = order
        .iter()
        .map(|id| {
            let kind = match id.to_lowercase().chars().next() {
                Some('c') => "Chorus",
                Some('p') => "Pre-Chorus",
                Some('b') => "Bridge",
                Some('e' | 'o') => "Outro",
                Some('i') => "Intro",
                _ => "Verse",
            };
            let digits: String = id.chars().filter(char::is_ascii_digit).take(2).collect();
            let v = &versions[id];
            let words = if v.len() > 1 { format!("{}\n{LANGUAGE_BREAK}\n{}", v[0], v[1]) } else { v[0].clone() };
            format!("{}\n{words}", name(kind, digits.parse().unwrap_or(1)))
        })
        .collect::<Vec<_>>()
        .join("\n\n");
    Some(Song { title, author, ccli, lyrics })
}

/// SongSelect's .usr: "Fields=" names the parts and "Words=" holds them, with /t between
/// parts and /n between lines.
fn usr(text: &str) -> Option<Song> {
    let values: HashMap<&str, &str> = text.lines().filter_map(|l| l.split_once('=')).map(|(k, v)| (k.trim(), v)).collect();
    let title = values.get("Title").map(|t| t.trim()).filter(|t| !t.is_empty())?.to_string();
    let names: Vec<&str> = values.get("Fields").unwrap_or(&"").split("/t").collect();
    let parts: Vec<String> = values
        .get("Words")?
        .split("/t")
        .enumerate()
        .filter_map(|(i, block)| {
            let words = block.split("/n").map(str::trim).filter(|l| !l.is_empty()).collect::<Vec<_>>().join("\n");
            let (kind, n) = names.get(i).and_then(|n| heading(n)).unwrap_or(("Verse", i as u32 + 1));
            (!words.is_empty()).then(|| format!("{}\n{words}", name(kind, n)))
        })
        .collect();
    let author = values.get("Author").unwrap_or(&"").split('|').map(str::trim).filter(|a| !a.is_empty()).collect::<Vec<_>>().join(", ");
    let mut ccli = values.get("CCLI").or(values.get("SongID")).unwrap_or(&"").trim().to_string();
    if ccli.is_empty() {
        // Some have it only in the section name: [S A1234567].
        ccli = text.lines().find_map(|l| l.trim().strip_prefix("[S A")?.strip_suffix(']').map(String::from)).unwrap_or_default();
    }
    Some(Song { title, author, ccli, lyrics: parts.join("\n\n") })
}

/// SongSelect's text download, and plain text: the title on the first line, the parts, then
/// credits ("CCLI Song # 1234567", "© …", "For use solely with…").
fn plain(text: &str, fallback: &str) -> Option<Song> {
    let text = text.replace("\r\n", "\n").replace('\r', "\n");
    let mut lines = text.split('\n').map(str::trim).skip_while(|l| l.is_empty()).peekable();
    let first = *lines.peek()?;
    let title = if heading(first).is_some() {
        fallback.to_string()
    } else {
        lines.next();
        first.to_string()
    };
    let (mut ccli, mut author, mut words, mut credits) = (String::new(), String::new(), vec![], false);
    for line in lines {
        let lower = line.to_lowercase();
        if let Some(at) = lower.find("ccli song") {
            let digits: String = lower[at..].chars().filter(char::is_ascii_digit).collect();
            if !digits.is_empty() {
                ccli = digits;
                credits = true; // everything after this is credits
                continue;
            }
        }
        let credit = ["ccli license", "ccli licence", "for use solely", "©", "(c)", "copyright", "public domain"].iter().any(|p| lower.starts_with(p))
            || lower.contains("songselect");
        if credits {
            // The writers come first, with | between names.
            if author.is_empty() && !line.is_empty() && !credit {
                author = line.replace(" | ", ", ");
            }
        } else if !credit {
            words.push(line);
        }
    }
    let lyrics = tidy(&words.join("\n"));
    (!lyrics.is_empty()).then_some(Song { title, author, ccli, lyrics })
}

// ---------------------------------------------------------------- EasyWorship

/// EasyWorship 6 and 7 keep songs in Songs.db and the words, as RTF, in SongWords.db beside it.
fn easyworship(path: &Path) -> Result<Vec<Song>, String> {
    let folder = if path.is_dir() { path } else { path.parent().unwrap_or(path) };
    let (songs, words) = (folder.join("Songs.db"), folder.join("SongWords.db"));
    if !songs.exists() {
        return Err(unreadable(path));
    }
    if !words.exists() {
        return Err("SongWords.db wasn't found beside Songs.db. EasyWorship keeps the words there.".into());
    }
    let bad = |_: rusqlite::Error| unreadable(path);
    let open = |p: &Path| Connection::open_with_flags(p, OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX).map_err(bad);
    // A column may hold NULL, a number or bytes, depending on the version.
    let text = |r: &rusqlite::Row, i: usize| -> String {
        use rusqlite::types::ValueRef::*;
        match r.get_ref(i) {
            Ok(Text(t) | Blob(t)) => decode(t),
            Ok(Integer(n)) => n.to_string(),
            _ => String::new(),
        }
    };
    let words_db = open(&words)?;
    let mut stmt = words_db.prepare("SELECT song_id, words FROM word").map_err(bad)?;
    let rtf: HashMap<i64, String> = stmt.query_map([], |r| Ok((r.get(0)?, text(r, 1)))).map_err(bad)?.flatten().collect();
    let songs_db = open(&songs)?;
    let mut stmt = songs_db.prepare("SELECT rowid, title, author, vendor_id FROM song").map_err(bad)?;
    let rows = stmt.query_map([], |r| Ok((r.get::<_, i64>(0)?, text(r, 1), text(r, 2), text(r, 3)))).map_err(bad)?;
    Ok(rows
        .flatten()
        .filter_map(|(id, title, author, ccli)| {
            let lyrics = tidy(&plain_from_rtf(rtf.get(&id)?));
            (!title.trim().is_empty() && !lyrics.is_empty()).then(|| Song { title: title.trim().into(), author: author.trim().into(), ccli: ccli.trim().into(), lyrics })
        })
        .collect())
}

/// The words in an RTF document: \par and \line are line breaks; fonts, colours and other
/// tables aren't words.
fn plain_from_rtf(rtf: &str) -> String {
    if !rtf.trim_start().starts_with("{\\rtf") {
        return rtf.to_string();
    }
    let hidden_groups = ["fonttbl", "colortbl", "stylesheet", "info", "pict", "header", "footer", "listtable", "listoverridetable", "generator"];
    let c: Vec<char> = rtf.chars().collect();
    let (mut out, mut i) = (String::new(), 0);
    // For each open group: hidden?, and how many characters stand in for a \u one.
    let mut stack: Vec<(bool, usize)> = vec![];
    let (mut hidden, mut stand_in, mut skip) = (false, 1usize, 0usize);
    let mut high: Option<u16> = None; // first half of an emoji or rare letter
    while i < c.len() {
        match c[i] {
            '{' => {
                stack.push((hidden, stand_in));
                i += 1;
            }
            '}' => {
                (hidden, stand_in) = stack.pop().unwrap_or((false, 1));
                skip = 0;
                i += 1;
            }
            '\r' | '\n' => i += 1,
            '\\' => {
                i += 1;
                match c.get(i) {
                    Some('\'') => {
                        let hex: String = c[i + 1..(i + 3).min(c.len())].iter().collect();
                        i += 3;
                        if skip > 0 {
                            skip -= 1;
                        } else if !hidden {
                            out.extend(u8::from_str_radix(&hex, 16).ok().map(cp1252));
                        }
                    }
                    Some('*') => {
                        hidden = true;
                        i += 1;
                    }
                    Some(s) if s.is_ascii_alphabetic() => {
                        let start = i;
                        while c.get(i).is_some_and(|x| x.is_ascii_alphabetic()) {
                            i += 1;
                        }
                        let word: String = c[start..i].iter().collect();
                        let from = i;
                        if c.get(i) == Some(&'-') {
                            i += 1;
                        }
                        while c.get(i).is_some_and(|x| x.is_ascii_digit()) {
                            i += 1;
                        }
                        let n: Option<i32> = c[from..i].iter().collect::<String>().parse().ok();
                        if c.get(i) == Some(&' ') {
                            i += 1;
                        }
                        if hidden_groups.contains(&word.as_str()) {
                            hidden = true;
                        }
                        if word == "uc" {
                            stand_in = n.unwrap_or(1).max(0) as usize;
                        }
                        if hidden {
                            continue;
                        }
                        match word.as_str() {
                            "par" | "line" | "sect" | "page" => out.push('\n'),
                            "tab" => out.push(' '),
                            "lquote" => out.push('‘'),
                            "rquote" => out.push('’'),
                            "ldblquote" => out.push('“'),
                            "rdblquote" => out.push('”'),
                            "endash" => out.push('–'),
                            "emdash" => out.push('—'),
                            "u" => {
                                let unit = n.unwrap_or(0) as i16 as u16;
                                skip = stand_in;
                                match (high.take(), unit) {
                                    (_, 0xD800..=0xDBFF) => high = Some(unit),
                                    (Some(h), _) => out.push_str(&String::from_utf16_lossy(&[h, unit])),
                                    (None, _) => out.extend(char::from_u32(unit as u32)),
                                }
                            }
                            _ => {}
                        }
                    }
                    Some(s) => {
                        // \~ is a space that doesn't break; \\ \{ \} are themselves.
                        if !hidden {
                            match s {
                                '~' => out.push(' '),
                                '\\' | '{' | '}' => out.push(*s),
                                '\r' | '\n' => out.push('\n'),
                                _ => {}
                            }
                        }
                        i += 1;
                    }
                    None => {}
                }
            }
            ch => {
                if skip > 0 {
                    skip -= 1;
                } else if !hidden {
                    out.push(ch);
                }
                i += 1;
            }
        }
    }
    out
}

/// Where EasyWorship keeps its library on this PC, newest version first.
fn find_easyworship(public: &Path) -> Option<PathBuf> {
    let root = public.join("Documents/Softouch/EasyWorship");
    let dirs = |p: &Path| -> Vec<PathBuf> {
        let mut v: Vec<PathBuf> = std::fs::read_dir(p).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| p.is_dir()).collect();
        v.sort();
        v.reverse();
        v
    };
    // …\EasyWorship\Default\v6.1\Databases\Data\Songs.db
    dirs(&root).iter().flat_map(|profile| dirs(profile)).map(|v| v.join("Databases/Data")).find(|d| d.join("Songs.db").exists())
}

// ---------------------------------------------------------------- online

fn client() -> Result<reqwest::Client, String> {
    reqwest::Client::builder().timeout(Duration::from_secs(20)).user_agent("AetherCast").build().map_err(|e| e.to_string())
}

async fn lyrics_from(base: &str, query: &str) -> Result<Value, String> {
    let r = client()?
        .get(format!("{base}/api/search"))
        .query(&[("q", query)])
        .send()
        .await
        .map_err(|_| "Couldn't reach the lyrics service. Check your internet connection.".to_string())?;
    if !r.status().is_success() {
        return Err(format!("The lyrics service returned an error ({}). Try again shortly.", r.status().as_u16()));
    }
    r.json().await.map_err(|_| "The lyrics service sent something unexpected.".into())
}

async fn planning_from(base: &str, path: &str, app_id: &str, secret: &str) -> Result<Value, String> {
    // Only this service's own addresses: the login goes with every request.
    let ok = path.starts_with("service_types") && !path.contains("..") && path.chars().all(|c| c.is_ascii_alphanumeric() || "/?&=_,-".contains(c));
    if !ok {
        return Err("invalid request".into());
    }
    let r = client()?
        .get(format!("{base}/{path}"))
        .basic_auth(app_id.trim(), Some(secret.trim()))
        .send()
        .await
        .map_err(|_| "Couldn't reach Planning Center. Check your internet connection.".to_string())?;
    match r.status().as_u16() {
        200 => r.json().await.map_err(|_| "Planning Center sent something unexpected.".into()),
        401 | 403 => Err("Planning Center didn't accept the Application ID and Secret.".into()),
        404 => Err("That plan isn't in Planning Center any more.".into()),
        429 => Err("Planning Center asked us to slow down. Try again in a minute.".into()),
        s => Err(format!("Planning Center answered with an error ({s}).")),
    }
}

// ---------------------------------------------------------------- commands

#[tauri::command]
pub async fn lyrics_search(query: String) -> Result<Value, String> {
    lyrics_from("https://lrclib.net", query.trim()).await
}

#[tauri::command]
pub async fn planning_get(path: String, app_id: String, secret: String) -> Result<Value, String> {
    planning_from("https://api.planningcenteronline.com/services/v2", &path, &app_id, &secret).await
}

#[derive(Serialize)]
pub struct Imported {
    songs: Vec<Song>,
    problems: Vec<String>,
}

#[tauri::command(async)]
pub fn songs_import(paths: Vec<PathBuf>) -> Imported {
    let mut out = Imported { songs: vec![], problems: vec![] };
    for p in paths {
        match read(&p) {
            Ok(mut s) => out.songs.append(&mut s),
            Err(e) => out.problems.push(e),
        }
    }
    out
}

/// This PC's EasyWorship library, if it has one.
#[tauri::command]
pub fn easyworship_folder() -> Option<PathBuf> {
    find_easyworship(&PathBuf::from(std::env::var_os("PUBLIC")?))
}

#[tauri::command]
pub fn lyrics_tidy(text: String) -> String {
    tidy(&text)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dir(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("aethercast-songs-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        std::fs::create_dir_all(&d).unwrap();
        d
    }

    #[test]
    fn parts_and_headings() {
        assert_eq!(heading("[Pre-Chorus 2]"), Some(("Pre-Chorus", 2)));
        assert_eq!(heading("V3"), Some(("Verse", 3)));
        assert_eq!(heading("Refrain:"), Some(("Chorus", 1)));
        assert_eq!(heading("Verse of praise"), None);
        assert_eq!(tidy("one\ntwo\r\n\r\nthree\nChorus\nfour\n\nfive"), "Verse 1\none\ntwo\n\nVerse 2\nthree\n\nChorus\nfour\n\nVerse 3\nfive");
        assert_eq!(tidy("\n \n"), "");
    }

    #[test]
    fn openlyrics_with_chords_and_two_languages() {
        let s = openlyrics(r#"<?xml version="1.0"?><song xmlns="http://openlyrics.info/namespace/2009/song"><properties><titles><title>Amazing Grace</title></titles>
            <authors><author>John Newton</author><author>Someone</author></authors><ccliNo>22025</ccliNo></properties><lyrics>
            <verse name="v1" lang="en"><lines><chord name="D"/>Amazing <chord name="D7">grace</chord>,<br/>how sweet<comment>softly</comment></lines></verse>
            <verse name="v1" lang="yo"><lines>Oore-ofe<br/>iyanu</lines></verse><verse name="c"><lines>Chorus words</lines></verse></lyrics></song>"#).unwrap();
        assert_eq!((s.title.as_str(), s.author.as_str(), s.ccli.as_str()), ("Amazing Grace", "John Newton, Someone", "22025"));
        assert_eq!(s.lyrics, "Verse 1\nAmazing grace,\nhow sweet\n//\nOore-ofe\niyanu\n\nChorus\nChorus words");
        assert!(openlyrics("<song/>").is_none());
        assert!(openlyrics("not xml").is_none());
    }

    #[test]
    fn songselect_files() {
        let s = usr("[File]\r\nType=SongSelect Import File\r\n[S A1234567]\r\nTitle=My Song\r\nAuthor=One | Two\r\nFields=Verse 1/tChorus 1\r\nWords=line a/nline b/tsing/nloud\r\n").unwrap();
        assert_eq!((s.author.as_str(), s.ccli.as_str()), ("One, Two", "1234567"));
        assert_eq!(s.lyrics, "Verse 1\nline a\nline b\n\nChorus\nsing\nloud");
        let t = plain("My Song\n\nVerse 1\nline a\n\nChorus\nsing\n\nCCLI Song # 7654321\nOne | Two\n© 2001 Someone\nFor use solely with the SongSelect Terms\n", "x").unwrap();
        assert_eq!((t.title.as_str(), t.author.as_str(), t.ccli.as_str()), ("My Song", "One, Two", "7654321"));
        assert_eq!(t.lyrics, "Verse 1\nline a\n\nChorus\nsing");
        assert_eq!(plain("Verse 1\nwords", "File name").unwrap().title, "File name");
        assert!(plain("Only a title", "x").is_none());
    }

    #[test]
    fn rtf_words() {
        let rtf = r"{\rtf1\ansi\ansicpg1252{\fonttbl{\f0 Arial;}}{\colortbl;\red0\green0\blue0;}{\*\generator Riched20;}\pard\f0\fs24 Verse 1\par It\rquote s caf\'e9 \{ok\}\line \u8217?end\par\par \uc0\u26085\u26412 !\par}";
        assert_eq!(plain_from_rtf(rtf), "Verse 1\nIt’s café {ok}\n’end\n\n日本!\n");
        assert_eq!(plain_from_rtf("just words"), "just words");
        assert_eq!(plain_from_rtf(r"{\rtf1 \u-10179?\u-8704?}"), "😀");
        for broken in [r"{\rtf1 \'", r"{\rtf1 \", r"{\rtf1 \u", r"{\rtf1 }}}}x", r"{\rtf1 \'zz"] {
            plain_from_rtf(broken);
        }
    }

    #[test]
    fn easyworship_library() {
        let d = dir("ew").join("Documents/Softouch/EasyWorship/Default/v6.1/Databases/Data");
        std::fs::create_dir_all(&d).unwrap();
        Connection::open(d.join("Songs.db")).unwrap().execute_batch(
            "CREATE TABLE song (rowid INTEGER PRIMARY KEY, title TEXT, author TEXT, vendor_id TEXT);
             INSERT INTO song VALUES (1, 'It Is Well', 'Spafford', '25376'), (2, 'No Words', NULL, NULL), (3, 'Numbered', NULL, 42);",
        ).unwrap();
        Connection::open(d.join("SongWords.db")).unwrap().execute_batch(
            r"CREATE TABLE word (rowid INTEGER PRIMARY KEY, song_id INTEGER, words TEXT);
              INSERT INTO word (song_id, words) VALUES (1, '{\rtf1 Verse 1\par When peace\par\par Chorus\par It is well\par}'), (3, 'plain words');",
        ).unwrap();
        let public = d.ancestors().nth(7).unwrap();
        let found = find_easyworship(public).unwrap();
        let songs = read(&found).unwrap();
        assert_eq!(songs.len(), 2);
        assert_eq!(songs[0], Song { title: "It Is Well".into(), author: "Spafford".into(), ccli: "25376".into(), lyrics: "Verse 1\nWhen peace\n\nChorus\nIt is well".into() });
        assert_eq!(songs[1].ccli, "42");
        assert_eq!(read(&d.join("Songs.db")).unwrap().len(), 2);
        std::fs::remove_file(d.join("SongWords.db")).unwrap();
        assert!(read(&d).unwrap_err().contains("SongWords.db"));
        assert!(find_easyworship(&d).is_none());
    }

    #[test]
    fn reports_files_it_cant_read() {
        let d = dir("bad");
        std::fs::write(d.join("a.xml"), "<nope/>").unwrap();
        std::fs::write(d.join("b.txt"), [b'C', b'a', b'f', 0xE9, b'\n', b'\n', b'w', 0x92, b's']).unwrap();
        let r = songs_import(vec![d.join("a.xml"), d.join("b.txt"), d.join("gone.txt")]);
        assert_eq!(r.songs.len(), 1);
        assert_eq!((r.songs[0].title.as_str(), r.songs[0].lyrics.as_str()), ("Café", "Verse 1\nw’s"));
        assert_eq!(r.problems.len(), 2);
    }

    #[tokio::test]
    async fn online_services() {
        use axum::{extract::Query, http::{HeaderMap, StatusCode}, routing::get, Json, Router};
        let app = Router::new()
            .route("/api/search", get(|Query(q): Query<HashMap<String, String>>| async move { Json(serde_json::json!([{ "trackName": q["q"] }])) }))
            .route("/service_types", get(|h: HeaderMap| async move {
                // "id:secret"
                if h["authorization"] == "Basic aWQ6c2VjcmV0" { Ok(Json(serde_json::json!({ "data": [] }))) } else { Err(StatusCode::UNAUTHORIZED) }
            }));
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let base = format!("http://{}", listener.local_addr().unwrap());
        tokio::spawn(async move { axum::serve(listener, app).await.unwrap() });
        assert_eq!(lyrics_from(&base, "how great & mighty").await.unwrap()[0]["trackName"], "how great & mighty");
        assert!(planning_from(&base, "service_types?per_page=100", " id ", "secret").await.is_ok());
        assert!(planning_from(&base, "service_types", "id", "wrong").await.unwrap_err().contains("didn't accept"));
        assert!(planning_from(&base, "../people", "id", "secret").await.is_err());
        assert!(planning_from(&base, "service_types/../../people", "id", "secret").await.is_err());
        assert!(lyrics_from("http://127.0.0.1:1", "x").await.unwrap_err().contains("internet"));
    }
}
