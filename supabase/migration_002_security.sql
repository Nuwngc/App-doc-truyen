-- ============================================================
-- MIGRATION 002 — dành cho project Supabase ĐÃ chạy schema.sql bản cũ.
-- Dán toàn bộ vào SQL Editor rồi Run (chạy lại nhiều lần vẫn an toàn).
-- Project mới: chỉ cần chạy schema.sql, KHÔNG cần file này.
-- ============================================================

-- Bỏ policy cho user tự insert profile (có thể tự gán role admin)
drop policy if exists "Users insert own profile" on public.profiles;

-- Siết policy insert novels
drop policy if exists "Authors and staff insert novels" on public.novels;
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

-- RPC cộng EXP (giới hạn 10 điểm/lần)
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
