-- 013 · Đăng nhập bằng tên đăng nhập, số điện thoại hoặc email. Admin tạo tài khoản nhân viên ngay trong phần mềm.
-- Supabase chỉ đăng nhập bằng email, nên nhân viên không có email được gán một email nội bộ <tên đăng nhập>@tpt.local.
-- Trang web đổi tên đăng nhập hoặc số điện thoại ra email đó qua hàm email_dang_nhap trước khi đăng nhập.

alter table staff add column ten_dang_nhap text;
create unique index staff_ten_dang_nhap_key on staff (lower(ten_dang_nhap)) where ten_dang_nhap is not null;
alter table staff add constraint staff_ten_dang_nhap_check check (ten_dang_nhap ~ '^[a-z0-9._-]{3,30}$');
grant select (ten_dang_nhap) on staff to app_user;

-- Gọi được khi chưa đăng nhập: chỉ trả email đăng nhập của nhân viên còn làm, không trả gì khác
create or replace function public.email_dang_nhap(p text) returns text
language sql stable security definer set search_path = public, app, pg_temp as $$
  select s.email from staff s
   where s.auth_user_id is not null and s.nghi_viec is null and s.email is not null
     and (lower(s.ten_dang_nhap) = lower(trim(p))
          or (s.sdt is not null and regexp_replace(s.sdt, '\D', '', 'g') = nullif(regexp_replace(p, '\D', '', 'g'), ''))
          or lower(s.email) = lower(trim(p)))
   order by (lower(s.ten_dang_nhap) = lower(trim(p))) desc nulls last
   limit 1
$$;

-- Admin điền thông tin cho tài khoản vừa tạo (hàm máy chủ tao-tai-khoan gọi bằng phiên của Admin)
create or replace function public.admin_setup_staff(p_uid uuid, p jsonb) returns uuid
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare sid uuid;
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ Admin hoặc chủ tiệm được tạo tài khoản' using errcode = '42501';
  end if;
  select id into sid from staff where auth_user_id = p_uid;
  if not found then raise exception 'Không tìm thấy tài khoản vừa tạo'; end if;
  if p ? 'role' and not exists (select 1 from roles where ma = p->>'role') then raise exception 'Không có vai trò %', p->>'role'; end if;
  update staff set
    ho_ten        = coalesce(nullif(trim(p->>'ho_ten'), ''), ho_ten),
    ten_dang_nhap = coalesce(nullif(lower(trim(p->>'ten_dang_nhap')), ''), ten_dang_nhap),
    sdt           = case when p ? 'sdt' then nullif(trim(p->>'sdt'), '') else sdt end,
    role          = coalesce(p->>'role', role),
    cong_viec     = case coalesce(p->>'role', role) when 'tho' then 'tho' when 'kho' then 'kho' when 'ketoan' then 'ketoan'
                      when 'thungan' then 'ban' when 'tiepnhan' then 'tiepnhan' when 'quanly' then 'ql' when 'chu' then 'chu' else cong_viec end
  where id = sid;
  return sid;
end $$;

-- Admin cho nhân viên nghỉ việc (khóa đăng nhập) hoặc đi làm lại
create or replace function public.set_staff_active(p_staff uuid, p_dang_lam boolean) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ Admin hoặc chủ tiệm được khóa tài khoản' using errcode = '42501';
  end if;
  if p_staff = app.me() and not p_dang_lam then raise exception 'Không tự khóa tài khoản của mình được'; end if;
  update staff set nghi_viec = case when p_dang_lam then null else current_date end where id = p_staff;
end $$;

drop function public.list_accounts();
create function public.list_accounts()
returns table (staff_id uuid, ho_ten text, ten_dang_nhap text, sdt text, email text, role text, ten_vai_tro text, co_tai_khoan boolean, nghi_viec date, auth_user_id uuid)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ Admin hoặc chủ tiệm xem được danh sách tài khoản' using errcode = '42501';
  end if;
  return query select s.id, s.ho_ten, s.ten_dang_nhap, s.sdt, s.email, s.role, r.ten, s.auth_user_id is not null, s.nghi_viec, s.auth_user_id
                 from staff s join roles r on r.ma = s.role order by s.nghi_viec is not null, s.ho_ten;
end $$;

revoke execute on function public.email_dang_nhap(text), public.admin_setup_staff(uuid, jsonb), public.set_staff_active(uuid, boolean), public.list_accounts() from public;
grant execute on function public.admin_setup_staff(uuid, jsonb), public.set_staff_active(uuid, boolean), public.list_accounts() to app_user;
grant execute on function public.email_dang_nhap(text) to app_user;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then execute 'grant execute on function public.email_dang_nhap(text) to anon'; end if;
end $$;

-- Đã có Admin chưa: trang web dùng để hiện màn hình tạo Admin đầu tiên khi tiệm mới bắt đầu
create or replace function public.co_admin() returns boolean
language sql stable security definer set search_path = public, app, pg_temp as $$
  select exists (select 1 from staff s join roles r on r.ma = s.role where r.toan_quyen and s.auth_user_id is not null and s.nghi_viec is null)
$$;
revoke execute on function public.co_admin() from public;
grant execute on function public.co_admin() to app_user;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then execute 'grant execute on function public.co_admin() to anon'; end if;
end $$;
