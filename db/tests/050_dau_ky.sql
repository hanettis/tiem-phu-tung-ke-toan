-- Kiểm tra nhập số dư đầu kỳ. Chạy sau cùng: dữ liệu thử của các file trước đã là nghiệp vụ thật nên trước hết kiểm tra bị khóa,
-- rồi xóa sổ cái và thẻ kho để giả lập một tiệm mới chưa ghi sổ.
\set ON_ERROR_STOP 1
reset role;
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select t.loi($$select public.set_opening_balances('{"tien_mat":1000}')$$, 'đã bắt đầu ghi sổ', 'Đã có nghiệp vụ thì không sửa số đầu kỳ được');
select t.ok((public.opening_status()->>'da_bat_dau')::boolean, 'Màn hình biết tiệm đã bắt đầu ghi sổ');
select t.la('a0000000-0000-0000-0000-000000000003');
select t.loi($$select public.opening_status()$$, 'Chỉ Admin', 'Thu ngân không xem, không nhập số đầu kỳ');
reset role;

truncate journal_entries, stock_moves cascade;
delete from period_locks;
update parts set ton = 0, gia_tri_ton = 0;

set role app_user;
select t.la('a0000000-0000-0000-0000-000000000003');
select t.loi($$select public.set_opening_balances('{"tien_mat":1000}')$$, 'Chỉ Admin', 'Thu ngân không nhập số đầu kỳ được');
select t.la('a0000000-0000-0000-0000-000000000001');
select t.ok(not (public.opening_status()->>'da_bat_dau')::boolean, 'Tiệm mới: được nhập số đầu kỳ');
select t.loi($$select public.set_opening_balances('{"lines":[{"ma":"X1","ten":"A","sl":1},{"ma":"x1","ten":"B","sl":1}]}')$$, 'trùng', 'Báo mã hàng trùng');
select t.loi($$select public.set_opening_balances('{"lines":[{"ma":"MOI-1","sl":1,"gia_von":10}]}')$$, 'cần nhập tên', 'Hàng mới phải có tên');
select t.loi($$select public.set_opening_balances('{"lines":[{"ma":"MOI-1","ten":"A","sl":-1}]}')$$, 'không được âm', 'Không nhận số lượng âm');
select t.loi(format($$select public.set_opening_balances('{"ngay":"%s"}')$$, current_date + 1), 'sau hôm nay', 'Không nhận ngày đầu kỳ ở tương lai');

select public.set_opening_balances(jsonb_build_object('ngay', current_date - 1, 'tien_mat', 5000000, 'ngan_hang', 20000000, 'lines', jsonb_build_array(
  jsonb_build_object('ma', (select ma from parts where id = '20000000-0000-0000-0000-000000000001'), 'sl', 10, 'gia_von', 80000),
  jsonb_build_object('ma', 'LOC-GIO-01', 'ten', 'Lọc gió', 'dvt', 'cái', 'nhom', 'Lọc', 'gia_ban', 120000, 'sl', 24, 'gia_von', 85000))));
select t.ok((select ton = 24 and gia_tri_ton = 2040000 and gia_ban = 120000 and dvt = 'cái' from parts where ma = 'LOC-GIO-01'), 'Hàng mới được tạo kèm tồn đầu kỳ');
select t.ok((select ton = 10 and gia_tri_ton = 800000 from parts where id = '20000000-0000-0000-0000-000000000001'), 'Hàng có sẵn nhận tồn đầu kỳ');
select t.ok((select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '156') = 2840000, 'TK 156 bằng giá trị kho');
select t.ok((select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '111') = 5000000
        and (select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '112') = 20000000, 'Tiền mặt, ngân hàng đầu kỳ đúng');
select t.ok((select sum(ps_no) = sum(ps_co) from public.trial_balance(current_date - 5, current_date)), 'Sổ cân sau khi nhập đầu kỳ');

-- Nhập sai rồi lưu lại: thay toàn bộ, không cộng dồn
select public.set_opening_balances(jsonb_build_object('ngay', current_date - 1, 'tien_mat', 3000000, 'lines', jsonb_build_array(
  jsonb_build_object('ma', 'loc-gio-01', 'sl', 12, 'gia_von', 85000))));
select t.ok((select ton = 12 and gia_tri_ton = 1020000 from parts where ma = 'LOC-GIO-01')
        and (select ton = 0 from parts where id = '20000000-0000-0000-0000-000000000001'), 'Lưu lại thì thay số cũ, không cộng dồn');
select t.ok((select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '156') = 1020000
        and coalesce((select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '112'), 0) = 0, 'Sổ cái theo số mới');
select t.ok((select (s->>'tien_mat')::bigint = 3000000 and jsonb_array_length(s->'lines') = 1 and (s->'lines'->0->>'gia_von')::bigint = 85000
            from public.opening_status() s), 'Màn hình đọc lại đúng số đầu kỳ');

-- Bán một món: tiệm bắt đầu ghi sổ, số đầu kỳ bị khóa
select public.post_sale(jsonb_build_object('hinh_thuc', 'tien_mat', 'lines', jsonb_build_array(
  jsonb_build_object('part_id', (select id from parts where ma = 'LOC-GIO-01'), 'sl', 1))));
select t.ok((select ton = 11 and gia_tri_ton = 935000 from parts where ma = 'LOC-GIO-01'), 'Bán hàng trừ kho theo giá vốn đầu kỳ');
select t.loi($$select public.set_opening_balances('{"tien_mat":1}')$$, 'đã bắt đầu ghi sổ', 'Bán hàng xong thì khóa số đầu kỳ');
reset role;
-- Supabase chặn UPDATE, DELETE không có WHERE: thử bật cơ chế tương tự nếu máy có safeupdate
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select public.set_shop_info('{"ten_tiem":"Tiệm thử","mst":"0312345678"}');
select public.set_accounting_mode('{"tl_gtgt_hang":1}');
select t.ok((select ten_tiem = 'Tiệm thử' and mst = '0312345678' from shop_settings), 'Lưu thông tin tiệm, chế độ thuế được');
reset role;
select t.ok(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
    lateral regexp_matches(p.prosrc, '(update\s+\w+\s+set[^;]*;|delete\s+from\s+\w+\s*;)', 'gi') m
  where n.nspname in ('public','app') and m[1] !~* '\mwhere\M'),
  'Mọi câu UPDATE, DELETE trong hàm máy chủ đều có WHERE (Supabase chặn câu thiếu WHERE)');
-- Số điện thoại khách chỉ giữ chữ số; nhập có khoảng trắng vẫn nhận ra khách cũ
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select public.create_repair_order('{"nhanh":true,"sdt":"0988 777 666","khach":"Anh Tư","lines":[{"loai":"cong","ten":"Vá săm","sl":1,"gia":20000}]}');
select public.create_repair_order('{"nhanh":true,"sdt":"0988777666","lines":[{"loai":"cong","ten":"Bơm hơi","sl":1,"gia":5000}]}');
select t.ok((select count(*) = 1 and min(ten) = 'Anh Tư' from customers where sdt = '0988777666'), 'Sửa nhanh có SĐT: lưu khách mới, lần sau nhận ra khách cũ');
select t.ok((select count(*) = 2 from repair_orders where sdt = '0988777666'), 'Phiếu lưu SĐT chỉ gồm chữ số');
select t.ok((select count(*) = 1 from repair_order_lines l join repair_orders o on o.id = l.order_id
            where o.sdt = '0988777666' and l.loai = 'cong' and l.ten = 'Bơm hơi' and l.service_id is null), 'Ghi việc tự do (không có trong danh mục) thành tiền công');
reset role;
-- Bảng chi phí khi nhập hàng: số tiền gồm VAT hoặc chưa gồm VAT, cộng hết vào giá vốn (hộ kinh doanh)
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select public.receive_purchase(jsonb_build_object('hinh_thuc', 'tien_mat', 'lines', jsonb_build_array(
    jsonb_build_object('part_id', (select id from parts where ma = 'LOC-GIO-01'), 'sl', 10, 'gia', 50000)),
  'costs', jsonb_build_array(
    jsonb_build_object('cost_type_id', (select id from cost_types where ten = 'Vận chuyển'), 'ten', 'Xe chở hàng', 'so_tien', 55000, 'gom_vat', true, 'vat_pct', 10),
    jsonb_build_object('cost_type_id', (select id from cost_types where ten = 'Bốc xếp'), 'so_tien', 100000, 'gom_vat', false, 'vat_pct', 8))));
select t.ok((select chi_phi = 163000 from purchases order by so desc limit 1), 'Chi phí nhập = tổng thành tiền (55.000 gồm VAT + 100.000 chưa VAT 8%)');
select t.ok((select count(*) = 2 and sum(tien_vat) = 13000 and min(ten) = 'Bốc xếp' from purchase_costs
            where purchase_id = (select id from purchases order by so desc limit 1)), 'Lưu chi tiết từng dòng chi phí, tách tiền VAT');
select t.ok((select gia_tri_ton = 935000 + 500000 + 163000 from parts where ma = 'LOC-GIO-01'), 'Chi phí cộng vào giá vốn hàng nhập');
select t.ok((select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '156')
           = (select sum(gia_tri_ton) from parts), 'TK 156 vẫn bằng giá trị kho');
select t.loi($$select public.receive_purchase('{"lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":1,"gia":1}],"costs":[{"so_tien":-5}]}')$$,
  'không được âm', 'Không nhận chi phí âm');
reset role;
-- Đang sửa vẫn bỏ được dòng: phụ tùng đã xuất nhập lại kho, không tính tiền
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select public.create_repair_order(jsonb_build_object('bien_so', '59K1-777.77', 'khach', 'Anh Bảy', 'lines', jsonb_build_array(
  jsonb_build_object('loai', 'pt', 'part_id', (select id from parts where ma = 'LOC-GIO-01'), 'sl', 2, 'gia', 90000),
  jsonb_build_object('loai', 'cong', 'ten', 'Công thay lọc', 'sl', 1, 'gia', 30000)))) as bd \gset
select public.confirm_quote(:'bd', 'tai_cho', '{}');
select ton as ton0 from parts where ma = 'LOC-GIO-01' \gset
select public.start_repair(:'bd', null);
select t.ok((select ton from parts where ma = 'LOC-GIO-01') = :ton0 - 2, 'Bắt đầu sửa xuất 2 lọc gió');
select public.remove_repair_line((select id from repair_order_lines where order_id = :'bd' and loai = 'pt'), 'Khách đổi ý');
select t.ok((select ton from parts where ma = 'LOC-GIO-01') = :ton0, 'Bỏ dòng thì nhập lại kho');
select t.ok((select pt = 0 and cong = 30000 from public.order_totals(:'bd')), 'Dòng bị bỏ không tính tiền');
select t.ok((select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '156')
           = (select sum(gia_tri_ton) from parts), 'TK 156 vẫn bằng giá trị kho sau khi bỏ dòng');
select t.loi(format($$select public.remove_repair_line(%L)$$, (select id from repair_order_lines where order_id = :'bd' and loai = 'pt')), 'đã bỏ', 'Không bỏ một dòng hai lần');
select public.cancel_repair_order(:'bd', 'thử hủy');
select t.ok((select ton from parts where ma = 'LOC-GIO-01') = :ton0 and (select du_cuoi_ky from public.trial_balance(current_date - 5, current_date) where so_tk = '156')
           = (select sum(gia_tri_ton) from parts), 'Hủy phiếu sau khi bỏ dòng: kho và sổ vẫn khớp');
reset role;
-- Phụ tùng thuộc công việc: lập phiếu với "cha", bỏ công việc thì bỏ luôn phụ tùng của nó
set role app_user;
select t.la('a0000000-0000-0000-0000-000000000001');
select public.create_repair_order(jsonb_build_object('bien_so', '59K1-888.88', 'khach', 'Chị Tư', 'lines', jsonb_build_array(
  jsonb_build_object('loai', 'cong', 'ten', 'Thay lọc gió', 'sl', 1, 'gia', 30000),
  jsonb_build_object('loai', 'pt', 'part_id', (select id from parts where ma = 'LOC-GIO-01'), 'sl', 1, 'gia', 90000, 'cha', 0),
  jsonb_build_object('loai', 'cong', 'ten', 'Rửa xe', 'sl', 1, 'gia', 20000)))) as cg \gset
select t.ok((select thuoc_dong = (select id from repair_order_lines where order_id = :'cg' and ten = 'Thay lọc gió')
             from repair_order_lines where order_id = :'cg' and loai = 'pt'), 'Phụ tùng ghi nhớ thuộc công việc nào');
select t.ok((select count(*) = 0 from repair_order_lines where order_id = :'cg' and ten = 'Rửa xe' and thuoc_dong is not null), 'Việc khác không bị gắn nhầm');
select public.confirm_quote(:'cg', 'tai_cho', '{}');
select ton as ton1 from parts where ma = 'LOC-GIO-01' \gset
select public.start_repair(:'cg', null);
select public.remove_repair_line((select id from repair_order_lines where order_id = :'cg' and ten = 'Thay lọc gió'), 'Khách đổi ý');
select t.ok((select count(*) = 2 from repair_order_lines where order_id = :'cg' and dong_y = false), 'Bỏ công việc thì bỏ luôn phụ tùng của nó');
select t.ok((select ton from parts where ma = 'LOC-GIO-01') = :ton1 and (select pt = 0 and cong = 20000 from public.order_totals(:'cg')), 'Phụ tùng nhập lại kho, chỉ còn tính rửa xe');
reset role;
