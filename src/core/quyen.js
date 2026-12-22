// Vai trò và quyền. Danh sách mã quyền trùng với bảng permissions trong cơ sở dữ liệu.
// Ở bản chạy thật, giao diện chỉ dùng phần này để ẩn hiện nút; máy chủ mới là nơi kiểm tra thật.

export const VAI_TRO = {
  chu: 'Chủ tiệm', quanly: 'Quản lý', ketoan: 'Kế toán', tiepnhan: 'Cố vấn dịch vụ',
  thungan: 'Thu ngân, bán hàng', tho: 'Thợ sửa xe', kho: 'Thủ kho',
};

export const QUYEN_MAC_DINH = {
  quanly: ['xem:xuong', 'xem:ban', 'xem:hoadon', 'xem:khach', 'xem:tracuu', 'xem:danhmuc', 'xem:kho', 'xem:congno', 'xem:baocao', 'xem:luong', 'thutien', 'giam', 'huy', 'gia', 'nhapkho', 'thuchi'],
  ketoan: ['xem:hoadon', 'xem:khach', 'xem:tracuu', 'xem:danhmuc', 'xem:kho', 'xem:congno', 'xem:soketoan', 'xem:bctc', 'xem:baocao', 'xem:luong', 'thuchi', 'luongq', 'khoaso'],
  tiepnhan: ['xem:xuong', 'xem:hoadon', 'xem:khach', 'xem:tracuu', 'giam', 'huy'],
  thungan: ['xem:xuong', 'xem:ban', 'xem:hoadon', 'xem:khach', 'xem:tracuu', 'thutien'],
  tho: ['xem:xuong', 'xem:tracuu'],
  kho: ['xem:danhmuc', 'xem:kho', 'xem:tracuu', 'nhapkho'],
};

/** profile: kết quả của hàm my_profile() trên máy chủ, hoặc { role } để dùng quyền mặc định. */
export function coQuyen(profile, quyen) {
  if (!profile) return false;
  if (profile.toan_quyen || profile.role === 'chu') return true;
  const ds = profile.quyen || QUYEN_MAC_DINH[profile.role] || [];
  return ds.includes(quyen);
}
