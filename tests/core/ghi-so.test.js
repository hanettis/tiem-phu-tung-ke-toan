import { test } from 'node:test';
import assert from 'node:assert/strict';
import { tongPhieu, tongPhieuNhap } from '../../src/core/tinh-tien.js';
import { butToanThuTienSuaChua, butToanBanQuay, butToanNhapMua, soDu } from '../../src/core/ghi-so.js';

const tong = E => E.reduce((a, e) => a + e.tien, 0);

test('thu tiền sửa xe: Nợ 111 / Có 5111, 5113, 33311', () => {
  const t = tongPhieu({ vat: 10, lines: [{ loai: 'pt', sl: 1, gia: 210000 }, { loai: 'cong', sl: 1, gia: 90000 }] });
  const E = butToanThuTienSuaChua(t, { hinhThuc: 'tien_mat', bienSo: '59X1-112.23' });
  assert.deepEqual(E.map(e => [e.no, e.co, e.tien]), [['111', '5111', 210000], ['111', '5113', 90000], ['111', '33311', 30000]]);
});

test('khách trả thiếu thì phần còn lại vào 131 và tổng vẫn khớp', () => {
  const t = tongPhieu({ vat: 10, lines: [{ loai: 'pt', sl: 1, gia: 123457 }, { loai: 'cong', sl: 1, gia: 54321 }] });
  const E = butToanThuTienSuaChua(t, { hinhThuc: 'chuyen_khoan', khachTra: 100000 });
  assert.equal(tong(E), t.tong);
  assert.equal(tong(E.filter(e => e.no === '131')), t.tong - 100000);
  assert.equal(tong(E.filter(e => e.no === '112')), 100000);
});

test('bán quầy ghi cả giá vốn', () => {
  const t = tongPhieu({ vat: 10, lines: [{ loai: 'pt', sl: 2, gia: 120000 }] });
  const E = butToanBanQuay(t, 160000);
  const d = soDu(E);
  assert.equal(d['632'], 160000);
  assert.equal(d['156'], -160000);
  assert.equal(d['111'], 264000);
  assert.equal(d['5111'], -240000);
});

test('nhập mua ghi nợ nhà cung cấp', () => {
  const t = tongPhieuNhap({ vat: 10, chi_phi: 50000, lines: [{ sl: 10, gia: 85000 }] });
  const d = soDu(butToanNhapMua(t, { hinhThuc: 'ghi_no' }));
  assert.deepEqual([d['156'], d['1331'], d['331']], [900000, 85000, -985000]);
});

test('mọi bút toán luôn cân: tổng số dư bằng 0', () => {
  const t = tongPhieu({ vat: 8, giam_gia: 7777, lines: [{ loai: 'pt', sl: 3, gia: 33333 }, { loai: 'cong', sl: 1, gia: 77777 }] });
  const E = butToanThuTienSuaChua(t, { hinhThuc: 'tien_mat', khachTra: 50000 });
  assert.equal(Object.values(soDu(E)).reduce((a, b) => a + b, 0), 0);
  assert.equal(tong(E), t.tong);
});
