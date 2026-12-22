-- 011 · Tài khoản đăng nhập và vai trò Admin.
-- Cách dùng: chủ tiệm tạo người dùng trên Supabase (Authentication → Users → Add user, hoặc gửi lời mời qua email).
--   * Người dùng đầu tiên tự thành Admin (toàn quyền).
--   * Người sau: nếu email trùng một nhân viên đã có thì nối vào nhân viên đó; nếu chưa có thì tạo nhân viên mới
--     ở vai trò "Chờ cấp quyền" (không xem được gì) để Admin chọn vai trò trong phần mềm.

insert into roles (ma, ten, toan_quyen) values
  ('admin', 'Admin (quản trị hệ thống)', true),
  ('cho_cap_quyen', 'Chờ cấp quyền', false)
on conflict (ma) do nothing;

alter table staff add column email text;
create unique index staff_email_key on staff (lower(email)) where email is not null;
alter table staff drop constraint staff_cong_viec_check;
alter table staff add constraint staff_cong_viec_check check (cong_viec in ('chu','ql','ketoan','tiepnhan','ban','tho','kho','khac'));

-- Nối một tài khoản đăng nhập vào nhân viên. Dùng cho trigger trên auth.users và để chạy tay khi cần.
create or replace function app.link_login(p_uid uuid, p_email text, p_ten text) returns uuid
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare sid uuid; first_user boolean;
begin
  select id into sid from staff where auth_user_id = p_uid;
  if found then return sid; end if;
  select id into sid from staff where p_email is not null and lower(email) = lower(p_email) and auth_user_id is null;
  if found then
    update staff set auth_user_id = p_uid where id = sid;
    return sid;
  end if;
  first_user := not exists (select 1 from staff s join roles r on r.ma = s.role where r.toan_quyen and s.auth_user_id is not null);
  insert into staff (ho_ten, cong_viec, role, email, auth_user_id)
  values (coalesce(nullif(p_ten, ''), split_part(coalesce(p_email, 'Người dùng mới'), '@', 1)), 'khac',
          case when first_user then 'admin' else 'cho_cap_quyen' end, p_email, p_uid)
  returning id into sid;
  return sid;
end $$;

create or replace function app.trg_auth_user_created() returns trigger
language plpgsql security definer set search_path = public, app, pg_temp as $$
begin
  perform app.link_login(new.id, new.email, coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'));
  return new;
end $$;

-- Gắn trigger vào auth.users khi có (Supabase). Trên PostgreSQL thường thì bỏ qua.
create or replace function app.install_auth_hook() returns void language plpgsql as $$
begin
  if to_regclass('auth.users') is not null then
    execute 'drop trigger if exists tpt_on_auth_user_created on auth.users';
    execute 'create trigger tpt_on_auth_user_created after insert on auth.users for each row execute function app.trg_auth_user_created()';
  end if;
end $$;
select app.install_auth_hook();

-- Admin hoặc chủ tiệm đổi vai trò của một nhân viên
create or replace function public.set_staff_role(p_staff uuid, p_role text) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ Admin hoặc chủ tiệm được đổi vai trò' using errcode = '42501';
  end if;
  if not exists (select 1 from roles where ma = p_role) then raise exception 'Không có vai trò %', p_role; end if;
  update staff set role = p_role where id = p_staff;
  if not found then raise exception 'Không tìm thấy nhân viên'; end if;
  if not exists (select 1 from staff s join roles r on r.ma = s.role
                  where r.toan_quyen and s.auth_user_id is not null and s.nghi_viec is null) then
    raise exception 'Phải còn ít nhất một người toàn quyền (Admin hoặc chủ tiệm)';
  end if;
end $$;

-- Danh sách tài khoản cho Admin: ai đã đăng nhập được, đang ở vai trò nào
create or replace function public.list_accounts()
returns table (staff_id uuid, ho_ten text, email text, role text, ten_vai_tro text, co_tai_khoan boolean, nghi_viec date)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ Admin hoặc chủ tiệm xem được danh sách tài khoản' using errcode = '42501';
  end if;
  return query select s.id, s.ho_ten, s.email, s.role, r.ten, s.auth_user_id is not null, s.nghi_viec
                 from staff s join roles r on r.ma = s.role order by s.auth_user_id is null, s.ho_ten;
end $$;

revoke execute on function app.link_login(uuid, text, text), app.trg_auth_user_created(), app.install_auth_hook(),
  public.set_staff_role(uuid, text), public.list_accounts() from public;
grant execute on function public.set_staff_role(uuid, text), public.list_accounts() to app_user;
grant select (email) on staff to app_user;
