-- 006 · Phân quyền trong cơ sở dữ liệu. Người dùng chỉ đọc được dữ liệu mà vai trò cho phép,
-- và chỉ sửa trực tiếp được phiếu sửa chữa đang làm dở. Mọi thao tác tiền, kho, sổ đi qua hàm ở 005.

---------------------------------------------------------------- chặn sửa tay các cột do hàm quản lý
create or replace function app.trg_order_guard() returns trigger language plpgsql as $$
begin
  if app.in_fn() then new.updated_at := now(); return new; end if;
  if tg_op = 'INSERT' then raise exception 'Lập phiếu bằng hàm create_repair_order' using errcode = '42501'; end if;
  if old.trang_thai in ('da_giao','huy') then raise exception 'Phiếu đã giao xe hoặc đã hủy, không sửa được' using errcode = '42501'; end if;
  if new.trang_thai is distinct from old.trang_thai or new.xuat_kho_luc is distinct from old.xuat_kho_luc
     or new.giao_luc is distinct from old.giao_luc or new.da_thu is distinct from old.da_thu
     or new.hinh_thuc_tt is distinct from old.hinh_thuc_tt or new.qc is distinct from old.qc or new.so is distinct from old.so then
    raise exception 'Đổi trạng thái phiếu bằng các nút nghiệp vụ, không sửa trực tiếp' using errcode = '42501';
  end if;
  if new.giam_gia is distinct from old.giam_gia and not app.has_perm('giam') then
    raise exception 'Bạn chưa có quyền: giảm giá' using errcode = '42501';
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger order_guard before insert or update on repair_orders for each row execute function app.trg_order_guard();

create or replace function app.trg_line_guard() returns trigger language plpgsql as $$
declare o repair_orders;
begin
  if app.in_fn() then return case when tg_op = 'DELETE' then old else new end; end if;
  select * into o from repair_orders where id = coalesce(new.order_id, old.order_id);
  if o.trang_thai in ('hoan_thanh','da_giao','huy') and not (o.nhanh and o.trang_thai not in ('da_giao','huy')) then
    raise exception 'Phiếu đã xong hoặc đã hủy, không sửa dòng được' using errcode = '42501';
  end if;
  if tg_op = 'INSERT' then
    new.da_xuat := false; new.gia_von := 0; new.lan_xac_nhan := null;
    if o.trang_thai = 'bao_gia' or o.nhanh then new.phat_sinh := false; new.dong_y := null;
    else new.phat_sinh := true; new.dong_y := null;    -- thêm trong lúc sửa: phát sinh, chờ khách đồng ý
    end if;
    return new;
  end if;
  if old.da_xuat or (old.dong_y is not null and o.trang_thai <> 'bao_gia') then
    raise exception 'Dòng "%" khách đã xác nhận hoặc đã xuất kho, không sửa được', old.ten using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' then
    if new.da_xuat is distinct from old.da_xuat or new.gia_von is distinct from old.gia_von
       or new.dong_y is distinct from old.dong_y or new.phat_sinh is distinct from old.phat_sinh or new.order_id <> old.order_id then
      raise exception 'Cột này chỉ đổi qua bước xác nhận của khách' using errcode = '42501';
    end if;
    return new;
  end if;
  return old;
end $$;
create trigger line_guard before insert or update or delete on repair_order_lines for each row execute function app.trg_line_guard();

---------------------------------------------------------------- quyền truy cập bảng
grant usage on schema public to app_user;
grant usage on schema app to app_user;
grant execute on all functions in schema app to app_user;   -- hàm trợ giúp; hàm ghi sổ là security definer
revoke execute on function app.opening_stock(uuid, numeric, bigint, date), app.opening_cash(text, bigint, date),
                           app.journal(date, text, text, text, uuid, jsonb), app.stock_out(uuid, numeric, date, text, text, uuid),
                           app.issue_stock(uuid), app.fn_on(), app.next_invoice_no(text)
  from app_user, public;
grant select on all tables in schema public to app_user;
grant execute on function public.order_totals(uuid), public.trial_balance(date, date), public.my_profile(),
  public.create_repair_order(jsonb), public.confirm_quote(uuid, text, uuid[]), public.start_repair(uuid, uuid),
  public.confirm_extras(uuid, text, uuid[], uuid[]), public.qc_result(uuid, boolean, text, boolean),
  public.deliver_repair_order(uuid, text, bigint, jsonb), public.cancel_repair_order(uuid, text),
  public.post_sale(jsonb), public.return_sale(uuid, text), public.receive_purchase(jsonb), public.pay_supplier(uuid, bigint, text),
  public.create_cash_voucher(jsonb), public.lock_period(text), public.unlock_period(text), public.set_role_permissions(text, text[])
  to app_user;

-- Ghi trực tiếp chỉ ở những chỗ an toàn
grant update (mo_ta, km, kiem_tra, hen_xong, tho_id, giam_gia, ly_do_giam, khach, sdt) on repair_orders to app_user;
grant insert, update, delete on repair_order_lines to app_user;
grant insert, update on customers, vehicles to app_user;
grant insert, update on parts, services, service_parts, suppliers to app_user;
grant delete on service_parts to app_user;
-- Lương, PIN, tài khoản: không cho đọc các cột lương trực tiếp
revoke select on staff from app_user;
grant select (id, ma, ho_ten, cong_viec, role, sdt, nghi_viec) on staff to app_user;

---------------------------------------------------------------- chính sách theo dòng
do $$ declare t text; begin
  foreach t in array array['shop_settings','accounts','roles','permissions','role_permissions','staff','customers','vehicles','suppliers',
    'parts','services','service_parts','doc_counters','invoice_series','repair_orders','repair_order_lines','repair_order_events','sales',
    'sale_lines','invoices','invoice_lines','purchases','purchase_lines','supplier_payments','cash_vouchers','period_locks',
    'journal_entries','journal_lines','stock_moves'] loop
    execute format('alter table %I enable row level security', t);
  end loop;
end $$;

-- Ai đăng nhập cũng đọc được danh mục chung
create policy doc_chung on shop_settings    for select using (app.me() is not null);
create policy doc_chung on accounts         for select using (app.me() is not null);
create policy doc_chung on roles            for select using (app.me() is not null);
create policy doc_chung on permissions      for select using (app.me() is not null);
create policy doc_chung on role_permissions for select using (app.me() is not null);
create policy doc_chung on staff            for select using (app.me() is not null);
create policy doc_chung on parts            for select using (app.me() is not null);
create policy doc_chung on services         for select using (app.me() is not null);
create policy doc_chung on service_parts    for select using (app.me() is not null);
create policy doc_chung on suppliers        for select using (app.me() is not null);

-- Sửa danh mục: cần quyền sửa giá; thủ kho được thêm hàng mới và nhà cung cấp mới khi nhập
create policy sua_gia  on parts    for update using (app.has_perm('gia')) with check (app.has_perm('gia'));
create policy them_hang on parts   for insert with check (app.has_perm('gia') or app.has_perm('nhapkho'));
create policy sua      on services for all using (app.has_perm('gia')) with check (app.has_perm('gia'));
create policy sua      on service_parts for all using (app.has_perm('gia')) with check (app.has_perm('gia'));
create policy them_ncc on suppliers for insert with check (app.has_perm('nhapkho') or app.has_perm('thuchi'));
create policy sua_ncc  on suppliers for update using (app.has_perm('nhapkho') or app.has_perm('thuchi'));

-- Khách hàng, xe
create policy doc on customers for select using (app.has_perm('xem:khach') or app.has_perm('xem:xuong') or app.has_perm('xem:ban') or app.has_perm('xem:hoadon') or app.has_perm('xem:tracuu'));
create policy ghi on customers for insert with check (app.has_perm('xem:khach') or app.has_perm('xem:xuong') or app.has_perm('xem:ban'));
create policy sua on customers for update using (app.has_perm('xem:khach') or app.has_perm('xem:xuong') or app.has_perm('xem:ban'));
create policy doc on vehicles  for select using (app.has_perm('xem:khach') or app.has_perm('xem:xuong') or app.has_perm('xem:tracuu'));
create policy ghi on vehicles  for insert with check (app.has_perm('xem:khach') or app.has_perm('xem:xuong'));
create policy sua on vehicles  for update using (app.has_perm('xem:khach') or app.has_perm('xem:xuong'));

-- Phiếu sửa chữa: thợ chỉ thấy xe giao cho mình
create or replace function app.can_see_order(o repair_orders) returns boolean language sql stable security definer set search_path = public, app as $$
  select (app.has_perm('xem:xuong') or app.has_perm('xem:tracuu') or app.has_perm('xem:hoadon'))
     and (app.my_role() <> 'tho' or o.tho_id = app.me())
$$;
create policy doc on repair_orders for select using (app.can_see_order(repair_orders));
create policy sua on repair_orders for update using (app.has_perm('xem:xuong') and app.can_see_order(repair_orders));
create policy doc on repair_order_lines  for select using (exists (select 1 from repair_orders o where o.id = order_id));
create policy ghi on repair_order_lines  for insert with check (app.has_perm('xem:xuong') and exists (select 1 from repair_orders o where o.id = order_id));
create policy sua on repair_order_lines  for update using (app.has_perm('xem:xuong') and exists (select 1 from repair_orders o where o.id = order_id));
create policy xoa on repair_order_lines  for delete using (app.has_perm('xem:xuong') and exists (select 1 from repair_orders o where o.id = order_id));
create policy doc on repair_order_events for select using (exists (select 1 from repair_orders o where o.id = order_id));

-- Bán quầy, hóa đơn
create policy doc on sales      for select using (app.has_perm('xem:ban') or app.has_perm('xem:hoadon') or app.has_perm('xem:congno'));
create policy doc on sale_lines for select using (exists (select 1 from sales s where s.id = sale_id));
create policy doc on invoices      for select using (app.has_perm('xem:hoadon'));
create policy doc on invoice_lines for select using (exists (select 1 from invoices i where i.id = invoice_id));

-- Kho, mua hàng, công nợ
create policy doc on purchases         for select using (app.has_perm('xem:kho') or app.has_perm('xem:congno'));
create policy doc on purchase_lines    for select using (exists (select 1 from purchases p where p.id = purchase_id));
create policy doc on stock_moves       for select using (app.has_perm('xem:kho') or app.has_perm('xem:soketoan'));
create policy doc on supplier_payments for select using (app.has_perm('xem:congno'));
create policy doc on cash_vouchers     for select using (app.has_perm('xem:congno') or app.has_perm('xem:soketoan'));

-- Sổ sách
create policy doc on journal_entries for select using (app.has_perm('xem:soketoan') or app.has_perm('xem:bctc'));
create policy doc on journal_lines   for select using (app.has_perm('xem:soketoan') or app.has_perm('xem:bctc'));
create policy doc on period_locks    for select using (app.me() is not null);
-- doc_counters, invoice_series: không có chính sách nên người dùng không đọc được; hàm vẫn dùng được.
