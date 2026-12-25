-- 018 · Tiệm nhỏ: đang sửa vẫn bỏ được một dòng của phiếu (khách đổi ý, không dùng phụ tùng).
-- Phụ tùng đã xuất thì nhập lại kho và đảo giá vốn; dòng bị bỏ không tính tiền, không lên hóa đơn.
create or replace function public.remove_repair_line(p_line uuid, p_ly_do text default null) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare l repair_order_lines; o repair_orders;
begin
  perform app.require_perm('xem:xuong');
  select * into l from repair_order_lines where id = p_line;
  if l.id is null then raise exception 'Không tìm thấy dòng'; end if;
  select * into o from repair_orders where id = l.order_id for update;
  if o.trang_thai not in ('da_duyet', 'dang_sua') then raise exception 'Chỉ bỏ dòng khi phiếu đang chờ sửa hoặc đang sửa'; end if;
  if l.dong_y = false then raise exception 'Dòng này đã bỏ rồi'; end if;
  perform app.fn_on();
  if l.da_xuat then
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id)
    values (current_date, l.part_id, l.sl, l.gia_von, o.so, 'huy_sua_chua', o.id);
    if l.gia_von > 0 then
      perform app.journal(current_date, o.so, 'Bỏ dòng, nhập lại kho · ' || l.ten, 'xuat_kho', o.id,
        jsonb_build_array(jsonb_build_object('no', '156', 'co', case when o.bao_hanh_cua is not null then '6421' else '632' end, 'tien', l.gia_von)));
    end if;
  end if;
  update repair_order_lines set dong_y = false, da_xuat = false, gia_von = 0 where id = p_line;
  perform app.event(o.id, 'bo_dong', 'Bỏ dòng: ' || l.ten || coalesce(' · ' || nullif(trim(p_ly_do), ''), ''));
  perform app.fn_off();
end $$;
revoke execute on function public.remove_repair_line(uuid, text) from public;
grant execute on function public.remove_repair_line(uuid, text) to app_user;
