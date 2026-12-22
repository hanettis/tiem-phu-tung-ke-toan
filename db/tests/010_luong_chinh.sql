-- Kiểm tra luồng chính với dữ liệu mẫu. Chạy bằng db/test.sh trên cơ sở dữ liệu trống.
\set ON_ERROR_STOP 1
reset role;

-- ===== Dữ liệu mẫu (quản trị viên tạo) =====
insert into staff (id, ho_ten, cong_viec, role, auth_user_id) values
 ('00000000-0000-0000-0000-000000000001','Chủ tiệm','chu','chu','10000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-000000000002','Anh Khang','tiepnhan','tiepnhan','10000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003','Chị Lan','ban','thungan','10000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004','Thợ Minh','tho','tho','10000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000005','Thợ Tuấn','tho','tho','10000000-0000-0000-0000-000000000005'),
 ('00000000-0000-0000-0000-000000000006','Anh Phúc','kho','kho','10000000-0000-0000-0000-000000000006'),
 ('00000000-0000-0000-0000-000000000007','Chị Hoa','ketoan','ketoan','10000000-0000-0000-0000-000000000007'),
 ('00000000-0000-0000-0000-000000000008','Anh Bảo','ql','quanly','10000000-0000-0000-0000-000000000008');

insert into parts (id, ma, ten, dvt, nhom, gia_ban, gia_si) values
 ('20000000-0000-0000-0000-000000000001','NHOT-1L','Nhớt 1 lít','chai','Dầu nhớt',120000,110000),
 ('20000000-0000-0000-0000-000000000002','MP-TR','Má phanh trước','bộ','Phanh',160000,150000),
 ('20000000-0000-0000-0000-000000000003','DAU-PHANH','Dầu phanh','chai','Phanh',50000,45000),
 ('20000000-0000-0000-0000-000000000004','MIENG-VA','Miếng vá săm','miếng','Vật tư',10000,9000);
select app.opening_stock('20000000-0000-0000-0000-000000000001', 20, 1600000, current_date - 40);
select app.opening_stock('20000000-0000-0000-0000-000000000002', 10, 1000000, current_date - 40);
select app.opening_stock('20000000-0000-0000-0000-000000000003', 10,  300000, current_date - 40);
select app.opening_stock('20000000-0000-0000-0000-000000000004', 50,  150000, current_date - 40);
select app.opening_cash('111', 20000000, current_date - 40);

insert into services (id, ma, ten, gia, nhom) values
 ('30000000-0000-0000-0000-000000000001','C-NHOT','Thay nhớt',30000,'Bảo dưỡng'),
 ('30000000-0000-0000-0000-000000000002','C-PHANH','Thay má phanh',50000,'Phanh'),
 ('30000000-0000-0000-0000-000000000003','C-VA','Vá săm',20000,'Sửa nhỏ');
insert into service_parts values
 ('30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',1),
 ('30000000-0000-0000-0000-000000000003','20000000-0000-0000-0000-000000000004',1);
insert into suppliers (id, ten) values ('40000000-0000-0000-0000-000000000001','Công ty Dầu nhớt Sài Gòn');

-- Biến tiện dùng
\set CHU      '10000000-0000-0000-0000-000000000001'
\set CV       '10000000-0000-0000-0000-000000000002'
\set THUNGAN  '10000000-0000-0000-0000-000000000003'
\set MINH     '10000000-0000-0000-0000-000000000004'
\set TUAN     '10000000-0000-0000-0000-000000000005'
\set KHO      '10000000-0000-0000-0000-000000000006'
\set KETOAN   '10000000-0000-0000-0000-000000000007'
\set QUANLY   '10000000-0000-0000-0000-000000000008'

set role app_user;

-- ===== 1. Tiếp nhận, báo giá =====
select t.la(:'CV');
select public.create_repair_order('{"bien_so":"59x1-112.23","khach":"Chị Mai","sdt":"0909999000","xe":"Honda Lead","km":18900,"mo_ta":"Phanh sau yếu, muốn thay nhớt",
  "lines":[{"service_id":"30000000-0000-0000-0000-000000000001"},{"service_id":"30000000-0000-0000-0000-000000000002"},
           {"loai":"pt","part_id":"20000000-0000-0000-0000-000000000002","sl":1}]}'::jsonb) as don \gset
select t.ok((select count(*) from repair_order_lines where order_id = :'don') = 4, 'Báo giá có 4 dòng, dịch vụ thay nhớt tự kèm nhớt');
select t.ok((select bien_so from repair_orders where id = :'don') = '59X1-112.23', 'Biển số viết hoa');
select t.ok((select count(*) from vehicles where bien_so = '59X1-112.23') = 1 and (select count(*) from customers where sdt = '0909999000') = 1, 'Tự lưu khách và xe');
update repair_orders set kiem_tra = '{"km":18900,"xang":"1/2","tinh_trang":"Trầy yếm trái"}' where id = :'don';
select t.ok((select kiem_tra->>'xang' from repair_orders where id = :'don') = '1/2', 'Lưu biên bản kiểm tra xe');
select t.loi(format($$update repair_orders set trang_thai = 'da_giao' where id = %L$$, :'don'), 'permission denied', 'Không tự đổi trạng thái phiếu được');

-- Khách từ chối thay nhớt (dòng công và dòng nhớt)
select array_agg(id) as tu_choi from repair_order_lines where order_id = :'don' and (ten = 'Thay nhớt' or part_id = '20000000-0000-0000-0000-000000000001') \gset
select public.confirm_quote(:'don', 'Zalo', :'tu_choi'::uuid[]);
select t.ok((select trang_thai from repair_orders where id = :'don') = 'da_duyet', 'Khách xác nhận báo giá');
select t.ok((select tong from public.order_totals(:'don')) = 231000, 'Tổng sau khi khách từ chối: 210.000 + VAT = 231.000', (select tong::text from public.order_totals(:'don')));
select t.loi(format($$update repair_order_lines set gia = 1 where order_id = %L and dong_y$$, :'don'), 'không sửa được', 'Không sửa dòng khách đã xác nhận');

-- ===== 2. Sửa, phát sinh =====
select public.start_repair(:'don', '00000000-0000-0000-0000-000000000004');
select t.ok((select ton from parts where ma = 'MP-TR') = 9, 'Bắt đầu sửa thì xuất kho má phanh');
select t.ok((select ton from parts where ma = 'NHOT-1L') = 20, 'Nhớt khách từ chối không xuất kho');

select t.la(:'TUAN');
select t.ok((select count(*) from repair_orders) = 0, 'Thợ Tuấn không thấy xe của thợ Minh');
select t.la(:'MINH');
select t.ok((select count(*) from repair_orders) = 1, 'Thợ Minh thấy xe được giao');
select t.loi(format($$update repair_orders set giam_gia = 50000 where id = %L$$, :'don'), 'giảm giá', 'Thợ không tự giảm giá được');
insert into repair_order_lines (order_id, stt, loai, part_id, ten, sl, gia, ly_do_ps)
  values (:'don', 10, 'pt', '20000000-0000-0000-0000-000000000003', 'Dầu phanh', 1, 50000, 'Dầu phanh bẩn');
insert into repair_order_lines (order_id, stt, loai, ten, sl, gia, ly_do_ps)
  values (:'don', 11, 'cong', 'Thay dầu phanh', 1, 40000, 'Dầu phanh bẩn');
select t.ok((select count(*) from repair_order_lines where order_id = :'don' and phat_sinh and dong_y is null) = 2, 'Dòng thêm lúc sửa thành phát sinh, chờ khách');
select t.ok((select tong from public.order_totals(:'don')) = 231000, 'Phát sinh chưa được khách đồng ý thì chưa tính tiền');
select t.ok((select ton from parts where ma = 'DAU-PHANH') = 10, 'Phát sinh chưa đồng ý thì chưa xuất kho');
select t.loi(format($$select public.qc_result(%L, true)$$, :'don'), 'phát sinh', 'Chưa xong kiểm tra chất lượng khi còn phát sinh chờ khách');
select t.loi(format($$select public.deliver_repair_order(%L, 'tien_mat')$$, :'don'), 'thu tiền', 'Thợ không thu tiền được');

select t.la(:'CV');
select array_agg(id) as ps from repair_order_lines where order_id = :'don' and phat_sinh \gset
select public.confirm_extras(:'don', 'Gọi điện', :'ps'::uuid[]);
select t.ok((select ton from parts where ma = 'DAU-PHANH') = 9, 'Khách đồng ý phát sinh thì xuất kho dầu phanh');
select t.ok((select tong from public.order_totals(:'don')) = 330000, 'Tổng có phát sinh: 300.000 + VAT = 330.000', (select tong::text from public.order_totals(:'don')));

select public.qc_result(:'don', false, 'Phanh còn kêu');
select t.ok((select trang_thai from repair_orders where id = :'don') = 'dang_sua', 'Kiểm tra không đạt thì quay lại sửa');
select public.qc_result(:'don', true, 'Chạy thử ổn');
select t.ok((select trang_thai from repair_orders where id = :'don') = 'hoan_thanh', 'Kiểm tra đạt thì chờ thanh toán');
select t.loi(format($$select public.deliver_repair_order(%L, 'tien_mat')$$, :'don'), 'thu tiền', 'Cố vấn dịch vụ không thu tiền được');

-- ===== 3. Thu tiền, hóa đơn =====
select t.la(:'THUNGAN');
select t.loi(format($$select public.deliver_repair_order(%L, 'tien_mat', 300000)$$, :'don'), 'không bán chịu', 'Không bán chịu thì phải trả đủ');
select public.deliver_repair_order(:'don', 'tien_mat', 330000, '{"ten":"Chị Mai"}') as hd \gset
select t.ok((select so from invoices where id = :'hd') = 1, 'Hóa đơn đầu tiên số 1');
select t.ok((select tong_tien from invoices where id = :'hd') = 330000, 'Hóa đơn 330.000');
select t.ok((select count(*) from invoice_lines where invoice_id = :'hd') = 4, 'Hóa đơn chỉ gồm 4 dòng khách đồng ý');
select t.ok(not exists (select 1 from invoice_lines where invoice_id = :'hd' and ten ilike '%nhớt%'), 'Dòng khách từ chối không lên hóa đơn');
select t.ok((select trang_thai from repair_orders where id = :'don') = 'da_giao', 'Đã giao xe');
select t.ok((select count(*) from journal_lines) = 0, 'Thu ngân không xem được sổ kế toán');

-- ===== 4. Bán quầy =====
select t.loi($$select public.post_sale('{"giam_gia":5000,"lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":1}]}')$$, 'giảm giá', 'Thu ngân không được giảm giá');
select public.post_sale('{"khach":"Anh Nam","hinh_thuc":"tien_mat","lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":2}]}') as ban \gset
select t.ok((:'ban'::jsonb->>'tong')::bigint = 264000, 'Bán 2 chai nhớt: 240.000 + VAT = 264.000');
select t.ok(:'ban'::jsonb->>'so_hoa_don' = '0000002', 'Hóa đơn bán quầy số 2');
select t.ok((select ton from parts where ma = 'NHOT-1L') = 18, 'Bán quầy trừ kho');
select t.la(:'QUANLY');
select public.post_sale('{"giam_gia":4000,"ly_do_giam":"Khách quen","hinh_thuc":"chuyen_khoan","lines":[{"part_id":"20000000-0000-0000-0000-000000000004","sl":2}]}') as ban2 \gset
select t.ok((:'ban2'::jsonb->>'tong')::bigint = 17600, 'Quản lý giảm giá được: 20.000 - 4.000 + VAT = 17.600');
select t.la(:'KHO');
select t.loi($$select public.post_sale('{"lines":[{"part_id":"20000000-0000-0000-0000-000000000004","sl":1}]}')$$, 'thu tiền', 'Thủ kho không bán hàng được');
select t.loi($$select public.post_sale('{"lines":[{"part_id":"20000000-0000-0000-0000-000000000002","sl":100}]}')$$, 'thu tiền', 'Kiểm tra quyền trước khi kiểm tra kho');

-- ===== 5. Nhập mua, giá vốn bình quân =====
select public.receive_purchase('{"supplier_id":"40000000-0000-0000-0000-000000000001","so_hd_ncc":"0001234","chi_phi":50000,"vat":10,"hinh_thuc":"ghi_no",
  "lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":10,"gia":85000}]}') as pn \gset
select t.ok((select ton from parts where ma = 'NHOT-1L') = 28, 'Nhập 10 chai nhớt');
select t.ok((select gia_tri_ton from parts where ma = 'NHOT-1L') = 1440000 + 850000 + 50000, 'Chi phí vận chuyển cộng vào giá vốn', (select gia_tri_ton::text from parts where ma = 'NHOT-1L'));
select t.la(:'THUNGAN');
select t.loi(format($$select public.pay_supplier(%L, 100000, 'tien_mat')$$, :'pn'), 'phiếu thu, phiếu chi', 'Thu ngân không trả tiền nhà cung cấp');
select t.la(:'KETOAN');
select public.pay_supplier(:'pn', 500000, 'chuyen_khoan');
select t.loi(format($$select public.pay_supplier(%L, 99000000, 'tien_mat')$$, :'pn'), 'lớn hơn số còn nợ', 'Không trả quá số nợ');
select public.create_cash_voucher('{"loai":"chi","noi_dung":"Tiền điện","doi_tuong":"Điện lực","tk":"6422","so_tien":1200000,"hinh_thuc":"tien_mat"}');

-- ===== 6. Hủy phiếu, trả hàng =====
select t.la(:'CV');
select public.create_repair_order('{"bien_so":"51F2-357.91","lines":[{"service_id":"30000000-0000-0000-0000-000000000002"},{"loai":"pt","part_id":"20000000-0000-0000-0000-000000000002","sl":2}]}') as don2 \gset
select public.confirm_quote(:'don2', 'Tại chỗ');
select public.start_repair(:'don2', '00000000-0000-0000-0000-000000000005');
select t.ok((select ton from parts where ma = 'MP-TR') = 7, 'Xuất 2 bộ má phanh cho phiếu thứ hai');
select public.cancel_repair_order(:'don2', 'Khách đổi ý');
select t.ok((select ton from parts where ma = 'MP-TR') = 9, 'Hủy phiếu thì nhập lại kho');
select t.la(:'CHU');
select public.return_sale((:'ban'::jsonb->>'sale_id')::uuid, 'Khách mua nhầm');
select t.ok((select ton from parts where ma = 'NHOT-1L') = 30, 'Khách trả hàng thì nhập lại kho');
select t.ok((select trang_thai from invoices where sale_id = (:'ban'::jsonb->>'sale_id')::uuid) = 'can_dieu_chinh', 'Hóa đơn bị trả hàng được đánh dấu cần điều chỉnh');

-- ===== 7. Sửa nhanh =====
select t.la(:'THUNGAN');
select public.create_repair_order('{"nhanh":true,"lines":[{"service_id":"30000000-0000-0000-0000-000000000003"}]}') as nhanh \gset
select public.deliver_repair_order(:'nhanh', 'tien_mat') as hd3 \gset
select t.ok((select tong_tien from invoices where id = :'hd3') = 33000, 'Sửa nhanh vá săm: 30.000 + VAT = 33.000');
select t.ok((select ton from parts where ma = 'MIENG-VA') = 47, 'Sửa nhanh tự trừ miếng vá');

-- ===== 8. Khóa sổ, phân quyền =====
select t.la(:'THUNGAN');
select t.loi($$select public.lock_period(to_char(current_date,'YYYY-MM'))$$, 'khóa sổ', 'Thu ngân không khóa sổ được');
select t.la(:'KETOAN');
select public.lock_period(to_char(current_date,'YYYY-MM'));
select t.la(:'THUNGAN');
select t.loi($$select public.post_sale('{"lines":[{"part_id":"20000000-0000-0000-0000-000000000004","sl":1}]}')$$, 'khóa sổ', 'Tháng đã khóa thì không bán được');
select t.la(:'KETOAN');
select public.unlock_period(to_char(current_date,'YYYY-MM'));
select t.ok((select count(*) from journal_lines) > 0, 'Kế toán xem được sổ');
select t.loi($$select public.set_role_permissions('thungan', array['xem:ban','thutien','giam'])$$, 'chủ tiệm', 'Kế toán không phân quyền được');
select t.la(:'CHU');
select public.set_role_permissions('thungan', array['xem:ban','xem:xuong','xem:hoadon','thutien','giam']);
select t.la(:'THUNGAN');
select t.ok((public.my_profile()->'quyen') ? 'giam', 'Chủ tiệm cấp thêm quyền giảm giá cho thu ngân');
select t.la(:'MINH');
select t.ok((select count(*) from staff) = 8, 'Ai cũng thấy danh sách nhân viên');
select t.loi('select luong_cb from staff', 'permission denied', 'Không ai đọc trực tiếp được lương');

-- ===== 9. Sổ sách khớp =====
reset role;
select t.ok((select so_du_156 = gia_tri_ton_kho from stock_check), 'Số dư TK 156 bằng giá trị tồn kho',
  (select so_du_156 || ' / ' || gia_tri_ton_kho from stock_check));
select t.ok((select sum(ps_no) = sum(ps_co) from public.trial_balance(current_date - 60, current_date)), 'Bảng cân đối: tổng phát sinh Nợ bằng Có');
select t.ok((select sum(du_cuoi_ky) from public.trial_balance(current_date - 60, current_date)) = 0, 'Tổng số dư cuối kỳ bằng 0');
select t.ok((select count(distinct so) = count(*) from invoices), 'Số hóa đơn không trùng');
