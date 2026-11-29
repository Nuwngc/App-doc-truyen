use axum::{
    body::Body,
    extract::{Path, State},
    http::{header, StatusCode},
    response::Response,
    routing::{get, post},
    Json, Router,
};
use reqwest::Client;
use serde::{Deserialize, Serialize};
use std::{
    env,
    path::{Path as StdPath, PathBuf},
    sync::Arc,
};
use tokio::{fs, process::Command};
use tokio_util::io::ReaderStream;
use tower_http::cors::{Any, CorsLayer};
use tracing::{error, info};
use uuid::Uuid;

#[derive(Clone)]
struct AppState {
    http: Client,
    supabase_url: String,
    supabase_service_key: String,
    cache_dir: PathBuf,
    tts_voice: String,
}

#[derive(Deserialize)]
struct MergeRequest {
    novel_title: String,
    chapter_ids: Vec<i64>,
}

#[derive(Deserialize, Serialize, Debug)]
struct ChapterRecord {
    id: i64,
    chapter_number: i32,
    title: String,
    content: String,
}

#[tokio::main]
async fn main() {
    let _ = dotenvy::dotenv();
    tracing_subscriber::fmt::init();

    let supabase_url = env::var("SUPABASE_URL").expect("Missing SUPABASE_URL");
    let supabase_service_key =
        env::var("SUPABASE_SERVICE_KEY").expect("Missing SUPABASE_SERVICE_KEY");
    let cache_dir = PathBuf::from(env::var("AUDIO_CACHE_DIR").unwrap_or_else(|_| "./audio_cache".into()));
    let tts_voice = env::var("TTS_VOICE").unwrap_or_else(|_| "vi-VN-HoaiMyNeural".into());
    let port = env::var("PORT").unwrap_or_else(|_| "8000".into());

    fs::create_dir_all(cache_dir.join("chapters"))
        .await
        .expect("Failed to create chapters cache dir");
    fs::create_dir_all(cache_dir.join("merged"))
        .await
        .expect("Failed to create merged cache dir");

    let state = Arc::new(AppState {
        http: Client::new(),
        supabase_url: supabase_url.trim_end_matches('/').to_string(),
        supabase_service_key,
        cache_dir,
        tts_voice,
    });

    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any);

    let app = Router::new()
        .route("/health", get(health_check))
        .route("/api/audio/chapter/:id", get(get_chapter_audio))
        .route("/api/audio/merge", post(merge_chapters_audio))
        .layer(cors)
        .with_state(state);

    let addr = format!("0.0.0.0:{port}");
    info!("Tu Tien TTS Rust Server listening on http://{addr}");
    let listener = tokio::net::TcpListener::bind(&addr).await.unwrap();
    axum::serve(listener, app).await.unwrap();
}

async fn health_check() -> &'static str {
    "OK - Tu Tien TTS Rust Server"
}

async fn get_chapter_audio(
    State(state): State<Arc<AppState>>,
    Path(chapter_id): Path<i64>,
) -> Result<Response, (StatusCode, String)> {
    let chapters = fetch_chapters(&state, &[chapter_id]).await?;
    let chapter = chapters
        .into_iter()
        .next()
        .ok_or((StatusCode::NOT_FOUND, "Chapter not found".to_string()))?;

    let mp3_path = ensure_chapter_mp3(&state, &chapter).await?;
    let filename = format!("Chuong_{}.mp3", chapter.chapter_number);
    stream_file_response(&mp3_path, &filename).await
}

async fn merge_chapters_audio(
    State(state): State<Arc<AppState>>,
    Json(payload): Json<MergeRequest>,
) -> Result<Response, (StatusCode, String)> {
    if payload.chapter_ids.is_empty() {
        return Err((StatusCode::BAD_REQUEST, "chapter_ids cannot be empty".into()));
    }
    if payload.chapter_ids.len() > 50 {
        return Err((
            StatusCode::BAD_REQUEST,
            "Maximum 50 chapters per merge request".into(),
        ));
    }

    let chapters = fetch_chapters(&state, &payload.chapter_ids).await?;
    if chapters.is_empty() {
        return Err((StatusCode::NOT_FOUND, "No matching chapters found".into()));
    }

    let mut chapter_files = Vec::with_capacity(chapters.len());
    for ch in &chapters {
        let mp3_path = ensure_chapter_mp3(&state, ch).await?;
        chapter_files.push(mp3_path);
    }

    let job_id = Uuid::new_v4();
    let list_path = state.cache_dir.join("merged").join(format!("{job_id}.txt"));
    let output_path = state.cache_dir.join("merged").join(format!("{job_id}.mp3"));

    let mut concat_manifest = String::new();
    for file in &chapter_files {
        let abs = fs::canonicalize(file)
            .await
            .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))?;
        let escaped = abs.to_string_lossy().replace('\'', "'\\''");
        concat_manifest.push_str(&format!("file '{}'\n", escaped));
    }

    fs::write(&list_path, concat_manifest)
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))?;

    let status = Command::new("ffmpeg")
        .args([
            "-y",
            "-f",
            "concat",
            "-safe",
            "0",
            "-i",
            list_path.to_str().unwrap(),
            "-c",
            "copy",
            output_path.to_str().unwrap(),
        ])
        .status()
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, format!("ffmpeg error: {e}")))?;

    let _ = fs::remove_file(&list_path).await;

    if !status.success() {
        return Err((
            StatusCode::INTERNAL_SERVER_ERROR,
            "ffmpeg failed to merge audio files".into(),
        ));
    }

    let from_num = chapters.first().map(|c| c.chapter_number).unwrap_or(1);
    let to_num = chapters.last().map(|c| c.chapter_number).unwrap_or(from_num);
    let safe_title: String = payload
        .novel_title
        .chars()
        .filter(|c| c.is_alphanumeric() || *c == '-' || *c == '_')
        .collect();
    let download_name = format!(
        "{}_C{}-C{}.mp3",
        if safe_title.is_empty() { "Truyen" } else { &safe_title },
        from_num,
        to_num
    );

    stream_file_response(&output_path, &download_name).await
}

async fn fetch_chapters(
    state: &AppState,
    ids: &[i64],
) -> Result<Vec<ChapterRecord>, (StatusCode, String)> {
    let id_list = ids
        .iter()
        .map(|id| id.to_string())
        .collect::<Vec<_>>()
        .join(",");
    let url = format!(
        "{}/rest/v1/chapters?select=id,chapter_number,title,content&id=in.({})&order=chapter_number.asc",
        state.supabase_url, id_list
    );

    // Key mới (sb_secret_...) không phải JWT → chỉ gửi qua header `apikey`.
    // Key cũ (service_role, dạng eyJ...) vẫn gửi thêm Authorization như trước.
    let mut req = state
        .http
        .get(&url)
        .header("apikey", &state.supabase_service_key);
    if state.supabase_service_key.starts_with("eyJ") {
        req = req.header(
            "Authorization",
            format!("Bearer {}", state.supabase_service_key),
        );
    }
    let res = req
        .send()
        .await
        .map_err(|e| (StatusCode::BAD_GATEWAY, format!("Supabase request failed: {e}")))?;

    if !res.status().is_success() {
        let txt = res.text().await.unwrap_or_default();
        return Err((StatusCode::BAD_GATEWAY, format!("Supabase error: {txt}")));
    }

    res.json::<Vec<ChapterRecord>>()
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, format!("Parse error: {e}")))
}

async fn ensure_chapter_mp3(
    state: &AppState,
    chapter: &ChapterRecord,
) -> Result<PathBuf, (StatusCode, String)> {
    let mp3_path = state
        .cache_dir
        .join("chapters")
        .join(format!("chapter_{}.mp3", chapter.id));

    if mp3_path.exists() {
        return Ok(mp3_path);
    }

    let text_path = state
        .cache_dir
        .join("chapters")
        .join(format!("chapter_{}.txt", chapter.id));
    let full_text = format!(
        "Chương {}: {}.\n{}",
        chapter.chapter_number, chapter.title, chapter.content
    );
    fs::write(&text_path, full_text)
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))?;

    let status = Command::new("edge-tts")
        .args([
            "--voice",
            &state.tts_voice,
            "--file",
            text_path.to_str().unwrap(),
            "--write-media",
            mp3_path.to_str().unwrap(),
        ])
        .status()
        .await
        .map_err(|e| {
            error!("edge-tts spawn failed: {e}");
            (StatusCode::INTERNAL_SERVER_ERROR, format!("edge-tts error: {e}"))
        })?;

    let _ = fs::remove_file(&text_path).await;

    if !status.success() {
        return Err((
            StatusCode::INTERNAL_SERVER_ERROR,
            format!("edge-tts failed for chapter {}", chapter.id),
        ));
    }

    Ok(mp3_path)
}

async fn stream_file_response(
    path: &StdPath,
    filename: &str,
) -> Result<Response, (StatusCode, String)> {
    let file = fs::File::open(path)
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))?;
    let metadata = file
        .metadata()
        .await
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))?;

    let stream = ReaderStream::new(file);
    let body = Body::from_stream(stream);

    Response::builder()
        .status(StatusCode::OK)
        .header(header::CONTENT_TYPE, "audio/mpeg")
        .header(header::CONTENT_LENGTH, metadata.len().to_string())
        .header(
            header::CONTENT_DISPOSITION,
            format!("attachment; filename=\"{filename}\""),
        )
        .body(body)
        .map_err(|e| (StatusCode::INTERNAL_SERVER_ERROR, e.to_string()))
}
