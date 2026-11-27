# Truyện Tu Tiên Audio App (Đọc Chữ + Giọng Google Server + Tu Luyện + Phân Quyền)

Dự án ứng dụng đọc truyện chữ, nghe truyện audio giọng Google từ server, tải lẻ/gộp nhiều chương MP3 nghe offline, phân quyền 4 cấp (`admin`, `qtv`, `author`, `user`) và hệ thống Tu Luyện (độc giả đọc/nghe online tăng EXP, tác giả nhận Tu Vi theo lượt đọc từng chương). Tự động build file cài đặt `.apk` bằng **GitHub Actions**.

## Cấu trúc dự án

```text
truyen-tu-tien-app/
├── .github/workflows/build-apk.yml   # GitHub Actions tự động build APK
├── backend/                          # FastAPI + gTTS + FFmpeg (Docker)
│   ├── Dockerfile
│   ├── main.py
│   └── requirements.txt
├── database/
│   └── schema.sql                    # Database, RLS phân quyền & Hàm cộng Tu Vi (Supabase)
└── flutter_app/                      # Mã nguồn Flutter App
    ├── pubspec.yaml
    └── lib/
        ├── main.dart
        ├── models/cultivation.dart
        ├── services/api_service.dart
        └── screens/
            ├── auth_screen.dart
            ├── home_screen.dart
            ├── story_detail_screen.dart
            ├── reader_screen.dart
            ├── offline_audio_screen.dart
            ├── author_screen.dart
            ├── qtv_screen.dart
            └── admin_screen.dart
```

## Hướng dẫn triển khai nhanh (4 bước)

### Bước 1: Tạo cơ sở dữ liệu trên Supabase
1. Tạo dự án miễn phí tại [supabase.com](https://supabase.com).
2. Vào **SQL Editor** -> Dán toàn bộ nội dung file `database/schema.sql` -> Bấm **Run**.
3. Vào **Authentication** -> **Providers** -> **Email**: tắt mục *Confirm email* nếu muốn đăng ký xong vào app ngay không cần xác nhận mail.
4. Vào **Project Settings** -> **API**, lưu lại 3 thông số:
   - `Project URL` (`SUPABASE_URL`)
   - `anon public` (`SUPABASE_ANON_KEY`)
   - `service_role` (`SUPABASE_SERVICE_ROLE_KEY` - chỉ dùng cho backend).
5. **Cấp quyền Admin đầu tiên:** Sau khi đăng ký tài khoản đầu tiên trong app (hoặc tạo trong Authentication), chạy lệnh sau trong SQL Editor:
   ```sql
   UPDATE profiles SET role = 'admin' WHERE username = 'ten_tai_khoan_cua_ban';
   ```

### Bước 2: Deploy Server giọng đọc Google (`backend/`)
1. Đẩy toàn bộ dự án này lên một Repository trên GitHub.
2. Tạo dịch vụ **Web Service** miễn phí trên [Render.com](https://render.com) hoặc [Railway.app](https://railway.app):
   - Kết nối tới repository GitHub vừa tạo.
   - **Root Directory**: `backend`
   - **Runtime / Environment**: `Docker`
   - Thêm 2 biến môi trường (Environment Variables):
     - `SUPABASE_URL`: URL Supabase của bạn
     - `SUPABASE_SERVICE_ROLE_KEY`: Service Role Key của Supabase
3. Sau khi deploy xong, copy đường dẫn server (ví dụ: `https://truyen-audio-api.onrender.com`).

### Bước 3: Cấu hình GitHub Secrets
Vào Repository trên GitHub -> **Settings** -> **Secrets and variables** -> **Actions** -> **New repository secret**, thêm 3 secret:
- `SUPABASE_URL`: URL Supabase của bạn
- `SUPABASE_ANON_KEY`: Anon key của Supabase
- `AUDIO_SERVER_URL`: Link backend vừa deploy ở Bước 2 (không có dấu `/` ở cuối)

### Bước 4: Build và tải file `.apk`
1. Vào tab **Actions** trên GitHub -> Chọn **Build Truyen App APK**.
2. Bấm **Run workflow** -> **Run workflow**.
3. Chờ khoảng 3–5 phút, bấm vào lượt build đã xanh -> kéo xuống mục **Artifacts** -> tải `truyen-tu-tien-apk` về giải nén để lấy file `app-release.apk` cài vào điện thoại Android.
