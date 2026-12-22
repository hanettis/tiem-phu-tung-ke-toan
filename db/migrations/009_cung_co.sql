-- 009 · Củng cố theo cảnh báo bảo mật của Supabase.
-- 1. Mọi hàm trong schema public và app dùng search_path cố định, không bị người gọi đổi được.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public','app') and p.prokind = 'f'
      and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  loop
    execute format('alter function %s set search_path = public, app, pg_temp', f.sig);
  end loop;
end $$;

-- 2. View đối chiếu kho chạy theo quyền của người xem, không theo quyền người tạo.
alter view stock_check set (security_invoker = on);

-- 3. doc_counters và invoice_series chỉ được ghi qua hàm máy chủ: bật RLS, không có chính sách nào là cố ý.
comment on table doc_counters   is 'Chỉ hàm máy chủ ghi. RLS bật, không có chính sách là cố ý.';
comment on table invoice_series is 'Chỉ hàm máy chủ ghi. RLS bật, không có chính sách là cố ý.';
