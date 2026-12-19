//! Bibles the church adds: files it owns (Zefania XML or OSIS), or read online from
//! API.Bible with its own key. Mirrors Sources/AetherCast/Engine/BibleLibrary.swift.
//! Imported text is kept in `bibles.sqlite` in the app's folder, beside the bundled
//! database; online chapters stay in memory.

use std::{
    collections::HashMap,
    path::{Path, PathBuf},
    sync::Mutex,
    time::Duration,
};

use roxmltree::{Document, Node, NodeId, ParsingOptions};
use rusqlite::{params, Connection, OptionalExtension};
use serde::Serialize;
use serde_json::Value;
use tauri::State;

use crate::{with_bible, Bible, Verse};

#[derive(Serialize, Clone, Debug, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct Added {
    pub code: String,
    pub name: String,
    /// "file" or "online".
    pub kind: String,
    pub remote_id: Option<String>,
    pub copyright: Option<String>,
}

pub struct Store {
    path: PathBuf,
    /// Online chapters by translation, book and chapter.
    chapters: Mutex<HashMap<(String, i64, i64), Numbered>>,
}

/// Book (1-66), chapter, verse and words.
type Row = (i64, i64, i64, String);
/// Verse numbers and words.
type Numbered = Vec<(i64, String)>;

impl Store {
    pub fn new(path: PathBuf) -> Self {
        let store = Store { path, chapters: Mutex::default() };
        if let Err(e) = store.open() {
            eprintln!("bibles.sqlite: {e}");
        }
        store
    }

    fn open(&self) -> rusqlite::Result<Connection> {
        if let Some(dir) = self.path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let c = Connection::open(&self.path)?;
        c.busy_timeout(Duration::from_secs(5))?;
        c.execute_batch(
            "CREATE TABLE IF NOT EXISTS verses (id INTEGER PRIMARY KEY, translation TEXT NOT NULL, book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL, verse INTEGER NOT NULL, text TEXT NOT NULL);
             CREATE INDEX IF NOT EXISTS idx_user_verses ON verses(translation, book_id, chapter, verse);
             CREATE TABLE IF NOT EXISTS translations (code TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL,
                remote_id TEXT, copyright TEXT);",
        )?;
        Ok(c)
    }

    /// Lets the bundled database's connection read the added Bibles too, as `all_verses`.
    pub fn attach(&self, bundled: &Connection) -> rusqlite::Result<()> {
        let attached = bundled.execute("ATTACH DATABASE ?1 AS user", params![self.path.to_string_lossy()]).is_ok()
            && bundled.prepare("SELECT 1 FROM user.verses").is_ok();
        bundled.execute_batch(if attached {
            "CREATE TEMP VIEW all_verses AS SELECT * FROM main.verses UNION ALL SELECT * FROM user.verses"
        } else {
            "CREATE TEMP VIEW all_verses AS SELECT * FROM main.verses"
        })
    }

    fn list(&self) -> rusqlite::Result<Vec<Added>> {
        let c = self.open()?;
        let mut stmt = c.prepare("SELECT code, name, kind, remote_id, copyright FROM translations ORDER BY name")?;
        let rows = stmt.query_map([], |r| {
            Ok(Added { code: r.get(0)?, name: r.get(1)?, kind: r.get(2)?, remote_id: r.get(3)?, copyright: r.get(4)? })
        })?;
        rows.collect()
    }

    /// Saves a Bible, replacing any with the same code. All of it or none.
    fn save(&self, entry: &Added, verses: &[Row]) -> rusqlite::Result<()> {
        let mut c = self.open()?;
        let tx = c.transaction()?;
        tx.execute("DELETE FROM verses WHERE translation = ?1", [&entry.code])?;
        {
            let mut insert = tx.prepare("INSERT INTO verses (translation, book_id, chapter, verse, text) VALUES (?1, ?2, ?3, ?4, ?5)")?;
            for (book, chapter, verse, text) in verses {
                insert.execute(params![entry.code, book, chapter, verse, text])?;
            }
        }
        tx.execute(
            "INSERT OR REPLACE INTO translations (code, name, kind, remote_id, copyright) VALUES (?1, ?2, ?3, ?4, ?5)",
            params![entry.code, entry.name, entry.kind, entry.remote_id, entry.copyright],
        )?;
        tx.commit()?;
        self.forget_chapters(&entry.code);
        Ok(())
    }

    fn remove(&self, code: &str) -> rusqlite::Result<()> {
        let mut c = self.open()?;
        let tx = c.transaction()?;
        tx.execute("DELETE FROM verses WHERE translation = ?1", [code])?;
        tx.execute("DELETE FROM translations WHERE code = ?1", [code])?;
        tx.commit()?;
        self.forget_chapters(code);
        Ok(())
    }

    fn forget_chapters(&self, code: &str) {
        self.chapters.lock().unwrap().retain(|(c, _, _), _| c != code);
    }
}

/// "niv " becomes "NIV". The bundled translations' codes can't be used again.
fn clean_code(bundled: &Connection, code: &str) -> Result<String, String> {
    let code = code.trim().to_uppercase();
    if code.is_empty() || code.chars().count() > 16 {
        return Err("Give it a short code, like NIV.".into());
    }
    let taken = bundled
        .query_row("SELECT 1 FROM main.verses WHERE translation = ?1 LIMIT 1", [&code], |_| Ok(()))
        .optional()
        .map_err(|e| e.to_string())?;
    match taken {
        Some(()) => Err(format!("{code} is one of AetherCast's own translations. Give this one another short code.")),
        None => Ok(code),
    }
}

// ---------------------------------------------------------------- Zefania and OSIS

/// OSIS book names, in canonical order (1-66).
const OSIS: [&str; 66] = [
    "Gen", "Exod", "Lev", "Num", "Deut", "Josh", "Judg", "Ruth", "1Sam", "2Sam", "1Kgs", "2Kgs", "1Chr", "2Chr", "Ezra", "Neh",
    "Esth", "Job", "Ps", "Prov", "Eccl", "Song", "Isa", "Jer", "Lam", "Ezek", "Dan", "Hos", "Joel", "Amos", "Obad", "Jonah",
    "Mic", "Nah", "Hab", "Zeph", "Hag", "Zech", "Mal", "Matt", "Mark", "Luke", "John", "Acts", "Rom", "1Cor", "2Cor", "Gal",
    "Eph", "Phil", "Col", "1Thess", "2Thess", "1Tim", "2Tim", "Titus", "Phlm", "Heb", "Jas", "1Pet", "2Pet", "1John", "2John",
    "3John", "Jude", "Rev",
];
/// USFM book ids, which API.Bible uses.
const USFM: [&str; 66] = [
    "GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA", "1KI", "2KI", "1CH", "2CH", "EZR", "NEH", "EST", "JOB",
    "PSA", "PRO", "ECC", "SNG", "ISA", "JER", "LAM", "EZK", "DAN", "HOS", "JOL", "AMO", "OBA", "JON", "MIC", "NAM", "HAB", "ZEP",
    "HAG", "ZEC", "MAL", "MAT", "MRK", "LUK", "JHN", "ACT", "ROM", "1CO", "2CO", "GAL", "EPH", "PHP", "COL", "1TH", "2TH", "1TI",
    "2TI", "TIT", "PHM", "HEB", "JAS", "1PE", "2PE", "1JN", "2JN", "3JN", "JUD", "REV",
];

/// XML files come as UTF-8, UTF-16 or, when old, Latin-1.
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
            Ok(text) => text.trim_start_matches('\u{feff}').to_string(),
            Err(_) => bytes.iter().map(|b| *b as char).collect(),
        },
    }
}

/// Footnotes, headings and cross-references aren't verse text.
fn is_aside(node: &Node) -> bool {
    matches!(node.tag_name().name().to_ascii_lowercase().as_str(), "note" | "title" | "rf" | "fn" | "dl" | "caption")
}

fn squeeze(text: &str) -> String {
    text.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// Zefania: `<BIBLEBOOK bnumber="43"><CHAPTER cnumber="3"><VERS vnumber="16">text</VERS>`.
/// OSIS: `<verse osisID="John.3.16">text</verse>`, or markers `<verse sID="John.3.16"/>text<verse eID="John.3.16"/>`.
fn read_verses(xml: &str) -> Result<Vec<Row>, String> {
    let options = ParsingOptions { allow_dtd: true, ..Default::default() };
    let doc = Document::parse_with_options(xml, options)
        .map_err(|_| "That file isn't a Bible AetherCast can read. Use Zefania XML or OSIS.".to_string())?;
    let mut out: Vec<Row> = vec![];
    // The open verse; `Some(element)` when its words are inside that element.
    let mut open: Option<(i64, i64, i64, Option<NodeId>)> = None;
    let mut text = String::new();
    let mut finish = |open: &mut Option<(i64, i64, i64, Option<NodeId>)>, text: &mut String| {
        if let Some((b, c, v, _)) = open.take() {
            let clean = squeeze(text);
            if !clean.is_empty() {
                out.push((b, c, v, clean));
            }
        }
        text.clear();
    };
    for node in doc.descendants() {
        if node.is_element() {
            match node.tag_name().name().to_ascii_lowercase().as_str() {
                "vers" => {
                    finish(&mut open, &mut text);
                    let number = |tag: &str, attribute: &str| {
                        node.ancestors()
                            .find(|a| a.tag_name().name().eq_ignore_ascii_case(tag))
                            .and_then(|a| a.attribute(attribute)?.trim().parse::<i64>().ok())
                    };
                    if let (Some(b @ 1..=66), Some(c), Some(v)) =
                        (number("biblebook", "bnumber"), number("chapter", "cnumber"), number("vers", "vnumber"))
                    {
                        open = Some((b, c, v, Some(node.id())));
                    }
                }
                "verse" => {
                    let id = node.attribute("osisID").or(node.attribute("sID"));
                    let parsed = id.and_then(|id| {
                        // "John.3.16 John.3.17" covers two verses; it's kept under the first.
                        let mut parts = id.split_whitespace().next()?.split('.');
                        let book = OSIS.iter().position(|b| Some(*b) == parts.clone().next())? as i64 + 1;
                        parts.next();
                        Some((book, parts.next()?.parse().ok()?, parts.next()?.parse().ok()?))
                    });
                    if let Some((b, c, v)) = parsed {
                        finish(&mut open, &mut text);
                        open = Some((b, c, v, node.has_children().then(|| node.id())));
                    } else if node.attribute("eID").is_some() {
                        finish(&mut open, &mut text);
                    }
                }
                _ => {}
            }
        } else if let (Some((_, _, _, inside)), Some(words)) = (open, node.text().filter(|_| node.is_text())) {
            let belongs = inside.map_or(true, |id| node.ancestors().any(|a| a.id() == id));
            if belongs && !node.ancestors().any(|a| is_aside(&a)) {
                text.push_str(words);
            }
        }
    }
    finish(&mut open, &mut text);
    if out.is_empty() {
        return Err("No verses were found in that file.".into());
    }
    Ok(out)
}

// ---------------------------------------------------------------- API.Bible

const API: &str = "https://rest.api.bible/v1";

async fn api_get(base: &str, key: &str, path: &str) -> Result<Value, String> {
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(15))
        .user_agent("AetherCast")
        .build()
        .map_err(|e| e.to_string())?;
    let response = client
        .get(format!("{base}/{path}"))
        .header("api-key", key.trim())
        .send()
        .await
        .map_err(|_| "Can't reach API.Bible. Check the internet connection.".to_string())?;
    match response.status().as_u16() {
        200 => response.json().await.map_err(|_| "API.Bible sent something unexpected.".into()),
        401 | 403 => Err("API.Bible didn't accept the key, or it isn't licensed for this Bible.".into()),
        404 => Err("API.Bible doesn't have that passage in this Bible.".into()),
        429 => Err("API.Bible's limit for this key was reached. Try again later.".into()),
        s => Err(format!("API.Bible answered with an error ({s}).")),
    }
}

/// "[16] For God so loved… [17] For God sent…" into numbered verses.
fn split_numbered(content: &str) -> Numbered {
    let mut out: Numbered = vec![];
    for (i, part) in content.split('[').enumerate() {
        match part.split_once(']').and_then(|(n, rest)| Some((n.parse::<i64>().ok()?, rest))) {
            Some((number, rest)) if i > 0 => out.push((number, rest.to_string())),
            // A bracket that isn't a verse number is part of the words.
            _ => {
                if let Some((_, text)) = out.last_mut() {
                    text.push('[');
                    text.push_str(part);
                }
            }
        }
    }
    out.into_iter().map(|(n, t)| (n, squeeze(&t))).filter(|(_, t)| !t.is_empty()).collect()
}

async fn fetch_chapter(base: &str, key: &str, bible: &str, book: i64, chapter: i64) -> Result<(Numbered, Option<String>), String> {
    let id = usize::try_from(book - 1).ok().and_then(|i| USFM.get(i)).ok_or("That book isn't in this Bible.")?;
    let path = format!(
        "bibles/{bible}/chapters/{id}.{chapter}?content-type=text&include-notes=false&include-titles=false\
         &include-chapter-numbers=false&include-verse-numbers=true&include-verse-spans=false"
    );
    let json = api_get(base, key, &path).await?;
    let data = &json["data"];
    let copyright = data["copyright"].as_str().map(squeeze).filter(|c| !c.is_empty());
    Ok((split_numbered(data["content"].as_str().unwrap_or("")), copyright))
}

#[derive(Serialize)]
pub struct Available {
    id: String,
    abbreviation: String,
    name: String,
    language: String,
}

// ---------------------------------------------------------------- commands

#[tauri::command]
pub fn bible_added(store: State<Store>) -> Result<Vec<Added>, String> {
    store.list().map_err(|e| e.to_string())
}

/// Reads a Bible file and keeps it under `code`. Returns how many verses it has.
#[tauri::command(async)]
pub fn bible_import(bible: State<Bible>, store: State<Store>, path: String, code: String, name: String) -> Result<usize, String> {
    let code = with_bible(&bible, |c| Ok(clean_code(c, &code)))??;
    let bytes = std::fs::read(Path::new(&path)).map_err(|e| format!("That file couldn't be read: {e}"))?;
    let verses = read_verses(&decode(&bytes))?;
    let name = if name.trim().is_empty() { code.clone() } else { name.trim().to_string() };
    let entry = Added { code, name, kind: "file".into(), remote_id: None, copyright: None };
    store.save(&entry, &verses).map_err(|e| format!("The Bible couldn't be saved: {e}"))?;
    Ok(verses.len())
}

#[tauri::command(async)]
pub fn bible_remove(store: State<Store>, code: String) -> Result<(), String> {
    store.remove(&code).map_err(|e| e.to_string())
}

/// The Bibles this key can read.
#[tauri::command]
pub async fn bible_online_list(key: String) -> Result<Vec<Available>, String> {
    let json = api_get(API, &key, "bibles").await?;
    let pick = |v: &Value, names: &[&str]| names.iter().find_map(|n| v[*n].as_str()).unwrap_or("").to_string();
    let mut list: Vec<Available> = json["data"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|b| Available {
            id: pick(b, &["id"]),
            abbreviation: pick(b, &["abbreviationLocal", "abbreviation"]),
            name: pick(b, &["nameLocal", "name"]),
            language: pick(&b["language"], &["name"]),
        })
        .collect();
    list.sort_by(|a, b| (&a.language, &a.name).cmp(&(&b.language, &b.name)));
    Ok(list)
}

/// Adds an online Bible to the translation menu. None of its text is saved.
#[tauri::command]
pub fn bible_online_add(bible: State<Bible>, store: State<Store>, id: String, code: String, name: String) -> Result<(), String> {
    let code = with_bible(&bible, |c| Ok(clean_code(c, &code)))??;
    let entry = Added { code, name, kind: "online".into(), remote_id: Some(id), copyright: None };
    store.save(&entry, &[]).map_err(|e| e.to_string())
}

#[derive(Serialize)]
pub struct Chapter {
    verses: Vec<Verse>,
    copyright: Option<String>,
}

#[tauri::command]
pub async fn bible_online_chapter(
    bible: State<'_, Bible>,
    store: State<'_, Store>,
    key: String,
    translation: String,
    book: String,
    chapter: i64,
) -> Result<Chapter, String> {
    let mut entry = (store.list().map_err(|e| e.to_string())?.into_iter())
        .find(|a| a.code == translation)
        .ok_or("That translation isn't installed.")?;
    let (number, name): (i64, String) = with_bible(&bible, |c| {
        c.query_row("SELECT id, name FROM books WHERE LOWER(name) = LOWER(?1)", [&book], |r| Ok((r.get(0)?, r.get(1)?)))
    })?;
    let cache_key = (translation, number, chapter);
    let cached = store.chapters.lock().unwrap().get(&cache_key).cloned();
    let verses = match cached {
        Some(v) => v,
        None => {
            if key.trim().is_empty() {
                return Err("Add your API.Bible key in Settings → Songs & Files to read this translation.".into());
            }
            let (verses, copyright) = fetch_chapter(API, &key, entry.remote_id.as_deref().unwrap_or(""), number, chapter).await?;
            if copyright.is_some() && copyright != entry.copyright {
                entry.copyright = copyright;
                let _ = store.open().and_then(|c| {
                    c.execute("UPDATE translations SET copyright = ?1 WHERE code = ?2", params![entry.copyright, entry.code])
                });
            }
            store.chapters.lock().unwrap().insert(cache_key, verses.clone());
            verses
        }
    };
    let verses = verses.into_iter().map(|(verse, text)| Verse { book: name.clone(), chapter, verse, text }).collect();
    Ok(Chapter { verses, copyright: entry.copyright })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn zefania() {
        let xml = r#"<?xml version="1.0"?><XMLBIBLE><BIBLEBOOK bnumber="43" bname="John"><CHAPTER cnumber="3"><CAPTION>Heading</CAPTION>
            <VERS vnumber="16">For God so loved the world <NOTE>a note</NOTE>that he gave &amp; gave</VERS>
            <VERS vnumber="17">For God sent not his Son</VERS></CHAPTER></BIBLEBOOK></XMLBIBLE>"#;
        assert_eq!(
            read_verses(xml).unwrap(),
            [(43, 3, 16, "For God so loved the world that he gave & gave".to_string()), (43, 3, 17, "For God sent not his Son".to_string())]
        );
    }

    #[test]
    fn osis_elements_and_markers() {
        let inside = r#"<osis xmlns="http://www.bibletechnologies.net/2003/OSIS/namespace"><chapter osisID="Ps.23"><title>A Psalm</title>
            <verse osisID="Ps.23.1">The <w lemma="x">LORD</w> is my shepherd</verse>stray<verse osisID="Ps.23.2">He maketh me</verse></chapter></osis>"#;
        assert_eq!(read_verses(inside).unwrap(), [(19, 23, 1, "The LORD is my shepherd".to_string()), (19, 23, 2, "He maketh me".to_string())]);
        let markers = r#"<osis><chapter sID="Rom.8"/><verse sID="Rom.8.28" osisID="Rom.8.28"/>And we know <note>n</note>that all things<verse eID="Rom.8.28"/>
            between<verse sID="Rom.8.29"/>For whom<verse eID="Rom.8.29"/></osis>"#;
        assert_eq!(read_verses(markers).unwrap(), [(45, 8, 28, "And we know that all things".to_string()), (45, 8, 29, "For whom".to_string())]);
        assert!(read_verses("<html/>").is_err() && read_verses("not xml").is_err());
    }

    #[test]
    fn file_encodings() {
        let mut utf16 = vec![0xFF, 0xFE];
        utf16.extend("<a>é</a>".encode_utf16().flat_map(u16::to_le_bytes));
        assert_eq!(decode(&utf16), "<a>é</a>");
        assert_eq!(decode("\u{feff}<a>é</a>".as_bytes()), "<a>é</a>");
        assert_eq!(decode(b"<a>\xE9</a>"), "<a>é</a>");
    }

    #[test]
    fn added_bibles_read_like_bundled_ones() {
        let dir = std::env::temp_dir().join(format!("aethercast-bibles-{}", crate::guard::new_token().unwrap()));
        let store = Store::new(dir.join("bibles.sqlite"));
        let bundled = Connection::open_with_flags(
            Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Sources/AetherCast/Resources/bible.sqlite"),
            rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY,
        )
        .unwrap();
        store.attach(&bundled).unwrap();
        let count = |t: &str| crate::query_passage(&bundled, t, "John", 3, 1, 999).unwrap().len();
        assert_eq!((count("KJV"), count("TZF")), (36, 0));

        assert_eq!(clean_code(&bundled, " tzf ").unwrap(), "TZF");
        assert!(clean_code(&bundled, "kjv").is_err() && clean_code(&bundled, " ").is_err());
        let entry = Added { code: "TZF".into(), name: "Test".into(), kind: "file".into(), remote_id: None, copyright: None };
        store.save(&entry, &[(43, 3, 16, "For God so loved".into())]).unwrap();
        // Seen straight away, by reference and by words.
        assert_eq!((count("KJV"), count("TZF")), (36, 1));
        assert_eq!(crate::query_search(&bundled, "TZF", "loved", 10).unwrap().len(), 1);
        store.save(&entry, &[(43, 3, 16, "a".into()), (43, 3, 17, "b".into())]).unwrap(); // replaces
        assert_eq!(count("TZF"), 2);
        assert_eq!(store.list().unwrap(), [entry]);
        store.remove("TZF").unwrap();
        assert_eq!((count("TZF"), store.list().unwrap().len()), (0, 0));
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn numbered_text() {
        assert_eq!(
            split_numbered("  [16] For God so loved [the] world. [17] For God \n sent "),
            [(16, "For God so loved [the] world.".to_string()), (17, "For God sent".to_string())]
        );
        assert!(split_numbered("nothing").is_empty());
    }

    #[tokio::test]
    async fn chapters_come_from_api_bible_with_the_key() {
        use axum::{extract::Path, http::{HeaderMap, StatusCode}, routing::get, Json, Router};
        let app = Router::new().route(
            "/bibles/{id}/chapters/{chapter}",
            get(|Path((id, chapter)): Path<(String, String)>, headers: HeaderMap| async move {
                if headers.get("api-key").and_then(|k| k.to_str().ok()) != Some("KEY") {
                    return Err(StatusCode::UNAUTHORIZED);
                }
                Ok(Json(serde_json::json!({ "data": { "content": format!("[1] {id} {chapter}"), "copyright": " © Test\n Publisher " } })))
            }),
        );
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let base = format!("http://{}", listener.local_addr().unwrap());
        tokio::spawn(async move { axum::serve(listener, app).await });
        let (verses, copyright) = fetch_chapter(&base, " KEY ", "abc", 43, 3).await.unwrap();
        assert_eq!(verses, [(1, "abc JHN.3".to_string())]);
        assert_eq!(copyright.as_deref(), Some("© Test Publisher"));
        assert!(fetch_chapter(&base, "bad", "abc", 43, 3).await.unwrap_err().contains("didn't accept the key"));
        assert!(fetch_chapter(&base, "KEY", "abc", 99, 3).await.is_err());
    }
}
