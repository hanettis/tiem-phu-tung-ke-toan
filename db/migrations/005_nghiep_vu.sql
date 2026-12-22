-- 005 · Hàm nghiệp vụ. Mọi việc làm thay đổi tiền, kho, sổ sách đều đi qua các hàm này:
-- kiểm tra quyền, ghi chứng từ, thẻ kho, bút toán và hóa đơn trong cùng một giao dịch.

---------------------------------------------------------------- tiện ích
create or replace function app.fn_on()  returns void language sql as $$ select set_config('app.fn','on',true) $$;
create or replace function app.fn_off() returns void language sql as $$ select set_config('app.fn','off',true) $$;
-- Đang chạy bên trong hàm nghiệp vụ (security definer) thì current_user là chủ sở hữu bảng.
-- Người dùng tự đặt biến app.fn cũng không qua được vì vẫn chạy dưới vai trò của mình.
create or replace function app.in_fn() returns boolean language sql stable as $$
  select coalesce(current_setting('app.fn',true),'') = 'on'
     and current_user = (select tableowner from pg_tables where schemaname = 'public' and tablename = 'repair_orders')
$$;

create or replace function app.next_no(prefix text, d date default current_date) returns text language plpgsql as $$
declare n integer;
begin
  insert into doc_counters as c (tien_to, ngay, so_cuoi) values (prefix, d, 1)
  on conflict (tien_to, ngay) do update set so_cuoi = c.so_cuoi + 1 returning c.so_cuoi into n;
  return prefix || to_char(d, 'YYMMDD') || '-' || lpad(n::text, case when prefix = 'BH' then 3 else 2 end, '0');
end $$;

create or replace function app.next_invoice_no(kh text) returns integer language plpgsql as $$
declare n integer;
begin
  insert into invoice_series as s (ky_hieu, so_cuoi) values (kh, 1)
  on conflict (ky_hieu) do update set so_cuoi = s.so_cuoi + 1 returning s.so_cuoi into n;
  return n;
end $$;

create or replace function app.tk_tien(hinh_thuc text) returns text language sql immutable as $$
  select case when hinh_thuc = 'chuyen_khoan' then '112' else '111' end
$$;

-- Ghi một bút toán. p_lines: [{"no":"632","co":"156","tien":100000,"dg":"..."}]; dòng 0 đồng bị bỏ qua.
create or replace function app.journal(p_ngay date, p_so_ct text, p_dien_giai text, p_nguon text, p_ref uuid, p_lines jsonb)
returns uuid language plpgsql as $$
declare eid uuid; x jsonb; n integer := 0;
begin
  if p_lines is null or jsonb_array_length(p_lines) = 0 then return null; end if;
  insert into journal_entries (ngay, so_ct, dien_giai, nguon, ref_id, created_by)
  values (p_ngay, p_so_ct, p_dien_giai, p_nguon, p_ref, app.me()) returning id into eid;
  for x in select value from jsonb_array_elements(p_lines) loop
    if (x->>'tien')::bigint > 0 then
      insert into journal_lines (entry_id, tk_no, tk_co, so_tien, dien_giai)
      values (eid, x->>'no', x->>'co', (x->>'tien')::bigint, coalesce(x->>'dg', p_dien_giai));
      n := n + 1;
    end if;
  end loop;
  if n = 0 then delete from journal_entries where id = eid; return null; end if;
  return eid;
end $$;

-- Chia số tiền thanh toán vào các khoản theo tỷ lệ, giống bản demo.
-- payers: [["111",300000],["131",50000]]  targets: [["5111",200000,"Doanh thu phụ tùng"], ...]
-- payer_is_debit = true: Nợ payer / Có target (bán hàng). false: Nợ target / Có payer (mua hàng).
create or replace function app.split(payers jsonb, targets jsonb, total numeric, suffix text, payer_is_debit boolean, prefix text default '')
returns jsonb language plpgsql immutable as $$
declare p record; t record; rest bigint; share bigint; n integer; out jsonb := '[]'::jsonb;
begin
  n := jsonb_array_length(targets);
  if total is null or total = 0 or n = 0 then return out; end if;
  for p in select value as v from jsonb_array_elements(payers) with ordinality order by ordinality loop
    rest := (p.v->>1)::bigint;
    for t in select value as v, ordinality as i from jsonb_array_elements(targets) with ordinality order by ordinality loop
      share := case when t.i = n then rest else round((p.v->>1)::numeric * (t.v->>1)::numeric / total)::bigint end;
      rest := rest - share;
      if share > 0 then
        out := out || jsonb_build_array(jsonb_build_object(
          'no',  case when payer_is_debit then p.v->>0 else t.v->>0 end,
          'co',  case when payer_is_debit then t.v->>0 else p.v->>0 end,
          'tien', share, 'dg', prefix || (t.v->>2) || suffix));
      end if;
    end loop;
  end loop;
  return out;
end $$;

-- Tính tiền: giống hàm tot() của bản demo
create or replace function app.calc(p_pt bigint, p_cong bigint, p_giam bigint, p_rate numeric,
  out pt bigint, out cong bigint, out gg bigint, out sub bigint, out rate numeric, out vat bigint, out tong bigint,
  out pt_net numeric, out cong_net numeric)
language plpgsql immutable as $$
declare gg_pt numeric;
begin
  pt := p_pt; cong := p_cong; rate := p_rate;
  gg := least(coalesce(p_giam,0), p_pt + p_cong);
  sub := p_pt + p_cong - gg;
  vat := round(sub * p_rate / 100)::bigint;
  tong := sub + vat;
  gg_pt := case when p_pt + p_cong > 0 then gg::numeric * p_pt / (p_pt + p_cong) else 0 end;
  pt_net := p_pt - gg_pt;
  cong_net := p_cong - (gg - gg_pt);
end $$;

-- Dòng có được tính tiền không: khách không từ chối, và dòng phát sinh thì khách đã đồng ý
create or replace function app.line_on(l repair_order_lines) returns boolean language sql immutable as $$
  select coalesce(l.dong_y, true) and not (l.phat_sinh and l.dong_y is not true)
$$;

create or replace function public.order_totals(p_order uuid)
returns table (pt bigint, cong bigint, gg bigint, sub bigint, rate numeric, vat bigint, tong bigint, von bigint, pt_net numeric, cong_net numeric)
language plpgsql stable as $$
declare o repair_orders; a_pt bigint; a_cong bigint; a_von bigint;
begin
  select * into o from repair_orders where id = p_order;
  if not found then return; end if;
  select coalesce(sum(case when l.loai = 'pt' then round(l.sl * l.gia) end), 0)::bigint,
         coalesce(sum(case when l.loai = 'cong' then round(l.sl * l.gia) end), 0)::bigint,
         coalesce(sum(case when l.loai = 'pt' then case when l.da_xuat then l.gia_von else round(l.sl * app.gia_von(p)) end end), 0)::bigint
    into a_pt, a_cong, a_von
    from repair_order_lines l left join parts p on p.id = l.part_id
   where l.order_id = p_order and app.line_on(l);
  return query select c.pt, c.cong, c.gg, c.sub, c.rate, c.vat, c.tong, a_von, c.pt_net, c.cong_net
    from app.calc(a_pt, a_cong, o.giam_gia, coalesce(o.vat, (select vat_mac_dinh from shop_settings))) c;
end $$;

-- Xuất một lượng hàng theo giá vốn bình quân, trả về giá trị xuất
create or replace function app.stock_out(p_part uuid, p_sl numeric, p_ngay date, p_so_ct text, p_nguon text, p_ref uuid)
returns bigint language plpgsql as $$
declare p parts; v bigint;
begin
  select * into p from parts where id = p_part for update;
  v := case when p.ton <= 0 then 0 when p_sl >= p.ton then round(p.gia_tri_ton * p_sl / p.ton) else round(p.gia_tri_ton * p_sl / p.ton) end;
  insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id) values (p_ngay, p_part, -p_sl, -v, p_so_ct, p_nguon, p_ref);
  return v;
end $$;

create or replace function app.event(p_order uuid, p_loai text, p_noi_dung text, p_chi_tiet jsonb default null) returns void language sql as $$
  insert into repair_order_events (order_id, loai, noi_dung, chi_tiet, staff_id) values (p_order, p_loai, p_noi_dung, p_chi_tiet, app.me())
$$;

-- Xuất kho các dòng phụ tùng khách đã đồng ý mà chưa xuất, ghi Nợ 632 (bảo hành: 6421) / Có 156
create or replace function app.issue_stock(p_order uuid) returns bigint language plpgsql as $$
declare o repair_orders; l record; v bigint; total bigint := 0;
begin
  select * into o from repair_orders where id = p_order;
  for l in select * from repair_order_lines x
            where x.order_id = p_order and x.loai = 'pt' and not x.da_xuat and app.line_on(x) order by stt, id loop
    v := app.stock_out(l.part_id, l.sl, current_date, o.so, 'sua_chua', o.id);
    update repair_order_lines set da_xuat = true, gia_von = v where id = l.id;
    total := total + v;
  end loop;
  if total > 0 then
    perform app.journal(current_date, o.so,
      case when o.bao_hanh_cua is not null then 'Xuất phụ tùng bảo hành' else 'Xuất phụ tùng sửa xe ' || coalesce(o.bien_so, 'vãng lai') end,
      'xuat_kho', o.id,
      jsonb_build_array(jsonb_build_object('no', case when o.bao_hanh_cua is not null then '6421' else '632' end, 'co', '156', 'tien', total)));
    update repair_orders set xuat_kho_luc = coalesce(xuat_kho_luc, now()) where id = o.id;
  end if;
  return total;
end $$;

-- Đảo các bút toán của một chứng từ (hủy phiếu, khách trả hàng)
create or replace function app.reverse(p_ref uuid, p_nguon text[], p_so_ct text, p_prefix text, p_nguon_moi text) returns void language plpgsql as $$
declare lines jsonb;
begin
  select jsonb_agg(jsonb_build_object('no', jl.tk_co, 'co', jl.tk_no, 'tien', jl.so_tien, 'dg', p_prefix || coalesce(jl.dien_giai, '')) order by jl.id)
    into lines
    from journal_lines jl join journal_entries e on e.id = jl.entry_id
   where e.ref_id = p_ref and e.nguon = any(p_nguon);
  perform app.journal(current_date, p_so_ct, p_prefix, p_nguon_moi, p_ref, lines);
end $$;

---------------------------------------------------------------- phiếu sửa chữa
create or replace function public.create_repair_order(p jsonb) returns uuid
language plpgsql security definer set search_path = public, app as $$
declare oid uuid; cid uuid; vid uuid; x jsonb; s services; k record; i integer := 0; nhanh boolean := coalesce((p->>'nhanh')::boolean, false);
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
      values (oid, i, 'cong', s.id, s.ten, coalesce((x->>'sl')::numeric, 1), coalesce((x->>'gia')::bigint, s.gia), coalesce((x->>'bat_buoc')::boolean, true));
      for k in select sp.sl, pa.* from service_parts sp join parts pa on pa.id = sp.part_id where sp.service_id = s.id loop
        i := i + 1;
        insert into repair_order_lines (order_id, stt, loai, part_id, ten, sl, gia, bat_buoc)
        values (oid, i, 'pt', k.id, k.ten, k.sl * coalesce((x->>'sl')::numeric, 1), k.gia_ban, coalesce((x->>'bat_buoc')::boolean, true));
      end loop;
    else
      insert into repair_order_lines (order_id, stt, loai, part_id, ten, sl, gia, bat_buoc)
      values (oid, i, x->>'loai', (x->>'part_id')::uuid,
              coalesce(x->>'ten', (select ten from parts where id = (x->>'part_id')::uuid)),
              coalesce((x->>'sl')::numeric, 1),
              coalesce((x->>'gia')::bigint, (select gia_ban from parts where id = (x->>'part_id')::uuid), 0),
              coalesce((x->>'bat_buoc')::boolean, true));
    end if;
  end loop;
  perform app.event(oid, 'tiep_nhan', case when nhanh then 'Lập phiếu sửa nhanh' else 'Tiếp nhận xe' end);
  perform app.fn_off();
  return oid;
end $$;

-- Khách xác nhận báo giá: đồng ý hoặc từ chối từng dòng
create or replace function public.confirm_quote(p_order uuid, p_kenh text, p_tu_choi uuid[] default '{}')
returns void language plpgsql security definer set search_path = public, app as $$
declare o repair_orders; dong text[]; tu text[];
begin
  perform app.require_perm('xem:xuong');
  select * into o from repair_orders where id = p_order for update;
  if o.trang_thai <> 'bao_gia' then raise exception 'Phiếu không ở bước báo giá'; end if;
  if not exists (select 1 from repair_order_lines where order_id = p_order) then raise exception 'Báo giá chưa có phụ tùng hoặc công việc nào'; end if;
  if not exists (select 1 from repair_order_lines where order_id = p_order and not (id = any(p_tu_choi))) then
    raise exception 'Khách chưa đồng ý việc nào. Nếu khách không sửa thì hủy phiếu';
  end if;
  perform app.fn_on();
  update repair_order_lines set dong_y = not (id = any(p_tu_choi)), lan_xac_nhan = 1 where order_id = p_order;
  select array_agg(ten order by stt) filter (where dong_y), array_agg(ten order by stt) filter (where not dong_y)
    into dong, tu from repair_order_lines where order_id = p_order;
  update repair_orders set trang_thai = 'da_duyet', updated_at = now() where id = p_order;
  perform app.event(p_order, 'xac_nhan', 'Khách xác nhận báo giá qua ' || coalesce(p_kenh, 'tại chỗ'),
                    jsonb_build_object('kenh', p_kenh, 'dong_y', dong, 'tu_choi', tu));
  perform app.fn_off();
end $$;

create or replace function public.start_repair(p_order uuid, p_tho uuid default null)
returns void language plpgsql security definer set search_path = public, app as $$
declare o repair_orders;
begin
  perform app.require_perm('xem:xuong');
  select * into o from repair_orders where id = p_order for update;
  if o.trang_thai <> 'da_duyet' then raise exception 'Phiếu chưa được khách xác nhận'; end if;
  perform app.fn_on();
  update repair_orders set trang_thai = 'dang_sua', tho_id = coalesce(p_tho, tho_id), updated_at = now() where id = p_order;
  perform app.issue_stock(p_order);
  perform app.event(p_order, 'bat_dau_sua', 'Bắt đầu sửa');
  perform app.fn_off();
end $$;

-- Khách trả lời phần phát sinh. Dòng đồng ý thì xuất kho ngay.
create or replace function public.confirm_extras(p_order uuid, p_kenh text, p_dong_y uuid[], p_tu_choi uuid[] default '{}')
returns void language plpgsql security definer set search_path = public, app as $$
declare o repair_orders; lan integer;
begin
  perform app.require_perm('xem:xuong');
  select * into o from repair_orders where id = p_order for update;
  if o.trang_thai not in ('da_duyet','dang_sua') then raise exception 'Phiếu không ở bước sửa chữa'; end if;
  select coalesce(max(lan_xac_nhan), 1) + 1 into lan from repair_order_lines where order_id = p_order;
  perform app.fn_on();
  update repair_order_lines set dong_y = true, lan_xac_nhan = lan
   where order_id = p_order and phat_sinh and dong_y is null and id = any(p_dong_y);
  update repair_order_lines set dong_y = false, lan_xac_nhan = lan
   where order_id = p_order and phat_sinh and dong_y is null and id = any(p_tu_choi);
  if o.trang_thai = 'dang_sua' then perform app.issue_stock(p_order); end if;
  perform app.event(p_order, 'xac_nhan_phat_sinh', 'Khách trả lời phát sinh qua ' || coalesce(p_kenh, 'tại chỗ'),
    jsonb_build_object('lan', lan, 'dong_y', (select array_agg(ten) from repair_order_lines where id = any(p_dong_y)),
                       'tu_choi', (select array_agg(ten) from repair_order_lines where id = any(p_tu_choi))));
  perform app.fn_off();
end $$;

create or replace function public.qc_result(p_order uuid, p_dat boolean, p_ghi_chu text default null, p_chay_thu boolean default true)
returns void language plpgsql security definer set search_path = public, app as $$
declare o repair_orders;
begin
  perform app.require_perm('xem:xuong');
  select * into o from repair_orders where id = p_order for update;
  if o.trang_thai <> 'dang_sua' then raise exception 'Phiếu không ở bước sửa chữa'; end if;
  if p_dat and exists (select 1 from repair_order_lines where order_id = p_order and phat_sinh and dong_y is null) then
    raise exception 'Còn phần phát sinh chờ khách trả lời';
  end if;
  perform app.fn_on();
  update repair_orders set qc = jsonb_build_object('dat', p_dat, 'chay_thu', p_chay_thu, 'ghi_chu', p_ghi_chu, 'luc', now(), 'nguoi', app.me()),
         trang_thai = case when p_dat then 'hoan_thanh' else trang_thai end, updated_at = now()
   where id = p_order;
  perform app.event(p_order, 'kiem_tra_chat_luong', case when p_dat then 'Kiểm tra chất lượng đạt' else 'Kiểm tra chất lượng không đạt, sửa lại' end,
                    jsonb_build_object('ghi_chu', p_ghi_chu));
  perform app.fn_off();
end $$;

-- Lập hóa đơn từ các dòng đã tính tiền
create or replace function app.make_invoice(p_order uuid, p_sale uuid, p_ngay date, p_mua jsonb, p_rate numeric,
  p_tien_hang bigint, p_gg bigint, p_vat bigint, p_tong bigint, p_ht text) returns uuid language plpgsql as $$
declare kh text := (select ky_hieu_hd from shop_settings); iid uuid;
begin
  insert into invoices (ky_hieu, so, ngay, repair_order_id, sale_id, nguoi_mua, mst_mua, dia_chi_mua, thue_suat,
                        tien_hang, giam_gia, tien_thue, tong_tien, hinh_thuc_tt, created_by)
  values (kh, app.next_invoice_no(kh), p_ngay, p_order, p_sale, coalesce(nullif(p_mua->>'ten',''), 'Khách lẻ'), p_mua->>'mst', p_mua->>'dia_chi',
          p_rate, p_tien_hang, p_gg, p_vat, p_tong, p_ht, app.me())
  returning id into iid;
  if p_order is not null then
    insert into invoice_lines (invoice_id, stt, ten, dvt, sl, don_gia, thanh_tien)
    select iid, row_number() over (order by l.stt, l.id), l.ten, case when l.loai = 'pt' then pa.dvt else 'lần' end, l.sl, l.gia, round(l.sl * l.gia)
      from repair_order_lines l left join parts pa on pa.id = l.part_id
     where l.order_id = p_order and app.line_on(l);
  else
    insert into invoice_lines (invoice_id, stt, ten, dvt, sl, don_gia, thanh_tien)
    select iid, row_number() over (order by l.ten, l.id), l.ten, pa.dvt, l.sl, l.gia, round(l.sl * l.gia)
      from sale_lines l join parts pa on pa.id = l.part_id where l.sale_id = p_sale;
  end if;
  return iid;
end $$;

-- Thu tiền, ra hóa đơn và giao xe: một bước
create or replace function public.deliver_repair_order(p_order uuid, p_hinh_thuc text, p_khach_tra bigint default null, p_nguoi_mua jsonb default null)
returns uuid language plpgsql security definer set search_path = public, app as $$
declare o repair_orders; t record; tra bigint; no_ bigint; payers jsonb := '[]'; targets jsonb; iid uuid; cho_no boolean := (select cho_no from shop_settings);
begin
  perform app.require_perm('thutien');
  select * into o from repair_orders where id = p_order for update;
  if o.trang_thai = 'da_giao' then raise exception 'Xe đã giao'; end if;
  if o.trang_thai = 'huy' then raise exception 'Phiếu đã hủy'; end if;
  if not o.nhanh and o.trang_thai <> 'hoan_thanh' then raise exception 'Xe chưa qua kiểm tra chất lượng'; end if;
  if exists (select 1 from repair_order_lines where order_id = p_order and phat_sinh and dong_y is null) then
    raise exception 'Còn phần phát sinh chờ khách trả lời';
  end if;
  if p_hinh_thuc not in ('tien_mat','chuyen_khoan','ghi_no') then raise exception 'Hình thức thanh toán không hợp lệ'; end if;
  perform app.fn_on();
  if o.nhanh then perform app.issue_stock(p_order); end if;
  select * into t from public.order_totals(p_order);
  tra := case when p_hinh_thuc = 'ghi_no' then 0 else least(coalesce(p_khach_tra, t.tong), t.tong) end;
  no_ := t.tong - tra;
  if no_ > 0 and not cho_no then raise exception 'Tiệm đang để chế độ không bán chịu: khách cần trả đủ %', t.tong; end if;
  if tra > 0 then payers := payers || jsonb_build_array(jsonb_build_array(app.tk_tien(p_hinh_thuc), tra)); end if;
  if no_ > 0 then payers := payers || jsonb_build_array(jsonb_build_array('131', no_)); end if;
  select coalesce(jsonb_agg(x), '[]') into targets from jsonb_array_elements(jsonb_build_array(
      jsonb_build_array('5111', t.pt_net, 'Doanh thu phụ tùng'), jsonb_build_array('5113', t.cong_net, 'Doanh thu tiền công'),
      jsonb_build_array('33311', t.vat, 'Thuế GTGT đầu ra'))) x where (x->>1)::numeric > 0;
  perform app.journal(current_date, o.so, 'Thu tiền sửa xe', 'sua_chua', o.id,
                      app.split(payers, targets, t.tong, ' · ' || coalesce(o.bien_so, 'sửa nhanh'), true));
  if t.tong > 0 then
    iid := app.make_invoice(p_order, null, current_date, coalesce(p_nguoi_mua, jsonb_build_object('ten', o.khach)), t.rate,
                            t.pt + t.cong, t.gg, t.vat, t.tong, p_hinh_thuc);
  end if;
  update repair_orders set trang_thai = 'da_giao', giao_luc = now(), hinh_thuc_tt = p_hinh_thuc, da_thu = tra, updated_at = now() where id = p_order;
  perform app.event(p_order, 'giao_xe', 'Thu tiền, xuất hóa đơn, giao xe', jsonb_build_object('tong', t.tong, 'da_thu', tra, 'hoa_don', iid));
  perform app.fn_off();
  return iid;
end $$;

create or replace function public.cancel_repair_order(p_order uuid, p_ly_do text)
returns void language plpgsql security definer set search_path = public, app as $$
declare o repair_orders; l record;
begin
  perform app.require_perm('huy');
  select * into o from repair_orders where id = p_order for update;
  if o.trang_thai in ('da_giao','huy') then raise exception 'Phiếu đã giao xe hoặc đã hủy, không hủy được'; end if;
  perform app.fn_on();
  for l in select * from repair_order_lines where order_id = p_order and da_xuat loop
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id) values (current_date, l.part_id, l.sl, l.gia_von, o.so, 'huy_sua_chua', o.id);
  end loop;
  perform app.reverse(p_order, array['xuat_kho'], o.so, 'Hủy phiếu, nhập lại kho · ', 'huy_sua_chua');
  update repair_order_lines set da_xuat = false where order_id = p_order;
  update repair_orders set trang_thai = 'huy', updated_at = now() where id = p_order;
  perform app.event(p_order, 'huy', 'Hủy phiếu: ' || coalesce(p_ly_do, ''));
  perform app.fn_off();
end $$;

---------------------------------------------------------------- bán tại quầy
-- p: {"khach":"..","customer_id":..,"loai_gia":"le|si","giam_gia":0,"vat":10,"hinh_thuc":"tien_mat","khach_tra":..,
--     "nguoi_mua":{"ten","mst","dia_chi"},"lines":[{"part_id":..,"sl":1,"gia":..}]}
create or replace function public.post_sale(p jsonb) returns jsonb
language plpgsql security definer set search_path = public, app as $$
declare sid uuid; so_ text; x jsonb; pa parts; g bigint; a_pt bigint := 0; von bigint := 0; v bigint; c record; tra bigint; no_ bigint;
        payers jsonb := '[]'; targets jsonb; iid uuid; ht text := coalesce(p->>'hinh_thuc', 'tien_mat');
        rate numeric := coalesce((p->>'vat')::numeric, (select vat_mac_dinh from shop_settings)); loai text := coalesce(p->>'loai_gia', 'le');
begin
  perform app.require_perm('thutien');
  if coalesce((p->>'giam_gia')::bigint, 0) > 0 then perform app.require_perm('giam'); end if;
  if jsonb_array_length(coalesce(p->'lines', '[]')) = 0 then raise exception 'Giỏ hàng trống'; end if;
  perform app.fn_on();
  so_ := app.next_no('BH');
  insert into sales (so, customer_id, khach, loai_gia, giam_gia, ly_do_giam, vat, hinh_thuc_tt, created_by)
  values (so_, (p->>'customer_id')::uuid, p->>'khach', loai, coalesce((p->>'giam_gia')::bigint, 0), p->>'ly_do_giam', rate, ht, app.me())
  returning id into sid;
  for x in select value from jsonb_array_elements(p->'lines') loop
    select * into pa from parts where id = (x->>'part_id')::uuid;
    if not found then raise exception 'Không tìm thấy phụ tùng'; end if;
    if pa.ngung_ban then raise exception 'Mặt hàng % đã ngừng bán', pa.ten; end if;
    g := coalesce((x->>'gia')::bigint, case when loai = 'si' then coalesce(pa.gia_si, pa.gia_ban) else pa.gia_ban end);
    v := app.stock_out(pa.id, (x->>'sl')::numeric, current_date, so_, 'ban_quay', sid);
    insert into sale_lines (sale_id, part_id, ten, sl, gia, gia_von) values (sid, pa.id, pa.ten, (x->>'sl')::numeric, g, v);
    a_pt := a_pt + round((x->>'sl')::numeric * g)::bigint; von := von + v;
  end loop;
  select * into c from app.calc(a_pt, 0, coalesce((p->>'giam_gia')::bigint, 0), rate);
  tra := case when ht = 'ghi_no' then 0 else least(coalesce((p->>'khach_tra')::bigint, c.tong), c.tong) end;
  no_ := c.tong - tra;
  if no_ > 0 and not (select cho_no from shop_settings) then raise exception 'Tiệm đang để chế độ không bán chịu: khách cần trả đủ %', c.tong; end if;
  if tra > 0 then payers := payers || jsonb_build_array(jsonb_build_array(app.tk_tien(ht), tra)); end if;
  if no_ > 0 then payers := payers || jsonb_build_array(jsonb_build_array('131', no_)); end if;
  select coalesce(jsonb_agg(y), '[]') into targets from jsonb_array_elements(jsonb_build_array(
      jsonb_build_array('5111', c.pt_net, 'Doanh thu bán phụ tùng'), jsonb_build_array('33311', c.vat, 'Thuế GTGT đầu ra'))) y
   where (y->>1)::numeric > 0;
  perform app.journal(current_date, so_, 'Bán hàng tại quầy', 'ban_quay', sid,
    jsonb_build_array(jsonb_build_object('no', '632', 'co', '156', 'tien', von, 'dg', 'Giá vốn hàng bán tại quầy'))
    || app.split(payers, targets, c.tong, ' · ' || coalesce(nullif(p->>'khach',''), 'khách lẻ'), true));
  update sales set da_thu = tra where id = sid;
  if c.tong > 0 then
    iid := app.make_invoice(null, sid, current_date, coalesce(p->'nguoi_mua', jsonb_build_object('ten', p->>'khach')), rate, c.pt, c.gg, c.vat, c.tong, ht);
  end if;
  perform app.fn_off();
  return jsonb_build_object('sale_id', sid, 'so', so_, 'tong', c.tong, 'invoice_id', iid,
                            'so_hoa_don', (select lpad(so::text, 7, '0') from invoices where id = iid));
end $$;

create or replace function public.return_sale(p_sale uuid, p_ly_do text default null)
returns void language plpgsql security definer set search_path = public, app as $$
declare s sales; l record;
begin
  perform app.require_perm('huy');
  select * into s from sales where id = p_sale for update;
  if s.trang_thai <> 'da_ban' then raise exception 'Đơn này đã trả hàng'; end if;
  perform app.fn_on();
  for l in select * from sale_lines where sale_id = p_sale loop
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id) values (current_date, l.part_id, l.sl, l.gia_von, s.so, 'tra_hang', s.id);
  end loop;
  perform app.reverse(p_sale, array['ban_quay'], s.so, 'Khách trả hàng · ', 'tra_hang');
  update sales set trang_thai = 'tra_hang', ngay_tra = now(), ly_do_giam = coalesce(ly_do_giam, '') where id = p_sale;
  update invoices set trang_thai = 'can_dieu_chinh' where sale_id = p_sale;
  perform app.fn_off();
end $$;

---------------------------------------------------------------- nhập mua, thu chi
-- p: {"supplier_id":..,"so_hd_ncc":"..","chi_phi":0,"vat":10,"hinh_thuc":"ghi_no","da_tra":0,"lines":[{"part_id":..,"sl":10,"gia":40000,"gia_ban":..}]}
create or replace function public.receive_purchase(p jsonb) returns uuid
language plpgsql security definer set search_path = public, app as $$
declare pid uuid; so_ text; x record; hang bigint; cp bigint := coalesce((p->>'chi_phi')::bigint, 0); rest bigint; share bigint; v bigint;
        rate numeric := coalesce((p->>'vat')::numeric, 0); vat bigint; tong bigint; ht text := coalesce(p->>'hinh_thuc', 'ghi_no');
        tra bigint; payers jsonb := '[]'; targets jsonb; n integer; ncc text;
begin
  perform app.require_perm('nhapkho');
  if jsonb_array_length(coalesce(p->'lines', '[]')) = 0 then raise exception 'Phiếu nhập chưa có hàng'; end if;
  perform app.fn_on();
  so_ := app.next_no('NK');
  select coalesce(sum(round((y->>'sl')::numeric * (y->>'gia')::bigint)), 0)::bigint into hang from jsonb_array_elements(p->'lines') y;
  vat := round(hang * rate / 100)::bigint; tong := hang + cp + vat;
  tra := case when ht = 'ghi_no' then 0 else least(coalesce((p->>'da_tra')::bigint, tong), tong) end;
  insert into purchases (so, supplier_id, so_hd_ncc, chi_phi, vat, hinh_thuc_tt, da_tra, created_by)
  values (so_, (p->>'supplier_id')::uuid, p->>'so_hd_ncc', cp, rate, ht, tra, app.me()) returning id into pid;
  n := jsonb_array_length(p->'lines'); rest := cp;
  for x in select value as v, ordinality as i from jsonb_array_elements(p->'lines') with ordinality order by ordinality loop
    insert into purchase_lines (purchase_id, part_id, ten, sl, gia)
    values (pid, (x.v->>'part_id')::uuid, (select ten from parts where id = (x.v->>'part_id')::uuid), (x.v->>'sl')::numeric, (x.v->>'gia')::bigint);
    v := round((x.v->>'sl')::numeric * (x.v->>'gia')::bigint)::bigint;
    share := case when x.i = n then rest when hang > 0 then round(cp::numeric * v / hang)::bigint else 0 end;   -- chia chi phí theo giá trị
    rest := rest - share;
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id)
    values (current_date, (x.v->>'part_id')::uuid, (x.v->>'sl')::numeric, v + share, so_, 'nhap_mua', pid);
    if x.v ? 'gia_ban' then update parts set gia_ban = (x.v->>'gia_ban')::bigint where id = (x.v->>'part_id')::uuid; end if;
  end loop;
  if tra > 0 then payers := payers || jsonb_build_array(jsonb_build_array(app.tk_tien(ht), tra)); end if;
  if tong - tra > 0 then payers := payers || jsonb_build_array(jsonb_build_array('331', tong - tra)); end if;
  select coalesce(jsonb_agg(y), '[]') into targets from jsonb_array_elements(jsonb_build_array(
      jsonb_build_array('156', hang + cp, 'Nhập kho phụ tùng'), jsonb_build_array('1331', vat, 'Thuế GTGT đầu vào'))) y where (y->>1)::numeric > 0;
  ncc := coalesce((select ten from suppliers where id = (p->>'supplier_id')::uuid), 'nhà cung cấp');
  perform app.journal(current_date, so_, 'Nhập mua hàng', 'nhap_mua', pid, app.split(payers, targets, tong, ' · ' || ncc, false));
  perform app.fn_off();
  return pid;
end $$;

create or replace function public.pay_supplier(p_purchase uuid, p_so_tien bigint, p_hinh_thuc text)
returns void language plpgsql security definer set search_path = public, app as $$
declare pu purchases; con bigint;
begin
  perform app.require_perm('thuchi');
  select * into pu from purchases where id = p_purchase for update;
  select (select coalesce(sum(round(sl*gia)),0) from purchase_lines where purchase_id = pu.id)
         + pu.chi_phi + round((select coalesce(sum(round(sl*gia)),0) from purchase_lines where purchase_id = pu.id) * pu.vat / 100) - pu.da_tra
    into con;
  if p_so_tien > con then raise exception 'Số tiền trả lớn hơn số còn nợ (%)', con; end if;
  perform app.fn_on();
  insert into supplier_payments (purchase_id, so_tien, hinh_thuc, created_by) values (pu.id, p_so_tien, p_hinh_thuc, app.me());
  update purchases set da_tra = da_tra + p_so_tien where id = pu.id;
  perform app.journal(current_date, pu.so, 'Trả tiền nhà cung cấp', 'tra_ncc', pu.id,
    jsonb_build_array(jsonb_build_object('no', '331', 'co', app.tk_tien(p_hinh_thuc), 'tien', p_so_tien)));
  perform app.fn_off();
end $$;

create or replace function public.create_cash_voucher(p jsonb) returns uuid
language plpgsql security definer set search_path = public, app as $$
declare vid uuid; so_ text; tk text := app.tk_tien(coalesce(p->>'hinh_thuc','tien_mat')); loai text := p->>'loai';
begin
  perform app.require_perm('thuchi');
  if loai not in ('thu','chi') then raise exception 'Loại phiếu phải là thu hoặc chi'; end if;
  perform app.fn_on();
  so_ := app.next_no(case when loai = 'chi' then 'PC' else 'PT' end);
  insert into cash_vouchers (so, loai, noi_dung, doi_tuong, tk_doi_ung, so_tien, hinh_thuc, created_by)
  values (so_, loai, p->>'noi_dung', p->>'doi_tuong', p->>'tk', (p->>'so_tien')::bigint, coalesce(p->>'hinh_thuc','tien_mat'), app.me())
  returning id into vid;
  perform app.journal(current_date, so_, p->>'noi_dung', 'thu_chi', vid, jsonb_build_array(
    case when loai = 'chi' then jsonb_build_object('no', p->>'tk', 'co', tk, 'tien', (p->>'so_tien')::bigint)
         else jsonb_build_object('no', tk, 'co', p->>'tk', 'tien', (p->>'so_tien')::bigint) end));
  perform app.fn_off();
  return vid;
end $$;

create or replace function public.lock_period(p_thang text) returns void
language plpgsql security definer set search_path = public, app as $$
begin
  perform app.require_perm('khoaso');
  insert into period_locks (thang, khoa_boi) values (p_thang, app.me()) on conflict do nothing;
end $$;
create or replace function public.unlock_period(p_thang text) returns void
language plpgsql security definer set search_path = public, app as $$
begin
  perform app.require_perm('khoaso');
  delete from period_locks where thang = p_thang;
end $$;

---------------------------------------------------------------- tài khoản người dùng
create or replace function public.my_profile() returns jsonb
language sql stable security definer set search_path = public, app as $$
  select jsonb_build_object('id', s.id, 'ho_ten', s.ho_ten, 'role', s.role, 'ten_vai_tro', r.ten, 'toan_quyen', r.toan_quyen,
    'quyen', case when r.toan_quyen then (select jsonb_agg(ma) from permissions) else (select coalesce(jsonb_agg(quyen), '[]') from role_permissions where role = s.role) end)
  from staff s join roles r on r.ma = s.role where s.auth_user_id = app.uid() and s.nghi_viec is null
$$;

create or replace function public.set_role_permissions(p_role text, p_quyen text[]) returns void
language plpgsql security definer set search_path = public, app as $$
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ chủ tiệm được phân quyền' using errcode = '42501';
  end if;
  if p_role = 'chu' then raise exception 'Chủ tiệm luôn có toàn quyền'; end if;
  delete from role_permissions where role = p_role;
  insert into role_permissions (role, quyen) select p_role, unnest(p_quyen);
end $$;

---------------------------------------------------------------- số dư đầu kỳ (chỉ chạy khi khởi tạo, không mở cho người dùng)
create or replace function app.opening_stock(p_part uuid, p_sl numeric, p_gia_tri bigint, p_ngay date) returns void language plpgsql as $$
begin
  insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon) values (p_ngay, p_part, p_sl, p_gia_tri, 'DK', 'dau_ky');
  perform app.journal(p_ngay, 'DK', 'Tồn kho đầu kỳ', 'dau_ky', null,
    jsonb_build_array(jsonb_build_object('no','156','co','411','tien',p_gia_tri)));
end $$;
create or replace function app.opening_cash(p_tk text, p_so_tien bigint, p_ngay date) returns void language plpgsql as $$
begin
  perform app.journal(p_ngay, 'DK', 'Số dư tiền đầu kỳ', 'dau_ky', null,
    jsonb_build_array(jsonb_build_object('no',p_tk,'co','411','tien',p_so_tien)));
end $$;
