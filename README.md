# Tu Tiên Truyện — Fullstack (Flutter + Rust TTS Server + Supabase)

Hệ thống đọc & nghe truyện Tu Tiên trọn bộ gồm:
- **Flutter Mobile App (`app/`)**: Dark Theme huyền huyễn, hệ thống tu luyện (EXP & Cảnh giới), phân quyền đa vai trò (`user`, `author`, `qtv`, `admin`), hộp thoại chọn dải chương tải gộp MP3 tối đa 50 chương và trình phát Audio Offline (chỉnh tốc độ `1.0x–2.0x`, tua ±15s).
- **Rust Audio & Merge Server (`backend-rust/`)**: Xây dựng bằng Axum + Tokio, tổng hợp giọng đọc tiếng Việt (`edge-tts`), gộp chương không mất chất lượng bằng `ffmpeg`, cache theo chương và hỗ trợ header `Content-Length` để hiển thị chính xác tiến trình `%` trên app.
- **Supabase Database (`supabase/schema.sql`)**: Bảng `profiles`, `novels`, `chapters`, `reading_progress` kèm Row Level Security (RLS) và trigger tự tạo profile khi đăng ký.
- **CI/CD (`.github/workflows/`)**: Tự động build & push Docker Image cho server Rust lên GHCR và build APK cho Flutter.

---

## Cấu trúc thư mục

```text
tu-tien-truyen/
├── .github/workflows/
│   ├── build_rust_server.yml     # Build & push Docker image server Rust lên GHCR
│   └── build_flutter_apk.yml     # Build Android APK với --dart-define
├── supabase/
│   ├── schema.sql                # Schema, RLS & trigger cho Supabase (project mới)
│   └── migration_002_security.sql # Vá bảo mật cho project đã chạy schema bản cũ
├── backend-rust/
│   ├── Cargo.toml
│   ├── Dockerfile
│   ├── .env.example
│   └── src/main.rs               # API /api/audio/merge & /api/audio/chapter/:id
└── app/
    ├── pubspec.yaml
    └── lib/
        ├── main.dart
        ├── theme/app_theme.dart
        ├── models/cultivation.dart
        ├── widgets/merge_download_sheet.dart
        └── screens/
            ├── library_screen.dart        # Thư viện + tìm kiếm truyện đã duyệt
            ├── novel_detail_screen.dart   # Giới thiệu, danh sách chương, đọc tiếp
            ├── offline_audio_screen.dart
            ├── reader_screen.dart         # Đọc chương (tải nội dung theo yêu cầu, lưu tiến độ)
            └── dashboard/role_dashboard_screen.dart
```

---

## Hướng dẫn triển khai nhanh

### 1. Thiết lập Supabase
1. Tạo project mới trên [Supabase](https://supabase.com).
2. Mở **SQL Editor**, dán toàn bộ nội dung file `supabase/schema.sql` và bấm **Run**.
   - Nếu project **đã chạy schema bản cũ**: chạy thêm `supabase/migration_002_security.sql` (vá lỗi user tự nâng quyền `admin`, tác giả tự duyệt truyện, thêm trigger tự tạo profile).
   - Muốn cấp quyền cho tài khoản đầu tiên: vào SQL Editor chạy `update public.profiles set role = 'admin' where username = 'ten-cua-ban';`
3. Lấy `SUPABASE_URL`, `SUPABASE_ANON_KEY` (cho Flutter) và `SUPABASE_SERVICE_KEY` (cho Server Rust).

### 2. Chạy Server Rust trên VPS (Docker)
Sau khi GitHub Actions build image thành công lên GHCR (hoặc build local bằng `docker build -t tts-server ./backend-rust`):

```bash
docker run -d --name tts-server --restart always -p 8000:8000 \
  -e SUPABASE_URL="https://xxx.supabase.co" \
  -e SUPABASE_SERVICE_KEY="your-service-role-key" \
  -v /data/audio_cache:/app/audio_cache \
  ghcr.io/<ten-github-cua-ban>/<ten-repo>/tts-server:latest
```

### 3. Chạy ứng dụng Flutter
Trong thư mục `app/`:
```bash
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://xxx.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-anon-key \
  --dart-define=AUDIO_API_URL=http://your-vps-ip:8000
```

### 4. GitHub Secrets cần cấu hình cho CI/CD
Vào **Settings → Secrets and variables → Actions** của repository và thêm:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `AUDIO_API_URL`

> **Lưu ý build Android:** repo không chứa thư mục `app/android/`. Workflow GitHub Actions tự chạy `flutter create --platforms=android .` và thêm quyền Internet trước khi build. Khi build local, chạy `flutter create --platforms=android .` một lần trong `app/` và thêm `<uses-permission android:name="android.permission.INTERNET"/>` vào `AndroidManifest.xml`. Nên dùng `https://` cho `AUDIO_API_URL` khi chạy thật.
> Yêu cầu Flutter >= 3.27.
