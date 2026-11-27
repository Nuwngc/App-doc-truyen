-- ============================================================================
-- HỆ THỐNG CƠ SỞ DỮ LIỆU: TRUYỆN TU TIÊN AUDIO + PHÂN QUYỀN + TU LUYỆN
-- Chạy toàn bộ file này trong SQL Editor của Supabase
-- ============================================================================

-- 1. Kiểu phân quyền tài khoản
DO $$ BEGIN
    CREATE TYPE user_role AS ENUM ('user', 'author', 'qtv', 'admin');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- 2. Bảng hồ sơ người dùng & Cảnh giới Tu Luyện
CREATE TABLE IF NOT EXISTS profiles (
    id UUID REFERENCES auth.users(id) ON DELETE CASCADE PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    role user_role DEFAULT 'user' NOT NULL,
    exp BIGINT DEFAULT 0 NOT NULL,
    realm TEXT DEFAULT 'Phàm Nhân' NOT NULL,
    last_exp_claim TIMESTAMPTZ DEFAULT NOW() - INTERVAL '2 minutes',
    is_banned BOOLEAN DEFAULT FALSE NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Bảng Truyện
CREATE TABLE IF NOT EXISTS stories (
    id BIGSERIAL PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT DEFAULT '',
    cover_url TEXT DEFAULT '',
    author_id UUID REFERENCES profiles(id) ON DELETE CASCADE NOT NULL,
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. Bảng Chương truyện (Lưu tu vi chương mang lại cho tác giả)
CREATE TABLE IF NOT EXISTS chapters (
    id BIGSERIAL PRIMARY KEY,
    story_id BIGINT REFERENCES stories(id) ON DELETE CASCADE NOT NULL,
    chapter_number INT NOT NULL,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    views BIGINT DEFAULT 0 NOT NULL,
    author_exp_earned BIGINT DEFAULT 0 NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(story_id, chapter_number)
);

-- 5. Trigger tự động tạo Profile khi đăng ký tài khoản mới
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
DECLARE
    v_username TEXT;
BEGIN
    v_username := COALESCE(
        NEW.raw_user_meta_data->>'username',
        split_part(NEW.email, '@', 1) || '_' || substr(NEW.id::text, 1, 4)
    );
    INSERT INTO public.profiles (id, username, role, exp, realm)
    VALUES (NEW.id, v_username, 'user', 0, 'Phàm Nhân')
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();

-- 6. Hàm tính Cảnh Giới theo EXP
CREATE OR REPLACE FUNCTION calculate_realm(current_exp BIGINT)
RETURNS TEXT AS $$
BEGIN
    IF current_exp >= 200000 THEN RETURN 'Đại La Kim Tiên';
    ELSIF current_exp >= 100000 THEN RETURN 'Độ Kiếp Kỳ';
    ELSIF current_exp >= 50000 THEN RETURN 'Đại Thừa Kỳ';
    ELSIF current_exp >= 20000 THEN RETURN 'Hợp Thể Kỳ';
    ELSIF current_exp >= 10000 THEN RETURN 'Hóa Thần Kỳ';
    ELSIF current_exp >= 4000  THEN RETURN 'Nguyên Anh Kỳ';
    ELSIF current_exp >= 1500  THEN RETURN 'Kim Đan Kỳ';
    ELSIF current_exp >= 500   THEN RETURN 'Trúc Cơ Kỳ';
    ELSIF current_exp >= 100   THEN RETURN 'Luyện Khí Kỳ';
    ELSE RETURN 'Phàm Nhân';
    END IF;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- 7. Hàm RPC: Cộng Tu Vi cho Độc giả (đọc/nghe online) & Tác giả (theo người đọc)
CREATE OR REPLACE FUNCTION claim_cultivation_exp(p_chapter_id BIGINT, p_mode TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_last_claim TIMESTAMPTZ;
    v_is_banned BOOLEAN;
    v_reader_gain INT := 10; -- Đọc chữ online: +10 EXP / phút
    v_author_gain INT := 5;  -- Tác giả nhận +5 Tu vi mỗi chu kỳ có độc giả đọc/nghe
    v_author_id UUID;
    v_new_reader_exp BIGINT;
    v_new_reader_realm TEXT;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Chưa đăng nhập';
    END IF;

    SELECT last_exp_claim, is_banned INTO v_last_claim, v_is_banned
    FROM profiles WHERE id = v_user_id;

    IF v_is_banned THEN
        RETURN jsonb_build_object('status', 'banned', 'message', 'Tài khoản đã bị phong ấn');
    END IF;

    -- Chống spam gọi API liên tục (tối thiểu 50 giây giữa 2 lần nhận)
    IF NOW() - v_last_claim < INTERVAL '50 seconds' THEN
        RETURN jsonb_build_object('status', 'cooldown', 'message', 'Đang ngưng tụ linh khí...');
    END IF;

    IF p_mode = 'audio' THEN
        v_reader_gain := 15; -- Nghe audio online: +15 EXP / phút
    END IF;

    -- Cộng tu vi cho độc giả
    UPDATE profiles
    SET exp = exp + v_reader_gain,
        realm = calculate_realm(exp + v_reader_gain),
        last_exp_claim = NOW()
    WHERE id = v_user_id
    RETURNING exp, realm INTO v_new_reader_exp, v_new_reader_realm;

    -- Tìm tác giả của chương truyện
    SELECT s.author_id INTO v_author_id
    FROM chapters c
    JOIN stories s ON c.story_id = s.id
    WHERE c.id = p_chapter_id;

    -- Cộng tu vi cho tác giả khi có độc giả khác đọc/nghe chương
    IF v_author_id IS NOT NULL AND v_author_id <> v_user_id THEN
        UPDATE profiles
        SET exp = exp + v_author_gain,
            realm = calculate_realm(exp + v_author_gain)
        WHERE id = v_author_id;

        UPDATE chapters
        SET author_exp_earned = author_exp_earned + v_author_gain,
            views = views + 1
        WHERE id = p_chapter_id;
    ELSE
        -- Nếu tác giả tự xem lại chương của mình chỉ tăng view, không tự cộng tu vi tác giả
        UPDATE chapters SET views = views + 1 WHERE id = p_chapter_id;
    END IF;

    RETURN jsonb_build_object(
        'status', 'success',
        'gained', v_reader_gain,
        'total_exp', v_new_reader_exp,
        'realm', v_new_reader_realm
    );
END;
$$;

-- 8. Hàm hỗ trợ kiểm tra quyền hiện tại
CREATE OR REPLACE FUNCTION get_my_role()
RETURNS user_role
LANGUAGE sql
SECURITY DEFINER
STABLE
AS $$
    SELECT role FROM profiles WHERE id = auth.uid();
$$;

-- 9. Kích hoạt Row Level Security (RLS)
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE stories ENABLE ROW LEVEL SECURITY;
ALTER TABLE chapters ENABLE ROW LEVEL SECURITY;

-- Policies cho PROFILES
DROP POLICY IF EXISTS "Public view profiles" ON profiles;
CREATE POLICY "Public view profiles" ON profiles FOR SELECT USING (true);

DROP POLICY IF EXISTS "Admin update any profile" ON profiles;
CREATE POLICY "Admin update any profile" ON profiles FOR UPDATE USING (
    get_my_role() = 'admin'
);

DROP POLICY IF EXISTS "QTV ban non-admin users" ON profiles;
CREATE POLICY "QTV ban non-admin users" ON profiles FOR UPDATE USING (
    get_my_role() = 'qtv' AND role IN ('user', 'author')
);

-- Policies cho STORIES
DROP POLICY IF EXISTS "Read stories policy" ON stories;
CREATE POLICY "Read stories policy" ON stories FOR SELECT USING (
    status = 'approved'
    OR author_id = auth.uid()
    OR get_my_role() IN ('qtv', 'admin')
);

DROP POLICY IF EXISTS "Authors create stories" ON stories;
CREATE POLICY "Authors create stories" ON stories FOR INSERT WITH CHECK (
    author_id = auth.uid() AND get_my_role() IN ('author', 'qtv', 'admin')
);

DROP POLICY IF EXISTS "Manage stories policy" ON stories;
CREATE POLICY "Manage stories policy" ON stories FOR UPDATE USING (
    author_id = auth.uid() OR get_my_role() IN ('qtv', 'admin')
);

DROP POLICY IF EXISTS "Delete stories policy" ON stories;
CREATE POLICY "Delete stories policy" ON stories FOR DELETE USING (
    author_id = auth.uid() OR get_my_role() IN ('qtv', 'admin')
);

-- Policies cho CHAPTERS
DROP POLICY IF EXISTS "Read chapters policy" ON chapters;
CREATE POLICY "Read chapters policy" ON chapters FOR SELECT USING (
    EXISTS (
        SELECT 1 FROM stories s
        WHERE s.id = chapters.story_id
        AND (s.status = 'approved' OR s.author_id = auth.uid() OR get_my_role() IN ('qtv', 'admin'))
    )
);

DROP POLICY IF EXISTS "Authors manage chapters" ON chapters;
CREATE POLICY "Authors manage chapters" ON chapters FOR ALL USING (
    EXISTS (
        SELECT 1 FROM stories s
        WHERE s.id = chapters.story_id
        AND (s.author_id = auth.uid() OR get_my_role() IN ('qtv', 'admin'))
    )
);
