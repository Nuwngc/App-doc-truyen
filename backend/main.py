import os
import io
import hashlib
from typing import List
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from pydantic import BaseModel
from gtts import gTTS
from pydub import AudioSegment
from supabase import create_client, Client

app = FastAPI(title="Truyen Tu Tien Audio Server", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

SUPABASE_URL = os.environ.get("SUPABASE_URL", "")
SUPABASE_KEY = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")

supabase: Client | None = None
if SUPABASE_URL and SUPABASE_KEY:
    supabase = create_client(SUPABASE_URL, SUPABASE_KEY)

CACHE_DIR = os.environ.get("AUDIO_CACHE_DIR", "./audio_cache")
os.makedirs(CACHE_DIR, exist_ok=True)


class MergeRequest(BaseModel):
    chapter_ids: List[int]


def require_supabase() -> Client:
    if supabase is None:
        raise HTTPException(
            status_code=500,
            detail="Thiếu cấu hình SUPABASE_URL hoặc SUPABASE_SERVICE_ROLE_KEY trên server.",
        )
    return supabase


def split_text(text: str, max_len: int = 2000) -> List[str]:
    """Cắt nhỏ văn bản dài để Google TTS xử lý mượt mà, không bị timeout."""
    chunks: List[str] = []
    current = ""
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        if len(line) > max_len:
            # Cắt thêm theo dấu chấm nếu một đoạn quá dài
            for sentence in line.split("."):
                s = sentence.strip()
                if not s:
                    continue
                if len(current) + len(s) + 2 < max_len:
                    current += s + ". "
                else:
                    if current.strip():
                        chunks.append(current.strip())
                    current = s + ". "
        elif len(current) + len(line) + 2 < max_len:
            current += line + ". "
        else:
            if current.strip():
                chunks.append(current.strip())
            current = line + ". "
    if current.strip():
        chunks.append(current.strip())
    return chunks


def get_or_generate_chapter_mp3(chapter_id: int) -> str:
    """Trả về đường dẫn file MP3 từ cache hoặc tạo mới bằng giọng đọc Google Tiếng Việt."""
    cache_path = os.path.join(CACHE_DIR, f"chapter_{chapter_id}.mp3")
    if os.path.exists(cache_path) and os.path.getsize(cache_path) > 0:
        return cache_path

    client = require_supabase()
    res = (
        client.table("chapters")
        .select("chapter_number, title, content")
        .eq("id", chapter_id)
        .single()
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail=f"Không tìm thấy chương {chapter_id}")

    ch = res.data
    full_text = f"Chương {ch['chapter_number']}: {ch['title']}.\n{ch['content']}"
    chunks = split_text(full_text)
    if not chunks:
        raise HTTPException(status_code=400, detail="Nội dung chương rỗng.")

    combined = AudioSegment.empty()
    for part in chunks:
        buf = io.BytesIO()
        tts = gTTS(text=part, lang="vi", slow=False)
        tts.write_to_fp(buf)
        buf.seek(0)
        combined += AudioSegment.from_file(buf, format="mp3")

    combined.export(cache_path, format="mp3", bitrate="64k")
    return cache_path


@app.get("/health")
def health_check():
    return {"status": "ok", "service": "truyen-tu-tien-audio-server"}


@app.get("/api/audio/chapter/{chapter_id}")
def stream_or_download_chapter(chapter_id: int, download: bool = False):
    """Nghe trực tuyến hoặc tải lẻ 1 chương audio."""
    file_path = get_or_generate_chapter_mp3(chapter_id)
    headers = {}
    if download:
        headers["Content-Disposition"] = f'attachment; filename="chuong_{chapter_id}.mp3"'
    return FileResponse(file_path, media_type="audio/mpeg", headers=headers)


@app.post("/api/audio/merge")
def merge_chapters_audio(req: MergeRequest):
    """Gộp nhiều chương truyện thành 1 file MP3 duy nhất để tải về máy."""
    if not req.chapter_ids:
        raise HTTPException(status_code=400, detail="Danh sách chương cần gộp đang trống.")
    if len(req.chapter_ids) > 50:
        raise HTTPException(status_code=400, detail="Tối đa gộp 50 chương mỗi lần để đảm bảo tốc độ.")

    key_str = "_".join(map(str, req.chapter_ids))
    merge_hash = hashlib.md5(key_str.encode("utf-8")).hexdigest()
    merged_path = os.path.join(CACHE_DIR, f"merged_{merge_hash}.mp3")

    if not os.path.exists(merged_path) or os.path.getsize(merged_path) == 0:
        combined = AudioSegment.empty()
        pause = AudioSegment.silent(duration=1500)  # Nghỉ 1.5 giây giữa mỗi chương

        for cid in req.chapter_ids:
            ch_path = get_or_generate_chapter_mp3(cid)
            combined += AudioSegment.from_mp3(ch_path) + pause

        combined.export(merged_path, format="mp3", bitrate="64k")

    filename = f"gop_{len(req.chapter_ids)}_chuong.mp3"
    return FileResponse(
        merged_path,
        media_type="audio/mpeg",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )
