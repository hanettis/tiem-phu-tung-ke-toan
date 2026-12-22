# Phần mềm kế toán tiệm phụ tùng (bản demo)

Ứng dụng web một trang cho tiệm bán và sửa chữa phụ tùng xe: xưởng sửa chữa, sửa nhanh, bán tại quầy, hóa đơn, khách hàng và xe, hàng hóa và dịch vụ, kho và nhập mua, công nợ, thu chi, lương, sổ kế toán (Thông tư 133) và báo cáo tài chính.

## Chạy thử
- Mở trang GitHub Pages của kho này, hoặc tải `index.html` về rồi mở bằng trình duyệt.
- Không cần cài đặt, không cần máy chủ.

## Dữ liệu lưu ở đâu
- Dữ liệu lưu trong trình duyệt của máy đang mở (localStorage, khóa `tiem-phu-tung-demo-v7`).
- Mỗi máy, mỗi trình duyệt, mỗi địa chỉ trang có kho dữ liệu riêng. Dữ liệu không tự lên GitHub.
- Cập nhật phiên bản mới không làm mất dữ liệu: lần mở đầu tiên phần mềm tự nâng cấp dữ liệu cũ.
- Nên vào tab Cài đặt, bấm "Tải bản sao lưu" mỗi ngày. Dùng "Mở bản sao lưu" để chuyển dữ liệu sang máy hoặc địa chỉ khác.

## Phiên bản
- Mỗi phiên bản có một tag Git (`v1.3.0`, `v1.4.0`…) và một bản phát hành trên GitHub.
- Lịch sử thay đổi xem trong `CHANGELOG.md`.
- Số phiên bản hiện ở góc trên của trang.


## Bản chạy thật (đang làm)

Nhánh `ban-that` có phần cơ sở dữ liệu PostgreSQL, hàm máy chủ, phân quyền và bộ kiểm tra tự động. Xem [docs/KIEN-TRUC.md](docs/KIEN-TRUC.md).
Bản demo `index.html` vẫn giữ nguyên.


## Bản chạy thật

- Trang web: `app/` (mở ở https://hanettis.github.io/tiem-phu-tung-ke-toan/app/). Đăng nhập bằng tài khoản do Admin tạo trên Supabase.
- Máy chủ: Supabase, cơ sở dữ liệu trong `db/migrations`. Kiểm tra: `./db/test.sh`, chạy thử trang web: `tests/web/README.md`.
