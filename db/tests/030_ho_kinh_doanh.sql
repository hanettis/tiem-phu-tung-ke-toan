-- Kiểm tra chế độ hộ kinh doanh (Thông tư 152/2025). Chạy sau 010 và 020, dùng chung dữ liệu.
\set ON_ERROR_STOP 1
\set CHU      '10000000-0000-0000-0000-000000000001'
\set CV       '10000000-0000-0000-0000-000000000002'
\set THUNGAN  '10000000-0000-0000-0000-000000000003'
\set KHO      '10000000-0000-0000-0000-000000000006'
\set KETOAN   '10000000-0000-0000-0000-000000000007'
set role app_user;

-- ===== Chuyển chế độ =====
select t.la(:'KETOAN');
select t.loi($$select public.set_accounting_mode('{"che_do":"HKD"}')$$, 'chưa có quyền', 'Kế toán không tự đổi chế độ kế toán được');
select t.la(:'CHU');
select public.set_accounting_mode('{"che_do":"HKD","phuong_phap":"ty_le","tl_gtgt_hang":1,"tl_tncn_hang":0.5,"tl_gtgt_dv":5,"tl_tncn_dv":2}');
select t.ok((select che_do_kt = 'HKD' and vat_mac_dinh = 0 from shop_settings), 'Chủ tiệm chuyển sang hộ kinh doanh, thuế GTGT trên hóa đơn về 0');
reset role;
select t.loi($$update shop_settings set vat_mac_dinh = 10$$, 'hkd_khong_vat', 'Hộ kinh doanh không đặt lại thuế GTGT mặc định được');
set role app_user;

-- ===== Bán quầy: hóa đơn bán hàng, không có thuế =====
select t.la(:'THUNGAN');
select public.post_sale('{"khach":"Anh Tư","lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":2}]}') as b \gset
select t.ok((:'b'::jsonb->>'tong')::bigint = 240000, 'Bán 2 chai nhớt: 240.000, không cộng thuế GTGT');
select t.ok((select loai_hd = 'BAN_HANG' and tien_thue = 0 and thue_suat = 0 from invoices where id = (:'b'::jsonb->>'invoice_id')::uuid),
  'Hóa đơn là hóa đơn bán hàng, không có dòng thuế');
select t.loi($$select public.post_sale('{"vat":10,"lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":1}]}')$$,
  'không tính thuế GTGT', 'Không bán có thuế GTGT khi là hộ kinh doanh');

-- ===== Nhập mua: giá đã gồm thuế =====
select t.la(:'KHO');
select t.loi($$select public.receive_purchase('{"supplier_id":"40000000-0000-0000-0000-000000000001","vat":10,"lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":1,"gia":80000}]}')$$,
  'đã gồm thuế', 'Hộ kinh doanh không tách thuế GTGT đầu vào');
reset role; select coalesce(sum(case when tk_no = '1331' then so_tien else -so_tien end), 0) as vat_dau from journal_lines where '1331' in (tk_no, tk_co) \gset
set role app_user; select t.la(:'KHO');
select public.receive_purchase('{"supplier_id":"40000000-0000-0000-0000-000000000001","hinh_thuc":"tien_mat","lines":[{"part_id":"20000000-0000-0000-0000-000000000001","sl":5,"gia":88000}]}');
reset role;
select t.ok((select coalesce(sum(case when tk_no = '1331' then so_tien else -so_tien end), 0) from journal_lines where '1331' in (tk_no, tk_co)) = :'vat_dau',
  'Nhập mua giá gồm thuế: không ghi thuế đầu vào, cả 440.000 vào giá vốn');
set role app_user;

-- ===== Sửa xe: ra hóa đơn bán hàng =====
select t.la(:'CV');
select public.create_repair_order('{"bien_so":"59x1-777.77","khach":"Chú Ba","lines":[{"service_id":"30000000-0000-0000-0000-000000000001"}]}'::jsonb) as don \gset
select public.confirm_quote(:'don', 'tai_cho', '{}');
select public.start_repair(:'don', '00000000-0000-0000-0000-000000000004');
select t.la(:'CHU');
select public.qc_result(:'don', true, 'ok', true);
select t.la(:'THUNGAN');
select public.deliver_repair_order(:'don', 'tien_mat', 150000) as hd \gset
select t.ok((select loai_hd = 'BAN_HANG' and tong_tien = 150000 and tien_thue = 0 from invoices where id = :'hd'),
  'Thay nhớt 30.000 công + 120.000 nhớt: hóa đơn bán hàng 150.000');

-- ===== Sổ S2 =====
select t.la(:'KETOAN');
select t.ok((select sum(cong) from public.hkd_doanh_thu(current_date - 60, current_date))
          = -(select sum(du_cuoi_ky - du_dau_ky) from public.trial_balance(current_date - 60, current_date) where so_tk in ('5111','5113')),
  'S2a, S2b: tổng doanh thu bằng số phát sinh TK 5111, 5113 trên sổ cái');
select t.ok((select sum(dt_dich_vu) from public.hkd_doanh_thu(current_date, current_date)) >= 30000
        and (select sum(dt_hang)    from public.hkd_doanh_thu(current_date, current_date)) >= 360000,
  'Doanh thu tách được hai nhóm: phụ tùng và dịch vụ sửa chữa');
select t.ok((select thue_gtgt = (select round(sum(dt_hang) * 0.01) + round(sum(dt_dich_vu) * 0.05) from public.hkd_doanh_thu(current_date - 60, current_date))
               from public.hkd_thue_ty_le(current_date - 60, current_date) where nhom = 'Tổng cộng'),
  'S2a: thuế GTGT tạm tính = 1% phụ tùng + 5% dịch vụ');
select t.ok((select so_tien from public.hkd_chi_phi(current_date - 60, current_date) where stt = 7)
          = (select so_tien from public.income_statement(current_date - 60, current_date) where stt = 9),
  'S2c: chênh lệch doanh thu và chi phí khớp báo cáo kết quả kinh doanh');
select t.ok((select sum(gt_cuoi) from public.hkd_kho(current_date - 60, current_date)) = (select gia_tri_ton_kho from stock_check),
  'S2d: tổng giá trị tồn cuối kỳ khớp thẻ kho và TK 156');
select t.ok((select bool_and(gt_dau + gt_nhap - gt_xuat = gt_cuoi and sl_dau + sl_nhap - sl_xuat = sl_cuoi) from public.hkd_kho(current_date - 60, current_date)),
  'S2d: đầu kỳ + nhập - xuất = cuối kỳ cho từng mặt hàng');
select t.ok((select ton from public.hkd_tien('111', current_date - 60, current_date) order by stt desc limit 1)
          = (select du_cuoi_ky from public.trial_balance(current_date - 60, current_date) where so_tk = '111'),
  'S2e: số tồn tiền mặt cuối sổ khớp số dư TK 111');
select t.la(:'THUNGAN');
select t.loi($$select * from public.hkd_doanh_thu(current_date - 30, current_date)$$, 'chưa có quyền', 'Thu ngân không xem được sổ doanh thu');

-- ===== Chuyển lại công ty =====
select t.la(:'CHU');
select public.set_accounting_mode('{"che_do":"TT133"}');
select t.ok((select che_do_kt = 'TT133' and vat_mac_dinh = 10 from shop_settings), 'Chuyển lại chế độ công ty thì thuế GTGT mặc định về 10%');
reset role;
select t.ok((select so_du_156 = gia_tri_ton_kho from stock_check), 'Sau chế độ hộ kinh doanh: TK 156 vẫn bằng giá trị tồn kho');
select t.ok((select sum(du_cuoi_ky) from public.trial_balance(current_date - 60, current_date)) = 0, 'Sau chế độ hộ kinh doanh: sổ vẫn cân');
