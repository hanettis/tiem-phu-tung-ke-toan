-- Khung kiểm tra: ok(), loi() để kiểm tra một câu lệnh phải báo lỗi.
create schema if not exists t;
grant usage on schema t to app_user;
create table if not exists t.ketqua (id serial, ten text, dat boolean, ghi_chu text);
grant insert, select on t.ketqua to app_user; grant usage on sequence t.ketqua_id_seq to app_user;
create or replace function t.ok(dk boolean, ten text, ghi_chu text default null) returns void language plpgsql as $$
begin
  insert into t.ketqua (ten, dat, ghi_chu) values (ten, coalesce(dk,false), ghi_chu);
  if not coalesce(dk,false) then raise warning 'SAI: % %', ten, coalesce(ghi_chu,''); end if;
end $$;
create or replace function t.loi(cau_lenh text, phai_chua text, ten text) returns void language plpgsql as $$
begin
  execute cau_lenh;
  perform t.ok(false, ten, 'không báo lỗi');
exception when others then
  perform t.ok(sqlerrm ilike '%' || phai_chua || '%', ten, sqlerrm);
end $$;
create or replace function t.la(u text) returns void language sql as $$ select set_config('app.user_id', u, false) $$;
grant execute on all functions in schema t to app_user;
