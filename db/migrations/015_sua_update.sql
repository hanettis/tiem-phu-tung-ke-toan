-- 015 · Supabase bật safeupdate: câu UPDATE hay DELETE không có WHERE bị chặn khi gọi qua API.
-- Thêm WHERE cho hai hàm sửa cài đặt tiệm (bảng shop_settings chỉ có một dòng).
create or replace function public.set_shop_info(p jsonb) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
begin
  perform app.require_perm('caidat');
  update shop_settings set
    ten_tiem   = coalesce(nullif(trim(p->>'ten_tiem'), ''), ten_tiem),
    mst        = case when p ? 'mst' then nullif(trim(p->>'mst'), '') else mst end,
    dia_chi    = case when p ? 'dia_chi' then nullif(trim(p->>'dia_chi'), '') else dia_chi end,
    ky_hieu_hd = coalesce(nullif(trim(p->>'ky_hieu_hd'), ''), ky_hieu_hd),
    cho_no     = coalesce((p->>'cho_no')::boolean, cho_no)
  where true;
end $$;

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
    tl_tncn_dv       = coalesce((p->>'tl_tncn_dv')::numeric, tl_tncn_dv)
  where true;
end $$;
