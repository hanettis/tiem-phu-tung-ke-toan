-- 001 · Nền tảng: cài đặt tiệm, hệ thống tài khoản (Thông tư 133), vai trò và quyền.
-- Chạy được trên PostgreSQL 14+ thường và trên Supabase.

create extension if not exists pgcrypto;
create schema if not exists app;          -- hàm nội bộ, không mở ra API

-- Vai trò đăng nhập của ứng dụng. Trên Supabase, người đã đăng nhập (authenticated) được gán vai trò này.
do $$ begin create role app_user nologin; exception when duplicate_object then null; end $$;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'authenticated') then execute 'grant app_user to authenticated'; end if;
end $$;

create table shop_settings (
  id            boolean primary key default true check (id),
  ten_tiem      text not null default 'Tiệm phụ tùng',
  mst           text,
  dia_chi       text,
  vat_mac_dinh  numeric(5,2) not null default 10 check (vat_mac_dinh between 0 and 100),
  ky_hieu_hd    text not null default '1C26TPT',
  cho_no        boolean not null default false,   -- tiệm không bán chịu nếu false
  cho_am_kho    boolean not null default false,   -- không cho xuất quá tồn nếu false
  che_do_kt     text not null default 'TT133' check (che_do_kt in ('TT133','HKD'))
);
insert into shop_settings default values;

-- Hệ thống tài khoản dùng trong phần mềm (rút gọn theo Thông tư 133)
create table accounts (
  so_tk  text primary key,
  ten    text not null,
  tinh_chat text not null check (tinh_chat in ('no','co','luong_tinh'))  -- số dư thường bên nợ / có
);
insert into accounts (so_tk, ten, tinh_chat) values
 ('111','Tiền mặt','no'),('112','Tiền gửi ngân hàng','no'),('131','Phải thu của khách hàng','luong_tinh'),
 ('1331','Thuế GTGT được khấu trừ','no'),('1381','Tài sản thiếu chờ xử lý','no'),('141','Tạm ứng','no'),
 ('156','Hàng hóa','no'),('211','Tài sản cố định','no'),
 ('331','Phải trả người bán','luong_tinh'),('33311','Thuế GTGT đầu ra','co'),('3335','Thuế thu nhập cá nhân','co'),
 ('334','Phải trả người lao động','co'),('3381','Tài sản thừa chờ giải quyết','co'),('3383','Bảo hiểm xã hội','co'),
 ('411','Vốn góp của chủ sở hữu','co'),('421','Lợi nhuận sau thuế chưa phân phối','luong_tinh'),
 ('5111','Doanh thu bán hàng hóa','co'),('5113','Doanh thu cung cấp dịch vụ','co'),
 ('632','Giá vốn hàng bán','no'),('6421','Chi phí bán hàng','no'),('6422','Chi phí quản lý doanh nghiệp','no'),
 ('711','Thu nhập khác','co'),('811','Chi phí khác','no'),('911','Xác định kết quả kinh doanh','luong_tinh');

-- Vai trò trong tiệm và quyền
create table roles (ma text primary key, ten text not null, toan_quyen boolean not null default false);
insert into roles values
 ('chu','Chủ tiệm',true),('quanly','Quản lý',false),('ketoan','Kế toán',false),('tiepnhan','Cố vấn dịch vụ',false),
 ('thungan','Thu ngân, bán hàng',false),('tho','Thợ sửa xe',false),('kho','Thủ kho',false);

create table permissions (ma text primary key, ten text not null, nhom text not null check (nhom in ('xem','lam')));
insert into permissions values
 ('xem:xuong','Xưởng sửa chữa','xem'),('xem:ban','Bán tại quầy','xem'),('xem:hoadon','Hóa đơn','xem'),
 ('xem:khach','Khách hàng, xe','xem'),('xem:tracuu','Tra cứu, bảo hành','xem'),('xem:danhmuc','Hàng hóa, dịch vụ','xem'),
 ('xem:kho','Kho, nhập mua','xem'),('xem:congno','Công nợ, thu chi','xem'),('xem:soketoan','Sổ kế toán','xem'),
 ('xem:bctc','Báo cáo tài chính','xem'),('xem:baocao','Báo cáo quản trị','xem'),('xem:luong','Nhân sự, lương','xem'),
 ('thutien','Thu tiền, ra hóa đơn, chốt ca','lam'),('giam','Giảm giá','lam'),('huy','Hủy phiếu, nhận trả hàng','lam'),
 ('gia','Sửa danh mục hàng, dịch vụ, giá bán','lam'),('nhapkho','Nhập hàng, kiểm kê, trả hàng nhà cung cấp','lam'),
 ('thuchi','Lập phiếu thu, phiếu chi','lam'),('luongq','Nhân viên, chấm công, chốt và trả lương','lam'),
 ('khoaso','Khóa sổ, mở khóa sổ','lam'),('caidat','Cài đặt, sao lưu dữ liệu','lam');

create table role_permissions (
  role  text references roles(ma) on delete cascade,
  quyen text references permissions(ma) on delete cascade,
  primary key (role, quyen)
);
-- Quyền mặc định, giống bản demo 1.4.0. Chủ tiệm có toàn quyền nên không cần dòng nào.
insert into role_permissions (role, quyen)
select r, q from (values
 ('quanly', array['xem:xuong','xem:ban','xem:hoadon','xem:khach','xem:tracuu','xem:danhmuc','xem:kho','xem:congno','xem:baocao','xem:luong','thutien','giam','huy','gia','nhapkho','thuchi']),
 ('ketoan', array['xem:hoadon','xem:khach','xem:tracuu','xem:danhmuc','xem:kho','xem:congno','xem:soketoan','xem:bctc','xem:baocao','xem:luong','thuchi','luongq','khoaso']),
 ('tiepnhan',array['xem:xuong','xem:hoadon','xem:khach','xem:tracuu','giam','huy']),
 ('thungan',array['xem:xuong','xem:ban','xem:hoadon','xem:khach','xem:tracuu','thutien']),
 ('tho',    array['xem:xuong','xem:tracuu']),
 ('kho',    array['xem:danhmuc','xem:kho','xem:tracuu','nhapkho'])
) as v(r, qs), unnest(qs) as q;
