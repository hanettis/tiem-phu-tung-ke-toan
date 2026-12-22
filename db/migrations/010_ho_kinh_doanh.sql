-- 010 · Chế độ hộ kinh doanh theo Thông tư 152/2025/TT-BTC (áp dụng từ 01/01/2026).
-- Bên trong phần mềm vẫn ghi sổ kép để số liệu luôn khớp. Chế độ này:
--   * hóa đơn là hóa đơn bán hàng, không có dòng thuế GTGT;
--   * giá mua nhập theo giá đã gồm thuế GTGT (hộ kinh doanh không được khấu trừ thuế đầu vào);
--   * in ra các sổ S2a đến S2e lấy từ chính sổ cái và thẻ kho.
-- Tỷ lệ thuế để chủ tiệm chỉnh; giá trị mặc định chỉ là mức hay gặp, cần kế toán xác nhận cho đúng tiệm.

alter table shop_settings
  add column phuong_phap_thue text not null default 'ty_le' check (phuong_phap_thue in ('mien','ty_le','thu_nhap')),
  add column tl_gtgt_hang numeric(5,2) not null default 1   check (tl_gtgt_hang between 0 and 100),
  add column tl_tncn_hang numeric(5,2) not null default 0.5 check (tl_tncn_hang between 0 and 100),
  add column tl_gtgt_dv   numeric(5,2) not null default 5   check (tl_gtgt_dv   between 0 and 100),
  add column tl_tncn_dv   numeric(5,2) not null default 2   check (tl_tncn_dv   between 0 and 100),
  add constraint hkd_khong_vat check (che_do_kt <> 'HKD' or vat_mac_dinh = 0);

alter table invoices add column loai_hd text not null default 'GTGT' check (loai_hd in ('GTGT','BAN_HANG'));

create or replace function app.is_hkd() returns boolean language sql stable as $$
  select coalesce((select che_do_kt = 'HKD' from shop_settings), false)
$$;

-- Hóa đơn: hộ kinh doanh lập hóa đơn bán hàng, không có thuế GTGT
create or replace function app.trg_invoice_hkd() returns trigger language plpgsql as $$
begin
  if app.is_hkd() then
    if new.thue_suat <> 0 or new.tien_thue <> 0 then
      raise exception 'Hộ kinh doanh lập hóa đơn bán hàng, không ghi thuế GTGT' using errcode = 'P0001';
    end if;
    new.loai_hd := 'BAN_HANG';
  else
    new.loai_hd := 'GTGT';
  end if;
  return new;
end $$;
create trigger invoice_hkd before insert on invoices for each row execute function app.trg_invoice_hkd();

-- Phiếu sửa, bán quầy, nhập mua: không nhận thuế suất khác 0 khi là hộ kinh doanh
create or replace function app.trg_no_vat_hkd() returns trigger language plpgsql as $$
begin
  if app.is_hkd() and coalesce(new.vat, 0) <> 0 then
    raise exception '%', case tg_table_name
      when 'purchases' then 'Hộ kinh doanh nhập giá mua đã gồm thuế GTGT, để thuế suất bằng 0'
      else 'Hộ kinh doanh không tính thuế GTGT trên hóa đơn, để thuế suất bằng 0' end using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger repair_orders_hkd before insert or update of vat on repair_orders for each row execute function app.trg_no_vat_hkd();
create trigger sales_hkd         before insert on sales         for each row execute function app.trg_no_vat_hkd();
create trigger purchases_hkd     before insert on purchases     for each row execute function app.trg_no_vat_hkd();

-- Chủ tiệm chọn chế độ kế toán và tỷ lệ thuế.
-- p: {"che_do":"HKD","phuong_phap":"ty_le","tl_gtgt_hang":1,"tl_tncn_hang":0.5,"tl_gtgt_dv":5,"tl_tncn_dv":2}
create or replace function public.set_accounting_mode(p jsonb) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare cd text := coalesce(p->>'che_do', (select che_do_kt from shop_settings));
begin
  perform app.require_perm('caidat');
  if cd not in ('TT133','HKD') then raise exception 'Chế độ kế toán không hợp lệ: %', cd; end if;
  if cd = 'HKD' and exists (select 1 from repair_orders where trang_thai not in ('da_giao','huy') and coalesce(vat, 0) <> 0) then
    raise exception 'Còn phiếu sửa đang làm có thuế GTGT, giao xe hoặc sửa thuế suất về 0 trước khi chuyển';
  end if;
  update shop_settings set
    che_do_kt        = cd,
    vat_mac_dinh     = case when cd = 'HKD' then 0 else coalesce((p->>'vat_mac_dinh')::numeric, case when che_do_kt = 'HKD' then 10 else vat_mac_dinh end) end,
    phuong_phap_thue = coalesce(p->>'phuong_phap', phuong_phap_thue),
    tl_gtgt_hang     = coalesce((p->>'tl_gtgt_hang')::numeric, tl_gtgt_hang),
    tl_tncn_hang     = coalesce((p->>'tl_tncn_hang')::numeric, tl_tncn_hang),
    tl_gtgt_dv       = coalesce((p->>'tl_gtgt_dv')::numeric, tl_gtgt_dv),
    tl_tncn_dv       = coalesce((p->>'tl_tncn_dv')::numeric, tl_tncn_dv);
end $$;

---------------------------------------------------------------- sổ hộ kinh doanh
-- Doanh thu theo từng chứng từ, tách hai nhóm ngành: bán phụ tùng (5111) và dịch vụ sửa chữa (5113).
-- Dùng cho S2a-HKD (thuế theo tỷ lệ trên doanh thu) và S2b-HKD (thuế trên thu nhập).
create or replace function public.hkd_doanh_thu(tu date, den date)
returns table (ngay date, so_ct text, dien_giai text, dt_hang bigint, dt_dich_vu bigint, cong bigint)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
begin
  perform app.require_perm('xem:soketoan');
  return query
  select e.ngay, e.so_ct, e.dien_giai,
         sum(case when l.tk_co = '5111' then l.so_tien when l.tk_no = '5111' then -l.so_tien else 0 end)::bigint,
         sum(case when l.tk_co = '5113' then l.so_tien when l.tk_no = '5113' then -l.so_tien else 0 end)::bigint,
         sum(case when l.tk_co in ('5111','5113') then l.so_tien when l.tk_no in ('5111','5113') then -l.so_tien else 0 end)::bigint
    from journal_entries e join journal_lines l on l.entry_id = e.id
   where e.ngay between tu and den and (l.tk_co in ('5111','5113') or l.tk_no in ('5111','5113'))
   group by e.id, e.ngay, e.so_ct, e.dien_giai
   order by e.ngay, e.so_ct;
end $$;

-- Cộng doanh thu theo nhóm ngành và thuế tạm tính theo tỷ lệ cài đặt (phần cuối của S2a-HKD)
create or replace function public.hkd_thue_ty_le(tu date, den date)
returns table (nhom text, doanh_thu bigint, tl_gtgt numeric, thue_gtgt bigint, tl_tncn numeric, thue_tncn bigint)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
declare st shop_settings; h bigint; d bigint;
begin
  perform app.require_perm('xem:soketoan');
  select * into st from shop_settings;
  select coalesce(sum(x.dt_hang), 0), coalesce(sum(x.dt_dich_vu), 0) into h, d from public.hkd_doanh_thu(tu, den) x;
  return query values
    ('Phân phối, cung cấp hàng hóa (phụ tùng)', h, st.tl_gtgt_hang, round(h * st.tl_gtgt_hang / 100)::bigint, st.tl_tncn_hang, round(h * st.tl_tncn_hang / 100)::bigint),
    ('Dịch vụ sửa chữa',                         d, st.tl_gtgt_dv,   round(d * st.tl_gtgt_dv   / 100)::bigint, st.tl_tncn_dv,   round(d * st.tl_tncn_dv   / 100)::bigint),
    ('Tổng cộng', h + d, null::numeric,
       (round(h * st.tl_gtgt_hang / 100) + round(d * st.tl_gtgt_dv / 100))::bigint, null::numeric,
       (round(h * st.tl_tncn_hang / 100) + round(d * st.tl_tncn_dv / 100))::bigint);
end $$;

-- S2c-HKD: doanh thu, chi phí hợp lý theo khoản mục, chênh lệch
create or replace function public.hkd_chi_phi(tu date, den date)
returns table (stt integer, chi_tieu text, so_tien bigint)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
declare dt bigint; gv bigint; bh bigint; ql bigint; k bigint;
begin
  perform app.require_perm('xem:soketoan');
  dt := -(app.ps('{5111,5113}', tu, den) + app.ps('{711}', tu, den));
  gv := app.ps('{632}', tu, den); bh := app.ps('{6421}', tu, den); ql := app.ps('{6422}', tu, den); k := app.ps('{811}', tu, den);
  return query values
    (1, 'Doanh thu bán hàng hóa, cung cấp dịch vụ và thu nhập khác', dt),
    (2, 'Chi phí: giá vốn phụ tùng đã bán, đã dùng sửa chữa', gv),
    (3, 'Chi phí: bán hàng, bảo hành', bh),
    (4, 'Chi phí: quản lý (lương, thuê mặt bằng, điện nước, ...)', ql),
    (5, 'Chi phí khác', k),
    (6, 'Tổng chi phí hợp lý', gv + bh + ql + k),
    (7, 'Chênh lệch doanh thu và chi phí', dt - (gv + bh + ql + k));
end $$;

-- S2d-HKD: chi tiết vật liệu, hàng hóa (số lượng và giá trị: đầu kỳ, nhập, xuất, cuối kỳ)
create or replace function public.hkd_kho(tu date, den date)
returns table (ma text, ten text, dvt text, sl_dau numeric, gt_dau bigint, sl_nhap numeric, gt_nhap bigint,
               sl_xuat numeric, gt_xuat bigint, sl_cuoi numeric, gt_cuoi bigint)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
begin
  if not (app.has_perm('xem:soketoan') or app.has_perm('xem:kho')) then perform app.require_perm('xem:soketoan'); end if;
  return query
  with m as (
    select p.id, p.ma, p.ten, p.dvt,
      coalesce(sum(s.sl)      filter (where s.ngay < tu), 0) sd, coalesce(sum(s.gia_tri) filter (where s.ngay < tu), 0) gd,
      coalesce(sum(s.sl)      filter (where s.ngay between tu and den and s.sl > 0), 0) sn,
      coalesce(sum(s.gia_tri) filter (where s.ngay between tu and den and s.sl > 0), 0) gn,
      coalesce(-sum(s.sl)     filter (where s.ngay between tu and den and s.sl < 0), 0) sx,
      coalesce(-sum(s.gia_tri) filter (where s.ngay between tu and den and s.sl < 0), 0) gx
    from parts p left join stock_moves s on s.part_id = p.id and s.ngay <= den
    group by p.id, p.ma, p.ten, p.dvt)
  select m.ma, m.ten, m.dvt, m.sd, m.gd::bigint, m.sn, m.gn::bigint, m.sx, m.gx::bigint, m.sd + m.sn - m.sx, (m.gd + m.gn - m.gx)::bigint
    from m where m.sd <> 0 or m.sn <> 0 or m.sx <> 0 order by m.ma;
end $$;

-- S2e-HKD: chi tiết tiền mặt (111) hoặc tiền gửi ngân hàng (112), có số tồn sau mỗi dòng
create or replace function public.hkd_tien(tk text, tu date, den date)
returns table (stt bigint, ngay date, so_ct text, dien_giai text, thu bigint, chi bigint, ton bigint)
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
declare dau bigint;
begin
  perform app.require_perm('xem:soketoan');
  if tk not in ('111','112') then raise exception 'Chỉ có sổ tiền mặt (111) và tiền gửi (112)'; end if;
  select coalesce(sum(case when l.tk_no = tk then l.so_tien else -l.so_tien end), 0) into dau
    from journal_lines l join journal_entries e on e.id = l.entry_id
   where e.ngay < tu and tk in (l.tk_no, l.tk_co);
  return query
  select 0::bigint, null::date, null::text, 'Số tồn đầu kỳ'::text, null::bigint, null::bigint, dau
  union all
  select row_number() over w, x.ngay, x.so_ct, x.dg, x.thu, x.chi, (dau + sum(x.thu - x.chi) over w)::bigint
    from (select e.ngay, e.so_ct, coalesce(l.dien_giai, e.dien_giai) dg, e.created_at ts, l.id,
                 case when l.tk_no = tk then l.so_tien else 0 end::bigint thu,
                 case when l.tk_co = tk then l.so_tien else 0 end::bigint chi
            from journal_lines l join journal_entries e on e.id = l.entry_id
           where e.ngay between tu and den and tk in (l.tk_no, l.tk_co)) x
  window w as (order by x.ngay, x.ts, x.id)
  order by 1;
end $$;

---------------------------------------------------------------- quyền
revoke execute on function public.set_accounting_mode(jsonb), public.hkd_doanh_thu(date, date), public.hkd_thue_ty_le(date, date),
  public.hkd_chi_phi(date, date), public.hkd_kho(date, date), public.hkd_tien(text, date, date) from public;
grant execute on function public.set_accounting_mode(jsonb), public.hkd_doanh_thu(date, date), public.hkd_thue_ty_le(date, date),
  public.hkd_chi_phi(date, date), public.hkd_kho(date, date), public.hkd_tien(text, date, date) to app_user;
revoke execute on function app.is_hkd(), app.trg_invoice_hkd(), app.trg_no_vat_hkd() from public;
grant execute on function app.is_hkd() to app_user;

-- search_path cố định cho các hàm mới (giống 009)
alter function app.is_hkd() set search_path = public, app, pg_temp;
alter function app.trg_invoice_hkd() set search_path = public, app, pg_temp;
alter function app.trg_no_vat_hkd() set search_path = public, app, pg_temp;
