-- Kiểm tra tài khoản đăng nhập và vai trò Admin. Giả lập bảng auth.users của Supabase.
\set ON_ERROR_STOP 1
reset role;
create schema if not exists auth;
create table if not exists auth.users (id uuid primary key, email text, raw_user_meta_data jsonb);
select app.install_auth_hook();
-- Cơ sở dữ liệu kiểm tra đã có chủ tiệm nên tạm để nhân viên mới là người đầu tiên bằng cách bỏ liên kết của các người toàn quyền
update staff set auth_user_id = null where role in (select ma from roles where toan_quyen);

insert into auth.users values ('a0000000-0000-0000-0000-000000000001', 'han@tiem.vn', '{"full_name":"Hân"}');
select t.ok((select role = 'admin' and ho_ten = 'Hân' from staff where auth_user_id = 'a0000000-0000-0000-0000-000000000001'),
  'Người dùng đầu tiên tạo trên Supabase tự thành Admin');
insert into auth.users values ('a0000000-0000-0000-0000-000000000002', 'tho.moi@tiem.vn', null);
select t.ok((select role = 'cho_cap_quyen' and ho_ten = 'tho.moi' from staff where auth_user_id = 'a0000000-0000-0000-0000-000000000002'),
  'Người dùng sau vào vai trò Chờ cấp quyền');
update staff set email = 'lan@tiem.vn', auth_user_id = null where ho_ten = 'Chị Lan';
insert into auth.users values ('a0000000-0000-0000-0000-000000000003', 'LAN@tiem.vn', null);
select t.ok((select auth_user_id = 'a0000000-0000-0000-0000-000000000003' and role = 'thungan' from staff where ho_ten = 'Chị Lan'),
  'Email trùng nhân viên đã có thì nối vào nhân viên đó, giữ vai trò cũ');

set role app_user;
select t.la('a0000000-0000-0000-0000-000000000002');
select t.ok((select count(*) from customers) = 0 and (select count(*) from journal_lines) = 0, 'Chờ cấp quyền: không xem được khách hàng, sổ sách');
select t.loi($$select public.post_sale('{"lines":[{"part_id":"20000000-0000-0000-0000-000000000004","sl":1}]}')$$, 'chưa có quyền', 'Chờ cấp quyền: không bán hàng được');
select t.loi($$select * from public.list_accounts()$$, 'Chỉ Admin', 'Chờ cấp quyền: không xem danh sách tài khoản');

select t.la('a0000000-0000-0000-0000-000000000001');
select t.ok((select (public.my_profile()->>'toan_quyen')::boolean), 'Admin có toàn quyền');
select t.ok((select count(*) from journal_lines) > 0 and (select count(*) from public.hkd_doanh_thu(current_date - 60, current_date)) > 0,
  'Admin xem được sổ cái và sổ S2');
select t.ok((select count(*) from public.list_accounts() where co_tai_khoan) >= 3, 'Admin xem được danh sách tài khoản');
select public.set_staff_role((select id from staff where email = 'tho.moi@tiem.vn'), 'tho');
select t.ok((select role = 'tho' from staff where email = 'tho.moi@tiem.vn'), 'Admin cấp vai trò Thợ cho người mới');
select t.loi(format($$select public.set_staff_role(%L, 'thungan')$$, (select id from staff where email = 'han@tiem.vn')),
  'ít nhất một người toàn quyền', 'Không tự hạ quyền khi là Admin cuối cùng');
select t.la('a0000000-0000-0000-0000-000000000003');
select t.loi(format($$select public.set_staff_role(%L, 'admin')$$, (select id from staff where email = 'lan@tiem.vn')),
  'Chỉ Admin', 'Thu ngân không tự nâng mình lên Admin được');
reset role;
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select public.set_shop_info('{"ten_tiem":"Tiệm Thanh Tây","mst":"0312345678","dia_chi":"12 Lê Lợi"}');
select t.ok((select ten_tiem = 'Tiệm Thanh Tây' and mst = '0312345678' from shop_settings), 'Admin sửa được tên tiệm, mã số thuế in trên hóa đơn');
select t.la('a0000000-0000-0000-0000-000000000003');
select t.loi($$select public.set_shop_info('{"ten_tiem":"X"}')$$, 'chưa có quyền', 'Thu ngân không sửa thông tin tiệm');
reset role;
