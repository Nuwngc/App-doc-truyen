-- ============================================================
-- TU TIÊN TRUYỆN - SUPABASE SCHEMA & RLS POLICIES
-- ============================================================

-- 1. Bảng Profiles (Thông tin đạo hữu, phân quyền & tu vi)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null default 'Đạo Hữu',
  role text not null default 'user' check (role in ('user', 'author', 'qtv', 'admin')),
  exp integer not null default 0,
  created_at timestamptz not null default now()
);

-- 2. Bảng Novels (Truyện)
create table if not exists public.novels (
  id bigint generated always as identity primary key,
  title text not null,
  author_id uuid references public.profiles(id) on delete set null,
  author_name text not null default 'Ẩn Danh',
  synopsis text default '',
  cover_url text default '',
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now()
);

-- 3. Bảng Chapters (Chương truyện)
create table if not exists public.chapters (
  id bigint generated always as identity primary key,
  novel_id bigint not null references public.novels(id) on delete cascade,
  chapter_number integer not null,
  title text not null,
  content text not null,
  created_at timestamptz not null default now(),
  unique (novel_id, chapter_number)
);

-- 4. Bảng Reading Progress (Lịch sử đọc)
create table if not exists public.reading_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  novel_id bigint not null references public.novels(id) on delete cascade,
  last_chapter_number integer not null default 1,
  updated_at timestamptz not null default now(),
  primary key (user_id, novel_id)
);

-- Bật Row Level Security
alter table public.profiles enable row level security;
alter table public.novels enable row level security;
alter table public.chapters enable row level security;
alter table public.reading_progress enable row level security;

-- Policies cho Profiles
create policy "Public read profiles" on public.profiles
  for select using (true);

create policy "Users update own profile" on public.profiles
  for update using (auth.uid() = id);

-- Policies cho Novels
create policy "Read approved novels or own/staff" on public.novels
  for select using (
    status = 'approved'
    or author_id = auth.uid()
    or exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.role in ('qtv', 'admin')
    )
  );

create policy "Authors and staff insert novels" on public.novels
  for insert with check (
    exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.role in ('qtv', 'admin')
    )
    or (
      author_id = auth.uid()
      and status = 'pending'
      and exists (
        select 1 from public.profiles p
        where p.id = auth.uid() and p.role = 'author'
      )
    )
  );

create policy "Staff update novels" on public.novels
  for update using (
    author_id = auth.uid()
    or exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.role in ('qtv', 'admin')
    )
  );

-- Policies cho Chapters
create policy "Read chapters of visible novels" on public.chapters
  for select using (
    exists (
      select 1 from public.novels n
      where n.id = novel_id and (
        n.status = 'approved'
        or n.author_id = auth.uid()
        or exists (
          select 1 from public.profiles p
          where p.id = auth.uid() and p.role in ('qtv', 'admin')
        )
      )
    )
  );

create policy "Authors and staff insert chapters" on public.chapters
  for insert with check (
    exists (
      select 1 from public.novels n
      where n.id = novel_id and (
        n.author_id = auth.uid()
        or exists (
          select 1 from public.profiles p
          where p.id = auth.uid() and p.role in ('qtv', 'admin')
        )
      )
    )
  );

-- Policies cho Reading Progress
create policy "Users manage own progress" on public.reading_progress
  for all using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- RPC cộng EXP khi đọc/nghe xong chương (tối đa 10 điểm mỗi lần gọi)
create or replace function public.add_cultivation_exp(points integer)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform set_config('app.allow_exp_update', 'on', true);
  update public.profiles
  set exp = exp + least(greatest(points, 0), 10)
  where id = auth.uid();
end;
$$;

-- ============================================================
-- BẢO MẬT & TỰ ĐỘNG HÓA (migration 002 đã gộp vào đây)
-- ============================================================

-- Tự tạo profile khi có tài khoản mới đăng ký
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, username)
  values (new.id, coalesce(nullif(split_part(new.email, '@', 1), ''), 'Đạo Hữu'))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Chặn user thường tự sửa role / exp của mình (chỉ admin hoặc SQL Editor / service key mới được)
create or replace function public.protect_profile_fields()
returns trigger
language plpgsql
as $$
begin
  if auth.uid() is null then
    return new; -- SQL Editor / service role
  end if;
  if exists (select 1 from public.profiles where id = auth.uid() and role = 'admin') then
    return new;
  end if;
  new.role := old.role;
  if coalesce(current_setting('app.allow_exp_update', true), '') <> 'on' then
    new.exp := old.exp;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_profile_fields on public.profiles;
create trigger trg_protect_profile_fields
  before update on public.profiles
  for each row execute function public.protect_profile_fields();

-- Chặn tác giả tự duyệt truyện của mình (chỉ qtv / admin được đổi status)
create or replace function public.protect_novel_status()
returns trigger
language plpgsql
as $$
begin
  if auth.uid() is not null
     and new.status is distinct from old.status
     and not exists (
       select 1 from public.profiles p
       where p.id = auth.uid() and p.role in ('qtv', 'admin')
     ) then
    new.status := old.status;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_novel_status on public.novels;
create trigger trg_protect_novel_status
  before update on public.novels
  for each row execute function public.protect_novel_status();
