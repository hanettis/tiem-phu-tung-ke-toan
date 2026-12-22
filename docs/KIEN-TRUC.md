# Kiến trúc bản chạy thật

Bản demo (`index.html`) giữ nguyên để trình bày quy trình. Bản chạy thật tách thành 3 phần:

| Phần | Làm gì | Ở đâu trong kho |
|---|---|---|
| Giao diện | Màn hình cho chủ tiệm, thu ngân, thợ, kho, kế toán. Chỉ hiển thị và gửi thao tác. | `src/` (đang tách dần từ bản demo) |
| Máy chủ | Kiểm tra đăng nhập và quyền, ghi sổ, xuất nhập kho, cấp số hóa đơn. | Hàm trong `db/migrations/005_nghiep_vu.sql` |
| Cơ sở dữ liệu | Lưu toàn bộ dữ liệu, mọi máy dùng chung. | PostgreSQL, `db/migrations/` |

Máy chủ được viết ngay trong PostgreSQL (hàm và chính sách phân quyền theo dòng). Nhờ vậy:

- Đặt ở **Supabase** thì dùng luôn đăng nhập và API có sẵn của Supabase.
- Đặt ở **máy chủ trong nước** (VPS cài PostgreSQL) thì thêm PostgREST hoặc một lớp API nhỏ phía trước. Cơ sở dữ liệu không phải sửa.

## Cơ sở dữ liệu

- `001_nen_tang.sql`: cài đặt tiệm, hệ thống tài khoản Thông tư 133, 7 vai trò, 21 quyền, quyền mặc định giống bản demo 1.4.0.
- `002_danh_muc.sql`: nhân viên, khách hàng, xe, nhà cung cấp, phụ tùng (tồn kho và giá trị tồn), dịch vụ sửa chữa kèm vật tư.
- `003_chung_tu.sql`: phiếu sửa chữa (dòng, nhật ký), bán quầy, hóa đơn, nhập mua, trả tiền nhà cung cấp, phiếu thu chi.
- `004_so_cai.sql`: bút toán (mỗi dòng một cặp Nợ/Có nên sổ luôn cân), thẻ kho, khóa sổ theo tháng, bảng cân đối, đối chiếu 156 với tồn kho.
- `005_nghiep_vu.sql`: các hàm nghiệp vụ, mỗi hàm chạy trọn trong một giao dịch.
- `006_phan_quyen.sql`: ai đọc được bảng nào, ai sửa được cột nào.
- `007_luong_kho_bao_cao.sql`: tạm ứng, tính và chốt lương, trả lương, chốt ca kiểm tiền, kiểm kê, trả hàng nhà cung cấp, thu nợ khách, báo cáo kết quả kinh doanh và bảng cân đối kế toán.

### Quy trình sửa chữa trên máy chủ

| Bước | Hàm | Quyền cần |
|---|---|---|
| Tiếp nhận, báo giá | `create_repair_order` | xem xưởng; giảm giá cần quyền giảm giá |
| Ghi biên bản kiểm tra, sửa dòng báo giá | sửa trực tiếp bảng | xem xưởng |
| Khách xác nhận từng dòng | `confirm_quote` | xem xưởng |
| Bắt đầu sửa, xuất kho | `start_repair` | xem xưởng |
| Thêm phát sinh | thêm dòng trực tiếp, tự thành "phát sinh, chờ khách" | xem xưởng |
| Khách trả lời phát sinh | `confirm_extras` | xem xưởng |
| Kiểm tra chất lượng | `qc_result` | xem xưởng |
| Thu tiền, hóa đơn, giao xe | `deliver_repair_order` | thu tiền |
| Hủy phiếu (nhập lại kho, đảo bút toán) | `cancel_repair_order` | hủy phiếu |

Khác: `post_sale`, `return_sale` (bán quầy, trả hàng), `receive_purchase` (nhập mua, chia chi phí vận chuyển vào giá vốn bình quân), `pay_supplier`, `create_cash_voucher`, `lock_period`/`unlock_period`, `set_role_permissions` (chỉ chủ tiệm), `my_profile`, `order_totals`, `trial_balance`.

Lương, kho, báo cáo: `create_advance`, `payroll_preview`, `close_payroll`, `pay_payroll`, `close_shift`, `save_stocktake`, `return_to_supplier`, `collect_receivable` (và bảng xem `receivables`), `income_statement`, `balance_sheet`. Bảo hành 0 đồng dùng `create_repair_order` với `bao_hanh_cua`: không ra hóa đơn, phụ tùng ghi vào chi phí 6421.

### Những gì cơ sở dữ liệu tự chặn

- Không có quyền thì không chạy được hàm, kể cả gọi thẳng API.
- Thợ chỉ thấy xe được giao cho mình. Thu ngân không đọc được sổ kế toán. Không ai đọc trực tiếp được cột lương.
- Không tự đổi trạng thái phiếu, không sửa dòng khách đã xác nhận hoặc đã xuất kho.
- Không xuất quá tồn kho (trừ khi bật cho phép âm kho).
- Tháng đã khóa sổ thì không ghi thêm.
- Số chứng từ và số hóa đơn cấp bằng một câu lệnh, nhiều máy bấm cùng lúc không trùng.

## Kiểm tra tự động

```bash
npm test                         # tính tiền, ghi sổ, đọc số, quyền (không cần cơ sở dữ liệu)
PGHOST=... PGUSER=... ./db/test.sh          # dựng cơ sở dữ liệu trống và chạy 83 kiểm tra nghiệp vụ
PGHOST=... PGUSER=... ./db/test_dong_thoi.sh  # 20 máy bán cùng lúc
```

Số liệu kiểm tra ở `tests/core` và `db/tests` là một, để chắc chắn giao diện và máy chủ tính ra cùng một con số.

## Lộ trình

1. **Xong:** cơ sở dữ liệu, hàm nghiệp vụ chính, phân quyền, bộ kiểm tra. Tách phần tính tiền, ghi sổ ra `src/core`.
2. **Xong:** lương, tạm ứng, chốt ca, kiểm kê, trả hàng nhà cung cấp, bảo hành 0 đồng, thu nợ khách, báo cáo tài chính bằng SQL.
3. **Xong:** máy chủ Supabase ở Singapore (dự án `tiem-phu-tung`), đã chạy migration 001 đến 010. Chế độ hộ kinh doanh (`010_ho_kinh_doanh.sql`): hóa đơn bán hàng không thuế GTGT, giá mua gồm thuế, sổ S2a đến S2e (`hkd_doanh_thu`, `hkd_thue_ty_le`, `hkd_chi_phi`, `hkd_kho`, `hkd_tien`).
4. **Tiếp theo:** tạo tài khoản nhân viên, nối giao diện vào API thay cho lưu trên trình duyệt, chuyển dữ liệu từ file sao lưu của bản demo.
5. **Chạy song song** vài ngày, đối chiếu sổ rồi dùng chính thức.
6. **Hóa đơn điện tử:** nối nhà cung cấp hóa đơn điện tử; bảng `invoices` đã có cột `ma_cqt` để lưu mã của cơ quan thuế.

## Cần người thật xác nhận

- Tiệm là hộ kinh doanh (chủ tiệm xác nhận 22/12/2026), đang dùng `che_do_kt = 'HKD'`. Kế toán cần xác nhận nhóm hộ kinh doanh, cách nộp thuế (`phuong_phap_thue`) và tỷ lệ thuế cho phụ tùng, dịch vụ sửa chữa (mặc định 1% / 0,5% và 5% / 2%, chỉ là mức hay gặp).
- Kế toán soát lại hệ thống tài khoản và các bút toán mẫu trong `005_nghiep_vu.sql`.
