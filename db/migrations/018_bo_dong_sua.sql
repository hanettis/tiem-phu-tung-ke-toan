-- 018 · Tiệm nhỏ: phụ tùng nằm trong công việc, đang sửa vẫn bỏ được dòng.
-- thuoc_dong: phụ tùng thuộc dòng công việc nào (hiện thụt vào dưới công việc đó). Bỏ công việc thì bỏ luôn phụ tùng của nó.
alter table repair_order_lines add column thuoc_dong uuid references repair_order_lines(id) on delete cascade;
create index on repair_order_lines (thuoc_dong);

-- Lập phiếu: dòng có "cha" (vị trí dòng công việc trong p.lines) là phụ tùng của công việc đó; dịch vụ tự kèm phụ tùng của nó
create or replace function public.create_repair_order(p jsonb) returns uuid
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare oid uuid; cid uuid; vid uuid; x jsonb; s services; k record; i integer := 0; nhanh boolean := coalesce((p->>'nhanh')::boolean, false);
        ids uuid[] := '{}'; lid uuid;
begin
  perform app.require_perm('xem:xuong');
  if coalesce((p->>'giam_gia')::bigint, 0) > 0 then perform app.require_perm('giam'); end if;
  if not nhanh and coalesce(trim(p->>'bien_so'), '') = '' then raise exception 'Cần nhập biển số xe'; end if;
  perform app.fn_on();
  if coalesce(p->>'sdt', '') <> '' then
    insert into customers (ten, sdt) values (coalesce(nullif(p->>'khach',''), 'Khách lẻ'), p->>'sdt')
    on conflict (sdt) do update set ten = coalesce(nullif(excluded.ten,'Khách lẻ'), customers.ten) returning id into cid;
  end if;
  if coalesce(trim(p->>'bien_so'), '') <> '' then
    insert into vehicles (bien_so, customer_id, hang_xe, km_gan_nhat) values (upper(trim(p->>'bien_so')), cid, p->>'xe', (p->>'km')::integer)
    on conflict (bien_so) do update set customer_id = coalesce(excluded.customer_id, vehicles.customer_id),
      hang_xe = coalesce(excluded.hang_xe, vehicles.hang_xe), km_gan_nhat = coalesce(excluded.km_gan_nhat, vehicles.km_gan_nhat)
    returning id into vid;
  end if;
  insert into repair_orders (so, bien_so, khach, sdt, km, mo_ta, nhanh, bao_hanh_cua, tho_id, nguoi_nhan, giam_gia, ly_do_giam, vat,
                             customer_id, vehicle_id, hen_xong, created_by)
  values (app.next_no(case when nhanh then 'SN' else 'SC' end), upper(nullif(trim(p->>'bien_so'), '')), p->>'khach', p->>'sdt',
          (p->>'km')::integer, p->>'mo_ta', nhanh, (p->>'bao_hanh_cua')::uuid, (p->>'tho_id')::uuid, app.me(),
          coalesce((p->>'giam_gia')::bigint, 0), p->>'ly_do_giam', (p->>'vat')::numeric, cid, vid, (p->>'hen_xong')::timestamptz, app.me())
  returning id into oid;
  for x in select value from jsonb_array_elements(coalesce(p->'lines', '[]'::jsonb)) loop
    i := i + 1;
    if x ? 'service_id' then
      select * into s from services where id = (x->>'service_id')::uuid;
      insert into repair_order_lines (order_id, stt, loai, service_id, ten, sl, gia, bat_buoc)
      values (oid, i, 'cong', s.id, s.ten, coalesce((x->>'sl')::numeric, 1), coalesce((x->>'gia')::bigint, s.gia), coalesce((x->>'bat_buoc')::boolean, true))
      returning id into lid;
      for k in select sp.sl, pa.* from service_parts sp join parts pa on pa.id = sp.part_id where sp.service_id = s.id loop
        i := i + 1;
        insert into repair_order_lines (order_id, stt, loai, part_id, ten, sl, gia, bat_buoc, thuoc_dong)
        values (oid, i, 'pt', k.id, k.ten, k.sl * coalesce((x->>'sl')::numeric, 1), k.gia_ban, coalesce((x->>'bat_buoc')::boolean, true), lid);
      end loop;
    else
      insert into repair_order_lines (order_id, stt, loai, part_id, ten, sl, gia, bat_buoc, thuoc_dong)
      values (oid, i, x->>'loai', (x->>'part_id')::uuid,
              coalesce(x->>'ten', (select ten from parts where id = (x->>'part_id')::uuid)),
              coalesce((x->>'sl')::numeric, 1),
              coalesce((x->>'gia')::bigint, (select gia_ban from parts where id = (x->>'part_id')::uuid), 0),
              coalesce((x->>'bat_buoc')::boolean, true),
              case when x ? 'cha' then ids[(x->>'cha')::integer + 1] end)
      returning id into lid;
    end if;
    ids := ids || lid;   -- vị trí trong p.lines -> id dòng, để dòng con ("cha": vị trí dòng công việc) tìm được dòng cha
  end loop;
  perform app.event(oid, 'tiep_nhan', case when nhanh then 'Lập phiếu sửa nhanh' else 'Tiếp nhận xe' end);
  perform app.fn_off();
  return oid;
end $$;

revoke execute on function public.create_repair_order(jsonb) from public;
grant execute on function public.create_repair_order(jsonb) to app_user;

-- Đang sửa vẫn bỏ được một dòng của phiếu (khách đổi ý, không dùng phụ tùng).
-- Phụ tùng đã xuất thì nhập lại kho và đảo giá vốn; dòng bị bỏ không tính tiền, không lên hóa đơn.
create or replace function public.remove_repair_line(p_line uuid, p_ly_do text default null) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare l repair_order_lines; o repair_orders; goc repair_order_lines;
begin
  perform app.require_perm('xem:xuong');
  select * into goc from repair_order_lines where id = p_line;
  if goc.id is null then raise exception 'Không tìm thấy dòng'; end if;
  select * into o from repair_orders where id = goc.order_id for update;
  if o.trang_thai not in ('da_duyet', 'dang_sua') then raise exception 'Chỉ bỏ dòng khi phiếu đang chờ sửa hoặc đang sửa'; end if;
  if goc.dong_y = false then raise exception 'Dòng này đã bỏ rồi'; end if;
  perform app.fn_on();
  -- bỏ dòng này và các phụ tùng thuộc công việc này
  for l in select * from repair_order_lines where (id = p_line or thuoc_dong = p_line) and dong_y is distinct from false loop
  if l.da_xuat then
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id)
    values (current_date, l.part_id, l.sl, l.gia_von, o.so, 'huy_sua_chua', o.id);
    if l.gia_von > 0 then
      perform app.journal(current_date, o.so, 'Bỏ dòng, nhập lại kho · ' || l.ten, 'xuat_kho', o.id,
        jsonb_build_array(jsonb_build_object('no', '156', 'co', case when o.bao_hanh_cua is not null then '6421' else '632' end, 'tien', l.gia_von)));
    end if;
  end if;
  update repair_order_lines set dong_y = false, da_xuat = false, gia_von = 0 where id = l.id;
  end loop;
  perform app.event(o.id, 'bo_dong', 'Bỏ dòng: ' || goc.ten || coalesce(' · ' || nullif(trim(p_ly_do), ''), ''));
  perform app.fn_off();
end $$;
revoke execute on function public.remove_repair_line(uuid, text) from public;
grant execute on function public.remove_repair_line(uuid, text) to app_user;
