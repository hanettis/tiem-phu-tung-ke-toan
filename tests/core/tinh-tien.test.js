import { test } from 'node:test';
import assert from 'node:assert/strict';
import { tongPhieu, tongPhieuNhap, chiaChiPhi, dongDuocTinh } from '../../src/core/tinh-tien.js';

// Cùng số liệu với db/tests/010_luong_chinh.sql để chắc chắn giao diện và máy chủ tính giống nhau.
const phieu = {
  vat: 10, giam_gia: 0,
  lines: [
    { loai: 'cong', ten: 'Thay nhớt', sl: 1, gia: 30000, dong_y: false },
    { loai: 'pt', ten: 'Nhớt 1 lít', sl: 1, gia: 120000, dong_y: false },
    { loai: 'cong', ten: 'Thay má phanh', sl: 1, gia: 50000, dong_y: true },
    { loai: 'pt', ten: 'Má phanh trước', sl: 1, gia: 160000, dong_y: true },
    { loai: 'pt', ten: 'Dầu phanh', sl: 1, gia: 50000, phat_sinh: true, dong_y: null },
    { loai: 'cong', ten: 'Thay dầu phanh', sl: 1, gia: 40000, phat_sinh: true, dong_y: null },
  ],
};

test('dòng khách từ chối và phát sinh chưa đồng ý không tính tiền', () => {
  assert.equal(tongPhieu(phieu).tong, 231000);
});

test('khách đồng ý phát sinh thì cộng vào', () => {
  const p = structuredClone(phieu);
  p.lines[4].dong_y = true; p.lines[5].dong_y = true;
  const t = tongPhieu(p);
  assert.deepEqual([t.pt, t.cong, t.vat, t.tong], [210000, 90000, 30000, 330000]);
});

test('dòng báo giá chưa hỏi khách vẫn tính', () => {
  assert.equal(dongDuocTinh({ dong_y: null }), true);
  assert.equal(dongDuocTinh({ dong_y: null, phat_sinh: true }), false);
});

test('giảm giá chia theo tỷ lệ phụ tùng và tiền công', () => {
  const t = tongPhieu({ vat: 10, giam_gia: 30000, lines: [{ loai: 'pt', sl: 1, gia: 200000 }, { loai: 'cong', sl: 1, gia: 100000 }] });
  assert.equal(t.sub, 270000);
  assert.equal(t.ptNet, 180000);
  assert.equal(t.congNet, 90000);
  assert.equal(t.tong, 297000);
});

test('giảm giá không vượt quá tiền hàng', () => {
  assert.equal(tongPhieu({ vat: 10, giam_gia: 999999, lines: [{ loai: 'pt', sl: 1, gia: 10000 }] }).tong, 0);
});

test('bán quầy có giảm giá giống máy chủ: 17.600', () => {
  assert.equal(tongPhieu({ vat: 10, giam_gia: 4000, lines: [{ loai: 'pt', sl: 2, gia: 10000 }] }).tong, 17600);
});

test('phiếu nhập và chia chi phí vận chuyển', () => {
  const p = { vat: 10, chi_phi: 50000, lines: [{ sl: 10, gia: 85000 }] };
  assert.deepEqual(tongPhieuNhap(p), { hang: 850000, chiPhi: 50000, vat: 85000, tong: 985000 });
  assert.deepEqual(chiaChiPhi([{ sl: 1, gia: 100 }, { sl: 1, gia: 200 }], 100), [133, 267]);
});
