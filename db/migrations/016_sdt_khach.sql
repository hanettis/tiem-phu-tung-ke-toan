-- 016 · Số điện thoại khách chỉ giữ chữ số, để "0912 345 678" và "0912345678" là cùng một khách
-- và phiếu sửa, sửa nhanh, bán quầy đều tìm được khách cũ.
create or replace function app.trg_chuan_sdt() returns trigger
language plpgsql set search_path = public, app, pg_temp as $$
begin
  new.sdt := nullif(regexp_replace(coalesce(new.sdt, ''), '\D', '', 'g'), '');
  return new;
end $$;
create trigger customers_sdt before insert or update of sdt on customers for each row execute function app.trg_chuan_sdt();
create trigger orders_sdt before insert or update of sdt on repair_orders for each row execute function app.trg_chuan_sdt();

-- Số cũ: chuẩn hóa những số không bị trùng sau khi bỏ khoảng trắng
update customers c set sdt = regexp_replace(c.sdt, '\D', '', 'g')
where c.sdt ~ '\D' and not exists (select 1 from customers d where d.id <> c.id and d.sdt = regexp_replace(c.sdt, '\D', '', 'g'));
do $$ begin
  perform app.fn_on();   -- qua được chốt chặn sửa phiếu (chạy với quyền chủ bảng)
  update repair_orders set sdt = regexp_replace(sdt, '\D', '', 'g') where sdt ~ '\D';
  perform app.fn_off();
end $$;
revoke execute on function app.trg_chuan_sdt() from public;
