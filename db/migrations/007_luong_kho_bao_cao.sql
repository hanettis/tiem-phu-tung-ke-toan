-- 007 · Lương, tạm ứng, chốt ca, kiểm kê, trả hàng nhà cung cấp, thu nợ khách, báo cáo tài chính.

alter table shop_settings add column ngay_cong_chuan integer not null default 26 check (ngay_cong_chuan > 0),
                          add column ty_le_bh_nld numeric(5,2) not null default 10.5;
alter table purchases add column tra_hang_tru_no bigint not null default 0;

---------------------------------------------------------------- lương
create table salary_advances (
  id uuid primary key default gen_random_uuid(), so text not null unique, ngay date not null default current_date,
  staff_id uuid not null references staff(id), so_tien bigint not null check (so_tien > 0),
  hinh_thuc text not null check (hinh_thuc in ('tien_mat','chuyen_khoan')), created_by uuid references staff(id)
);
create table payrolls (
  thang char(7) primary key, trang_thai text not null check (trang_thai in ('da_chot','da_tra')),
  ngay_chot date not null, ngay_tra date, hinh_thuc text, created_by uuid references staff(id)
);
create table payroll_lines (
  thang char(7) not null references payrolls(thang) on delete cascade, staff_id uuid not null references staff(id),
  cong_viec text not null, cong numeric(5,2) not null, luong_cong bigint not null, phu_cap bigint not null,
  tien_cong bigint not null, hoa_hong bigint not null, thuong bigint not null, gross bigint not null,
  bh bigint not null, tam_ung bigint not null, tncn bigint not null, thuc_linh bigint not null,
  primary key (thang, staff_id)
);

create or replace function public.create_advance(p_staff uuid, p_so_tien bigint, p_hinh_thuc text default 'tien_mat') returns uuid
language plpgsql security definer set search_path = public, app as $$
declare aid uuid; so_ text; ten text;
begin
  perform app.require_perm('luongq');
  select ho_ten into ten from staff where id = p_staff;
  so_ := app.next_no('TU');
  insert into salary_advances (so, staff_id, so_tien, hinh_thuc, created_by) values (so_, p_staff, p_so_tien, p_hinh_thuc, app.me()) returning id into aid;
  perform app.journal(current_date, so_, 'Tạm ứng lương · ' || ten, 'tam_ung', aid,
    jsonb_build_array(jsonb_build_object('no','141','co',app.tk_tien(p_hinh_thuc),'tien',p_so_tien)));
  return aid;
end $$;

-- Bảng lương tạm tính. p_adj: {"<staff_id>": {"cong":24,"thuong":200000,"tncn":0}}
create or replace function public.payroll_preview(p_thang text, p_adj jsonb default '{}')
returns table (staff_id uuid, ho_ten text, cong_viec text, cong numeric, luong_cong bigint, phu_cap bigint, tien_cong bigint,
               hoa_hong bigint, thuong bigint, gross bigint, bh bigint, tam_ung bigint, tncn bigint, thuc_linh bigint)
language plpgsql stable security definer set search_path = public, app as $$
declare st shop_settings; tu date := (p_thang || '-01')::date; den date := ((p_thang || '-01')::date + interval '1 month')::date;
begin
  perform app.require_perm('xem:luong');
  select * into st from shop_settings;
  return query
  with tc as (   -- tiền công thợ làm trong tháng, sau giảm giá
    select o.tho_id, sum(t.cong_net) as cn from repair_orders o, lateral public.order_totals(o.id) t
     where o.trang_thai = 'da_giao' and o.giao_luc >= tu and o.giao_luc < den and o.tho_id is not null group by o.tho_id
  ), tu_ as (
    select a.staff_id, sum(a.so_tien) as s from salary_advances a where a.ngay >= tu and a.ngay < den group by a.staff_id
  ), b as (
    select s.*, coalesce((p_adj -> s.id::text ->> 'cong')::numeric, st.ngay_cong_chuan) as c,
           coalesce((p_adj -> s.id::text ->> 'thuong')::bigint, 0) as th, coalesce((p_adj -> s.id::text ->> 'tncn')::bigint, 0) as tn,
           case when s.cong_viec = 'tho' then coalesce(round(tc.cn), 0) else 0 end::bigint as tcong, coalesce(tu_.s, 0)::bigint as ung
      from staff s left join tc on tc.tho_id = s.id left join tu_ on tu_.staff_id = s.id
     where (s.nghi_viec is null or s.nghi_viec >= tu) and (s.ngay_vao is null or s.ngay_vao < den)
  )
  select b.id, b.ho_ten, b.cong_viec, b.c, round(b.luong_cb * b.c / st.ngay_cong_chuan)::bigint, b.phu_cap, b.tcong,
         round(b.tcong * b.hoa_hong / 100)::bigint, b.th,
         (round(b.luong_cb * b.c / st.ngay_cong_chuan) + b.phu_cap + round(b.tcong * b.hoa_hong / 100) + b.th)::bigint,
         case when b.dong_bh then round(b.luong_cb * st.ty_le_bh_nld / 100) else 0 end::bigint, b.ung, b.tn,
         (round(b.luong_cb * b.c / st.ngay_cong_chuan) + b.phu_cap + round(b.tcong * b.hoa_hong / 100) + b.th
           - case when b.dong_bh then round(b.luong_cb * st.ty_le_bh_nld / 100) else 0 end - b.ung - b.tn)::bigint
    from b order by b.ho_ten;
end $$;

-- Chốt giữa tháng thì ghi sổ ở ngày chốt, chốt sau tháng thì ghi ngày cuối tháng
create or replace function public.close_payroll(p_thang text, p_adj jsonb default '{}') returns void
language plpgsql security definer set search_path = public, app as $$
declare ng date := least(((p_thang || '-01')::date + interval '1 month - 1 day')::date, current_date); ct text := 'BL' || replace(p_thang, '-', '');
        s record; lbl text := to_char((p_thang || '-01')::date, 'MM/YYYY');
begin
  perform app.require_perm('luongq');
  if exists (select 1 from payrolls where thang = p_thang) then raise exception 'Bảng lương tháng % đã chốt', lbl; end if;
  insert into payrolls (thang, trang_thai, ngay_chot, created_by) values (p_thang, 'da_chot', ng, app.me());
  insert into payroll_lines select p_thang, x.staff_id, x.cong_viec, x.cong, x.luong_cong, x.phu_cap, x.tien_cong, x.hoa_hong, x.thuong, x.gross,
                                   x.bh, x.tam_ung, x.tncn, x.thuc_linh from public.payroll_preview(p_thang, p_adj) x;
  select sum(gross) filter (where cong_viec not in ('ql','chu','ketoan')) as bh_, sum(gross) filter (where cong_viec in ('ql','chu','ketoan')) as ql,
         sum(bh) as bh, sum(tam_ung) as tu, sum(tncn) as tn into s from payroll_lines where thang = p_thang;
  perform app.journal(ng, ct, 'Chốt lương tháng ' || lbl, 'luong', null, jsonb_build_array(
    jsonb_build_object('no','6421','co','334','tien',coalesce(s.bh_,0),'dg','Lương thợ và bán hàng tháng ' || lbl),
    jsonb_build_object('no','6422','co','334','tien',coalesce(s.ql,0),'dg','Lương quản lý tháng ' || lbl),
    jsonb_build_object('no','334','co','3383','tien',coalesce(s.bh,0),'dg','Trừ bảo hiểm phần người lao động'),
    jsonb_build_object('no','334','co','141','tien',coalesce(s.tu,0),'dg','Trừ tạm ứng vào lương'),
    jsonb_build_object('no','334','co','3335','tien',coalesce(s.tn,0),'dg','Thuế thu nhập cá nhân khấu trừ')));
end $$;

create or replace function public.pay_payroll(p_thang text, p_hinh_thuc text default 'chuyen_khoan') returns void
language plpgsql security definer set search_path = public, app as $$
declare tong bigint;
begin
  perform app.require_perm('luongq');
  if not exists (select 1 from payrolls where thang = p_thang and trang_thai = 'da_chot') then raise exception 'Bảng lương chưa chốt hoặc đã trả'; end if;
  select sum(thuc_linh) into tong from payroll_lines where thang = p_thang;
  update payrolls set trang_thai = 'da_tra', ngay_tra = current_date, hinh_thuc = p_hinh_thuc where thang = p_thang;
  perform app.journal(current_date, 'BL' || replace(p_thang, '-', ''), 'Chi trả lương', 'tra_luong', null,
    jsonb_build_array(jsonb_build_object('no','334','co',app.tk_tien(p_hinh_thuc),'tien',coalesce(tong,0))));
end $$;

---------------------------------------------------------------- chốt ca
create table cash_shifts (
  id uuid primary key default gen_random_uuid(), so text not null unique, luc timestamptz not null default now(),
  ngay date not null default current_date, staff_id uuid references staff(id),
  so_sach bigint not null, thuc_te bigint not null, chenh bigint not null
);
create or replace function app.so_du(p_tk text) returns bigint language sql stable as $$
  select (coalesce(sum(case when tk_no = p_tk then so_tien end),0) - coalesce(sum(case when tk_co = p_tk then so_tien end),0))::bigint
    from journal_lines where p_tk in (tk_no, tk_co)
$$;
create or replace function public.close_shift(p_thuc_te bigint) returns jsonb
language plpgsql security definer set search_path = public, app as $$
declare so_ text; ss bigint; d bigint; sid uuid;
begin
  perform app.require_perm('thutien');
  ss := app.so_du('111'); d := p_thuc_te - ss; so_ := app.next_no('CC');
  insert into cash_shifts (so, staff_id, so_sach, thuc_te, chenh) values (so_, app.me(), ss, p_thuc_te, d) returning id into sid;
  if d <> 0 then
    perform app.journal(current_date, so_, 'Chốt ca', 'chot_ca', sid, jsonb_build_array(case when d < 0
      then jsonb_build_object('no','1381','co','111','tien',-d,'dg','Chốt ca thiếu tiền mặt, chờ xử lý')
      else jsonb_build_object('no','111','co','3381','tien',d,'dg','Chốt ca thừa tiền mặt, chờ xử lý') end));
  end if;
  return jsonb_build_object('so', so_, 'so_sach', ss, 'thuc_te', p_thuc_te, 'chenh', d);
end $$;

---------------------------------------------------------------- kiểm kê
create table stocktakes (
  id uuid primary key default gen_random_uuid(), so text not null unique, ngay date not null default current_date,
  created_by uuid references staff(id)
);
create table stocktake_lines (
  stocktake_id uuid not null references stocktakes(id) on delete cascade, part_id uuid not null references parts(id),
  so_sach numeric(12,3) not null, thuc_te numeric(12,3) not null, chenh numeric(12,3) not null, gia_tri bigint not null,
  primary key (stocktake_id, part_id)
);
-- p_lines: [{"part_id":..,"thuc_te":12}]
create or replace function public.save_stocktake(p_lines jsonb) returns uuid
language plpgsql security definer set search_path = public, app as $$
declare kid uuid; so_ text; x jsonb; pa parts; d numeric; v bigint; lines jsonb := '[]';
begin
  perform app.require_perm('nhapkho');
  so_ := app.next_no('KK');
  insert into stocktakes (so, created_by) values (so_, app.me()) returning id into kid;
  for x in select value from jsonb_array_elements(p_lines) loop
    select * into pa from parts where id = (x->>'part_id')::uuid for update;
    d := (x->>'thuc_te')::numeric - pa.ton;
    if d = 0 then continue; end if;
    if d < 0 then
      v := app.stock_out(pa.id, -d, current_date, so_, 'kiem_ke', kid);
      lines := lines || jsonb_build_array(jsonb_build_object('no','1381','co','156','tien',v,'dg','Kiểm kê thiếu, chờ xử lý · ' || pa.ten));
    else
      v := round(d * app.gia_von(pa))::bigint;
      insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id) values (current_date, pa.id, d, v, so_, 'kiem_ke', kid);
      lines := lines || jsonb_build_array(jsonb_build_object('no','156','co','3381','tien',v,'dg','Kiểm kê thừa, chờ xử lý · ' || pa.ten));
    end if;
    insert into stocktake_lines values (kid, pa.id, pa.ton, (x->>'thuc_te')::numeric, d, case when d < 0 then -v else v end);
  end loop;
  perform app.journal(current_date, so_, 'Kiểm kê kho', 'kiem_ke', kid, lines);
  return kid;
end $$;

---------------------------------------------------------------- trả hàng nhà cung cấp
create table supplier_returns (
  id uuid primary key default gen_random_uuid(), so text not null unique, ngay date not null default current_date,
  purchase_id uuid not null references purchases(id), hinh_thuc text not null check (hinh_thuc in ('tru_no','tien_mat','chuyen_khoan')),
  ly_do text, hang bigint not null, vat bigint not null, tong bigint not null, created_by uuid references staff(id)
);
create table supplier_return_lines (
  return_id uuid not null references supplier_returns(id) on delete cascade, part_id uuid not null references parts(id),
  sl numeric(12,3) not null check (sl > 0), gia bigint not null, primary key (return_id, part_id)
);
create or replace function app.purchase_debt(p purchases) returns bigint language sql stable as $$
  select (h + p.chi_phi + round(h * p.vat / 100) - p.da_tra - p.tra_hang_tru_no)::bigint
    from (select coalesce(sum(round(sl * gia)), 0) as h from purchase_lines where purchase_id = p.id) x
$$;
-- p_lines: [{"part_id":..,"sl":2}]  giá trả = giá trên phiếu nhập
create or replace function public.return_to_supplier(p_purchase uuid, p_lines jsonb, p_hinh_thuc text, p_ly_do text default null) returns uuid
language plpgsql security definer set search_path = public, app as $$
declare pu purchases; rid uuid; so_ text; x jsonb; g bigint; da_nhap numeric; da_tra numeric; v_hang bigint := 0; v_vat bigint; v_tong bigint; tk text; ncc text;
begin
  perform app.require_perm('nhapkho');
  select * into pu from purchases where id = p_purchase for update;
  so_ := app.next_no('TH');
  insert into supplier_returns (so, purchase_id, hinh_thuc, ly_do, hang, vat, tong, created_by) values (so_, pu.id, p_hinh_thuc, p_ly_do, 0, 0, 0, app.me()) returning id into rid;
  for x in select value from jsonb_array_elements(p_lines) loop
    select max(gia), sum(sl) into g, da_nhap from purchase_lines where purchase_id = pu.id and part_id = (x->>'part_id')::uuid;
    if g is null then raise exception 'Phụ tùng này không có trong phiếu nhập'; end if;
    select coalesce(sum(l.sl), 0) into da_tra from supplier_return_lines l join supplier_returns r on r.id = l.return_id
     where r.purchase_id = pu.id and l.part_id = (x->>'part_id')::uuid;
    if (x->>'sl')::numeric > da_nhap - da_tra then raise exception 'Trả nhiều hơn số đã nhập (còn trả được %)', da_nhap - da_tra; end if;
    insert into supplier_return_lines values (rid, (x->>'part_id')::uuid, (x->>'sl')::numeric, g);
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id)
    values (current_date, (x->>'part_id')::uuid, -(x->>'sl')::numeric, -round((x->>'sl')::numeric * g)::bigint, so_, 'tra_ncc', rid);
    v_hang := v_hang + round((x->>'sl')::numeric * g)::bigint;
  end loop;
  v_vat := round(v_hang * pu.vat / 100)::bigint; v_tong := v_hang + v_vat;
  if p_hinh_thuc = 'tru_no' then
    if v_tong > app.purchase_debt(pu) then raise exception 'Giá trị trả lớn hơn số đang nợ, chọn nhận lại tiền'; end if;
    update purchases set tra_hang_tru_no = tra_hang_tru_no + v_tong where id = pu.id;
    tk := '331';
  else tk := app.tk_tien(p_hinh_thuc);
  end if;
  update supplier_returns r set hang = v_hang, vat = v_vat, tong = v_tong where r.id = rid;
  ncc := coalesce((select ten from suppliers where id = pu.supplier_id), 'nhà cung cấp');
  perform app.journal(current_date, so_, 'Trả hàng nhà cung cấp', 'tra_ncc_hang', rid, jsonb_build_array(
    jsonb_build_object('no',tk,'co','156','tien',v_hang,'dg','Trả hàng nhà cung cấp · ' || ncc),
    jsonb_build_object('no',tk,'co','1331','tien',v_vat,'dg','Giảm thuế GTGT đầu vào do trả hàng · ' || ncc)));
  return rid;
end $$;

-- Sửa lại hàm trả tiền nhà cung cấp để trừ phần trả hàng
create or replace function public.pay_supplier(p_purchase uuid, p_so_tien bigint, p_hinh_thuc text)
returns void language plpgsql security definer set search_path = public, app as $$
declare pu purchases; con bigint;
begin
  perform app.require_perm('thuchi');
  select * into pu from purchases where id = p_purchase for update;
  con := app.purchase_debt(pu);
  if p_so_tien > con then raise exception 'Số tiền trả lớn hơn số còn nợ (%)', con; end if;
  insert into supplier_payments (purchase_id, so_tien, hinh_thuc, created_by) values (pu.id, p_so_tien, p_hinh_thuc, app.me());
  update purchases set da_tra = da_tra + p_so_tien where id = pu.id;
  perform app.journal(current_date, pu.so, 'Trả tiền nhà cung cấp', 'tra_ncc', pu.id,
    jsonb_build_array(jsonb_build_object('no', '331', 'co', app.tk_tien(p_hinh_thuc), 'tien', p_so_tien)));
end $$;

---------------------------------------------------------------- công nợ khách
create or replace view receivables with (security_invoker = true) as
  select 'sua_chua'::text as nguon, o.id, o.so, o.giao_luc::date as ngay, coalesce(o.khach, 'Khách lẻ') as khach, t.tong, o.da_thu, t.tong - o.da_thu as con_no
    from repair_orders o, lateral public.order_totals(o.id) t where o.trang_thai = 'da_giao' and t.tong > o.da_thu
  union all
  select 'ban_quay', s.id, s.so, s.ngay::date, coalesce(s.khach, 'Khách lẻ'), i.tong_tien, s.da_thu, i.tong_tien - s.da_thu
    from sales s join invoices i on i.sale_id = s.id where s.trang_thai = 'da_ban' and i.tong_tien > s.da_thu;

create table customer_receipts (
  id uuid primary key default gen_random_uuid(), so text not null unique, ngay date not null default current_date,
  nguon text not null, ref_id uuid not null, khach text, so_tien bigint not null check (so_tien > 0),
  hinh_thuc text not null check (hinh_thuc in ('tien_mat','chuyen_khoan')), created_by uuid references staff(id)
);
create or replace function public.collect_receivable(p_nguon text, p_ref uuid, p_so_tien bigint, p_hinh_thuc text default 'tien_mat') returns uuid
language plpgsql security definer set search_path = public, app as $$
declare r record; so_ text; rid uuid;
begin
  if not (app.has_perm('thuchi') or app.has_perm('thutien')) then perform app.require_perm('thuchi'); end if;
  select * into r from receivables where nguon = p_nguon and id = p_ref;
  if not found then raise exception 'Chứng từ này không còn nợ'; end if;
  if p_so_tien > r.con_no then raise exception 'Số tiền thu lớn hơn số còn nợ (%)', r.con_no; end if;
  so_ := app.next_no('PT');
  insert into customer_receipts (so, nguon, ref_id, khach, so_tien, hinh_thuc, created_by) values (so_, p_nguon, p_ref, r.khach, p_so_tien, p_hinh_thuc, app.me()) returning id into rid;
  if p_nguon = 'sua_chua' then perform app.fn_on(); update repair_orders set da_thu = da_thu + p_so_tien where id = p_ref; perform app.fn_off();
  else update sales set da_thu = da_thu + p_so_tien where id = p_ref; end if;
  perform app.journal(current_date, so_, 'Thu nợ khách · ' || r.khach, 'thu_no', rid,
    jsonb_build_array(jsonb_build_object('no',app.tk_tien(p_hinh_thuc),'co','131','tien',p_so_tien)));
  return rid;
end $$;

---------------------------------------------------------------- báo cáo tài chính
create or replace function app.ps(p_tk text[], tu date, den date) returns bigint language sql stable as $$   -- phát sinh Nợ - Có
  select (coalesce(sum(case when jl.tk_no = any(p_tk) then jl.so_tien end),0) - coalesce(sum(case when jl.tk_co = any(p_tk) then jl.so_tien end),0))::bigint
    from journal_lines jl join journal_entries e on e.id = jl.entry_id
   where e.ngay between tu and den and (jl.tk_no = any(p_tk) or jl.tk_co = any(p_tk))
$$;

-- Báo cáo kết quả kinh doanh
create or replace function public.income_statement(tu date, den date) returns table (stt integer, chi_tieu text, so_tien bigint)
language sql stable as $$
  with v as (select -app.ps('{5111,5113}', tu, den) dt, app.ps('{632}', tu, den) gv, app.ps('{6421}', tu, den) bh,
                    app.ps('{6422}', tu, den) ql, -app.ps('{711}', tu, den) tnk, app.ps('{811}', tu, den) cpk)
  select * from (values
    (1, 'Doanh thu bán hàng và cung cấp dịch vụ', (select dt from v)),
    (2, 'Giá vốn hàng bán', (select gv from v)),
    (3, 'Lợi nhuận gộp', (select dt - gv from v)),
    (4, 'Chi phí bán hàng', (select bh from v)),
    (5, 'Chi phí quản lý doanh nghiệp', (select ql from v)),
    (6, 'Lợi nhuận từ hoạt động kinh doanh', (select dt - gv - bh - ql from v)),
    (7, 'Thu nhập khác', (select tnk from v)),
    (8, 'Chi phí khác', (select cpk from v)),
    (9, 'Lợi nhuận trước thuế', (select dt - gv - bh - ql + tnk - cpk from v))
  ) x(stt, chi_tieu, so_tien)
$$;

-- Bảng cân đối kế toán rút gọn tại một ngày
create or replace function public.balance_sheet(den date) returns table (stt integer, phan text, chi_tieu text, so_tien bigint)
language sql stable as $$
  with b as (select so_tk, du_cuoi_ky d from public.trial_balance('1900-01-01', den)),
  g as (select coalesce((select sum(d) from b where so_tk = any(t)), 0)::bigint v, t from (values
        ('{111,112}'::text[]),('{131}'),('{1331}'),('{141,1381}'),('{156}'),('{211}'),
        ('{331}'),('{33311,3335}'),('{334}'),('{3381,3383}'),('{411}'),('{421,5111,5113,632,6421,6422,711,811,911}')) x(t))
  select * from (values
    (1,  'Tài sản', 'Tiền', (select v from g where t = '{111,112}')),
    (2,  'Tài sản', 'Phải thu của khách hàng', (select v from g where t = '{131}')),
    (3,  'Tài sản', 'Thuế GTGT được khấu trừ', (select v from g where t = '{1331}')),
    (4,  'Tài sản', 'Tạm ứng, tài sản thiếu chờ xử lý', (select v from g where t = '{141,1381}')),
    (5,  'Tài sản', 'Hàng tồn kho', (select v from g where t = '{156}')),
    (6,  'Tài sản', 'Tài sản cố định', (select v from g where t = '{211}')),
    (10, 'Tài sản', 'TỔNG TÀI SẢN', (select sum(v) from g where t[1] in ('111','131','1331','141','156','211'))),
    (11, 'Nguồn vốn', 'Phải trả người bán', -(select v from g where t = '{331}')),
    (12, 'Nguồn vốn', 'Thuế phải nộp nhà nước', -(select v from g where t = '{33311,3335}')),
    (13, 'Nguồn vốn', 'Phải trả người lao động', -(select v from g where t = '{334}')),
    (14, 'Nguồn vốn', 'Phải trả khác', -(select v from g where t = '{3381,3383}')),
    (15, 'Nguồn vốn', 'Vốn góp của chủ sở hữu', -(select v from g where t = '{411}')),
    (16, 'Nguồn vốn', 'Lợi nhuận chưa phân phối', -(select v from g where t[1] = '421')),
    (20, 'Nguồn vốn', 'TỔNG NGUỒN VỐN', -(select sum(v) from g where t[1] in ('331','33311','334','3381','411','421')))
  ) x(stt, phan, chi_tieu, so_tien)
$$;

---------------------------------------------------------------- quyền cho phần mới
grant select on salary_advances, payrolls, payroll_lines, cash_shifts, stocktakes, stocktake_lines,
                supplier_returns, supplier_return_lines, customer_receipts, receivables to app_user;
grant execute on function public.create_advance(uuid, bigint, text), public.payroll_preview(text, jsonb), public.close_payroll(text, jsonb),
  public.pay_payroll(text, text), public.close_shift(bigint), public.save_stocktake(jsonb), public.return_to_supplier(uuid, jsonb, text, text),
  public.collect_receivable(text, uuid, bigint, text), public.income_statement(date, date), public.balance_sheet(date) to app_user;
revoke execute on function app.so_du(text) from app_user, public;
do $$ declare t text; begin
  foreach t in array array['salary_advances','payrolls','payroll_lines','cash_shifts','stocktakes','stocktake_lines',
                           'supplier_returns','supplier_return_lines','customer_receipts'] loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;
create policy doc on salary_advances      for select using (app.has_perm('xem:luong'));
create policy doc on payrolls             for select using (app.has_perm('xem:luong'));
create policy doc on payroll_lines        for select using (app.has_perm('xem:luong'));
create policy doc on cash_shifts          for select using (app.has_perm('thutien') or app.has_perm('xem:congno'));
create policy doc on stocktakes           for select using (app.has_perm('xem:kho'));
create policy doc on stocktake_lines      for select using (app.has_perm('xem:kho'));
create policy doc on supplier_returns     for select using (app.has_perm('xem:kho') or app.has_perm('xem:congno'));
create policy doc on supplier_return_lines for select using (app.has_perm('xem:kho') or app.has_perm('xem:congno'));
create policy doc on customer_receipts    for select using (app.has_perm('xem:congno'));
