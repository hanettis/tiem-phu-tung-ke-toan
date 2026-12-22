import { test } from 'node:test';
import assert from 'node:assert/strict';
import { docTien } from '../../src/core/doc-so.js';
import { coQuyen } from '../../src/core/quyen.js';

test('đọc số tiền thành chữ', () => {
  assert.equal(docTien(330000), 'Ba trăm ba mươi nghìn đồng');
  assert.equal(docTien(396000), 'Ba trăm chín mươi sáu nghìn đồng');
  assert.equal(docTien(1005000), 'Một triệu không trăm lẻ năm nghìn đồng');
  assert.equal(docTien(21500), 'Hai mươi mốt nghìn năm trăm đồng');
  assert.equal(docTien(15000), 'Mười lăm nghìn đồng');
  assert.equal(docTien(0), 'Không đồng');
});

test('quyền theo vai trò', () => {
  assert.equal(coQuyen({ role: 'chu' }, 'khoaso'), true);
  assert.equal(coQuyen({ role: 'thungan' }, 'thutien'), true);
  assert.equal(coQuyen({ role: 'thungan' }, 'giam'), false);
  assert.equal(coQuyen({ role: 'tho' }, 'xem:ban'), false);
  assert.equal(coQuyen({ role: 'thungan', quyen: ['giam'] }, 'giam'), true);
  assert.equal(coQuyen(null, 'xem:xuong'), false);
});
