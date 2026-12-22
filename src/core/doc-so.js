// Đọc số tiền thành chữ, dùng trên hóa đơn.
const CS = ['không', 'một', 'hai', 'ba', 'bốn', 'năm', 'sáu', 'bảy', 'tám', 'chín'];

function docBaSo(n, du) {
  const a = Math.floor(n / 100), b = Math.floor((n % 100) / 10), c = n % 10, r = [];
  if (du || a) r.push(CS[a] + ' trăm');
  if (b === 0 && c && (du || a)) r.push('lẻ');
  else if (b === 1) r.push('mười');
  else if (b > 1) r.push(CS[b] + ' mươi');
  if (c) r.push(c === 1 && b > 1 ? 'mốt' : c === 5 && b >= 1 ? 'lăm' : CS[c]);
  return r.join(' ');
}

export function docTien(n) {
  n = Math.round(Number(n) || 0);
  if (!n) return 'Không đồng';
  const DV = ['', 'nghìn', 'triệu', 'tỷ', 'nghìn tỷ'], g = [];
  for (let x = n; x > 0; x = Math.floor(x / 1000)) g.push(x % 1000);
  const r = [];
  for (let i = g.length - 1; i >= 0; i--) {
    if (!g[i]) continue;
    r.push(docBaSo(g[i], i < g.length - 1) + (DV[i] ? ' ' + DV[i] : ''));
  }
  const s = r.join(' ');
  return s.charAt(0).toUpperCase() + s.slice(1) + ' đồng';
}
