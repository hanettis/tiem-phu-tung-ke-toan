// Quy tắc ghi sổ kế toán (Thông tư 133), giống các hàm trong db/migrations/005_nghiep_vu.sql.
// Mỗi bút toán là một dòng { no, co, tien, dg }.
import { tinhTong } from './tinh-tien.js';

export const tkTien = hinhThuc => (hinhThuc === 'chuyen_khoan' ? '112' : '111');

/**
 * Chia các khoản thanh toán vào các khoản doanh thu, thuế theo tỷ lệ. Khoản cuối nhận phần lẻ.
 * nguoiTra: [[tk, tien]]  khoan: [[tk, tien, dienGiai]]
 * benTraLaNo = true: Nợ tk trả / Có khoản (bán hàng). false: Nợ khoản / Có tk trả (mua hàng).
 */
export function chia(nguoiTra, khoan, tong, hauTo = '', benTraLaNo = true, tienTo = '') {
  const out = [];
  if (!tong || !khoan.length) return out;
  for (const [tkTra, tienTra] of nguoiTra) {
    let con = tienTra;
    khoan.forEach(([tk, tien, dg], i) => {
      const phan = i === khoan.length - 1 ? con : Math.round((tienTra * tien) / tong);
      con -= phan;
      if (phan > 0) out.push(benTraLaNo ? { no: tkTra, co: tk, tien: phan, dg: tienTo + dg + hauTo } : { no: tk, co: tkTra, tien: phan, dg: tienTo + dg + hauTo });
    });
  }
  return out;
}

function nguoiTra(tong, hinhThuc, khachTra) {
  const tra = hinhThuc === 'ghi_no' ? 0 : Math.min(khachTra ?? tong, tong);
  const L = [];
  if (tra > 0) L.push([tkTien(hinhThuc), tra]);
  if (tong - tra > 0) L.push(['131', tong - tra]);
  return L;
}

/** Bút toán thu tiền phiếu sửa chữa (giá vốn đã ghi lúc xuất kho). t = kết quả tongPhieu(). */
export function butToanThuTienSuaChua(t, { hinhThuc = 'tien_mat', khachTra, bienSo = 'sửa nhanh' } = {}) {
  const khoan = [['5111', t.ptNet, 'Doanh thu phụ tùng'], ['5113', t.congNet, 'Doanh thu tiền công'], ['33311', t.vat, 'Thuế GTGT đầu ra']].filter(k => k[1] > 0);
  return chia(nguoiTra(t.tong, hinhThuc, khachTra), khoan, t.tong, ' · ' + bienSo, true);
}

/** Bút toán bán tại quầy: giá vốn và doanh thu. */
export function butToanBanQuay(t, giaVon, { hinhThuc = 'tien_mat', khachTra, khach = 'khách lẻ' } = {}) {
  const E = [];
  if (giaVon > 0) E.push({ no: '632', co: '156', tien: giaVon, dg: 'Giá vốn hàng bán tại quầy' });
  const khoan = [['5111', t.ptNet, 'Doanh thu bán phụ tùng'], ['33311', t.vat, 'Thuế GTGT đầu ra']].filter(k => k[1] > 0);
  return E.concat(chia(nguoiTra(t.tong, hinhThuc, khachTra), khoan, t.tong, ' · ' + khach, true));
}

/** Bút toán nhập mua. t = tongPhieuNhap(). */
export function butToanNhapMua(t, { hinhThuc = 'ghi_no', daTra, ncc = 'nhà cung cấp' } = {}) {
  const tra = hinhThuc === 'ghi_no' ? 0 : Math.min(daTra ?? t.tong, t.tong);
  const tra2 = [];
  if (tra > 0) tra2.push([tkTien(hinhThuc), tra]);
  if (t.tong - tra > 0) tra2.push(['331', t.tong - tra]);
  const khoan = [['156', t.hang + t.chiPhi, 'Nhập kho phụ tùng'], ['1331', t.vat, 'Thuế GTGT đầu vào']].filter(k => k[1] > 0);
  return chia(tra2, khoan, t.tong, ' · ' + ncc, false);
}

/** Kiểm tra bảng cân đối từ danh sách bút toán: trả về số dư từng tài khoản (dương = dư Nợ). */
export function soDu(butToan) {
  const m = {};
  for (const e of butToan) { m[e.no] = (m[e.no] || 0) + e.tien; m[e.co] = (m[e.co] || 0) - e.tien; }
  return m;
}

export { tinhTong };
