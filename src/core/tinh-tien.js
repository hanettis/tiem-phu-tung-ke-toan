// Tính tiền phiếu sửa chữa, đơn bán quầy, phiếu nhập.
// Công thức giống hệt hàm app.calc và public.order_totals trong cơ sở dữ liệu (db/migrations/005_nghiep_vu.sql).

/** Dòng có được tính tiền không: khách không từ chối, dòng phát sinh thì khách đã đồng ý. */
export function dongDuocTinh(dong) {
  const dongY = dong.dong_y ?? null;
  return dongY !== false && !(dong.phat_sinh && dongY !== true);
}

/** Tổng tiền từ tiền phụ tùng, tiền công, giảm giá, thuế suất. Tiền là số nguyên đồng. */
export function tinhTong({ pt = 0, cong = 0, giamGia = 0, thueSuat = 10 }) {
  const gg = Math.min(giamGia || 0, pt + cong);
  const sub = pt + cong - gg;
  const vat = Math.round((sub * thueSuat) / 100);
  const ggPt = pt + cong > 0 ? (gg * pt) / (pt + cong) : 0;
  return { pt, cong, gg, sub, thueSuat, vat, tong: sub + vat, ptNet: pt - ggPt, congNet: cong - (gg - ggPt) };
}

/** Tổng của một phiếu sửa chữa hoặc đơn bán: { lines:[{loai:'pt'|'cong', sl, gia, dong_y, phat_sinh}], giam_gia, vat } */
export function tongPhieu(phieu, thueSuatMacDinh = 10) {
  let pt = 0, cong = 0;
  for (const l of phieu.lines || []) {
    if (!dongDuocTinh(l)) continue;
    const tien = Math.round((Number(l.sl) || 0) * (Number(l.gia) || 0));
    if ((l.loai || 'pt') === 'pt') pt += tien; else cong += tien;
  }
  return tinhTong({ pt, cong, giamGia: phieu.giam_gia || 0, thueSuat: phieu.vat ?? thueSuatMacDinh });
}

/** Tổng phiếu nhập: tiền hàng, chi phí mua, thuế GTGT đầu vào. */
export function tongPhieuNhap(phieu) {
  const hang = (phieu.lines || []).reduce((a, l) => a + Math.round((Number(l.sl) || 0) * (Number(l.gia) || 0)), 0);
  const chiPhi = phieu.chi_phi || 0;
  const vat = Math.round((hang * (phieu.vat || 0)) / 100);
  return { hang, chiPhi, vat, tong: hang + chiPhi + vat };
}

/** Chia chi phí mua hàng vào từng dòng theo giá trị; dòng cuối nhận phần lẻ. */
export function chiaChiPhi(lines, chiPhi) {
  const giaTri = lines.map(l => Math.round(l.sl * l.gia));
  const hang = giaTri.reduce((a, b) => a + b, 0);
  let con = chiPhi;
  return giaTri.map((v, i) => {
    const phan = i === giaTri.length - 1 ? con : hang > 0 ? Math.round((chiPhi * v) / hang) : 0;
    con -= phan;
    return v + phan;
  });
}
