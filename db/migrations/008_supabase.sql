-- 008 · Chạy trên Supabase: Supabase mặc định cấp toàn quyền mọi bảng, hàm trong schema public cho anon và authenticated.
-- Bỏ các quyền đó để chỉ còn quyền đã cấp cho app_user (authenticated là thành viên của app_user, xem 001).
-- Trên PostgreSQL thường không có hai vai trò này thì file này không làm gì.
do $$
declare r text;
begin
  foreach r in array array['anon','authenticated'] loop
    if exists (select 1 from pg_roles where rolname = r) then
      execute format('revoke all on all tables in schema public from %I', r);
      execute format('revoke all on all sequences in schema public from %I', r);
      execute format('revoke all on all functions in schema public from %I', r);
      execute format('alter default privileges in schema public revoke all on tables from %I', r);
      execute format('alter default privileges in schema public revoke all on sequences from %I', r);
      execute format('alter default privileges in schema public revoke all on functions from %I', r);
      execute format('revoke all on schema app from %I', r);
    end if;
  end loop;
  revoke execute on all functions in schema public from public;
  -- cấp lại đúng những hàm người dùng được gọi
  grant execute on function public.order_totals(uuid), public.trial_balance(date, date), public.my_profile(),
    public.create_repair_order(jsonb), public.confirm_quote(uuid, text, uuid[]), public.start_repair(uuid, uuid),
    public.confirm_extras(uuid, text, uuid[], uuid[]), public.qc_result(uuid, boolean, text, boolean),
    public.deliver_repair_order(uuid, text, bigint, jsonb), public.cancel_repair_order(uuid, text),
    public.post_sale(jsonb), public.return_sale(uuid, text), public.receive_purchase(jsonb), public.pay_supplier(uuid, bigint, text),
    public.create_cash_voucher(jsonb), public.lock_period(text), public.unlock_period(text), public.set_role_permissions(text, text[]),
    public.create_advance(uuid, bigint, text), public.payroll_preview(text, jsonb), public.close_payroll(text, jsonb),
    public.pay_payroll(text, text), public.close_shift(bigint), public.save_stocktake(jsonb), public.return_to_supplier(uuid, jsonb, text, text),
    public.collect_receivable(text, uuid, bigint, text), public.income_statement(date, date), public.balance_sheet(date)
  to app_user;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'grant app_user to authenticated';
    execute 'grant usage on schema app to authenticated';   -- hàm trong app được gọi từ chính sách phân quyền
  end if;
end $$;
