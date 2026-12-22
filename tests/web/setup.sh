# Dựng máy chủ thử giống Supabase: PostgreSQL + PostgREST + đăng nhập giả. Xem README trong thư mục này.
export PGHOST=/tmp/pg PGPORT=5433 PGUSER=postgres
psql -q -d postgres -c "select pg_terminate_backend(pid) from pg_stat_activity where datname='tpt_web'" >/dev/null
psql -q -d postgres -c "drop database if exists tpt_web" -c "create database tpt_web"
psql -q -d tpt_web <<'X'
grant usage on schema public to anon, authenticated;
alter default privileges in schema public grant all on tables to anon, authenticated;
alter default privileges in schema public grant all on functions to anon, authenticated;
alter default privileges in schema public grant all on sequences to anon, authenticated;
create schema auth;
create table auth.users (id uuid primary key, email text, raw_user_meta_data jsonb);
X
for f in "$(dirname "$0")"/../../db/migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d tpt_web -f $f >/dev/null 2>/tmp/e || { cat /tmp/e; echo FAIL $f; }; done
psql -q -d tpt_web -v ON_ERROR_STOP=1 >/dev/null <<'X'
update shop_settings set che_do_kt='HKD', vat_mac_dinh=0, ten_tiem='Tiệm phụ tùng Thanh Tây';
insert into auth.users values ('a0000000-0000-0000-0000-000000000001','admin@tiem.vn','{"full_name":"Hân"}'),
 ('a0000000-0000-0000-0000-000000000002','lan@tiem.vn','{"full_name":"Chị Lan"}'),
 ('a0000000-0000-0000-0000-000000000003','minh@tiem.vn','{"full_name":"Thợ Minh"}');
update staff set role='thungan' where email='lan@tiem.vn';
update staff set role='tho', cong_viec='tho' where email='minh@tiem.vn';
insert into parts (id, ma, ten, dvt, nhom, gia_ban, gia_si) values
 ('20000000-0000-0000-0000-000000000001','NHOT-1L','Nhớt Castrol 1 lít','chai','Dầu nhớt',120000,110000),
 ('20000000-0000-0000-0000-000000000002','MP-TR','Má phanh trước','bộ','Phanh',160000,150000),
 ('20000000-0000-0000-0000-000000000004','MIENG-VA','Miếng vá săm','miếng','Vật tư',10000,9000);
select app.opening_stock('20000000-0000-0000-0000-000000000001', 20, 1600000, current_date - 10);
select app.opening_stock('20000000-0000-0000-0000-000000000002', 10, 1000000, current_date - 10);
select app.opening_stock('20000000-0000-0000-0000-000000000004', 50, 150000, current_date - 10);
select app.opening_cash('111', 5000000, current_date - 10);
insert into services (id, ma, ten, gia, nhom) values
 ('30000000-0000-0000-0000-000000000001','C-NHOT','Thay nhớt',30000,'Bảo dưỡng'),
 ('30000000-0000-0000-0000-000000000002','C-PHANH','Thay má phanh',50000,'Phanh'),
 ('30000000-0000-0000-0000-000000000003','C-VA','Vá săm',20000,'Sửa nhỏ');
insert into service_parts values ('30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',1),
 ('30000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000004',1);
X
kill -USR1 $(pgrep -f "postgrest pgrst.conf") 2>/dev/null; sleep 1
