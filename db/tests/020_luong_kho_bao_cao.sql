-- Kiểm tra phần lương, chốt ca, kiểm kê, trả hàng nhà cung cấp, bảo hành, thu nợ, báo cáo. Chạy sau 010.
\set ON_ERROR_STOP 1
reset role;
update staff set luong_cb = 6000000, phu_cap = 600000, hoa_hong = 12, dong_bh = true where ho_ten = 'Thợ Minh';
update staff set luong_cb = 5500000, phu_cap = 500000 where ho_ten = 'Chị Lan';
update staff set luong_cb = 8000000 where ho_ten = 'Chị Hoa';
\set CHU      '10000000-0000-0000-0000-000000000001'
\set CV       '10000000-0000-0000-0000-000000000002'
\set THUNGAN  '10000000-0000-0000-0000-000000000003'
\set MINH     '10000000-0000-0000-0000-000000000004'
\set KHO      '10000000-0000-0000-0000-000000000006'
\set KETOAN   '10000000-0000-0000-0000-000000000007'
set role app_user;

-- ===== Lương =====
select t.la(:'THUNGAN');
select t.loi($$select * from public.payroll_preview(to_char(current_date,'YYYY-MM'))$$, 'nhân sự', 'Thu ngân không xem được bảng lương');
select t.la(:'KETOAN');
select public.create_advance('00000000-0000-0000-0000-000000000004', 1000000, 'tien_mat');
select t.ok((select tien_cong from public.payroll_preview(to_char(current_date,'YYYY-MM')) where ho_ten = 'Thợ Minh') = 90000,
  'Tiền công thợ Minh làm trong tháng: 90.000', (select tien_cong::text from public.payroll_preview(to_char(current_date,'YYYY-MM')) where ho_ten = 'Thợ Minh'));
select t.ok((select thuc_linh from public.payroll_preview(to_char(current_date,'YYYY-MM'), '{"00000000-0000-0000-0000-000000000004":{"cong":24,"thuong":200000}}') where ho_ten = 'Thợ Minh')
  = round(6000000*24/26.0) + 600000 + 10800 + 200000 - 630000 - 1000000,
  'Lương thợ Minh: lương theo công + phụ cấp + hoa hồng 12% + thưởng - bảo hiểm 10,5% - tạm ứng');
select public.close_payroll(to_char(current_date,'YYYY-MM'), '{"00000000-0000-0000-0000-000000000004":{"cong":24,"thuong":200000}}');
select t.loi($$select public.close_payroll(to_char(current_date,'YYYY-MM'))$$, 'đã chốt', 'Không chốt lương hai lần');
select public.pay_payroll(to_char(current_date,'YYYY-MM'), 'chuyen_khoan');
reset role;
select t.ok(app.so_du('334') = 0, 'Trả lương xong thì TK 334 về 0', app.so_du('334')::text);
select t.ok(app.so_du('141') = 0, 'Tạm ứng đã trừ hết vào lương');
set role app_user;

-- ===== Chốt ca =====
select t.la(:'THUNGAN');
reset role; select app.so_du('111') as quy \gset
set role app_user; select t.la(:'THUNGAN');
select public.close_shift(:quy - 20000) as ca \gset
select t.ok((:'ca'::jsonb->>'chenh')::bigint = -20000, 'Chốt ca thiếu 20.000');
reset role;
select t.ok(app.so_du('1381') = 20000 and app.so_du('111') = :quy - 20000, 'Tiền thiếu ghi vào TK 1381 chờ xử lý');
set role app_user;

-- ===== Kiểm kê =====
select t.la(:'KHO');
select public.save_stocktake('[{"part_id":"20000000-0000-0000-0000-000000000003","thuc_te":8},{"part_id":"20000000-0000-0000-0000-000000000004","thuc_te":30}]');
select t.ok((select ton from parts where ma = 'DAU-PHANH') = 8 and (select ton from parts where ma = 'MIENG-VA') = 30, 'Kiểm kê chỉnh tồn theo số đếm');

-- ===== Trả hàng nhà cung cấp =====
select id as pn from purchases order by so limit 1 \gset
select public.return_to_supplier(:'pn', '[{"part_id":"20000000-0000-0000-0000-000000000001","sl":2}]', 'tru_no', 'Hàng lỗi');
select t.ok((select tra_hang_tru_no from purchases where id = :'pn') = 187000, 'Trả 2 chai nhớt lỗi, trừ nợ 170.000 + VAT = 187.000');
select t.loi(format($$select public.return_to_supplier(%L, '[{"part_id":"20000000-0000-0000-0000-000000000001","sl":9}]', 'tien_mat')$$, :'pn'), 'nhiều hơn số đã nhập', 'Không trả quá số đã nhập');
select t.la(:'KETOAN');
select t.loi(format($$select public.pay_supplier(%L, 300000, 'tien_mat')$$, :'pn'), 'lớn hơn số còn nợ', 'Số nợ nhà cung cấp đã trừ phần trả hàng');
select public.pay_supplier(:'pn', 298000, 'tien_mat');
select t.ok((select app.purchase_debt(p) from purchases p where id = :'pn') = 0, 'Trả hết nợ nhà cung cấp');

-- ===== Bảo hành 0 đồng =====
select t.la(:'CV');
select id as don_cu from repair_orders where bien_so = '59X1-112.23' \gset
select public.create_repair_order(format('{"bien_so":"59X1-112.23","bao_hanh_cua":"%s","lines":[{"loai":"pt","part_id":"20000000-0000-0000-0000-000000000002","sl":1,"gia":0},{"loai":"cong","ten":"Thay lại má phanh","sl":1,"gia":0}]}', :'don_cu')::jsonb) as bh \gset
select public.confirm_quote(:'bh', 'Tại chỗ');
select public.start_repair(:'bh', '00000000-0000-0000-0000-000000000004');
select public.qc_result(:'bh', true);
select t.la(:'THUNGAN');
select public.deliver_repair_order(:'bh', 'tien_mat') is null as khong_hd \gset
select t.ok(:'khong_hd'::boolean, 'Bảo hành 0 đồng không ra hóa đơn');
reset role;
select t.ok((select sum(jl.so_tien) from journal_lines jl join journal_entries e on e.id = jl.entry_id where e.ref_id = :'bh' and jl.tk_no = '6421') = 100000,
  'Phụ tùng bảo hành ghi vào chi phí bán hàng 6421');
set role app_user;

-- ===== Bán chịu, thu nợ =====
reset role; update shop_settings set cho_no = true; set role app_user;
select t.la(:'THUNGAN');
select public.post_sale('{"khach":"Gara Minh Long","loai_gia":"si","hinh_thuc":"ghi_no","lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":2}]}') as chiu \gset
select t.ok((:'chiu'::jsonb->>'tong')::bigint = 242000, 'Gara mua giá sỉ: 2 × 110.000 + VAT = 242.000');
select t.ok((select con_no from receivables where id = (:'chiu'::jsonb->>'sale_id')::uuid) = 242000, 'Ghi nợ khách');
select public.collect_receivable('ban_quay', (:'chiu'::jsonb->>'sale_id')::uuid, 142000, 'chuyen_khoan');
select t.ok((select con_no from receivables where id = (:'chiu'::jsonb->>'sale_id')::uuid) = 100000, 'Thu nợ một phần, còn 100.000');
select t.loi(format($$select public.collect_receivable('ban_quay', %L, 200000)$$, :'chiu'::jsonb->>'sale_id'), 'lớn hơn số còn nợ', 'Không thu quá số nợ');

-- ===== Báo cáo tài chính =====
select t.la(:'KETOAN');
select t.ok((select so_tien from public.income_statement(current_date - 60, current_date) where stt = 1) > 0, 'Kế toán xem được báo cáo kết quả kinh doanh');
select t.ok((select so_tien from public.balance_sheet(current_date) where stt = 10) = (select so_tien from public.balance_sheet(current_date) where stt = 20),
  'Bảng cân đối kế toán: tổng tài sản bằng tổng nguồn vốn',
  (select string_agg(chi_tieu || '=' || so_tien, '; ' order by stt) from public.balance_sheet(current_date)));
select t.ok((select so_tien from public.balance_sheet(current_date) where stt = 16) = (select so_tien from public.income_statement(current_date - 60, current_date) where stt = 9),
  'Lợi nhuận chưa phân phối bằng lợi nhuận trong báo cáo kết quả kinh doanh');
select t.la(:'THUNGAN');
select t.ok((select so_tien from public.income_statement(current_date - 60, current_date) where stt = 1) = 0, 'Thu ngân không thấy số liệu báo cáo tài chính');

reset role;
select t.ok((select so_du_156 = gia_tri_ton_kho from stock_check), 'Cuối cùng: số dư TK 156 vẫn bằng giá trị tồn kho', (select so_du_156 || ' / ' || gia_tri_ton_kho from stock_check));
select t.ok((select sum(du_cuoi_ky) from public.trial_balance(current_date - 60, current_date)) = 0, 'Cuối cùng: sổ vẫn cân');
