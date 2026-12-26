# Lịch sử phiên bản

## 2.5.1 · 26/12/2026
- Màn đăng nhập có ô "Ghi nhớ đăng nhập trên máy này". Bỏ dấu (máy dùng chung) thì đóng trình duyệt là phải đăng nhập lại.
- Mở trang nhanh hơn: tải hồ sơ và danh mục cùng lúc, nối sẵn tới máy chủ, tải trước các file mã.

## 2.5.0 · 25/12/2026
- Báo giá gọn cho tiệm nhỏ: bỏ cột "Cần làm / Nên làm" và ô tick từng dòng. Khách muốn bớt việc thì sửa phiếu (bỏ dòng, đổi giá), không sửa thì hủy phiếu.
- In báo giá cho khách xem và ký.
- Khách đồng ý: chọn thợ, hẹn giờ lấy xe, bắt đầu sửa. Giờ hẹn hiện trên bảng xưởng (quá hẹn thì đỏ).
- Đang sửa: thêm việc phát sinh là ghi nhận luôn; bỏ được dòng, phụ tùng đã xuất thì tự nhập lại kho (migration 018).
- Danh sách xổ xuống mở khi bấm vào ô hoặc nút ▾.
- Toàn bộ giao diện dùng font Segoe UI.
- Phụ tùng nằm trong công việc: bỏ icon, công việc có nút + để mở phụ tùng của nó (thụt vào) và thêm phụ tùng cho việc đó; bỏ công việc thì bỏ luôn phụ tùng (cột thuoc_dong, migration 018).

## 2.4.0 · 24/12/2026
- Ô chọn khách, nhà cung cấp, dịch vụ, phụ tùng có nút ▾ xổ danh sách; chưa có thì chọn "+ Thêm mới" ngay trên phiếu.
- Phiếu nhập có bảng chi phí mua hàng: loại chi phí (danh mục, thêm loại mới ngay trên phiếu), tên, số tiền, đã gồm VAT hay chưa, % VAT, tiền VAT, thành tiền. Tổng chi phí chia vào giá vốn từng món theo giá trị.
- Máy chủ: bảng cost_types, purchase_costs; receive_purchase nhận danh sách chi phí và tự tính lại (migration 017).

## 2.3.0 · 24/12/2026
- Tiếp nhận xe, sửa nhanh: chia 2 khối rõ ràng (khách hàng, xe / chi tiết báo giá). Bảng báo giá nhập theo dòng: thêm dòng, gõ tên để chọn dịch vụ hoặc phụ tùng, ghi tự do việc không có trong danh mục, sửa SL, đơn giá, cần làm / nên làm ngay trên dòng.
- Phiếu đang báo giá: sửa, thêm, bỏ dòng trước khi khách xác nhận.
- Gõ tên hoặc SĐT khách: hiện khách đã lưu, chọn là điền sẵn SĐT, tên, biển số. Khách mới có SĐT tự lưu vào danh mục. SĐT chỉ giữ chữ số để không trùng.
- Mới: Danh mục đối tượng (khách hàng, nhà cung cấp): tìm, thêm, sửa. Khách gara tự áp giá sỉ khi bán quầy.
- Nhập hàng: nhà cung cấp mới nhập đủ tên, SĐT, MST, địa chỉ là tự lưu; lần sau gõ tên, SĐT hoặc MST là tự điền.
- Sửa tìm kiếm có chữ "Đ" hoa.

## 2.2.0 · 22/12/2026
- Sửa lỗi "UPDATE requires a WHERE clause" khi lưu thông tin tiệm và cài đặt thuế trên Supabase.
- Mục Tài khoản, cài đặt thành danh sách chức năng, bấm vào từng mục mới mở ra.
- Mới: Số dư đầu kỳ (tồn kho, tiền mặt, ngân hàng), nhập tay hoặc dán từ Excel. Hàng chưa có tự thêm vào danh mục. Khóa khi tiệm đã bắt đầu bán, nhập hàng.

## 2.1.0 · 22/12/2026
- Admin tạo tài khoản nhân viên ngay trong phần mềm: họ tên, tên đăng nhập, số điện thoại, mật khẩu, vai trò. Không cần vào Supabase.
- Đăng nhập bằng tên đăng nhập, số điện thoại hoặc email.
- Admin đặt lại mật khẩu, khóa và mở khóa tài khoản nhân viên.
- Tiệm mới chưa có ai: trang đăng nhập hiện màn hình tạo tài khoản Admin đầu tiên.

## 2.0.0 · 22/12/2026 · bản chạy thật (thư mục `app/`)
- Trang web mới ở `/app/`, dữ liệu lưu trên máy chủ Supabase, nhiều máy dùng chung.
- Đăng nhập bằng email và mật khẩu, quên mật khẩu, nhận lời mời qua email. Menu theo vai trò, máy chủ kiểm tra quyền.
- Xưởng: tiếp nhận xe, báo giá, khách xác nhận từng dòng, giao thợ, phát sinh chờ khách đồng ý, kiểm tra chất lượng, thu tiền, hóa đơn, giao xe.
- Sửa nhanh, bán tại quầy (giá lẻ, giá sỉ), nhập hàng (thêm nhà cung cấp mới ngay trên phiếu).
- Hóa đơn bán hàng cho hộ kinh doanh, sổ hóa đơn theo tháng, tải bảng kê.
- Danh mục phụ tùng và dịch vụ, dịch vụ kèm vật tư.
- Sổ hộ kinh doanh S2a đến S2e theo Thông tư 152/2025.
- Admin: gán vai trò cho người dùng, thông tin tiệm in trên hóa đơn, chế độ kế toán và tỷ lệ thuế.
- Bản demo ở trang gốc vẫn giữ nguyên.

## 1.4.0 · 21/12/2026
- Menu bên trái chia nhóm: Bán hàng dịch vụ, Kho hàng hóa, Kế toán, Nhân sự, Hệ thống.
- Đăng nhập bằng tên và mã PIN. Đầu trang hiện người đang dùng, có nút Đổi người.
- 7 vai trò: chủ tiệm, quản lý, kế toán, cố vấn dịch vụ, thu ngân, thợ, thủ kho. Mỗi vai trò chỉ thấy mục được giao.
- Chặn thao tác theo quyền: thu tiền, giảm giá, hủy phiếu, sửa giá, nhập kho, thu chi, lương, khóa sổ, cài đặt.
- Mục Phân quyền cho chủ tiệm: đặt vai trò và PIN cho từng người, bảng tick quyền theo vai trò.
- Thợ chỉ thấy xe được giao cho mình, không thấy doanh thu.
- Nhật ký hồ sơ ghi tên người thao tác.

## 1.3.1 · 19/12/2026
- Giao diện nền sáng trắng xanh làm mặc định, không tự đổi theo chế độ tối của máy.
- Thêm nút "Nền tối / Nền sáng" ở đầu trang, nhớ lựa chọn.

## 1.3.0 · 19/12/2026
- Hồ sơ sửa chữa 9 bước nối nhau: tiếp nhận, kiểm tra xe, báo giá, khách xác nhận từng dòng, lệnh sửa chữa, kiểm tra chất lượng, thanh toán, hóa đơn, giao xe.
- Phát sinh khi đang sửa thành báo giá bổ sung, chỉ tính tiền và xuất kho khi khách đồng ý.
- Hóa đơn tự cấp số khi thu tiền (xưởng, sửa nhanh, bán quầy), in được, có số tiền bằng chữ.
- Tab Hóa đơn: sổ hóa đơn bán ra theo tháng, tải bảng kê CSV.
- Cài đặt: mã số thuế của tiệm, ký hiệu hóa đơn.

## 1.2.0 · 19/12/2026
- Sửa nhanh cho việc nhỏ, thu tiền một bước.
- Danh mục khách hàng và xe, nhắc bảo dưỡng.
- Phụ tùng chia nhóm, có vật tư sửa chữa; dịch vụ sửa chữa gắn sẵn vật tư.
- Nhập mua: thêm hàng mới, nhà cung cấp mới ngay trên phiếu; trả hàng nhà cung cấp.
- Bảo hành 0 đồng, chốt ca thu ngân, sao lưu và khôi phục dữ liệu.

## 1.1.0 · 18/12/2026
- Bản đầu: xưởng sửa chữa, bán quầy, kho, công nợ, lương, sổ kế toán, báo cáo tài chính.
