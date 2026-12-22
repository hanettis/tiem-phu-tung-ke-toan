-- 012 · Chủ tiệm sửa thông tin tiệm in trên hóa đơn: tên, mã số thuế, địa chỉ, ký hiệu hóa đơn, cho bán chịu.
create or replace function public.set_shop_info(p jsonb) returns void
language plpgsql security definer set search_path = public, app, pg_temp as $$
begin
  perform app.require_perm('caidat');
  update shop_settings set
    ten_tiem   = coalesce(nullif(trim(p->>'ten_tiem'), ''), ten_tiem),
    mst        = case when p ? 'mst' then nullif(trim(p->>'mst'), '') else mst end,
    dia_chi    = case when p ? 'dia_chi' then nullif(trim(p->>'dia_chi'), '') else dia_chi end,
    ky_hieu_hd = coalesce(nullif(trim(p->>'ky_hieu_hd'), ''), ky_hieu_hd),
    cho_no     = coalesce((p->>'cho_no')::boolean, cho_no);
end $$;
revoke execute on function public.set_shop_info(jsonb) from public;
grant execute on function public.set_shop_info(jsonb) to app_user;
