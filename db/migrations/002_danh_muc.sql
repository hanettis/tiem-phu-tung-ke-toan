-- 002 · Danh mục: nhân viên, khách hàng, xe, nhà cung cấp, phụ tùng, dịch vụ sửa chữa.
-- Tiền là số nguyên đồng (bigint). Số lượng cho phép số lẻ (lít nhớt).

create table staff (
  id           uuid primary key default gen_random_uuid(),
  ma           text unique,
  ho_ten       text not null,
  cong_viec    text not null default 'tho' check (cong_viec in ('chu','ql','ketoan','tiepnhan','ban','tho','kho')),
  role         text not null references roles(ma),
  sdt          text,
  ngay_vao     date,
  luong_cb     bigint not null default 0 check (luong_cb >= 0),
  phu_cap      bigint not null default 0 check (phu_cap >= 0),
  hoa_hong     numeric(5,2) not null default 0,       -- % tiền công cho thợ
  dong_bh      boolean not null default false,
  nghi_viec    date,
  auth_user_id uuid unique,                           -- tài khoản đăng nhập (Supabase auth.users.id)
  created_at   timestamptz not null default now()
);

-- Ai đang gọi: lấy từ JWT của Supabase/PostgREST, hoặc từ biến app.user_id khi chạy PostgreSQL thường.
create or replace function app.uid() returns uuid language sql stable as $$
  select nullif(coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub',
    nullif(current_setting('app.user_id', true), '')
  ), '')::uuid
$$;
create or replace function app.me() returns uuid language sql stable security definer set search_path = public, app as $$
  select id from staff where auth_user_id = app.uid() and nghi_viec is null
$$;
create or replace function app.my_role() returns text language sql stable security definer set search_path = public, app as $$
  select role from staff where auth_user_id = app.uid() and nghi_viec is null
$$;
create or replace function app.has_perm(q text) returns boolean language sql stable security definer set search_path = public, app as $$
  select coalesce((
    select r.toan_quyen or exists (select 1 from role_permissions rp where rp.role = s.role and rp.quyen = q)
    from staff s join roles r on r.ma = s.role
    where s.auth_user_id = app.uid() and s.nghi_viec is null), false)
$$;
create or replace function app.require_perm(q text) returns void language plpgsql stable security definer set search_path = public, app as $$
begin
  if app.me() is null then raise exception 'Chưa đăng nhập hoặc tài khoản đã nghỉ việc' using errcode = '42501'; end if;
  if not app.has_perm(q) then
    raise exception 'Bạn chưa có quyền: %', coalesce((select lower(ten) from permissions where ma = q), q) using errcode = '42501';
  end if;
end $$;

create table customers (
  id         uuid primary key default gen_random_uuid(),
  ten        text not null,
  sdt        text unique,
  loai       text not null default 'le' check (loai in ('le','gara')),  -- gara được giá sỉ
  mst        text,
  dia_chi    text,
  ghi_chu    text,
  created_at timestamptz not null default now()
);

create table vehicles (
  id           uuid primary key default gen_random_uuid(),
  bien_so      text not null unique,
  customer_id  uuid references customers(id),
  hang_xe      text,
  km_gan_nhat  integer,
  created_at   timestamptz not null default now()
);

create table suppliers (
  id      uuid primary key default gen_random_uuid(),
  ten     text not null,
  sdt     text,
  mst     text,
  dia_chi text
);

create table parts (
  id          uuid primary key default gen_random_uuid(),
  ma          text not null unique,
  ten         text not null,
  dvt         text not null default 'cái',
  nhom        text,
  dong_xe     text,
  ma_vach     text unique,
  gia_ban     bigint not null default 0 check (gia_ban >= 0),
  gia_si      bigint check (gia_si >= 0),
  ton         numeric(12,3) not null default 0,
  gia_tri_ton bigint not null default 0,   -- giá trị tồn kho; giá vốn bình quân = gia_tri_ton / ton
  toi_thieu   numeric(12,3) not null default 0,
  ngung_ban   boolean not null default false
);
-- Giá vốn bình quân hiện tại
create or replace function app.gia_von(p parts) returns numeric language sql immutable as $$
  select case when p.ton > 0 then p.gia_tri_ton / p.ton else 0 end
$$;

create table services (
  id             uuid primary key default gen_random_uuid(),
  ma             text not null unique,
  ten            text not null,
  gia            bigint not null default 0 check (gia >= 0),
  nhom           text,
  phut           integer,
  bao_hanh_thang integer not null default 0,
  ngung          boolean not null default false
);
create table service_parts (   -- vật tư đi kèm dịch vụ, ví dụ vá săm kèm miếng vá
  service_id uuid references services(id) on delete cascade,
  part_id    uuid references parts(id),
  sl         numeric(12,3) not null check (sl > 0),
  primary key (service_id, part_id)
);
