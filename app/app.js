// Phần mềm tiệm phụ tùng · bản chạy thật, dữ liệu trên máy chủ Supabase.
import * as api from './api.js';
import { docTien } from '../src/core/doc-so.js';

const PHIEN_BAN = '2.5.1';
const $ = (s, g = document) => g.querySelector(s);
const $$ = (s, g = document) => [...g.querySelectorAll(s)];
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const tien = (n) => Math.round(Number(n) || 0).toLocaleString('vi-VN');
const so = (s) => Number(String(s ?? '').replace(/[^\d-]/g, '')) || 0;
const ngay = (d) => d ? new Date(d).toLocaleDateString('vi-VN') : '';
const gio = (d) => d ? new Date(d).toLocaleString('vi-VN', { dateStyle: 'short', timeStyle: 'short' }) : '';
const homNay = () => new Date().toISOString().slice(0, 10);
const dauThang = () => homNay().slice(0, 8) + '01';
const enc = encodeURIComponent;
const chuanSdt = (s) => String(s || '').replace(/\D/g, '');

function bao(msg, loi = false) {
  const d = document.createElement('div');
  d.textContent = msg; if (loi) d.className = 'loi';
  $('#thongbao').append(d); setTimeout(() => d.remove(), loi ? 6000 : 3000);
}
// Chạy một thao tác, báo lỗi máy chủ cho người dùng, khóa nút trong lúc chờ
async function lam(nut, fn) {
  if (nut) nut.disabled = true;
  try { return await fn(); } catch (e) { bao(e.message || String(e), true); throw e; } finally { if (nut) nut.disabled = false; }
}

// ===== trạng thái chung =====
const S = { toi: null, cai: null, hang: [], dv: [], dvPt: [], nv: [], ncc: [], loaiCp: [], trang: 'xuong' };
const co = (q) => S.toi && (S.toi.toan_quyen || (S.toi.quyen || []).includes(q));
const duocXem = (q) => q === '*' || (Array.isArray(q) ? q.some(co) : co(q));

const MENU = [
  ['xuong', 'Xưởng sửa chữa', 'xem:xuong'], ['ban', 'Bán tại quầy', 'xem:ban'], ['nhap', 'Nhập hàng', 'nhapkho'],
  ['hoadon', 'Hóa đơn', 'xem:hoadon'], ['danhmuc', 'Hàng hóa, dịch vụ', 'xem:danhmuc'],
  ['doituong', 'Danh mục đối tượng', ['xem:khach', 'xem:xuong', 'xem:ban', 'nhapkho']], ['so', 'Sổ hộ kinh doanh', 'xem:soketoan'],
  ['taikhoan', 'Tài khoản, cài đặt', '*'],
];
const TT = { bao_gia: ['Báo giá', 'vang'], da_duyet: ['Khách đã duyệt', 'xanh'], dang_sua: ['Đang sửa', 'xanh'],
             hoan_thanh: ['Sửa xong, chờ giao', 'luc'], da_giao: ['Đã giao', ''], huy: ['Đã hủy', 'do'] };
const HT = { tien_mat: 'Tiền mặt', chuyen_khoan: 'Chuyển khoản', ghi_no: 'Ghi nợ' };

// ===== khởi động =====
async function khoiDong() {
  const loai = api.nhanPhienTuLienKet();
  if (!api.coPhien()) return manDangNhap();
  if (loai === 'invite' || loai === 'recovery') return manDatMatKhau(loai);
  // Tải hồ sơ và danh mục cùng lúc để trang mở nhanh hơn
  const danhMuc = taiDanhMuc().then(() => null, (e) => e);
  try {
    S.toi = await api.rpc('my_profile');
  } catch (e) { return manDangNhap(e.message); }
  if (!S.toi) return manChuaNoi();
  if (S.toi.role === 'cho_cap_quyen') return manChoQuyen();
  const loiDm = await danhMuc;
  if (loiDm) await taiDanhMuc();
  const muon = location.hash.slice(1);
  const duoc = MENU.filter(([k, , q]) => duocXem(q));
  S.trang = duoc.find(([k]) => k === muon) ? muon : duoc[0][0];
  ve();
}
async function taiDanhMuc() {
  [S.cai, S.hang, S.dv, S.dvPt, S.nv, S.ncc, S.loaiCp] = await Promise.all([
    api.doc('shop_settings', 'select=*').then((r) => r[0] || {}),
    api.doc('parts', 'select=id,ma,ten,dvt,nhom,gia_ban,gia_si,ton,ngung_ban&order=ten'),
    api.doc('services', 'select=id,ma,ten,gia,nhom,ngung&order=ten'),
    api.doc('service_parts', 'select=service_id,part_id,sl'),
    api.doc('staff', 'select=id,ho_ten,cong_viec,role,nghi_viec&order=ho_ten'),
    api.doc('suppliers', 'select=id,ten,sdt,mst,dia_chi&order=ten'),
    api.doc('cost_types', 'select=id,ten,ngung&order=ten').catch(() => []),
  ]);
}
window.addEventListener('hashchange', () => {
  const k = location.hash.slice(1);
  if (S.toi && MENU.some(([m]) => m === k) && k !== S.trang) { S.trang = k; ve(); }
});

// ===== đăng nhập =====
async function manDangNhap(loiTruoc) {
  let coAdmin = true;
  try { coAdmin = await api.rpcKhach('co_admin'); } catch { /* mất mạng thì vẫn hiện ô đăng nhập */ }
  if (!coAdmin) return manKhoiTao();
  $('#app').innerHTML = `<form class="dangnhap" id="fDN">
    <h1>Tiệm phụ tùng</h1><p class="mo">Đăng nhập bằng tài khoản Admin của tiệm đã tạo cho bạn.</p>
    <label>Tên đăng nhập, số điện thoại hoặc email</label><input name="email" autocomplete="username" autocapitalize="none" required>
    <label style="margin-top:10px">Mật khẩu</label><input name="mk" type="password" autocomplete="current-password" required>
    <label class="ghi-nho"><input type="checkbox" name="nho" checked> Ghi nhớ đăng nhập trên máy này</label>
    <p class="mo" style="margin:2px 0 0">Máy dùng chung thì bỏ dấu: đóng trình duyệt là phải đăng nhập lại.</p>
    <button class="nut chinh-nut">Đăng nhập</button>
    <p class="loi" id="dnLoi">${esc(loiTruoc || '')}</p>
    <p class="mo">Quên mật khẩu: nhờ Admin của tiệm đặt lại. Tài khoản có email thật thì <a href="#" id="quen">gửi thư đặt lại</a>.</p></form>`;
  $('#fDN').onsubmit = async (e) => {
    e.preventDefault();
    const f = e.target;
    try { await lam(f.querySelector('button'), async () => api.dangNhap(await api.emailTu(f.email.value), f.mk.value, f.nho.checked)); khoiDong(); }
    catch (er) { $('#dnLoi').textContent = er.message; }
  };
  $('#quen').onclick = async (e) => {
    e.preventDefault();
    const email = $('#fDN').email.value.trim();
    if (!email.includes('@')) { $('#dnLoi').textContent = 'Nhập email của bạn vào ô trên trước'; return; }
    try { await api.quenMatKhau(email); $('#dnLoi').textContent = ''; bao('Đã gửi thư đặt lại mật khẩu, bạn mở email để làm tiếp'); }
    catch (er) { $('#dnLoi').textContent = er.message; }
  };
}
// Tiệm chưa có ai: tạo tài khoản Admin đầu tiên ngay trên trang
function manKhoiTao() {
  $('#app').innerHTML = `<form class="dangnhap" id="fKT">
    <h1>Bắt đầu dùng phần mềm</h1><p class="mo">Tiệm chưa có tài khoản nào. Tạo tài khoản Admin (toàn quyền) cho bạn trước, sau đó bạn tạo tài khoản cho nhân viên.</p>
    <label>Họ tên</label><input name="ten" required>
    <label style="margin-top:10px">Tên đăng nhập</label><input name="tdn" autocapitalize="none" placeholder="ví dụ: han" required>
    <label style="margin-top:10px">Số điện thoại (để đăng nhập bằng SĐT, không bắt buộc)</label><input name="sdt" inputmode="tel">
    <label style="margin-top:10px">Mật khẩu (ít nhất 6 ký tự)</label><input name="mk" type="password" minlength="6" autocomplete="new-password" required>
    <button class="nut chinh-nut">Tạo tài khoản Admin</button><p class="loi" id="ktLoi"></p></form>`;
  $('#fKT').onsubmit = async (e) => {
    e.preventDefault();
    const f = e.target;
    try {
      await lam(f.querySelector('button'), async () => {
        const r = await api.ham('tai-khoan', { hanh_dong: 'khoi_tao', ho_ten: f.ten.value.trim(), ten_dang_nhap: f.tdn.value.trim(), sdt: f.sdt.value.trim(), mat_khau: f.mk.value });
        await api.dangNhap(await api.emailTu(r.ten_dang_nhap), f.mk.value);
      });
      khoiDong();
    } catch (er) { $('#ktLoi').textContent = er.message; }
  };
}
function manDatMatKhau(loai) {
  $('#app').innerHTML = `<form class="dangnhap" id="fMK">
    <h1>${loai === 'invite' ? 'Chào mừng bạn' : 'Đặt lại mật khẩu'}</h1><p class="mo">Đặt mật khẩu để lần sau đăng nhập.</p>
    <label>Mật khẩu mới (ít nhất 8 ký tự)</label><input name="mk" type="password" minlength="8" autocomplete="new-password" required>
    <label style="margin-top:10px">Nhập lại</label><input name="mk2" type="password" minlength="8" autocomplete="new-password" required>
    <button class="nut chinh-nut">Lưu mật khẩu</button><p class="loi" id="mkLoi"></p></form>`;
  $('#fMK').onsubmit = async (e) => {
    e.preventDefault();
    const f = e.target;
    if (f.mk.value !== f.mk2.value) { $('#mkLoi').textContent = 'Hai mật khẩu không giống nhau'; return; }
    try { await lam(f.querySelector('button'), () => api.doiMatKhau(f.mk.value)); bao('Đã lưu mật khẩu'); khoiDong(); }
    catch (er) { $('#mkLoi').textContent = er.message; }
  };
}
function manChoQuyen() {
  $('#app').innerHTML = `<div class="dangnhap"><h1>Chờ cấp quyền</h1>
    <p>Xin chào <b>${esc(S.toi.ho_ten)}</b>. Tài khoản của bạn đã tạo xong nhưng chưa được giao việc.</p>
    <p class="mo">Bạn nhờ chủ tiệm hoặc Admin chọn vai trò cho bạn, rồi tải lại trang này.</p>
    <button class="nut" id="tl">Tải lại</button> <button class="nut" id="dx">Đăng xuất</button></div>`;
  $('#tl').onclick = () => location.reload();
  $('#dx').onclick = async () => { await api.dangXuat(); location.reload(); };
}
function manChuaNoi() {
  $('#app').innerHTML = `<div class="dangnhap"><h1>Chưa nối tài khoản</h1>
    <p>Tài khoản đăng nhập này chưa gắn với nhân viên nào trong tiệm, hoặc nhân viên đã nghỉ việc.</p>
    <button class="nut" id="dx">Đăng xuất</button></div>`;
  $('#dx').onclick = async () => { await api.dangXuat(); location.reload(); };
}

// ===== khung chính =====
function ve() {
  const duoc = MENU.filter(([, , q]) => duocXem(q));
  $('#app').innerHTML = `<div class="khung">
    <nav class="ben"><h1>${esc(S.cai.ten_tiem || 'Tiệm phụ tùng')}</h1>
      ${duoc.map(([k, t]) => `<a href="#${k}" class="${k === S.trang ? 'dang' : ''}">${t}</a>`).join('')}
      <div class="ai"><b>${esc(S.toi.ho_ten)}</b><br>${esc(S.toi.ten_vai_tro)}<br>
        <a href="#" id="dx">Đăng xuất</a><br><span>Phiên bản ${PHIEN_BAN}</span></div></nav>
    <main class="chinh" id="chinh"></main></div>`;
  $('#dx').onclick = async (e) => { e.preventDefault(); await api.dangXuat(); location.hash = ''; location.reload(); };
  // Bấm vào menu Tài khoản, cài đặt thì luôn về danh sách chức năng
  const cd = $('nav.ben a[href="#taikhoan"]');
  if (cd) cd.onclick = () => { sessionStorage.removeItem('tpt-cd'); if (S.trang === 'taikhoan') ve(); };
  const fn = { xuong: vXuong, ban: vBan, nhap: vNhap, hoadon: vHoaDon, danhmuc: vDanhMuc, so: vSo, doituong: vDoiTuong, taikhoan: vTaiKhoan }[S.trang];
  fn($('#chinh')).catch((e) => { $('#chinh').innerHTML = `<p class="loi">${esc(e.message)}</p>`; });
}

function hop(tieuDe, noiDung) {
  const n = document.createElement('div');
  n.className = 'mo-nen';
  n.innerHTML = `<div class="hop" role="dialog" aria-label="${esc(tieuDe)}"><h3>${esc(tieuDe)}</h3>${noiDung}</div>`;
  n.addEventListener('mousedown', (e) => { if (e.target === n) n.remove(); });
  document.body.append(n);
  const dong = () => n.remove();
  $$('[data-dong]', n).forEach((b) => (b.onclick = dong));
  return { el: $('.hop', n), dong };
}

// ===== ô tìm hàng, dịch vụ =====
// chon(muc): muc = {loai:'dv'|'pt', x}
// Nút ▾ bên phải ô nhập: bấm để xổ danh sách đầy đủ
function nutXo(o, input, mo) {
  const b = document.createElement('button');
  b.type = 'button'; b.className = 'nut-xo'; b.tabIndex = -1; b.title = 'Xem danh sách'; b.textContent = '▾';
  b.addEventListener('mousedown', (e) => { e.preventDefault(); input.focus(); mo(); });
  o.classList.add('co-xo'); o.append(b);
}
// Ô chọn dịch vụ, phụ tùng: gõ để lọc, bấm ▾ hoặc bấm vào ô trống để xem cả danh sách.
// Chưa có thì chọn dòng "+ Thêm ... mới" để thêm vào danh mục rồi dùng luôn.
function oTim(o, { dichVu = true, phuTung = true, chon, themMoi = true }) {
  const input = $('input', o), ul = document.createElement('ul');
  ul.hidden = true; o.append(ul);
  let ds = [], i = 0;
  const bo = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/đ/g, 'd');
  const duocThemDv = () => themMoi && dichVu && co('gia');
  const duocThemPt = () => themMoi && phuTung && (co('gia') || co('nhapkho'));
  const veDs = () => {
    ul.innerHTML = ds.map((m, k) => m.them
      ? `<li data-k="${k}" class="them-moi ${k === i ? 'chon' : ''}">+ Thêm ${m.them === 'dv' ? 'dịch vụ' : 'phụ tùng, vật tư'} mới${m.q ? ` "${esc(m.q)}"` : ''}</li>`
      : `<li data-k="${k}" class="${k === i ? 'chon' : ''}"><span>${m.loai === 'dv' ? '🔧 ' : ''}${esc(m.x.ten)}
      <span class="mo">${esc(m.x.ma)}${m.loai === 'pt' ? ' · tồn ' + Number(m.x.ton) : ''}</span></span><b>${tien(m.loai === 'dv' ? m.x.gia : m.x.gia_ban)}</b></li>`).join('');
    ul.hidden = !ds.length;
    ul.querySelector('.chon')?.scrollIntoView({ block: 'nearest' });
  };
  const loc = (q0) => {
    const q = bo(q0.trim());
    ds = [...(dichVu ? S.dv.filter((d) => !d.ngung).map((x) => ({ loai: 'dv', x })) : []),
          ...(phuTung ? S.hang.filter((h) => !h.ngung_ban).map((x) => ({ loai: 'pt', x })) : [])]
      .filter((m) => !q || bo(m.x.ten + ' ' + m.x.ma).includes(q)).slice(0, q ? 15 : 60);
    if (duocThemDv()) ds.push({ them: 'dv', q: q0.trim() });
    if (duocThemPt()) ds.push({ them: 'pt', q: q0.trim() });
    i = 0; veDs();
  };
  input.addEventListener('input', () => { if (input.value.trim()) loc(input.value); else { ds = []; veDs(); } });
  input.addEventListener('click', () => { if (!input.value.trim()) loc(''); });
  nutXo(o, input, () => (ul.hidden ? loc('') : (ds = [], veDs())));
  const lay = (k) => {
    const m = ds[k]; if (!m) return;
    ds = []; veDs();
    if (m.them) {
      const xong = (x) => { if (x) { input.value = ''; chon({ loai: m.them, x }); } };
      return m.them === 'dv' ? hopDv(null, xong, { ten: input.value.trim() }) : hopHang(null, xong, { ten: input.value.trim() });
    }
    input.value = ''; chon(m); input.focus();
  };
  input.addEventListener('keydown', (e) => {
    if (ul.hidden) return;
    if (e.key === 'ArrowDown') { i = Math.min(i + 1, ds.length - 1); veDs(); e.preventDefault(); }
    else if (e.key === 'ArrowUp') { i = Math.max(i - 1, 0); veDs(); e.preventDefault(); }
    else if (e.key === 'Enter') { e.preventDefault(); if (ds[i] && !ds[i].them) lay(i); else { ds = []; veDs(); } }
    else if (e.key === 'Escape') { ds = []; veDs(); }
  });
  ul.addEventListener('mousedown', (e) => { const li = e.target.closest('li'); if (li) { e.preventDefault(); lay(+li.dataset.k); } });
  input.addEventListener('blur', () => setTimeout(() => { if (document.activeElement !== input) ul.hidden = true; }, 150));
}
// Gõ tên hoặc số điện thoại: hiện khách đã lưu, chọn là điền sẵn thông tin. inputs: các ô nhập, chon(kh)
const KH_COT = 'select=id,ten,sdt,loai,mst,dia_chi,vehicles(bien_so,km_gan_nhat)';
function goiyKhach(inputs, chon) {
  for (const input of inputs) {
    const o = input.parentElement; o.classList.add('goiy-kh');
    const ul = document.createElement('ul'); ul.hidden = true; o.append(ul);
    let ds = [], i = 0, hen;
    const veDs = () => {
      ul.innerHTML = ds.map((k, n) => k.them ? `<li data-k="${n}" class="them-moi ${n === i ? 'chon' : ''}">+ Thêm khách mới${k.q ? ` "${esc(k.q)}"` : ''}</li>`
        : `<li data-k="${n}" class="${n === i ? 'chon' : ''}"><span><b>${esc(k.ten)}</b> ${k.loai === 'gara' ? '<span class="nhan">Gara</span>' : ''}
        <span class="mo">${esc(k.sdt || 'chưa có SĐT')}${k.vehicles?.length ? ' · ' + k.vehicles.map((v) => esc(v.bien_so)).join(', ') : ''}</span></span></li>`).join('');
      ul.hidden = !ds.length;
    };
    const tim = (q) => {
      clearTimeout(hen);
      const d = chuanSdt(q), laSo = /^[\d\s.+-]+$/.test(q);
      hen = setTimeout(async () => {
        const loc = !q ? '' : laSo ? `&sdt=like.*${enc(d)}*` : `&ten=ilike.*${enc(q.replace(/[*,()]/g, ''))}*`;
        try { ds = await api.doc('customers', `${KH_COT}${loc}&order=${q ? 'ten' : 'created_at.desc'}&limit=${q ? 10 : 30}`); } catch { ds = []; }
        ds.push({ them: true, q });
        i = 0; veDs();
      }, q ? 200 : 0);
    };
    input.addEventListener('input', () => { const q = input.value.trim(); if (q) tim(q); else { ds = []; veDs(); } });
    input.addEventListener('click', () => { if (!input.value.trim()) tim(''); });
    nutXo(o, input, () => (ul.hidden ? tim('') : (ds = [], veDs())));
    const lay = (n) => {
      const k = ds[n]; if (!k) return; ds = []; veDs();
      if (k.them) { const q = input.value.trim(); return hopKhach(/^[\d\s.+-]+$/.test(q) ? { sdt: q } : { ten: q }, (kh) => kh && chon({ ...kh, vehicles: [] })); }
      chon(k);
    };
    input.addEventListener('keydown', (e) => {
      if (ul.hidden) return;
      if (e.key === 'ArrowDown') { i = Math.min(i + 1, ds.length - 1); veDs(); e.preventDefault(); }
      else if (e.key === 'ArrowUp') { i = Math.max(i - 1, 0); veDs(); e.preventDefault(); }
      else if (e.key === 'Enter') { e.preventDefault(); if (ds[i] && !ds[i].them) lay(i); else { ds = []; veDs(); } }
      else if (e.key === 'Escape') { ds = []; veDs(); }
    });
    ul.addEventListener('mousedown', (e) => { const li = e.target.closest('li'); if (li) { e.preventDefault(); lay(+li.dataset.k); } });
    input.addEventListener('blur', () => setTimeout(() => { if (document.activeElement !== input) ul.hidden = true; }, 150));
  }
}
// Gợi ý từ một danh sách có sẵn: tim(q) trả về các mục, veMuc(x) là HTML một mục, chon(x)
// them: { nhan: 'nhà cung cấp', lam(q) } thêm dòng "+ Thêm ... mới" cuối danh sách
function goiyDs(inputs, tim, veMuc, chon, them) {
  for (const input of inputs) {
    const o = input.parentElement; o.classList.add('goiy-kh');
    const ul = document.createElement('ul'); ul.hidden = true; o.append(ul);
    let ds = [], i = 0;
    const veDs = () => { ul.innerHTML = ds.map((x, n) => x.__them ? `<li data-k="${n}" class="them-moi ${n === i ? 'chon' : ''}">+ Thêm ${them.nhan} mới${x.q ? ` "${esc(x.q)}"` : ''}</li>`
      : `<li data-k="${n}" class="${n === i ? 'chon' : ''}">${veMuc(x)}</li>`).join(''); ul.hidden = !ds.length; };
    const mo = (q) => { ds = tim(q); if (them) ds.push({ __them: true, q }); i = 0; veDs(); };
    input.addEventListener('input', () => { const q = input.value.trim(); if (q) mo(q); else { ds = []; veDs(); } });
    input.addEventListener('click', () => { if (!input.value.trim()) mo(''); });
    nutXo(o, input, () => (ul.hidden ? mo('') : (ds = [], veDs())));
    const lay = (n) => { const x = ds[n]; if (!x) return; ds = []; veDs(); if (x.__them) them.lam(input.value.trim()); else chon(x); };
    input.addEventListener('keydown', (e) => {
      if (ul.hidden) return;
      if (e.key === 'ArrowDown') { i = Math.min(i + 1, ds.length - 1); veDs(); e.preventDefault(); }
      else if (e.key === 'ArrowUp') { i = Math.max(i - 1, 0); veDs(); e.preventDefault(); }
      else if (e.key === 'Enter') { e.preventDefault(); if (ds[i] && !ds[i].__them) lay(i); else { ds = []; veDs(); } }
      else if (e.key === 'Escape') { ds = []; veDs(); }
    });
    ul.addEventListener('mousedown', (e) => { const li = e.target.closest('li'); if (li) { e.preventDefault(); lay(+li.dataset.k); } });
    input.addEventListener('blur', () => setTimeout(() => { if (document.activeElement !== input) ul.hidden = true; }, 150));
  }
}
// Lưu khách vào danh mục nếu chưa có (theo số điện thoại), trả về id khách
async function luuKhach(ten, sdt) {
  const d = chuanSdt(sdt);
  if (!d) return null;
  const cu = (await api.doc('customers', `select=id,ten&sdt=eq.${d}`))[0];
  if (cu) return cu.id;
  const [moi] = await api.them('customers', { ten: ten || 'Khách lẻ', sdt: d });
  return moi.id;
}

// Dòng của phiếu từ một dịch vụ: dòng công và vật tư đi kèm
function dongTuMuc(m, sl = 1) {
  if (m.loai === 'pt') return [{ loai: 'pt', part_id: m.x.id, ten: m.x.ten, sl, gia: m.x.gia_ban }];
  return [{ loai: 'cong', service_id: m.x.id, ten: m.x.ten, sl, gia: m.x.gia },
          ...S.dvPt.filter((k) => k.service_id === m.x.id).map((k) => {
            const p = S.hang.find((h) => h.id === k.part_id) || {};
            return { loai: 'pt', part_id: k.part_id, ten: p.ten, sl: Number(k.sl) * sl, gia: p.gia_ban };
          })];
}
function bangDong(dong, { sua = true } = {}) {
  if (!dong.length) return '<p class="rong">Chưa có dòng nào. Gõ tên dịch vụ hoặc phụ tùng ở ô trên.</p>';
  return `<table><tr><th>Nội dung</th><th class="so">SL</th><th class="so">Đơn giá</th><th class="so">Thành tiền</th>${sua ? '<th></th>' : ''}</tr>
    ${dong.map((d, k) => `<tr><td>${d.loai === 'cong' ? '🔧 ' : ''}${esc(d.ten)}</td>
      <td class="so">${sua ? `<input data-sl="${k}" value="${Number(d.sl)}" style="width:70px;text-align:right" inputmode="decimal">` : Number(d.sl)}</td>
      <td class="so">${sua ? `<input data-gia="${k}" value="${tien(d.gia)}" style="width:110px;text-align:right" inputmode="numeric">` : tien(d.gia)}</td>
      <td class="so">${tien(d.sl * d.gia)}</td>${sua ? `<td><button class="nut nho do" data-xoa="${k}" title="Bỏ dòng">✕</button></td>` : ''}</tr>`).join('')}</table>`;
}
function ganSuaDong(el, dong, veLai0) {
  const veLai = () => setTimeout(veLai0, 0);   // vẽ lại sau khi ô nhập mất focus xong
  $$('[data-sl]', el).forEach((i) => (i.onchange = () => { dong[i.dataset.sl].sl = Number(i.value.replace(',', '.')) || 1; veLai(); }));
  $$('[data-gia]', el).forEach((i) => (i.onchange = () => { dong[i.dataset.gia].gia = so(i.value); veLai(); }));
  $$('[data-xoa]', el).forEach((b) => (b.onclick = () => { dong.splice(+b.dataset.xoa, 1); veLai(); }));
}
// Bảng báo giá nhập theo dòng như Excel. Mỗi dòng: gõ tên để chọn dịch vụ, phụ tùng trong danh mục,
// hoặc ghi tự do (tính là tiền công, việc khác). Sửa số lượng, đơn giá ngay trên dòng.
// dong: danh sách phẳng [{id?, loai, part_id, service_id, ten, sl, gia, cha?, mo?}]. Phụ tùng thuộc công việc có cha = dòng công việc,
// đứng ngay sau công việc đó. Công việc có nút + để mở phụ tùng của nó (thụt vào) và thêm phụ tùng cho việc đó.
const conCua = (dong, d) => dong.filter((x) => x.cha === d);
function sapNhom(dong) {   // xếp lại: công việc, rồi các phụ tùng của nó
  const goc = dong.filter((d) => !d.cha || !dong.includes(d.cha));
  goc.forEach((d) => { d.cha = null; });
  const kq = goc.flatMap((d) => [d, ...conCua(dong, d)]);
  dong.splice(0, dong.length, ...kq);
}
function luoiDong(host, dong, { onDoi = () => {} } = {}) {
  const trong = (cha = null) => ({ loai: cha ? 'pt' : 'cong', ten: '', sl: 1, gia: 0, cha });
  if (!dong.length) dong.push(trong());
  const ton = (d) => { const h = S.hang.find((x) => x.id === d.part_id); return h ? ' · tồn ' + Number(h.ton) : ''; };
  const nhan = (d) => {
    if (d.part_id) return 'Phụ tùng' + ton(d);
    const c = conCua(dong, d).filter((x) => x.ten.trim());
    const pt = c.length ? `${c.length} phụ tùng · ${tien(tongDong(c))} đ` : '';
    return [d.service_id ? 'Dịch vụ' : d.ten.trim() ? 'Tiền công, việc khác' : '', pt].filter(Boolean).join(' · ');
  };
  const laViec = (d) => !d.cha && d.loai === 'cong';
  const ve = (focus) => {
    sapNhom(dong);
    let so_ = 0;
    const hang = [];
    dong.forEach((d, k) => {
      if (d.cha && !d.cha.mo) return;
      const con = !!d.cha;
      hang.push(`<tr class="${con ? 'dong-con' : ''}">
        <td class="mo">${con ? '' : ++so_}</td>
        <td><div class="o-ten">${laViec(d) ? `<button class="nut-mo" data-mo="${k}" title="${d.mo ? 'Thu gọn' : 'Xem, thêm phụ tùng của việc này'}">${d.mo ? '−' : '+'}</button>` : ''}
          <div class="goiy"><input data-ten="${k}" value="${esc(d.ten)}" placeholder="${con ? 'Gõ tên phụ tùng của việc này' : 'Gõ tên dịch vụ, phụ tùng, hoặc ghi việc khác'}" autocomplete="off"></div></div>
          <span class="mo" data-nhan="${k}">${nhan(d)}</span></td>
        <td class="so"><input data-sl="${k}" value="${Number(d.sl)}" style="width:64px;text-align:right" inputmode="decimal"></td>
        <td class="so"><input data-gia="${k}" value="${d.gia ? tien(d.gia) : ''}" placeholder="0" style="width:110px;text-align:right" inputmode="numeric"></td>
        <td class="so" data-tt="${k}">${tien(Math.round(d.sl * d.gia))}</td>
        <td><button class="nut nho do" data-xoa="${k}" title="${laViec(d) && conCua(dong, d).length ? 'Bỏ việc này và phụ tùng của nó' : 'Bỏ dòng'}">✕</button></td></tr>`);
      const cuoiNhom = laViec(d) ? d : d.cha;
      const keTiep = dong[k + 1];
      if (cuoiNhom && cuoiNhom.mo && (!keTiep || keTiep.cha !== cuoiNhom)) {
        hang.push(`<tr class="dong-con"><td></td><td colspan="5"><button class="nut nho" data-thempt="${dong.indexOf(cuoiNhom)}">+ Thêm phụ tùng cho "${esc(cuoiNhom.ten || 'việc này')}"</button></td></tr>`);
      }
    });
    host.innerHTML = `<div class="luoi-dong"><table><tr><th>#</th><th style="min-width:260px">Nội dung</th>
      <th class="so">SL</th><th class="so">Đơn giá</th><th class="so">Thành tiền</th><th></th></tr>${hang.join('')}</table></div>
      <button class="nut" data-them style="margin-top:6px">+ Thêm dòng</button>`;
    $$('[data-ten]', host).forEach((i) => {
      const k = +i.dataset.ten, d = dong[k];
      i.addEventListener('input', () => { d.ten = i.value; $(`[data-nhan="${k}"]`, host).textContent = nhan(d); });
      oTim(i.parentElement, { dichVu: !d.cha, chon: (m) => {
        const moi = dongTuMuc(m);
        if (d.cha) { Object.assign(d, moi[0], { cha: d.cha }); ve(k); onDoi(); return; }
        const [dau, ...them_] = moi;
        them_.forEach((x) => { x.cha = dau; });
        Object.assign(d, dau, { mo: false }); them_.forEach((x) => { x.cha = d; });
        dong.splice(k + 1, 0, ...them_);
        if (!dong.some((x) => !x.cha && !x.ten.trim())) dong.push(trong());
        sapNhom(dong);
        ve(dong.findIndex((x) => !x.cha && !x.ten.trim())); onDoi();
      } });
    });
    $$('[data-mo]', host).forEach((b) => (b.onclick = () => { const d = dong[b.dataset.mo]; d.mo = !d.mo; ve(); }));
    $$('[data-thempt]', host).forEach((b) => (b.onclick = () => {
      const cha = dong[b.dataset.thempt], x = trong(cha);
      const sau = dong.indexOf(conCua(dong, cha).pop() || cha);
      dong.splice(sau + 1, 0, x); ve(dong.indexOf(x));
    }));
    $$('[data-sl]', host).forEach((i) => (i.oninput = () => { const d = dong[i.dataset.sl]; d.sl = Number(i.value.replace(',', '.')) || 0; capNhat(i.dataset.sl); }));
    $$('[data-gia]', host).forEach((i) => {
      i.oninput = () => { dong[i.dataset.gia].gia = so(i.value); capNhat(i.dataset.gia); };
      i.onblur = () => { i.value = dong[i.dataset.gia].gia ? tien(dong[i.dataset.gia].gia) : ''; };
      i.onkeydown = (e) => { if (e.key === 'Enter') { e.preventDefault(); them(); } };
    });
    $$('[data-xoa]', host).forEach((b) => (b.onclick = () => {
      const d = dong[b.dataset.xoa];
      const bo = new Set([d, ...conCua(dong, d)]);
      dong.splice(0, dong.length, ...dong.filter((x) => !bo.has(x)));
      if (!dong.length) dong.push(trong());
      ve(); onDoi();
    }));
    $('[data-them]', host).onclick = them;
    if (focus != null && focus >= 0) $(`[data-ten="${focus}"]`, host)?.focus();
  };
  const capNhat = (k) => {
    const d = dong[k]; $(`[data-tt="${k}"]`, host).textContent = tien(Math.round(d.sl * d.gia));
    if (d.cha) { const kc = dong.indexOf(d.cha); const n = $(`[data-nhan="${kc}"]`, host); if (n) n.textContent = nhan(d.cha); }
    onDoi();
  };
  const them = () => { dong.push(trong()); ve(dong.length - 1); };
  ve();
  return { ve };
}
// Dòng đã nhập xong để gửi lên máy chủ; báo lỗi nếu có dòng chưa rõ
function dongHopLe(dong) {
  const ds = dong.filter((d) => d.ten.trim() || d.gia);
  ds.forEach((d) => { if (d.cha && !ds.includes(d.cha)) d.cha = null; });
  const loi = ds.find((d) => !d.ten.trim()) ? 'Có dòng có giá nhưng chưa ghi nội dung'
    : ds.find((d) => !(d.sl > 0)) ? 'Số lượng phải lớn hơn 0' : '';
  return { ds, loi };
}
const tongDong = (dong) => dong.reduce((s, d) => s + Math.round(d.sl * d.gia), 0);
const thueSuat = () => Number(S.cai.vat_mac_dinh || 0);

// ===== XƯỞNG =====
async function vXuong(el) {
  const loc = sessionStorage.getItem('tpt-loc') || 'dang';
  const NHOM = { dang: ['bao_gia', 'da_duyet', 'dang_sua', 'hoan_thanh'], da_giao: ['da_giao'], huy: ['huy'] };
  const ds = await api.doc('repair_orders', `select=id,so,bien_so,khach,sdt,trang_thai,ngay_nhan,nhanh,tho_id,mo_ta&trang_thai=in.(${NHOM[loc].join(',')})&order=ngay_nhan.desc&limit=200`);
  el.innerHTML = `<h2>Xưởng sửa chữa</h2>
    <div class="hang khong-in" style="margin-bottom:12px">
      <div style="flex:0 0 auto"><button class="nut chinh-nut" id="tiepNhan">+ Tiếp nhận xe</button>
      ${co('thutien') ? '<button class="nut" id="suaNhanh">⚡ Sửa nhanh</button>' : ''}</div>
      <div class="tab" style="flex:1 1 auto;justify-content:flex-end;margin:0">
        ${[['dang', 'Đang làm'], ['da_giao', 'Đã giao'], ['huy', 'Đã hủy']].map(([k, t]) => `<button data-loc="${k}" class="${k === loc ? 'dang' : ''}">${t}</button>`).join('')}</div></div>
    ${ds.length ? '' : '<p class="rong the">Không có phiếu nào.</p>'}
    ${loc === 'dang' ? NHOM.dang.map((t) => {
      const c = ds.filter((o) => o.trang_thai === t);
      return `<h3 style="margin:16px 0 8px;font-size:15px">${TT[t][0]} <span class="nhan">${c.length}</span></h3>
        <div class="luoi">${c.map(theXe).join('') || '<p class="mo">Trống</p>'}</div>`;
    }).join('') : `<div class="luoi">${ds.map(theXe).join('')}</div>`}`;
  $$('[data-loc]', el).forEach((b) => (b.onclick = () => { sessionStorage.setItem('tpt-loc', b.dataset.loc); vXuong(el); }));
  $$('[data-don]', el).forEach((p) => (p.onclick = () => moPhieu(p.dataset.don, () => vXuong(el))));
  $('#tiepNhan').onclick = () => hopTiepNhan(false, () => vXuong(el));
  if ($('#suaNhanh')) $('#suaNhanh').onclick = () => hopTiepNhan(true, () => vXuong(el));
}
function theXe(o) {
  const tho = S.nv.find((n) => n.id === o.tho_id);
  return `<div class="phieu" data-don="${o.id}" tabindex="0"><b>${esc(o.bien_so || 'Sửa nhanh')}</b> <span class="nhan ${TT[o.trang_thai][1]}">${TT[o.trang_thai][0]}</span>
    <div>${esc(o.khach || 'Khách lẻ')} ${o.sdt ? '· ' + esc(o.sdt) : ''}</div>
    <div class="mo">${esc(o.so)} · ${gio(o.ngay_nhan)}${tho ? ' · thợ ' + esc(tho.ho_ten) : ''}</div>
    ${o.hen_xong && !['da_giao', 'huy'].includes(o.trang_thai) ? `<div><span class="nhan ${new Date(o.hen_xong) < new Date() && o.trang_thai !== 'hoan_thanh' ? 'do' : 'vang'}">Hẹn lấy ${gio(o.hen_xong)}</span></div>` : ''}
    ${o.mo_ta ? `<div class="mo">${esc(o.mo_ta)}</div>` : ''}</div>`;
}

function hopTiepNhan(nhanh, xong) {
  const dong = [];
  const h = hop(nhanh ? 'Sửa nhanh, thu tiền luôn' : 'Tiếp nhận xe, lập báo giá', `
    <section class="khoi"><div class="khoi-dau"><b>1. Khách hàng${nhanh ? '' : ', xe'}</b><span class="mo" id="khTT">Gõ số điện thoại hoặc biển số để tìm khách cũ</span></div>
      <div class="hang">
        <div><label>Số điện thoại</label><input id="sdt" inputmode="tel" autocomplete="off" placeholder="09xx xxx xxx"></div>
        <div><label>Tên khách</label><input id="kh" placeholder="Khách lẻ"></div>
        <div><label>Biển số${nhanh ? ' (không bắt buộc)' : ''}</label><input id="bs" autocomplete="off" style="text-transform:uppercase"></div>
        ${nhanh ? '' : '<div><label>Số km</label><input id="km" inputmode="numeric"></div>'}</div>
      ${nhanh ? '' : `<div style="margin-top:8px"><label>Khách tả lỗi</label><input id="mt" placeholder="Ghi đúng lời khách nói"></div>
      <div class="hang" style="margin-top:8px"><div><label>Mức xăng</label><select id="xang"><option></option><option>Gần hết</option><option>1/4</option><option>1/2</option><option>3/4</option><option>Đầy</option></select></div>
        <div><label>Tình trạng bên ngoài</label><input id="tt" placeholder="Trầy, móp..."></div><div><label>Đồ khách để lại</label><input id="do"></div></div>`}
    </section>
    <section class="khoi khoi-ct"><div class="khoi-dau"><b>2. ${nhanh ? 'Việc làm, phụ tùng' : 'Chi tiết báo giá'}</b>
        <span class="mo">Gõ tên để chọn dịch vụ, phụ tùng có sẵn. Việc không có trong danh mục thì ghi tự do, tính là tiền công.</span></div>
      <div id="dong"></div>
      <p class="tong" style="text-align:right;margin:10px 0 0">Tổng cộng: <span id="tg">0</span> đ</p></section>
    ${nhanh ? `<section class="khoi"><div class="khoi-dau"><b>3. Thu tiền</b></div><div class="hang"><div><label>Hình thức</label><select id="ht"><option value="tien_mat">Tiền mặt</option><option value="chuyen_khoan">Chuyển khoản</option></select></div>
      <div><label>Khách đưa</label><input id="kt" inputmode="numeric"></div><div><label>Tiền thối</label><input id="thoi" disabled></div></div></section>` : ''}
    <p class="loi" id="loi"></p>
    <div class="cuoi"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="luu">${nhanh ? 'Thu tiền, in hóa đơn' : 'Lưu báo giá'}</button></div>`);
  h.el.classList.add('hop-rong');
  const veLai = () => {
    const t = Math.round(tongDong(dong) * (1 + thueSuat() / 100));
    $('#tg', h.el).textContent = tien(t);
    if (nhanh) $('#thoi', h.el).value = so($('#kt', h.el).value) ? tien(so($('#kt', h.el).value) - t) : '';
  };
  luoiDong($('#dong', h.el), dong, { onDoi: () => veLai() });
  if (nhanh) $('#kt', h.el).oninput = veLai;
  // khách cũ: gõ số điện thoại hoặc biển số thì điền tên; khách mới thì báo sẽ lưu vào danh mục
  const timKhach = async () => {
    const bs = $('#bs', h.el).value.trim().toUpperCase(), sdt = chuanSdt($('#sdt', h.el).value);
    const tt = $('#khTT', h.el);
    try {
      let kh = null;
      if (sdt) kh = (await api.doc('customers', `select=ten,sdt&sdt=eq.${enc(sdt)}`))[0];
      if (!kh && bs) {
        const v = (await api.doc('vehicles', `select=bien_so,km_gan_nhat,customers(ten,sdt)&bien_so=eq.${enc(bs)}`))[0];
        if (v && v.customers) kh = v.customers;
      }
      if (kh) {
        $('#kh', h.el).value ||= kh.ten; $('#sdt', h.el).value ||= kh.sdt || '';
        tt.innerHTML = `<span class="nhan luc">Khách cũ</span> ${esc(kh.ten)}${kh.sdt ? ' · ' + esc(kh.sdt) : ''}`;
      } else tt.innerHTML = sdt ? '<span class="nhan xanh">Khách mới</span> sẽ lưu vào danh mục khách hàng khi lưu phiếu' : 'Gõ số điện thoại hoặc biển số để tìm khách cũ';
    } catch { /* không có quyền xem khách thì bỏ qua */ }
  };
  $('#bs', h.el).onchange = timKhach; $('#sdt', h.el).onchange = timKhach;
  goiyKhach([$('#sdt', h.el), $('#kh', h.el)], (kh) => {
    $('#sdt', h.el).value = kh.sdt || ''; $('#kh', h.el).value = kh.ten;
    const xe = kh.vehicles || [];
    if (xe.length === 1 && !$('#bs', h.el).value.trim()) { $('#bs', h.el).value = xe[0].bien_so; if ($('#km', h.el) && xe[0].km_gan_nhat) $('#km', h.el).placeholder = 'lần trước ' + tien(xe[0].km_gan_nhat); }
    $('#khTT', h.el).innerHTML = `<span class="nhan luc">Khách cũ</span> ${esc(kh.ten)}${kh.sdt ? ' · ' + esc(kh.sdt) : ''}
      ${xe.length > 1 ? ' · chọn xe: ' + xe.map((v) => `<a href="#" data-bsx="${esc(v.bien_so)}">${esc(v.bien_so)}</a>`).join(', ') : ''}`;
    $$('[data-bsx]', h.el).forEach((a) => (a.onclick = (e) => { e.preventDefault(); $('#bs', h.el).value = a.dataset.bsx; }));
    ($('#bs', h.el).value ? ($('#mt', h.el) || $('#dong input', h.el)) : $('#bs', h.el))?.focus();
  });
  veLai();
  $('#sdt', h.el).focus();
  $('#luu', h.el).onclick = (e) => lam(e.target, async () => {
    const v = (id) => ($('#' + id, h.el) || {}).value?.trim() || '';
    if (!nhanh && !v('bs')) { $('#loi', h.el).textContent = 'Cần nhập biển số xe'; return; }
    const { ds, loi } = dongHopLe(dong);
    if (loi) { $('#loi', h.el).textContent = loi; return; }
    if (!ds.length) { $('#loi', h.el).textContent = 'Phiếu chưa có dòng nào'; return; }
    const p = { nhanh, bien_so: v('bs').toUpperCase(), sdt: chuanSdt(v('sdt')), khach: v('kh'),
      lines: ds.map((d) => ({ loai: d.loai, part_id: d.part_id, ten: d.ten.trim(), sl: d.sl, gia: d.gia, ...(d.cha ? { cha: ds.indexOf(d.cha) } : {}) })) };
    if (!nhanh) Object.assign(p, { km: so(v('km')) || null, mo_ta: v('mt') });
    const id = await api.rpc('create_repair_order', { p });
    if (!nhanh && (v('xang') || v('tt') || v('do') || v('km'))) {
      await api.sua('repair_orders', 'id=eq.' + id, { kiem_tra: { km: so(v('km')) || null, xang: v('xang'), tinh_trang: v('tt'), do_de_lai: v('do') } });
    }
    if (nhanh) {
      const hd = await api.rpc('deliver_repair_order', { p_order: id, p_hinh_thuc: v('ht'), p_khach_tra: so(v('kt')) || null,
        p_nguoi_mua: { ten: v('kh') || 'Khách lẻ' } });
      h.dong(); xong(); xemHoaDon(hd); return;
    }
    h.dong(); bao('Đã lưu báo giá'); xong(); moPhieu(id, xong);
  });
}

async function moPhieu(id, xong, dangMo = []) {
  const [o] = await api.doc('repair_orders', 'select=*&id=eq.' + id);
  const [dong, ev, [t], hd] = await Promise.all([
    api.doc('repair_order_lines', `select=*&order_id=eq.${id}&order=stt,id`),
    api.doc('repair_order_events', `select=luc,noi_dung,staff_id&order_id=eq.${id}&order=luc`),
    api.rpc('order_totals', { p_order: id }),
    co('xem:hoadon') ? api.doc('invoices', `select=id&repair_order_id=eq.${id}`) : Promise.resolve([]),
  ]);
  const choKhach = dong.filter((d) => d.phat_sinh && d.dong_y === null);
  const trangDong = (d) => d.dong_y === false ? '<span class="nhan do">Đã bỏ</span>'
    : d.phat_sinh && d.dong_y === null ? '<span class="nhan vang">Phát sinh, chờ khách</span>'
    : d.phat_sinh ? '<span class="nhan xanh">Phát sinh</span>' : '';
  const suaBG = o.trang_thai === 'bao_gia' && co('xem:xuong');
  const dangSua = ['da_duyet', 'dang_sua'].includes(o.trang_thai) && co('xem:xuong');
  const xepXem = dong.filter((d) => !d.thuoc_dong || !dong.some((x) => x.id === d.thuoc_dong))
    .flatMap((d) => [d, ...dong.filter((x) => x.thuoc_dong === d.id)]);
  const coChon = choKhach.length;
  const henVal = (x) => { if (!x) return ''; const d = new Date(x); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); };
  const tho = S.nv.filter((n) => !n.nghi_viec && (n.role === 'tho' || n.cong_viec === 'tho'));
  const h = hop(`${o.so} · ${o.bien_so || 'Sửa nhanh'}`, `
    <p><span class="nhan ${TT[o.trang_thai][1]}">${TT[o.trang_thai][0]}</span> ${esc(o.khach || 'Khách lẻ')} ${o.sdt ? '· ' + esc(o.sdt) : ''}
      ${o.km ? '· ' + tien(o.km) + ' km' : ''} <span class="mo">· nhận lúc ${gio(o.ngay_nhan)}</span>
      ${o.hen_xong && !['bao_gia'].includes(o.trang_thai) ? `<span class="nhan vang">Hẹn lấy xe ${gio(o.hen_xong)}</span>` : ''}</p>
    ${o.mo_ta ? `<p class="mo">Khách tả: ${esc(o.mo_ta)}</p>` : ''}
    ${o.kiem_tra && (o.kiem_tra.xang || o.kiem_tra.tinh_trang || o.kiem_tra.do_de_lai) ? `<p class="mo">Kiểm tra xe: ${esc([o.kiem_tra.xang && 'xăng ' + o.kiem_tra.xang, o.kiem_tra.tinh_trang, o.kiem_tra.do_de_lai && 'để lại: ' + o.kiem_tra.do_de_lai].filter(Boolean).join(' · '))}</p>` : ''}
    ${suaBG ? `<p class="mo khong-in">Khách muốn bớt việc thì bấm ✕ ở dòng đó, đổi số lượng, giá ngay trên bảng rồi lưu lại.</p>
      <div id="bgSua"></div><p style="text-align:right"><span class="tong">Tổng báo giá: <span id="bgTong">0</span> đ</span></p>
      <div style="display:flex;justify-content:flex-end;gap:8px" class="khong-in"><button class="nut" id="bgIn">In báo giá</button><button class="nut" id="bgLuu">Lưu sửa phiếu</button></div>` : `
    <table><tr>${coChon ? '<th>Khách đồng ý</th>' : ''}<th>Nội dung</th><th class="so">SL</th><th class="so">Đơn giá</th><th class="so">Thành tiền</th><th></th></tr>
      ${xepXem.map((d, k) => `<tr class="${d.thuoc_dong ? 'dong-con' : ''}" ${d.thuoc_dong ? `data-cua="${d.thuoc_dong}" hidden` : ''} style="${d.dong_y === false ? 'opacity:.55;text-decoration:line-through' : ''}">
        ${coChon ? `<td>${o.trang_thai === 'bao_gia' || (d.phat_sinh && d.dong_y === null) ? `<input type="checkbox" data-dy="${d.id}" checked style="width:auto">` : ''}</td>` : ''}
        <td><div class="o-ten">${!d.thuoc_dong && d.loai === 'cong' ? `<button class="nut-mo khong-in" data-nhom="${d.id}" title="Xem phụ tùng của việc này">+</button>` : ''}<span>${esc(d.ten)}
          ${!d.thuoc_dong && d.loai === 'cong' && dong.some((x) => x.thuoc_dong === d.id && x.dong_y !== false)
            ? `<br><span class="mo">${dong.filter((x) => x.thuoc_dong === d.id && x.dong_y !== false).length} phụ tùng · ${tien(tongDong(dong.filter((x) => x.thuoc_dong === d.id && x.dong_y !== false)))} đ</span>` : ''}</span></div></td><td class="so">${Number(d.sl)}</td><td class="so">${tien(d.gia)}</td>
        <td class="so">${tien(d.sl * d.gia)}</td><td>${trangDong(d)}${dangSua && d.dong_y !== false && !(d.phat_sinh && d.dong_y === null)
          ? ` <button class="nut nho do khong-in" data-bo="${d.id}" title="Bỏ dòng này">Bỏ</button>` : ''}</td></tr>
        ${((g) => g && dangSua && g.dong_y !== false && xepXem[k + 1]?.thuoc_dong !== g.id ? `<tr class="dong-con khong-in" data-cua="${g.id}" hidden><td colspan="5">
          <div class="goiy" data-ptcho="${g.id}"><input placeholder="+ Thêm phụ tùng cho &quot;${esc(g.ten)}&quot; (gõ tên hoặc bấm ▾)" autocomplete="off"></div></td></tr>` : '')(
          d.thuoc_dong ? xepXem.find((x) => x.id === d.thuoc_dong) : d.loai === 'cong' ? d : null)}`).join('')}</table>
    <p style="text-align:right">${t.gg ? `Giảm giá ${tien(t.gg)} · ` : ''}${t.vat ? `Thuế GTGT ${tien(t.vat)} · ` : ''}<span class="tong">Tổng ${tien(t.tong)} đ</span></p>`}
    ${dangSua ? `<div class="goiy khong-in" id="psMoi"><label>Thêm việc phát sinh (đã hỏi khách)</label>
      <input placeholder="Gõ tên dịch vụ hoặc phụ tùng, bấm ▾ để xem danh sách" autocomplete="off"></div>` : ''}
    <div class="the khong-in" style="margin-top:12px" id="viec"></div>
    <details><summary class="mo">Nhật ký hồ sơ (${ev.length})</summary><ul class="mo">${ev.map((x) => `<li>${gio(x.luc)} · ${esc(x.noi_dung)}${x.staff_id ? ' · ' + esc((S.nv.find((n) => n.id === x.staff_id) || {}).ho_ten || '') : ''}</li>`).join('')}</ul></details>
    <div class="cuoi"><button class="nut" data-dong>Đóng</button></div>`);
  const lai = (mo) => { h.dong(); xong && xong(); moPhieu(id, xong, Array.isArray(mo) ? mo : []); };
  const moNhom = (cha, hien) => {
    $$(`[data-cua="${cha}"]`, h.el).forEach((r) => { r.hidden = !hien; });
    const b = $(`[data-nhom="${cha}"]`, h.el); if (b) b.textContent = hien ? '−' : '+';
  };
  $$('[data-nhom]', h.el).forEach((b) => (b.onclick = () => moNhom(b.dataset.nhom, b.textContent === '+')));
  (Array.isArray(dangMo) ? dangMo : []).forEach((c) => moNhom(c, true));
  const chonId = (dk) => $$('[data-dy]', h.el).filter((c) => c.checked === dk).map((c) => c.dataset.dy);
  // Báo giá sửa trên bảng: lưu lại các dòng đã đổi, thêm, bỏ
  const bg = suaBG ? dong.map((d) => ({ id: d.id, thuoc: d.thuoc_dong, loai: d.loai, part_id: d.part_id, service_id: d.service_id, ten: d.ten, sl: Number(d.sl), gia: d.gia,
    cu: JSON.stringify([d.ten, Number(d.sl), d.gia]) })) : [];
  bg.forEach((d) => { if (d.thuoc) d.cha = bg.find((x) => x.id === d.thuoc) || null; });
  const luuBG = async () => {
    const { ds, loi } = dongHopLe(bg);
    if (loi) throw new Error(loi);
    if (!ds.length) throw new Error('Báo giá chưa có dòng nào');
    const giu = new Set(ds.filter((d) => d.id).map((d) => d.id));
    const bo = dong.filter((d) => !giu.has(d.id)).map((d) => d.id);
    if (bo.length) await api.xoa('repair_order_lines', `id=in.(${bo.join(',')})`);
    let stt = Math.max(0, ...dong.map((d) => d.stt));
    for (const d of ds) {
      if (d.cha && !d.cha.id) continue;   // phụ tùng của việc mới: thêm sau khi có việc
      if (d.id) {
        if (JSON.stringify([d.ten, d.sl, d.gia]) !== d.cu) await api.sua('repair_order_lines', 'id=eq.' + d.id, { ten: d.ten.trim(), sl: d.sl, gia: d.gia });
      } else {
        const [r] = await api.them('repair_order_lines', { order_id: id, stt: ++stt, loai: d.part_id ? 'pt' : 'cong', part_id: d.part_id || null,
          service_id: d.service_id || null, ten: d.ten.trim(), sl: d.sl, gia: d.gia, thuoc_dong: d.cha?.id || null });
        d.id = r.id;
        for (const c of ds.filter((x) => x.cha === d && !x.id)) {
          const [rc] = await api.them('repair_order_lines', { order_id: id, stt: ++stt, loai: c.part_id ? 'pt' : 'cong', part_id: c.part_id || null,
            ten: c.ten.trim(), sl: c.sl, gia: c.gia, thuoc_dong: d.id });
          c.id = rc.id;
        }
      }
    }
    return ds;
  };
  if (suaBG) {
    const tongBG = () => { $('#bgTong', h.el).textContent = tien(Math.round(tongDong(bg) * (1 + Number(o.vat || 0) / 100))); };
    luoiDong($('#bgSua', h.el), bg, { onDoi: tongBG }); tongBG();
    $('#bgLuu', h.el).onclick = (e) => lam(e.target, async () => { await luuBG(); bao('Đã lưu phiếu'); lai(); });
    $('#bgIn', h.el).onclick = (e) => lam(e.target, async () => { const ds = await luuBG(); inBaoGia(o, ds); });
  }
  const themPhatSinh = async (m, cha = null) => {
    let stt = Math.max(0, ...dong.map((d) => d.stt));
    const [dau, ...con] = dongTuMuc(m);
    const r = (d, thuoc) => ({ order_id: id, stt: ++stt, loai: d.loai, part_id: d.part_id || null, service_id: d.service_id || null,
      ten: d.ten, sl: d.sl, gia: d.gia, thuoc_dong: thuoc });
    const [a] = await api.them('repair_order_lines', r(dau, cha));
    const b = con.length ? await api.them('repair_order_lines', con.map((d) => r(d, a.id))) : [];
    await api.rpc('confirm_extras', { p_order: id, p_kenh: 'tại chỗ', p_dong_y: [a.id, ...b.map((x) => x.id)], p_tu_choi: [] });
    bao('Đã thêm ' + m.x.ten); lai(cha ? [cha] : []);
  };
  const goiY = $('#psMoi', h.el);
  if (goiY) oTim(goiY, { chon: (m) => lam(null, () => themPhatSinh(m)) });
  $$('[data-ptcho]', h.el).forEach((o_) => oTim(o_, { dichVu: false, chon: (m) => lam(null, () => themPhatSinh(m, o_.dataset.ptcho)) }));
  const viec = $('#viec', h.el);
  const kenh = `<select id="kenh" style="max-width:160px"><option value="tai_cho">Tại chỗ</option><option value="dien_thoai">Gọi điện</option><option value="zalo">Zalo</option></select>`;
  if (o.trang_thai === 'bao_gia') {
    viec.innerHTML = `<b>Khách đồng ý giá thì giao thợ, hẹn giờ lấy xe</b>
      <div class="hang"><div><label>Thợ sửa</label><select id="tho"><option value="">Chọn thợ</option>
        ${tho.map((n) => `<option value="${n.id}" ${n.id === o.tho_id ? 'selected' : ''}>${esc(n.ho_ten)}</option>`).join('')}</select></div>
        <div><label>Hẹn khách lấy xe</label><input type="datetime-local" id="hen" value="${henVal(o.hen_xong)}"></div></div>
      <div class="hang" style="margin-top:8px"><div style="flex:0 0 auto"><button class="nut chinh-nut" id="dyl">Khách đồng ý, bắt đầu sửa</button></div>
      <div style="flex:0 0 auto"><button class="nut" id="dy">Khách đồng ý, sửa sau</button></div>
      ${co('huy') ? '<div style="flex:0 0 auto"><button class="nut do" id="huy">Khách không sửa, hủy phiếu</button></div>' : ''}</div>`;
    const dy = async (luon) => {
      if (suaBG) await luuBG();
      const hen = $('#hen', h.el).value, thoId = $('#tho', h.el).value || null;
      if (hen || thoId) await api.sua('repair_orders', 'id=eq.' + id, { hen_xong: hen ? new Date(hen).toISOString() : null, tho_id: thoId });
      await api.rpc('confirm_quote', { p_order: id, p_kenh: 'tại chỗ', p_tu_choi: [] });
      if (luon) await api.rpc('start_repair', { p_order: id, p_tho: thoId });
      lai();
    };
    $('#dy', h.el).onclick = (e) => lam(e.target, () => dy(false));
    $('#dyl', h.el).onclick = (e) => lam(e.target, () => dy(true));
  } else if (o.trang_thai === 'da_duyet') {
    viec.innerHTML = `<b>Giao thợ, bắt đầu sửa</b><div class="hang"><div><select id="tho"><option value="">Chọn thợ</option>
      ${tho.map((n) => `<option value="${n.id}" ${n.id === o.tho_id ? 'selected' : ''}>${esc(n.ho_ten)}</option>`).join('')}</select></div>
      <div><input type="datetime-local" id="hen" value="${henVal(o.hen_xong)}" title="Hẹn khách lấy xe"></div>
      <div style="flex:0 0 auto"><button class="nut chinh-nut" id="bd">Bắt đầu sửa, xuất kho</button></div>
      ${co('huy') ? '<div style="flex:0 0 auto"><button class="nut do" id="huy">Hủy phiếu</button></div>' : ''}</div>`;
    $('#bd', h.el).onclick = (e) => lam(e.target, async () => {
      const hen = $('#hen', h.el).value;
      await api.sua('repair_orders', 'id=eq.' + id, { hen_xong: hen ? new Date(hen).toISOString() : null });
      await api.rpc('start_repair', { p_order: id, p_tho: $('#tho', h.el).value || null }); lai();
    });
  } else if (o.trang_thai === 'dang_sua') {
    viec.innerHTML = choKhach.length ? `<b>Có ${choKhach.length} dòng phát sinh chờ khách</b><p class="mo">Bỏ dấu ở dòng khách không đồng ý.</p>
        <div class="hang"><div style="flex:0 0 auto">${kenh}</div><div style="flex:0 0 auto"><button class="nut chinh-nut" id="ps">Ghi nhận ý khách</button></div></div>`
      : `<div class="hang" style="margin-bottom:8px"><div><label>Hẹn khách lấy xe</label><input type="datetime-local" id="hen" value="${henVal(o.hen_xong)}"></div></div>
        <b>Kiểm tra chất lượng</b><div class="hang"><div><input id="qcg" placeholder="Ghi chú: chạy thử, phanh, đèn..."></div>
        <div style="flex:0 0 auto"><label style="display:inline"><input type="checkbox" id="ct" checked style="width:auto"> Đã chạy thử</label></div>
        <div style="flex:0 0 auto"><button class="nut chinh-nut" id="dat">Đạt</button></div><div style="flex:0 0 auto"><button class="nut do" id="kdat">Không đạt</button></div></div>`;
    if (choKhach.length) {
      $('#ps', h.el).onclick = (e) => lam(e.target, async () => {
        await api.rpc('confirm_extras', { p_order: id, p_kenh: $('#kenh', h.el).value, p_dong_y: chonId(true), p_tu_choi: chonId(false) }); lai();
      });
    } else {
      const qc = (dat) => api.rpc('qc_result', { p_order: id, p_dat: dat, p_ghi_chu: $('#qcg', h.el).value, p_chay_thu: $('#ct', h.el).checked }).then(lai);
      $('#dat', h.el).onclick = (e) => lam(e.target, () => qc(true));
      $('#kdat', h.el).onclick = (e) => lam(e.target, () => qc(false));
    }
  } else if (o.trang_thai === 'hoan_thanh') {
    viec.innerHTML = co('thutien') ? `<b>Thu tiền, ra hóa đơn, giao xe</b>
      <div class="hang"><div><label>Hình thức</label><select id="ht"><option value="tien_mat">Tiền mặt</option><option value="chuyen_khoan">Chuyển khoản</option>
        ${S.cai.cho_no ? '<option value="ghi_no">Ghi nợ</option>' : ''}</select></div>
        <div><label>Khách đưa</label><input id="kt" inputmode="numeric" placeholder="${tien(t.tong)}"></div>
        <div><label>Tiền thối</label><input id="thoi" disabled></div></div>
      <details style="margin-top:8px"><summary class="mo">Khách lấy hóa đơn công ty (tên, mã số thuế)</summary>
        <div class="hang"><div><label>Tên người mua</label><input id="nm" value="${esc(o.khach || '')}"></div><div><label>Mã số thuế</label><input id="mst"></div>
        <div><label>Địa chỉ</label><input id="dc"></div></div></details>
      <div class="cuoi"><button class="nut chinh-nut" id="giao">Thu ${tien(t.tong)} đ, in hóa đơn, giao xe</button></div>`
      : '<p class="mo">Xe đã sửa xong. Thu ngân thu tiền và giao xe.</p>';
    if (co('thutien')) {
      $('#kt', h.el).oninput = () => { const k = so($('#kt', h.el).value); $('#thoi', h.el).value = k ? tien(k - t.tong) : ''; };
      $('#giao', h.el).onclick = (e) => lam(e.target, async () => {
        const hdId = await api.rpc('deliver_repair_order', { p_order: id, p_hinh_thuc: $('#ht', h.el).value, p_khach_tra: so($('#kt', h.el).value) || null,
          p_nguoi_mua: { ten: $('#nm', h.el).value.trim() || o.khach || 'Khách lẻ', mst: $('#mst', h.el).value.trim(), dia_chi: $('#dc', h.el).value.trim() } });
        h.dong(); xong && xong(); if (hdId) xemHoaDon(hdId); else bao('Đã giao xe (bảo hành 0 đồng, không ra hóa đơn)');
      });
    }
  } else if (o.trang_thai === 'da_giao') {
    viec.innerHTML = `<b>Đã giao xe lúc ${gio(o.giao_luc)}</b> ${hd[0] ? '<button class="nut" id="xhd">Xem hóa đơn</button>' : ''}`;
    if (hd[0]) $('#xhd', h.el).onclick = () => { h.dong(); xemHoaDon(hd[0].id); };
  } else viec.remove();
  if (o.trang_thai === 'dang_sua' && $('#hen', h.el)) $('#hen', h.el).onchange = (e) => lam(null, async () => {
    await api.sua('repair_orders', 'id=eq.' + id, { hen_xong: e.target.value ? new Date(e.target.value).toISOString() : null }); bao('Đã lưu giờ hẹn'); xong && xong();
  });
  $$('[data-bo]', h.el).forEach((b) => (b.onclick = () => {
    const d = dong.find((x) => x.id === b.dataset.bo);
    const ly = prompt(`Bỏ "${d.ten}" khỏi phiếu? Ghi lý do (vd: khách đổi ý)${d.da_xuat ? '. Phụ tùng sẽ được nhập lại kho.' : ''}`, 'Khách đổi ý');
    if (ly === null) return;
    lam(b, async () => { await api.rpc('remove_repair_line', { p_line: d.id, p_ly_do: ly }); bao('Đã bỏ ' + d.ten); lai(d.thuoc_dong ? [d.thuoc_dong] : []); });
  }));
  if ($('#huy', h.el)) $('#huy', h.el).onclick = (e) => {
    const ly = prompt('Lý do hủy phiếu?'); if (!ly) return;
    lam(e.target, async () => { await api.rpc('cancel_repair_order', { p_order: id, p_ly_do: ly }); lai(); });
  };
}

function inBaoGia(o, ds) {
  const tong = tongDong(ds), vat = Math.round(tong * Number(o.vat || 0) / 100);
  const h = hop('Báo giá sửa chữa', `<div class="hoadon" id="inBG">
      <div><b>${esc(S.cai.ten_tiem || '')}</b><br><span class="mo">${esc(S.cai.dia_chi || '')}${S.cai.sdt ? ' · ĐT ' + esc(S.cai.sdt) : ''}</span></div>
      <h2>BÁO GIÁ SỬA CHỮA</h2>
      <p class="giua mo">Số ${esc(o.so)} · Ngày ${ngay(new Date())}</p>
      <p>Khách hàng: <b>${esc(o.khach || 'Khách lẻ')}</b>${o.sdt ? ' · ' + esc(o.sdt) : ''}<br>Biển số: <b>${esc(o.bien_so || '')}</b>${o.km ? ' · ' + tien(o.km) + ' km' : ''}
        ${o.mo_ta ? '<br>Tình trạng: ' + esc(o.mo_ta) : ''}</p>
      <table><tr><th>STT</th><th>Nội dung</th><th class="so">SL</th><th class="so">Đơn giá</th><th class="so">Thành tiền</th></tr>
        ${ds.map((d, k) => `<tr><td>${k + 1}</td><td>${esc(d.ten)}</td><td class="so">${Number(d.sl)}</td><td class="so">${tien(d.gia)}</td><td class="so">${tien(Math.round(d.sl * d.gia))}</td></tr>`).join('')}
        ${vat ? `<tr><td colspan="4" class="so">Thuế GTGT</td><td class="so">${tien(vat)}</td></tr>` : ''}
        <tr><td colspan="4" class="so"><b>Tổng cộng</b></td><td class="so"><b>${tien(tong + vat)}</b></td></tr></table>
      <p>Bằng chữ: <i>${esc(docTien(tong + vat))}</i></p>
      <p class="mo">Giá có thể thay đổi nếu phát sinh thêm hư hỏng khi tháo xe; tiệm sẽ báo khách trước khi làm thêm.</p>
      <div class="hang giua" style="margin-top:30px"><div><b>Khách hàng đồng ý</b><br><span class="mo">(ký, ghi rõ họ tên)</span></div>
        <div><b>Người lập báo giá</b><br><span class="mo">(ký, ghi rõ họ tên)</span></div></div></div>
    <div class="cuoi khong-in"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="in">In</button></div>`);
  $('#in', h.el).onclick = () => window.print();
}

// ===== HÓA ĐƠN =====
async function xemHoaDon(id) {
  const [[d], dong] = await Promise.all([api.doc('invoices', 'select=*&id=eq.' + id), api.doc('invoice_lines', `select=*&invoice_id=eq.${id}&order=stt`)]);
  const ban = d.loai_hd === 'BAN_HANG';
  const h = hop('Hóa đơn', `<div class="hoadon" id="inHD">
      <div><b>${esc(S.cai.ten_tiem || '')}</b><br><span class="mo">${esc(S.cai.dia_chi || '')}${S.cai.mst ? ' · MST ' + esc(S.cai.mst) : ''}</span></div>
      <h2>${ban ? 'HÓA ĐƠN BÁN HÀNG' : 'HÓA ĐƠN GIÁ TRỊ GIA TĂNG'}</h2>
      <p class="giua mo">Ký hiệu ${esc(d.ky_hieu)} · Số ${String(d.so).padStart(7, '0')} · Ngày ${ngay(d.ngay)}</p>
      <p>Người mua: <b>${esc(d.nguoi_mua)}</b>${d.mst_mua ? ' · MST ' + esc(d.mst_mua) : ''}${d.dia_chi_mua ? '<br>Địa chỉ: ' + esc(d.dia_chi_mua) : ''}
        <br>Hình thức thanh toán: ${esc(HT[d.hinh_thuc_tt] || d.hinh_thuc_tt || '')}</p>
      <table><tr><th>STT</th><th>Tên hàng hóa, dịch vụ</th><th>ĐVT</th><th class="so">SL</th><th class="so">Đơn giá</th><th class="so">Thành tiền</th></tr>
        ${dong.map((l) => `<tr><td>${l.stt}</td><td>${esc(l.ten)}</td><td>${esc(l.dvt || '')}</td><td class="so">${Number(l.sl)}</td><td class="so">${tien(l.don_gia)}</td><td class="so">${tien(l.thanh_tien)}</td></tr>`).join('')}
        <tr><td colspan="5" class="so">Cộng tiền hàng</td><td class="so">${tien(d.tien_hang)}</td></tr>
        ${d.giam_gia ? `<tr><td colspan="5" class="so">Giảm giá</td><td class="so">-${tien(d.giam_gia)}</td></tr>` : ''}
        ${ban ? '' : `<tr><td colspan="5" class="so">Thuế GTGT ${Number(d.thue_suat)}%</td><td class="so">${tien(d.tien_thue)}</td></tr>`}
        <tr><td colspan="5" class="so"><b>Tổng cộng thanh toán</b></td><td class="so"><b>${tien(d.tong_tien)}</b></td></tr></table>
      <p>Số tiền viết bằng chữ: <i>${esc(docTien(d.tong_tien))}</i></p>
      ${d.trang_thai !== 'da_lap' ? `<p class="loi">Trạng thái: ${d.trang_thai === 'huy' ? 'đã hủy' : 'cần điều chỉnh (khách trả hàng)'}</p>` : ''}
      <div class="hang giua" style="margin-top:30px"><div><b>Người mua hàng</b><br><span class="mo">(ký, ghi rõ họ tên)</span></div>
        <div><b>Người bán hàng</b><br><span class="mo">(ký, ghi rõ họ tên)</span></div></div></div>
    <div class="cuoi khong-in"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="in">In</button></div>`);
  $('#in', h.el).onclick = () => window.print();
}
async function vHoaDon(el) {
  const thang = sessionStorage.getItem('tpt-hd-thang') || homNay().slice(0, 7);
  const tu = thang + '-01', den = new Date(new Date(tu).getFullYear(), new Date(tu).getMonth() + 1, 1).toISOString().slice(0, 10);
  const ds = await api.doc('invoices', `select=id,ky_hieu,so,ngay,nguoi_mua,mst_mua,tong_tien,tien_thue,hinh_thuc_tt,trang_thai,loai_hd,repair_order_id&ngay=gte.${tu}&ngay=lt.${den}&order=so.desc`);
  const hl = ds.filter((d) => d.trang_thai !== 'huy');
  el.innerHTML = `<h2>Sổ hóa đơn bán ra</h2>
    <div class="hang khong-in" style="margin-bottom:12px"><div style="flex:0 0 200px"><label>Tháng</label><input type="month" id="th" value="${thang}"></div>
      <div style="flex:0 0 auto"><button class="nut" id="csv">Tải bảng kê (CSV)</button></div></div>
    <div class="the"><p>Số hóa đơn: <b>${hl.length}</b> · Doanh thu: <b>${tien(hl.reduce((s, d) => s + d.tong_tien - d.tien_thue, 0))} đ</b>
      ${hl.some((d) => d.tien_thue) ? ` · Thuế GTGT: <b>${tien(hl.reduce((s, d) => s + d.tien_thue, 0))} đ</b>` : ''}</p>
    ${ds.length ? `<table><tr><th>Số</th><th>Ngày</th><th>Người mua</th><th>Nguồn</th><th>Thanh toán</th><th class="so">Tổng tiền</th><th></th></tr>
      ${ds.map((d) => `<tr class="click" data-hd="${d.id}"><td>${esc(d.ky_hieu)}-${d.so}</td><td>${ngay(d.ngay)}</td><td>${esc(d.nguoi_mua)}${d.mst_mua ? '<br><span class="mo">MST ' + esc(d.mst_mua) + '</span>' : ''}</td>
        <td>${d.repair_order_id ? 'Sửa chữa' : 'Bán quầy'}</td><td>${esc(HT[d.hinh_thuc_tt] || '')}</td><td class="so">${tien(d.tong_tien)}</td>
        <td>${d.trang_thai === 'da_lap' ? '' : `<span class="nhan do">${d.trang_thai === 'huy' ? 'Hủy' : 'Cần điều chỉnh'}</span>`}</td></tr>`).join('')}</table>` : '<p class="rong">Tháng này chưa có hóa đơn.</p>'}</div>`;
  $('#th', el).onchange = (e) => { sessionStorage.setItem('tpt-hd-thang', e.target.value); vHoaDon(el); };
  $$('[data-hd]', el).forEach((r) => (r.onclick = () => xemHoaDon(r.dataset.hd)));
  $('#csv', el).onclick = () => taiCsv(`bang-ke-hoa-don-${thang}.csv`, [['Ký hiệu', 'Số', 'Ngày', 'Người mua', 'MST', 'Tiền thuế', 'Tổng tiền', 'Trạng thái'],
    ...ds.map((d) => [d.ky_hieu, d.so, d.ngay, d.nguoi_mua, d.mst_mua || '', d.tien_thue, d.tong_tien, d.trang_thai])]);
}
function taiCsv(ten, hang) {
  const s = '\ufeff' + hang.map((r) => r.map((c) => `"${String(c ?? '').replace(/"/g, '""')}"`).join(',')).join('\r\n');
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([s], { type: 'text/csv;charset=utf-8' })); a.download = ten; a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}

// ===== BÁN QUẦY =====
async function vBan(el) {
  const gio_ = [];
  el.innerHTML = `<h2>Bán tại quầy</h2><div class="the">
    <div class="hang"><div><label>Số điện thoại</label><input id="sdt" inputmode="tel" autocomplete="off"></div><div><label>Khách</label><input id="kh" placeholder="Khách lẻ" autocomplete="off"></div>
      <div><label>Loại giá</label><select id="lg"><option value="le">Giá lẻ</option><option value="si">Giá sỉ (gara)</option></select></div></div>
    <div class="goiy" style="margin-top:10px"><label>Thêm phụ tùng (gõ tên, mã hoặc quét mã vạch)</label><input autocomplete="off" autofocus></div>
    <div id="gio" style="margin-top:8px"></div>
    <div class="hang" style="margin-top:8px">${co('giam') ? '<div><label>Giảm giá</label><input id="gg" inputmode="numeric"></div>' : ''}
      <div><label>Hình thức</label><select id="ht"><option value="tien_mat">Tiền mặt</option><option value="chuyen_khoan">Chuyển khoản</option>${S.cai.cho_no ? '<option value="ghi_no">Ghi nợ</option>' : ''}</select></div>
      <div><label>Khách đưa</label><input id="kt" inputmode="numeric"></div><div><label>Tiền thối</label><input id="thoi" disabled></div></div>
    <p class="tong" style="text-align:right">Tổng: <span id="tg">0</span> đ</p>
    <div class="cuoi" style="display:flex;justify-content:flex-end"><button class="nut chinh-nut" id="ban">Thu tiền, in hóa đơn</button></div></div>`;
  const tinh = () => {
    const sub = tongDong(gio_) - so(($('#gg', el) || {}).value);
    return Math.max(0, Math.round(sub * (1 + thueSuat() / 100)));
  };
  const veLai = () => {
    $('#gio', el).innerHTML = bangDong(gio_); ganSuaDong(el, gio_, veLai);
    const t = tinh(); $('#tg', el).textContent = tien(t);
    $('#thoi', el).value = so($('#kt', el).value) ? tien(so($('#kt', el).value) - t) : '';
  };
  const giaTheoLoai = (p) => ($('#lg', el).value === 'si' && p.gia_si ? p.gia_si : p.gia_ban);
  oTim($('.goiy', el), { dichVu: false, chon: (m) => {
    const c = gio_.find((d) => d.part_id === m.x.id);
    if (c) c.sl += 1; else gio_.push({ loai: 'pt', part_id: m.x.id, ten: m.x.ten, sl: 1, gia: giaTheoLoai(m.x) });
    veLai();
  } });
  let khId = null;
  goiyKhach([$('#sdt', el), $('#kh', el)], (kh) => {
    khId = kh.id; $('#sdt', el).value = kh.sdt || ''; $('#kh', el).value = kh.ten;
    if (kh.loai === 'gara' && $('#lg', el).value !== 'si') { $('#lg', el).value = 'si'; $('#lg', el).onchange(); bao('Khách gara: đã chuyển sang giá sỉ'); }
  });
  $('#sdt', el).addEventListener('input', () => { khId = null; });
  $('#lg', el).onchange = () => { gio_.forEach((d) => { const p = S.hang.find((h) => h.id === d.part_id); if (p) d.gia = giaTheoLoai(p); }); veLai(); };
  $('#kt', el).oninput = veLai; if ($('#gg', el)) $('#gg', el).oninput = veLai;
  veLai();
  $('#ban', el).onclick = (e) => lam(e.target, async () => {
    if (!gio_.length) { bao('Giỏ hàng trống', true); return; }
    const kid = khId || await luuKhach($('#kh', el).value.trim(), $('#sdt', el).value).catch(() => null);
    const r = await api.rpc('post_sale', { p: { customer_id: kid, khach: $('#kh', el).value.trim(), sdt: chuanSdt($('#sdt', el).value), loai_gia: $('#lg', el).value,
      giam_gia: so(($('#gg', el) || {}).value), hinh_thuc: $('#ht', el).value, khach_tra: so($('#kt', el).value) || null,
      lines: gio_.map((d) => ({ part_id: d.part_id, sl: d.sl, gia: d.gia })) } });
    S.hang = await api.doc('parts', 'select=id,ma,ten,dvt,nhom,gia_ban,gia_si,ton,ngung_ban&order=ten');
    vBan(el); if (r.invoice_id) xemHoaDon(r.invoice_id);
  });
}

// ===== NHẬP HÀNG =====
async function vNhap(el) {
  const dong = [];
  const gan = await api.doc('purchases', 'select=id,so,ngay,suppliers(ten),hinh_thuc_tt,chi_phi,purchase_lines(sl,gia)&order=ngay.desc,so.desc&limit=20').catch(() => []);
  el.innerHTML = `<h2>Nhập hàng</h2><div class="the">
    <section class="khoi"><div class="khoi-dau"><b>1. Nhà cung cấp</b><span class="mo" id="nccTT">Gõ tên, số điện thoại hoặc mã số thuế để chọn nhà cung cấp đã lưu</span></div>
      <div class="hang"><div><label>Tên nhà cung cấp</label><input id="ncc" autocomplete="off" placeholder="Chọn hoặc gõ tên mới"></div>
        <div><label>Số điện thoại</label><input id="nccSdt" inputmode="tel" autocomplete="off"></div>
        <div><label>Mã số thuế</label><input id="nccMst" autocomplete="off"></div></div>
      <div class="hang" style="margin-top:8px"><div style="flex-basis:320px"><label>Địa chỉ</label><input id="nccDc"></div>
        <div><label>Số hóa đơn của nhà cung cấp</label><input id="shd"></div>
        <div><label>Thanh toán</label><select id="ht"><option value="ghi_no">Ghi nợ nhà cung cấp</option><option value="tien_mat">Tiền mặt</option><option value="chuyen_khoan">Chuyển khoản</option></select></div></div>
    </section>
    <section class="khoi khoi-ct"><div class="khoi-dau"><b>2. Hàng nhập</b></div>
    <div class="goiy" style="margin-top:10px"><label>Thêm hàng ${S.cai.che_do_kt === 'HKD' ? '(nhập giá mua đã gồm thuế GTGT)' : ''}</label><input autocomplete="off" placeholder="Gõ tên hoặc mã phụ tùng"></div>
    <div id="dong"></div>
    <p style="text-align:right;margin:8px 0 0">Tiền hàng: <b id="tHang">0</b> đ</p>
    </section>
    <section class="khoi"><div class="khoi-dau"><b>3. Chi phí mua hàng</b><span class="mo">Vận chuyển, bốc xếp... được chia vào giá vốn từng món hàng theo giá trị${S.cai.che_do_kt === 'HKD' ? '. Hộ kinh doanh: cả tiền VAT cũng tính vào giá vốn' : ''}</span></div>
      <div id="cpBang"></div>
      <p style="text-align:right;margin:8px 0 0">Tổng chi phí: <b id="tCp">0</b> đ</p></section>
    <p class="tong" style="text-align:right">Tổng phiếu nhập: <span id="tg">0</span> đ</p>
    <div style="display:flex;justify-content:flex-end"><button class="nut chinh-nut" id="luu">Nhập kho</button></div></div>
    <div class="the"><b>Phiếu nhập gần đây</b>${gan.length ? `<table><tr><th>Số</th><th>Ngày</th><th>Nhà cung cấp</th><th>Thanh toán</th><th class="so">Tổng</th></tr>
      ${gan.map((p) => `<tr><td>${esc(p.so)}</td><td>${ngay(p.ngay)}</td><td>${esc(p.suppliers?.ten || '')}</td><td>${esc(HT[p.hinh_thuc_tt] || '')}</td>
        <td class="so">${tien(p.purchase_lines.reduce((s, l) => s + Math.round(l.sl * l.gia), 0) + p.chi_phi)}</td></tr>`).join('')}</table>` : '<p class="mo">Chưa có.</p>'}</div>`;
  // Bảng chi phí: loại chi phí (danh mục), tên, số tiền, đã gồm VAT chưa, % VAT, tiền VAT, thành tiền
  const cp = [];
  const tinhCp = (c) => {
    const v = c.gom ? c.tien - Math.round(c.tien / (1 + c.vat / 100)) : Math.round(c.tien * c.vat / 100);
    return { vat: v, tt: c.gom ? c.tien : c.tien + v };
  };
  const tongCp = () => cp.reduce((a, c) => a + tinhCp(c).tt, 0);
  const capTong = () => { $('#tHang', el).textContent = tien(tongDong(dong)); $('#tCp', el).textContent = tien(tongCp()); $('#tg', el).textContent = tien(tongDong(dong) + tongCp()); };
  const loaiOpt = (id) => S.loaiCp.filter((l) => !l.ngung || l.id === id).map((l) => `<option value="${l.id}" ${l.id === id ? 'selected' : ''}>${esc(l.ten)}</option>`).join('');
  const veCp = () => {
    $('#cpBang', el).innerHTML = `${cp.length ? `<table><tr><th>Loại chi phí</th><th>Tên chi phí, diễn giải</th><th class="so">Số tiền</th><th>Giá</th><th class="so">% VAT</th>
        <th class="so">Tiền VAT</th><th class="so">Thành tiền</th><th></th></tr>
      ${cp.map((c, k) => { const t = tinhCp(c); return `<tr>
        <td><select data-cl="${k}" style="min-width:150px"><option value="">Chọn loại</option>${loaiOpt(c.loai)}<option value="__moi">+ Thêm loại mới...</option></select></td>
        <td><input data-ct="${k}" value="${esc(c.ten)}" placeholder="vd: Xe chở hàng từ Chợ Lớn" style="min-width:180px"></td>
        <td class="so"><input data-cs="${k}" value="${c.tien ? tien(c.tien) : ''}" placeholder="0" inputmode="numeric" style="width:110px;text-align:right"></td>
        <td><select data-cg="${k}" style="width:auto"><option value="1">Đã gồm VAT</option><option value="0" ${c.gom ? '' : 'selected'}>Chưa gồm VAT</option></select></td>
        <td class="so"><select data-cv="${k}" style="width:auto">${[0, 5, 8, 10].map((v) => `<option value="${v}" ${v === c.vat ? 'selected' : ''}>${v}%</option>`).join('')}</select></td>
        <td class="so" data-cvt="${k}">${tien(t.vat)}</td><td class="so" data-ctt="${k}"><b>${tien(t.tt)}</b></td>
        <td><button class="nut nho do" data-cx="${k}" title="Bỏ dòng">✕</button></td></tr>`; }).join('')}</table>` : '<p class="mo">Không có chi phí.</p>'}
      <button class="nut" id="cpThem" style="margin-top:6px">+ Thêm chi phí</button>`;
    const cap = (k) => { const t = tinhCp(cp[k]); $(`[data-cvt="${k}"]`, el).textContent = tien(t.vat); $(`[data-ctt="${k}"]`, el).innerHTML = `<b>${tien(t.tt)}</b>`; capTong(); };
    $$('[data-cl]', el).forEach((x) => (x.onchange = async () => {
      const k = +x.dataset.cl;
      if (x.value !== '__moi') { cp[k].loai = x.value; return; }
      const ten = (prompt('Tên loại chi phí mới (vd: Phí kiểm định):') || '').trim();
      if (!ten) { x.value = cp[k].loai || ''; return; }
      try {
        const [l] = await api.them('cost_types', { ten });
        S.loaiCp = await api.doc('cost_types', 'select=id,ten,ngung&order=ten');
        cp[k].loai = l.id; bao('Đã thêm loại chi phí ' + ten);
      } catch (e) { bao(e.message, true); }
      veCp();
    }));
    $$('[data-ct]', el).forEach((x) => (x.oninput = () => { cp[x.dataset.ct].ten = x.value; }));
    $$('[data-cs]', el).forEach((x) => { x.oninput = () => { cp[x.dataset.cs].tien = so(x.value); cap(x.dataset.cs); };
      x.onblur = () => { x.value = cp[x.dataset.cs].tien ? tien(cp[x.dataset.cs].tien) : ''; }; });
    $$('[data-cg]', el).forEach((x) => (x.onchange = () => { cp[x.dataset.cg].gom = x.value === '1'; cap(x.dataset.cg); }));
    $$('[data-cv]', el).forEach((x) => (x.onchange = () => { cp[x.dataset.cv].vat = Number(x.value); cap(x.dataset.cv); }));
    $$('[data-cx]', el).forEach((b) => (b.onclick = () => { cp.splice(+b.dataset.cx, 1); veCp(); }));
    $('#cpThem', el).onclick = () => {
      cp.push({ loai: (S.loaiCp.find((l) => l.ten === 'Vận chuyển') || {}).id || '', ten: '', tien: 0, gom: true, vat: 0 });
      veCp(); $$('[data-cs]', el).pop()?.focus();
    };
    capTong();
  };
  const veLai = () => { $('#dong', el).innerHTML = bangDong(dong); ganSuaDong(el, dong, veLai); capTong(); };
  oTim($('.goiy', el), { dichVu: false, chon: (m) => { dong.push({ loai: 'pt', part_id: m.x.id, ten: m.x.ten, sl: 1, gia: 0 }); veLai(); } });
  veCp(); veLai();
  // Nhà cung cấp: chọn NCC đã lưu thì tự điền SĐT, MST, địa chỉ; NCC mới thì lưu vào danh mục khi nhập kho
  let nccChon = null;
  const O = { ten: '#ncc', sdt: '#nccSdt', mst: '#nccMst', dia_chi: '#nccDc' };
  const dien = (n) => {
    nccChon = n;
    for (const [k, id] of Object.entries(O)) $(id, el).value = n[k] || '';
    $('#nccTT', el).innerHTML = `<span class="nhan luc">Đã có trong danh mục</span> ${esc(n.ten)}`;
  };
  const bo = (x) => String(x || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/đ/g, 'd');
  goiyDs([$('#ncc', el), $('#nccSdt', el), $('#nccMst', el)], (q) => {
    const d = chuanSdt(q);
    if (!q) return S.ncc.slice(0, 60);
    return S.ncc.filter((n) => bo(n.ten).includes(bo(q)) || (d.length >= 3 && chuanSdt(n.sdt).includes(d)) || (n.mst && n.mst.includes(q))).slice(0, 10);
  }, (n) => `<b>${esc(n.ten)}</b> <span class="mo">${esc([n.sdt, n.mst && 'MST ' + n.mst, n.dia_chi].filter(Boolean).join(' · '))}</span>`, dien,
  { nhan: 'nhà cung cấp', lam: (q) => hopNcc(/^[\d\s.+-]+$/.test(q) ? { sdt: q } : { ten: q }, (n) => n && dien(n)) });
  $('#ncc', el).addEventListener('change', () => {
    const ten = $('#ncc', el).value.trim();
    const n = S.ncc.find((x) => bo(x.ten) === bo(ten));
    if (n) { if (nccChon !== n) dien(n); return; }
    nccChon = null;
    $('#nccTT', el).innerHTML = ten ? '<span class="nhan xanh">Nhà cung cấp mới</span> nhập đủ SĐT, MST, địa chỉ, sẽ lưu vào danh mục khi nhập kho' : '';
  });
  $('#luu', el).onclick = (e) => lam(e.target, async () => {
    if (!dong.length) { bao('Phiếu nhập chưa có hàng', true); return; }
    if (cp.some((c) => c.tien > 0 && !c.loai && !c.ten.trim())) { bao('Dòng chi phí cần chọn loại hoặc ghi tên', true); return; }
    const ten = $('#ncc', el).value.trim();
    const v = { ten, sdt: chuanSdt($('#nccSdt', el).value) || null, mst: $('#nccMst', el).value.trim() || null, dia_chi: $('#nccDc', el).value.trim() || null };
    let ncc = nccChon || S.ncc.find((n) => bo(n.ten) === bo(ten));
    if (ten && !ncc) { [ncc] = await api.them('suppliers', v); S.ncc.push(ncc); }
    else if (ncc && ['sdt', 'mst', 'dia_chi'].some((k) => v[k] && v[k] !== ncc[k])) {   // bổ sung thông tin còn thiếu hoặc đã đổi
      const [m] = await api.sua('suppliers', 'id=eq.' + ncc.id, { sdt: v.sdt || ncc.sdt, mst: v.mst || ncc.mst, dia_chi: v.dia_chi || ncc.dia_chi });
      if (m) Object.assign(ncc, m);
    }
    await api.rpc('receive_purchase', { p: { supplier_id: ncc?.id || null, so_hd_ncc: $('#shd', el).value.trim(), hinh_thuc: $('#ht', el).value,
      costs: cp.filter((c) => c.tien > 0).map((c) => ({ cost_type_id: c.loai || null, ten: c.ten.trim() || (S.loaiCp.find((l) => l.id === c.loai) || {}).ten || 'Chi phí',
        so_tien: c.tien, gom_vat: c.gom, vat_pct: c.vat })),
      lines: dong.map((d) => ({ part_id: d.part_id, sl: d.sl, gia: d.gia })) } });
    bao('Đã nhập kho');
    S.hang = await api.doc('parts', 'select=id,ma,ten,dvt,nhom,gia_ban,gia_si,ton,ngung_ban&order=ten');
    vNhap(el);
  });
}

// Hộp thêm, sửa khách hàng. xong(kh) nhận khách đã lưu
function hopKhach(k = {}, xong = () => {}) {
  const h = hop(k.id ? 'Sửa thông tin khách' : 'Thêm khách hàng', `
    <div class="hang"><div><label>Tên khách</label><input id="fTen" value="${esc(k.ten || '')}"></div>
      <div><label>Số điện thoại</label><input id="fSdt" inputmode="tel" value="${esc(k.sdt || '')}"></div>
      <div><label>Loại khách</label><select id="fLoai"><option value="le">Khách lẻ</option><option value="gara" ${k.loai === 'gara' ? 'selected' : ''}>Gara (giá sỉ)</option></select></div></div>
    <div class="hang" style="margin-top:8px"><div><label>Mã số thuế (khách lấy hóa đơn công ty)</label><input id="fMst" value="${esc(k.mst || '')}"></div>
      <div style="flex-basis:320px"><label>Địa chỉ</label><input id="fDc" value="${esc(k.dia_chi || '')}"></div></div>
    <div style="margin-top:8px"><label>Ghi chú</label><input id="fGc" value="${esc(k.ghi_chu || '')}"></div>
    ${k.vehicles?.length ? `<p class="mo">Xe: ${k.vehicles.map((v) => esc(v.bien_so) + (v.km_gan_nhat ? ` (${tien(v.km_gan_nhat)} km)` : '')).join(', ')}</p>` : ''}
    <p class="loi" id="fLoi"></p>
    <div class="cuoi"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="fLuu">Lưu</button></div>`);
  (k.ten ? $('#fSdt', h.el) : $('#fTen', h.el)).focus();
  $('#fLuu', h.el).onclick = (e) => lam(e.target, async () => {
    const v = { ten: $('#fTen', h.el).value.trim(), sdt: chuanSdt($('#fSdt', h.el).value) || null, loai: $('#fLoai', h.el).value,
      mst: $('#fMst', h.el).value.trim() || null, dia_chi: $('#fDc', h.el).value.trim() || null, ghi_chu: $('#fGc', h.el).value.trim() || null };
    if (!v.ten) { $('#fLoi', h.el).textContent = 'Cần nhập tên khách'; return; }
    if (v.sdt) {
      const trung = (await api.doc('customers', `select=id,ten&sdt=eq.${v.sdt}`)).find((x) => x.id !== k.id);
      if (trung) { $('#fLoi', h.el).textContent = `Số điện thoại này đã là của khách "${trung.ten}"`; return; }
    }
    const [kh] = k.id ? await api.sua('customers', 'id=eq.' + k.id, v) : await api.them('customers', v);
    h.dong(); bao('Đã lưu khách hàng'); xong(kh);
  });
}
// Hộp thêm, sửa nhà cung cấp. xong(ncc) nhận nhà cung cấp đã lưu
function hopNcc(n = {}, xong = () => {}) {
  const h = hop(n.id ? 'Sửa nhà cung cấp' : 'Thêm nhà cung cấp', `
    <div class="hang"><div><label>Tên nhà cung cấp</label><input id="fTen" value="${esc(n.ten || '')}"></div>
      <div><label>Số điện thoại</label><input id="fSdt" inputmode="tel" value="${esc(n.sdt || '')}"></div>
      <div><label>Mã số thuế</label><input id="fMst" value="${esc(n.mst || '')}"></div></div>
    <div style="margin-top:8px"><label>Địa chỉ</label><input id="fDc" value="${esc(n.dia_chi || '')}"></div>
    <p class="loi" id="fLoi"></p>
    <div class="cuoi"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="fLuu">Lưu</button></div>`);
  (n.ten ? $('#fSdt', h.el) : $('#fTen', h.el)).focus();
  $('#fLuu', h.el).onclick = (e) => lam(e.target, async () => {
    const v = { ten: $('#fTen', h.el).value.trim(), sdt: chuanSdt($('#fSdt', h.el).value) || null, mst: $('#fMst', h.el).value.trim() || null,
      dia_chi: $('#fDc', h.el).value.trim() || null };
    if (!v.ten) { $('#fLoi', h.el).textContent = 'Cần nhập tên nhà cung cấp'; return; }
    const trung = S.ncc.find((x) => x.id !== n.id && x.ten.trim().toLowerCase() === v.ten.toLowerCase());
    if (trung) { $('#fLoi', h.el).textContent = `Đã có nhà cung cấp "${trung.ten}"`; return; }
    const [m] = n.id ? await api.sua('suppliers', 'id=eq.' + n.id, v) : await api.them('suppliers', v);
    S.ncc = await api.doc('suppliers', 'select=id,ten,sdt,mst,dia_chi&order=ten');
    h.dong(); bao('Đã lưu nhà cung cấp'); xong(S.ncc.find((x) => x.id === m?.id) || m);
  });
}
// Mã gợi ý cho hàng, dịch vụ mới: PT-001, DV-001...
const maMoi = (dau, ds) => { let n = ds.length + 1; while (ds.some((x) => x.ma.toUpperCase() === `${dau}-${String(n).padStart(3, '0')}`)) n++; return `${dau}-${String(n).padStart(3, '0')}`; };

// ===== DANH MỤC ĐỐI TƯỢNG: khách hàng, nhà cung cấp =====
async function vDoiTuong(el) {
  const coKh = co('xem:khach') || co('xem:xuong') || co('xem:ban'), coNcc = co('nhapkho') || co('thuchi');
  let tab = sessionStorage.getItem('tpt-dt') || 'kh';
  if (tab === 'kh' && !coKh) tab = 'ncc';
  el.innerHTML = `<h2>Danh mục đối tượng</h2>
    <div class="tab khong-in">${coKh ? `<button data-t="kh" class="${tab === 'kh' ? 'dang' : ''}">Khách hàng</button>` : ''}
      ${coNcc || S.ncc.length ? `<button data-t="ncc" class="${tab === 'ncc' ? 'dang' : ''}">Nhà cung cấp (${S.ncc.length})</button>` : ''}</div>
    <div class="the"><div class="hang" style="margin-bottom:10px"><div><input id="loc" placeholder="${tab === 'kh' ? 'Tìm theo tên, số điện thoại, biển số' : 'Tìm theo tên, số điện thoại'}" autocomplete="off"></div>
      ${(tab === 'kh' && coKh) || (tab === 'ncc' && coNcc) ? `<div style="flex:0 0 auto"><button class="nut chinh-nut" id="them">+ Thêm ${tab === 'kh' ? 'khách hàng' : 'nhà cung cấp'}</button></div>` : ''}</div>
      <div id="bang"></div></div>`;
  $$('[data-t]', el).forEach((b) => (b.onclick = () => { sessionStorage.setItem('tpt-dt', b.dataset.t); vDoiTuong(el); }));
  const LOAI = { le: 'Khách lẻ', gara: 'Gara (giá sỉ)' };
  let hen;
  const veBang = async () => {
    const q = $('#loc', el).value.trim(), d = chuanSdt(q);
    if (tab === 'kh') {
      let loc = '';
      if (q) loc = /^[\d\s.+-]+$/.test(q) ? `&sdt=like.*${enc(d)}*` : `&or=(ten.ilike.*${enc(q.replace(/[*,()]/g, ''))}*,mst.ilike.*${enc(q.replace(/[*,()]/g, ''))}*)`;
      let ds = await api.doc('customers', `${KH_COT},ghi_chu&order=created_at.desc${loc}&limit=200`);
      if (q && !ds.length) {   // tìm theo biển số
        const xe = await api.doc('vehicles', `select=customer_id&bien_so=ilike.*${enc(q.replace(/[*,()]/g, ''))}*&limit=20`).catch(() => []);
        const ids = [...new Set(xe.map((v) => v.customer_id).filter(Boolean))];
        if (ids.length) ds = await api.doc('customers', `${KH_COT},ghi_chu&id=in.(${ids.join(',')})`);
      }
      $('#bang', el).innerHTML = ds.length ? `<table><tr><th>Tên khách</th><th>Số điện thoại</th><th>Loại</th><th>Xe</th><th>Mã số thuế, địa chỉ</th></tr>
        ${ds.map((k) => `<tr class="click" data-kh="${k.id}"><td>${esc(k.ten)}</td><td>${esc(k.sdt || '')}</td><td>${LOAI[k.loai] || ''}</td>
          <td>${(k.vehicles || []).map((v) => esc(v.bien_so)).join(', ')}</td><td class="mo">${esc([k.mst, k.dia_chi].filter(Boolean).join(' · '))}</td></tr>`).join('')}</table>`
        : `<p class="rong">${q ? 'Không tìm thấy khách.' : 'Chưa có khách. Khách được tự lưu khi lập phiếu, bán hàng có số điện thoại, hoặc bấm Thêm khách hàng.'}</p>`;
      $$('[data-kh]', el).forEach((r) => (r.onclick = () => formKhach(ds.find((k) => k.id === r.dataset.kh))));
    } else {
      const bo = (x) => x.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/đ/g, 'd');
      const ds = S.ncc.filter((n) => !q || bo(n.ten + ' ' + (n.sdt || '') + ' ' + (n.mst || '')).includes(bo(q)) || (d && chuanSdt(n.sdt).includes(d)));
      $('#bang', el).innerHTML = ds.length ? `<table><tr><th>Nhà cung cấp</th><th>Số điện thoại</th><th>Mã số thuế</th><th>Địa chỉ</th></tr>
        ${ds.map((n) => `<tr class="${coNcc ? 'click' : ''}" data-ncc="${n.id}"><td>${esc(n.ten)}</td><td>${esc(n.sdt || '')}</td><td>${esc(n.mst || '')}</td><td>${esc(n.dia_chi || '')}</td></tr>`).join('')}</table>`
        : '<p class="rong">Chưa có nhà cung cấp.</p>';
      if (coNcc) $$('[data-ncc]', el).forEach((r) => (r.onclick = () => formNcc(S.ncc.find((n) => n.id === r.dataset.ncc))));
    }
  };
  const formKhach = (k) => hopKhach(k, () => veBang());
  const formNcc = (n) => hopNcc(n, () => vDoiTuong(el));
  $('#loc', el).oninput = () => { clearTimeout(hen); hen = setTimeout(veBang, 250); };
  if ($('#them', el)) $('#them', el).onclick = () => (tab === 'kh' ? formKhach() : formNcc());
  await veBang();
}

// ===== DANH MỤC =====
async function vDanhMuc(el) {
  const tab = sessionStorage.getItem('tpt-dm') || 'hang';
  const sua = co('gia');
  el.innerHTML = `<h2>Hàng hóa, dịch vụ</h2>
    <div class="tab khong-in"><button data-t="hang" class="${tab === 'hang' ? 'dang' : ''}">Phụ tùng, vật tư (${S.hang.length})</button>
      <button data-t="dv" class="${tab === 'dv' ? 'dang' : ''}">Dịch vụ sửa chữa (${S.dv.length})</button></div>
    <div class="the"><div class="hang" style="margin-bottom:10px"><div><input id="loc" placeholder="Lọc theo tên, mã"></div>
      ${sua || (tab === 'hang' && co('nhapkho')) ? '<div style="flex:0 0 auto"><button class="nut chinh-nut" id="them">+ Thêm</button></div>' : ''}</div><div id="bang"></div></div>`;
  $$('[data-t]', el).forEach((b) => (b.onclick = () => { sessionStorage.setItem('tpt-dm', b.dataset.t); vDanhMuc(el); }));
  const veBang = () => {
    const q = $('#loc', el).value.trim().toLowerCase();
    if (tab === 'hang') {
      const ds = S.hang.filter((h) => (h.ten + ' ' + h.ma).toLowerCase().includes(q));
      $('#bang', el).innerHTML = `<table><tr><th>Mã</th><th>Tên</th><th>Nhóm</th><th>ĐVT</th><th class="so">Giá lẻ</th><th class="so">Giá sỉ</th><th class="so">Tồn</th></tr>
        ${ds.map((h) => `<tr class="${sua ? 'click' : ''}" data-id="${h.id}" style="${h.ngung_ban ? 'opacity:.5' : ''}"><td>${esc(h.ma)}</td><td>${esc(h.ten)}</td><td>${esc(h.nhom || '')}</td>
          <td>${esc(h.dvt)}</td><td class="so">${tien(h.gia_ban)}</td><td class="so">${h.gia_si == null ? '' : tien(h.gia_si)}</td><td class="so">${Number(h.ton)}</td></tr>`).join('')}</table>`;
    } else {
      const ds = S.dv.filter((h) => (h.ten + ' ' + h.ma).toLowerCase().includes(q));
      $('#bang', el).innerHTML = `<table><tr><th>Mã</th><th>Tên</th><th>Nhóm</th><th class="so">Tiền công</th><th>Vật tư đi kèm</th></tr>
        ${ds.map((d) => `<tr class="${sua ? 'click' : ''}" data-id="${d.id}" style="${d.ngung ? 'opacity:.5' : ''}"><td>${esc(d.ma)}</td><td>${esc(d.ten)}</td><td>${esc(d.nhom || '')}</td>
          <td class="so">${tien(d.gia)}</td><td class="mo">${S.dvPt.filter((k) => k.service_id === d.id).map((k) => esc((S.hang.find((h) => h.id === k.part_id) || {}).ten) + ' × ' + Number(k.sl)).join(', ')}</td></tr>`).join('')}</table>`;
    }
    if (sua) $$('[data-id]', el).forEach((r) => (r.onclick = () => (tab === 'hang' ? hopHang : hopDv)(r.dataset.id, () => vDanhMuc(el))));
  };
  $('#loc', el).oninput = veBang; veBang();
  if ($('#them', el)) $('#them', el).onclick = () => (tab === 'hang' ? hopHang : hopDv)(null, () => vDanhMuc(el));
}
function hopHang(id, xong, mau = {}) {
  const h0 = S.hang.find((h) => h.id === id) || { dvt: 'cái', gia_ban: 0, ma: maMoi('PT', S.hang), ...mau };
  const h = hop(id ? 'Sửa phụ tùng' : 'Thêm phụ tùng, vật tư', `<div class="hang">
      <div><label>Mã</label><input id="ma" value="${esc(h0.ma || '')}"></div><div style="flex-basis:280px"><label>Tên</label><input id="ten" value="${esc(h0.ten || '')}"></div></div>
    <div class="hang" style="margin-top:8px"><div><label>Nhóm</label><input id="nhom" value="${esc(h0.nhom || '')}" placeholder="Dầu nhớt, Phanh, Vật tư..."></div>
      <div><label>Đơn vị tính</label><input id="dvt" value="${esc(h0.dvt)}"></div>
      <div><label>Giá lẻ</label><input id="gb" inputmode="numeric" value="${tien(h0.gia_ban)}"></div><div><label>Giá sỉ</label><input id="gs" inputmode="numeric" value="${h0.gia_si == null ? '' : tien(h0.gia_si)}"></div></div>
    ${id ? `<p><label style="display:inline"><input type="checkbox" id="ngung" ${h0.ngung_ban ? 'checked' : ''} style="width:auto"> Ngừng bán</label></p>` : '<p class="mo">Tồn kho tăng khi nhập hàng.</p>'}
    <div class="cuoi"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="luu">Lưu</button></div>`);
  $('#luu', h.el).onclick = (e) => lam(e.target, async () => {
    const v = (k) => $('#' + k, h.el).value.trim();
    if (!v('ma') || !v('ten')) { bao('Cần nhập mã và tên', true); return; }
    const row = { ma: v('ma'), ten: v('ten'), nhom: v('nhom') || null, dvt: v('dvt') || 'cái', gia_ban: so(v('gb')), gia_si: v('gs') ? so(v('gs')) : null };
    const [r] = id ? await api.sua('parts', 'id=eq.' + id, { ...row, ngung_ban: $('#ngung', h.el).checked }) : await api.them('parts', row);
    S.hang = await api.doc('parts', 'select=id,ma,ten,dvt,nhom,gia_ban,gia_si,ton,ngung_ban&order=ten');
    h.dong(); bao('Đã lưu'); xong(S.hang.find((x) => x.id === r?.id));
  });
}
function hopDv(id, xong, mau = {}) {
  const d0 = S.dv.find((d) => d.id === id) || { gia: 0, ma: maMoi('DV', S.dv), ...mau };
  const kem = S.dvPt.filter((k) => k.service_id === id).map((k) => ({ ...k }));
  const h = hop(id ? 'Sửa dịch vụ' : 'Thêm dịch vụ sửa chữa', `<div class="hang">
      <div><label>Mã</label><input id="ma" value="${esc(d0.ma || '')}"></div><div style="flex-basis:280px"><label>Tên</label><input id="ten" value="${esc(d0.ten || '')}"></div></div>
    <div class="hang" style="margin-top:8px"><div><label>Nhóm</label><input id="nhom" value="${esc(d0.nhom || '')}"></div>
      <div><label>Tiền công</label><input id="gia" inputmode="numeric" value="${tien(d0.gia)}"></div></div>
    <div class="goiy" style="margin-top:10px"><label>Vật tư tự thêm khi chọn dịch vụ này</label><input autocomplete="off" placeholder="Gõ tên phụ tùng"></div>
    <div id="kem"></div>
    ${id ? `<p><label style="display:inline"><input type="checkbox" id="ngung" ${d0.ngung ? 'checked' : ''} style="width:auto"> Ngừng dùng</label></p>` : ''}
    <div class="cuoi"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="luu">Lưu</button></div>`);
  const veKem = () => {
    $('#kem', h.el).innerHTML = kem.map((k, i) => `<div class="hang" style="margin-top:4px"><div>${esc((S.hang.find((x) => x.id === k.part_id) || {}).ten)}</div>
      <div style="flex:0 0 90px"><input data-ksl="${i}" value="${Number(k.sl)}"></div><div style="flex:0 0 auto"><button class="nut nho do" data-kx="${i}">✕</button></div></div>`).join('');
    $$('[data-ksl]', h.el).forEach((x) => (x.onchange = () => { kem[x.dataset.ksl].sl = Number(x.value.replace(',', '.')) || 1; }));
    $$('[data-kx]', h.el).forEach((b) => (b.onclick = () => { kem.splice(+b.dataset.kx, 1); veKem(); }));
  };
  oTim($('.goiy', h.el), { dichVu: false, chon: (m) => { if (!kem.some((k) => k.part_id === m.x.id)) kem.push({ part_id: m.x.id, sl: 1 }); veKem(); } });
  veKem();
  $('#luu', h.el).onclick = (e) => lam(e.target, async () => {
    const v = (k) => $('#' + k, h.el).value.trim();
    if (!v('ma') || !v('ten')) { bao('Cần nhập mã và tên', true); return; }
    const row = { ma: v('ma'), ten: v('ten'), nhom: v('nhom') || null, gia: so(v('gia')) };
    let sid = id;
    if (id) await api.sua('services', 'id=eq.' + id, { ...row, ngung: $('#ngung', h.el).checked });
    else sid = (await api.them('services', row))[0].id;
    await api.xoa('service_parts', 'service_id=eq.' + sid);
    if (kem.length) await api.them('service_parts', kem.map((k) => ({ service_id: sid, part_id: k.part_id, sl: k.sl })));
    [S.dv, S.dvPt] = await Promise.all([api.doc('services', 'select=id,ma,ten,gia,nhom,ngung&order=ten'), api.doc('service_parts', 'select=service_id,part_id,sl')]);
    h.dong(); bao('Đã lưu'); xong(S.dv.find((x) => x.id === sid));
  });
}

// ===== SỔ HỘ KINH DOANH =====
async function vSo(el) {
  const tab = sessionStorage.getItem('tpt-so') || 's2a';
  const tu = sessionStorage.getItem('tpt-so-tu') || dauThang(), den = sessionStorage.getItem('tpt-so-den') || homNay();
  const TAB = [['s2a', 'S2a, S2b · Doanh thu'], ['s2c', 'S2c · Chi phí'], ['s2d', 'S2d · Hàng hóa'], ['s2e1', 'S2e · Tiền mặt'], ['s2e2', 'S2e · Tiền gửi']];
  el.innerHTML = `<h2>Sổ kế toán hộ kinh doanh</h2>
    <div class="hang khong-in" style="margin-bottom:10px"><div style="flex:0 0 170px"><label>Từ ngày</label><input type="date" id="tu" value="${tu}"></div>
      <div style="flex:0 0 170px"><label>Đến ngày</label><input type="date" id="den" value="${den}"></div>
      <div style="flex:0 0 auto"><button class="nut" id="in">In sổ</button></div></div>
    <div class="tab khong-in">${TAB.map(([k, t]) => `<button data-t="${k}" class="${k === tab ? 'dang' : ''}">${t}</button>`).join('')}</div>
    <div class="the" id="so"><p class="mo">Đang tải…</p></div>`;
  $$('[data-t]', el).forEach((b) => (b.onclick = () => { sessionStorage.setItem('tpt-so', b.dataset.t); vSo(el); }));
  $('#tu', el).onchange = (e) => { sessionStorage.setItem('tpt-so-tu', e.target.value); vSo(el); };
  $('#den', el).onchange = (e) => { sessionStorage.setItem('tpt-so-den', e.target.value); vSo(el); };
  $('#in', el).onclick = () => window.print();
  const k = $('#so', el), dau = `<p class="mo">Từ ${ngay(tu)} đến ${ngay(den)} · ${esc(S.cai.ten_tiem || '')}</p>`;
  if (tab === 's2a') {
    const [ds, thue] = await Promise.all([api.rpc('hkd_doanh_thu', { tu, den }), api.rpc('hkd_thue_ty_le', { tu, den })]);
    k.innerHTML = `<h3>Sổ doanh thu bán hàng hóa, dịch vụ (S2a-HKD, S2b-HKD)</h3>${dau}
      <table><tr><th>Ngày</th><th>Chứng từ</th><th>Diễn giải</th><th class="so">Phụ tùng</th><th class="so">Dịch vụ sửa chữa</th><th class="so">Cộng</th></tr>
      ${ds.map((r) => `<tr><td>${ngay(r.ngay)}</td><td>${esc(r.so_ct)}</td><td>${esc(r.dien_giai || '')}</td><td class="so">${tien(r.dt_hang)}</td><td class="so">${tien(r.dt_dich_vu)}</td><td class="so">${tien(r.cong)}</td></tr>`).join('')}</table>
      <h3 style="margin-top:18px">Thuế tạm tính theo tỷ lệ trên doanh thu</h3>
      <table><tr><th>Nhóm ngành</th><th class="so">Doanh thu</th><th class="so">Tỷ lệ GTGT</th><th class="so">Thuế GTGT</th><th class="so">Tỷ lệ TNCN</th><th class="so">Thuế TNCN</th></tr>
      ${thue.map((r) => `<tr${r.tl_gtgt == null ? ' style="font-weight:700"' : ''}><td>${esc(r.nhom)}</td><td class="so">${tien(r.doanh_thu)}</td><td class="so">${r.tl_gtgt == null ? '' : r.tl_gtgt + '%'}</td>
        <td class="so">${tien(r.thue_gtgt)}</td><td class="so">${r.tl_tncn == null ? '' : r.tl_tncn + '%'}</td><td class="so">${tien(r.thue_tncn)}</td></tr>`).join('')}</table>
      <p class="mo">Tỷ lệ thuế chỉnh ở mục Tài khoản, cài đặt. Cần kế toán xác nhận tỷ lệ và cách tính cho đúng nhóm hộ kinh doanh của tiệm.</p>`;
  } else if (tab === 's2c') {
    const ds = await api.rpc('hkd_chi_phi', { tu, den });
    k.innerHTML = `<h3>Sổ chi tiết doanh thu, chi phí (S2c-HKD)</h3>${dau}<table>
      ${ds.map((r) => `<tr${[1, 6, 7].includes(r.stt) ? ' style="font-weight:700"' : ''}><td>${esc(r.chi_tieu)}</td><td class="so">${tien(r.so_tien)}</td></tr>`).join('')}</table>`;
  } else if (tab === 's2d') {
    const ds = await api.rpc('hkd_kho', { tu, den });
    k.innerHTML = `<h3>Sổ chi tiết vật liệu, dụng cụ, sản phẩm, hàng hóa (S2d-HKD)</h3>${dau}
      <table><tr><th>Mã</th><th>Tên hàng</th><th>ĐVT</th><th class="so">Tồn đầu</th><th class="so">Nhập</th><th class="so">Xuất</th><th class="so">Tồn cuối</th><th class="so">Giá trị tồn cuối</th></tr>
      ${ds.map((r) => `<tr><td>${esc(r.ma)}</td><td>${esc(r.ten)}</td><td>${esc(r.dvt)}</td><td class="so">${Number(r.sl_dau)}</td><td class="so">${Number(r.sl_nhap)}</td>
        <td class="so">${Number(r.sl_xuat)}</td><td class="so">${Number(r.sl_cuoi)}</td><td class="so">${tien(r.gt_cuoi)}</td></tr>`).join('')}
      <tr style="font-weight:700"><td colspan="7">Cộng giá trị</td><td class="so">${tien(ds.reduce((s, r) => s + r.gt_cuoi, 0))}</td></tr></table>`;
  } else {
    const tk = tab === 's2e1' ? '111' : '112';
    const ds = await api.rpc('hkd_tien', { tk, tu, den });
    k.innerHTML = `<h3>Sổ chi tiết tiền ${tk === '111' ? 'mặt' : 'gửi ngân hàng'} (S2e-HKD)</h3>${dau}
      <table><tr><th>Ngày</th><th>Chứng từ</th><th>Diễn giải</th><th class="so">Thu (gửi vào)</th><th class="so">Chi (rút ra)</th><th class="so">Tồn</th></tr>
      ${ds.map((r) => `<tr><td>${ngay(r.ngay)}</td><td>${esc(r.so_ct || '')}</td><td>${esc(r.dien_giai || '')}</td><td class="so">${r.thu ? tien(r.thu) : ''}</td>
        <td class="so">${r.chi ? tien(r.chi) : ''}</td><td class="so">${tien(r.ton)}</td></tr>`).join('')}</table>`;
  }
}

// ===== SỐ DƯ ĐẦU KỲ (chỉ Admin, chủ tiệm) =====
// Cột khi dán từ Excel: Mã, Tên, ĐVT, Nhóm, Giá bán, Số lượng, Giá vốn một đơn vị
const COT_DK = [['ma', 'Mã'], ['ten', 'Tên hàng'], ['dvt', 'ĐVT'], ['nhom', 'Nhóm'], ['gia_ban', 'Giá bán'], ['sl', 'Số lượng'], ['gia_von', 'Giá vốn/đv']];
const SO_DK = ['gia_ban', 'sl', 'gia_von'];
async function vDauKy(el) {
  const st = await api.rpc('opening_status');
  if (st.da_bat_dau) {
    const tk = st.lines.reduce((s, l) => s + Math.round(l.sl * l.gia_von), 0);
    el.innerHTML = `<div class="the"><p>Tiệm đã bắt đầu ghi sổ nên số đầu kỳ đã khóa. Muốn chỉnh tồn kho thì dùng kiểm kê.</p>
      <p>Ngày đầu kỳ: <b>${ngay(st.ngay)}</b> · Tiền mặt: <b>${tien(st.tien_mat)}</b> đ · Ngân hàng: <b>${tien(st.ngan_hang)}</b> đ · Hàng tồn: <b>${st.lines.length}</b> mặt hàng, <b>${tien(tk)}</b> đ</p></div>`;
    return;
  }
  const dong = st.lines.map((l) => ({ ma: l.ma, ten: l.ten, dvt: l.dvt, nhom: l.nhom || '', gia_ban: l.gia_ban, sl: Number(l.sl), gia_von: l.gia_von }));
  el.innerHTML = `<div class="the"><p class="mo">Nhập số tiền và hàng tồn thực tế của tiệm vào ngày bắt đầu dùng phần mềm. Lưu lại là thay toàn bộ số cũ,
      nên nhập sai cứ sửa rồi lưu lại. Khi tiệm đã bán, nhập hàng hay sửa xe trên phần mềm thì số đầu kỳ sẽ khóa.</p>
      <div class="hang"><div><label>Ngày đầu kỳ</label><input type="date" id="dkNgay" value="${st.ngay || homNay()}" max="${homNay()}"></div>
        <div><label>Tiền mặt trong két</label><input id="dkTm" inputmode="numeric" value="${st.tien_mat ? tien(st.tien_mat) : ''}"></div>
        <div><label>Tiền trong tài khoản ngân hàng</label><input id="dkNh" inputmode="numeric" value="${st.ngan_hang ? tien(st.ngan_hang) : ''}"></div></div></div>
    <div class="the"><div class="hang khong-in" style="margin-bottom:10px">
        <div style="flex:0 0 auto"><button class="nut" id="dkThem">+ Thêm dòng</button></div>
        <div style="flex:0 0 auto"><button class="nut" id="dkDm">Lấy danh mục hàng đang có</button></div>
        <div style="flex:0 0 auto"><button class="nut" id="dkDan">Dán từ Excel</button></div></div>
      <div id="dkBang" style="overflow-x:auto"></div>
      <p class="tong" style="text-align:right">Giá trị hàng tồn: <span id="dkTong">0</span> đ</p>
      <div style="display:flex;justify-content:flex-end"><button class="nut chinh-nut" id="dkLuu">Lưu số dư đầu kỳ</button></div></div>`;
  const tinh = () => { $('#dkTong', el).textContent = tien(dong.reduce((s, d) => s + Math.round((Number(d.sl) || 0) * (Number(d.gia_von) || 0)), 0)); };
  const ve = () => {
    $('#dkBang', el).innerHTML = dong.length ? `<table><tr>${COT_DK.map(([k, t]) => `<th class="${SO_DK.includes(k) ? 'so' : ''}">${t}</th>`).join('')}<th class="so">Thành tiền</th><th></th></tr>
      ${dong.map((d, i) => `<tr>${COT_DK.map(([k]) => `<td><input data-i="${i}" data-k="${k}" value="${esc(SO_DK.includes(k) ? (d[k] ? (k === 'sl' ? d[k] : tien(d[k])) : '') : d[k] ?? '')}"
          ${SO_DK.includes(k) ? 'inputmode="decimal" style="text-align:right;min-width:80px"' : `style="min-width:${k === 'ten' ? 180 : 70}px"`}></td>`).join('')}
        <td class="so" data-tt="${i}">${tien(Math.round(d.sl * d.gia_von))}</td><td><button class="nut" data-xoa="${i}" title="Bỏ dòng">×</button></td></tr>`).join('')}</table>`
      : '<p class="mo">Chưa có hàng tồn. Bấm "Lấy danh mục hàng đang có", thêm từng dòng, hoặc dán từ Excel.</p>';
    $$('input[data-i]', el).forEach((o) => (o.oninput = () => {
      const d = dong[o.dataset.i], k = o.dataset.k;
      d[k] = k === 'sl' ? Number(o.value.replace(',', '.')) || 0 : SO_DK.includes(k) ? so(o.value) : o.value;
      $(`[data-tt="${o.dataset.i}"]`, el).textContent = tien(Math.round(d.sl * d.gia_von)); tinh();
    }));
    $$('[data-xoa]', el).forEach((b) => (b.onclick = () => { dong.splice(b.dataset.xoa, 1); ve(); }));
    tinh();
  };
  ve();
  $('#dkThem', el).onclick = () => { dong.push({ ma: '', ten: '', dvt: 'cái', nhom: '', gia_ban: 0, sl: 0, gia_von: 0 }); ve(); $$('input[data-k="ma"]', el).pop()?.focus(); };
  $('#dkDm', el).onclick = () => {
    const co_ = new Set(dong.map((d) => d.ma.toLowerCase()));
    S.hang.filter((h) => !h.ngung_ban && !co_.has(h.ma.toLowerCase())).forEach((h) => dong.push({ ma: h.ma, ten: h.ten, dvt: h.dvt, nhom: h.nhom || '', gia_ban: h.gia_ban, sl: 0, gia_von: 0 }));
    ve();
  };
  $('#dkDan', el).onclick = () => {
    const h = hop('Dán từ Excel', `<p class="mo">Trong Excel, chọn các cột theo đúng thứ tự: <b>Mã, Tên, ĐVT, Nhóm, Giá bán, Số lượng, Giá vốn</b>, bấm Ctrl+C rồi dán vào đây.
      Dòng tiêu đề (nếu có) sẽ tự bỏ qua. Mã đã có trong bảng thì được thay bằng số mới.</p>
      <textarea id="dkTxt" rows="10" style="width:100%"></textarea>
      <div style="display:flex;gap:8px;justify-content:flex-end;margin-top:10px"><button class="nut" data-dong>Đóng</button><button class="nut chinh-nut" id="dkNhan">Thêm vào bảng</button></div>`);
    $('#dkTxt', h.el).focus();
    $('#dkNhan', h.el).onclick = () => {
      let n = 0;
      for (const hang of $('#dkTxt', h.el).value.split(/\r?\n/)) {
        const c = hang.split('\t').map((x) => x.trim());
        if (!c[0] || /^mã/i.test(c[0])) continue;
        const d = { ma: c[0], ten: c[1] || '', dvt: c[2] || 'cái', nhom: c[3] || '', gia_ban: so(c[4]), sl: Number(String(c[5] || '').replace(/\./g, '').replace(',', '.')) || 0, gia_von: so(c[6]) };
        const cu = dong.findIndex((x) => x.ma.toLowerCase() === d.ma.toLowerCase());
        if (cu >= 0) dong[cu] = d; else dong.push(d);
        n++;
      }
      h.dong(); ve(); bao(`Đã thêm ${n} dòng`);
    };
  };
  $('#dkLuu', el).onclick = (e) => lam(e.target, async () => {
    const ds = dong.filter((d) => d.ma.trim() || d.ten.trim());
    const thieu = ds.find((d) => !d.ma.trim());
    if (thieu) { bao(`Dòng "${thieu.ten}" chưa có mã hàng`, true); return; }
    const tm = so($('#dkTm', el).value), nh = so($('#dkNh', el).value);
    const tk = ds.reduce((s, d) => s + Math.round(d.sl * d.gia_von), 0);
    if (!confirm(`Lưu số dư đầu kỳ ngày ${ngay($('#dkNgay', el).value)}?\nTiền mặt ${tien(tm)} đ, ngân hàng ${tien(nh)} đ, hàng tồn ${tien(tk)} đ.`)) return;
    const kq = await api.rpc('set_opening_balances', { p: { ngay: $('#dkNgay', el).value, tien_mat: tm, ngan_hang: nh,
      lines: ds.map((d) => ({ ma: d.ma.trim(), ten: d.ten.trim(), dvt: d.dvt.trim(), nhom: d.nhom.trim(), gia_ban: d.gia_ban, sl: d.sl, gia_von: d.gia_von })) } });
    bao(`Đã lưu: ${kq.mat_hang} mặt hàng tồn kho${kq.hang_moi ? `, thêm ${kq.hang_moi} hàng mới vào danh mục` : ''}`);
    S.hang = await api.doc('parts', 'select=id,ma,ten,dvt,nhom,gia_ban,gia_si,ton,ngung_ban&order=ten');
    vDauKy(el);
  });
}

// ===== TÀI KHOẢN, CÀI ĐẶT =====
// Mục Tài khoản, cài đặt: danh sách chức năng, bấm vào từng mục mới mở ra
const MUC_CD = [
  ['toi', 'Tài khoản của tôi', 'Đổi mật khẩu đăng nhập', false],
  ['nhanvien', 'Nhân viên, tài khoản', 'Tạo tài khoản, đổi vai trò, đặt lại mật khẩu, khóa tài khoản', true],
  ['tiem', 'Thông tin tiệm', 'Tên tiệm, mã số thuế, địa chỉ, ký hiệu hóa đơn, cho ghi nợ', true],
  ['thue', 'Thuế, chế độ kế toán', 'Hộ kinh doanh hay doanh nghiệp, tỷ lệ thuế', true],
  ['dauky', 'Số dư đầu kỳ', 'Tồn kho, tiền mặt, ngân hàng khi bắt đầu dùng phần mềm', true],
];
async function vTaiKhoan(goc) {
  const muc = MUC_CD.filter((m) => !m[3] || S.toi.toan_quyen);
  const m = muc.find((x) => x[0] === sessionStorage.getItem('tpt-cd'));
  if (!m) {
    goc.innerHTML = `<h2>Tài khoản, cài đặt</h2><div class="ds-muc">${muc.map(([k, t, mo]) =>
      `<button class="muc-cd" data-cd="${k}"><b>${t}</b><span>${mo}</span></button>`).join('')}</div>`;
    $$('[data-cd]', goc).forEach((b) => (b.onclick = () => { sessionStorage.setItem('tpt-cd', b.dataset.cd); vTaiKhoan(goc); }));
    return;
  }
  goc.innerHTML = `<div class="khong-in"><a href="#taikhoan" id="veCd">← Tài khoản, cài đặt</a></div><h2>${m[1]}</h2><div id="cdNd"></div>`;
  $('#veCd', goc).onclick = (e) => { e.preventDefault(); sessionStorage.removeItem('tpt-cd'); vTaiKhoan(goc); };
  const el = $('#cdNd', goc);
  if (m[0] === 'dauky') return vDauKy(el);
  if (m[0] === 'toi') {
    el.innerHTML = `<div class="the"><p>${esc(S.toi.ho_ten)} · ${esc(S.toi.ten_vai_tro)}</p>
      <div class="hang"><div><label>Mật khẩu mới</label><input type="password" id="mk" minlength="8" autocomplete="new-password"></div>
      <div style="flex:0 0 auto"><button class="nut" id="doiMk">Đổi mật khẩu</button></div></div></div>`;
    $('#doiMk', el).onclick = (e) => lam(e.target, async () => {
      if ($('#mk', el).value.length < 8) { bao('Mật khẩu cần ít nhất 8 ký tự', true); return; }
      await api.doiMatKhau($('#mk', el).value); $('#mk', el).value = ''; bao('Đã đổi mật khẩu');
    });
    return;
  }
  const c = S.cai;
  if (m[0] === 'nhanvien') {
    const [ds, vt] = await Promise.all([api.rpc('list_accounts'), api.doc('roles', 'select=ma,ten,toan_quyen&order=ten')]);
    el.innerHTML = `<div class="the"><b>Tạo tài khoản mới</b>
      <div class="hang" style="margin-top:8px"><div><label>Họ tên</label><input id="nvTen"></div><div><label>Tên đăng nhập</label><input id="nvTdn" autocapitalize="none" placeholder="vd: lan"></div>
        <div><label>Số điện thoại</label><input id="nvSdt" inputmode="tel"></div></div>
      <div class="hang" style="margin-top:8px"><div><label>Mật khẩu ban đầu</label><input id="nvMk" placeholder="ít nhất 6 ký tự"></div>
        <div><label>Vai trò</label><select id="nvVt">${vt.filter((r) => r.ma !== 'cho_cap_quyen').map((r) => `<option value="${esc(r.ma)}" ${r.ma === 'thungan' ? 'selected' : ''}>${esc(r.ten)}</option>`).join('')}</select></div>
        <div style="flex:0 0 auto"><button class="nut chinh-nut" id="nvThem">+ Tạo tài khoản</button></div></div>
      <p class="mo">Nhân viên đăng nhập bằng tên đăng nhập hoặc số điện thoại và mật khẩu bạn đặt. Quên mật khẩu thì bạn đặt lại ở bảng dưới.</p>
      <table><tr><th>Họ tên</th><th>Tên đăng nhập</th><th>SĐT</th><th>Vai trò</th><th></th></tr>
      ${ds.map((a) => `<tr style="${a.nghi_viec ? 'opacity:.55' : ''}"><td>${esc(a.ho_ten)}${a.nghi_viec ? ' <span class="nhan do">Đã khóa</span>' : ''}</td>
        <td>${esc(a.ten_dang_nhap || (a.email && !a.email.endsWith('@tpt.local') ? a.email : ''))}</td><td>${esc(a.sdt || '')}</td>
        <td><select data-nv="${a.staff_id}" ${a.nghi_viec ? 'disabled' : ''}>${vt.map((r) => `<option value="${esc(r.ma)}" ${r.ma === a.role ? 'selected' : ''}>${esc(r.ten)}</option>`).join('')}</select></td>
        <td style="white-space:nowrap">${a.auth_user_id ? `<button class="nut nho" data-mk="${a.auth_user_id}" data-ten="${esc(a.ho_ten)}">Đặt lại mật khẩu</button>
          ${a.staff_id === S.toi.id ? '' : `<button class="nut nho ${a.nghi_viec ? '' : 'do'}" data-khoa="${a.auth_user_id}" data-mo="${a.nghi_viec ? 1 : 0}">${a.nghi_viec ? 'Mở khóa' : 'Khóa'}</button>`}` : ''}</td></tr>`).join('')}</table>
      <p class="mo">Nên tắt đăng ký tự do trên Supabase (Authentication → Sign In / Providers → tắt "Allow new users to sign up"), vì tài khoản đã tạo ở đây.</p></div>`;
  $('#nvThem', el).onclick = (e) => lam(e.target, async () => {
    const tdn = $('#nvTdn', el).value.trim();
    if (!$('#nvTen', el).value.trim() || !tdn) { bao('Cần họ tên và tên đăng nhập', true); return; }
    await api.ham('tai-khoan', { hanh_dong: 'tao', ho_ten: $('#nvTen', el).value.trim(), ten_dang_nhap: tdn, sdt: $('#nvSdt', el).value.trim(),
      mat_khau: $('#nvMk', el).value, role: $('#nvVt', el).value });
    bao('Đã tạo tài khoản ' + tdn.toLowerCase()); S.nv = await api.doc('staff', 'select=id,ho_ten,cong_viec,role,nghi_viec&order=ho_ten'); vTaiKhoan(goc);
  });
  $$('[data-mk]', el).forEach((b) => (b.onclick = () => {
    const mk = prompt('Mật khẩu mới cho ' + b.dataset.ten + ' (ít nhất 6 ký tự):'); if (!mk) return;
    lam(b, () => api.ham('tai-khoan', { hanh_dong: 'dat_mat_khau', auth_user_id: b.dataset.mk, mat_khau: mk })).then(() => bao('Đã đặt lại mật khẩu'));
  }));
  $$('[data-khoa]', el).forEach((b) => (b.onclick = () => {
    const mo = b.dataset.mo === '1';
    if (!mo && !confirm('Khóa tài khoản này? Người đó sẽ không đăng nhập được nữa.')) return;
    lam(b, () => api.ham('tai-khoan', { hanh_dong: mo ? 'mo_khoa' : 'khoa', auth_user_id: b.dataset.khoa })).then(() => { bao(mo ? 'Đã mở khóa' : 'Đã khóa tài khoản'); vTaiKhoan(goc); });
  }));
  $$('[data-nv]', el).forEach((s) => (s.onchange = () => lam(s, async () => {
    await api.rpc('set_staff_role', { p_staff: s.dataset.nv, p_role: s.value }); bao('Đã đổi vai trò'); S.nv = await api.doc('staff', 'select=id,ho_ten,cong_viec,role,nghi_viec&order=ho_ten');
  }).catch(() => vTaiKhoan(goc))));
    return;
  }
  if (m[0] === 'tiem') {
    el.innerHTML = `<div class="the"><p class="mo">Các thông tin này in trên hóa đơn.</p>
      <div class="hang" style="margin-top:8px"><div><label>Tên tiệm</label><input id="ttT" value="${esc(c.ten_tiem || '')}"></div>
        <div><label>Mã số thuế</label><input id="ttM" value="${esc(c.mst || '')}"></div><div><label>Ký hiệu hóa đơn</label><input id="ttK" value="${esc(c.ky_hieu_hd || '')}"></div></div>
      <div class="hang" style="margin-top:8px"><div style="flex-basis:400px"><label>Địa chỉ</label><input id="ttD" value="${esc(c.dia_chi || '')}"></div>
        <div style="flex:0 0 auto"><label style="display:inline"><input type="checkbox" id="ttN" ${c.cho_no ? 'checked' : ''} style="width:auto"> Cho khách ghi nợ</label></div></div>
      <div style="display:flex;justify-content:flex-end;margin-top:8px"><button class="nut chinh-nut" id="luuTT">Lưu thông tin tiệm</button></div></div>`;
  $('#luuTT', el).onclick = (e) => lam(e.target, async () => {
    await api.rpc('set_shop_info', { p: { ten_tiem: $('#ttT', el).value, mst: $('#ttM', el).value, dia_chi: $('#ttD', el).value,
      ky_hieu_hd: $('#ttK', el).value, cho_no: $('#ttN', el).checked } });
    S.cai = (await api.doc('shop_settings', 'select=*'))[0]; bao('Đã lưu thông tin tiệm'); ve();
  });
    return;
  }
  el.innerHTML = `<div class="the">
      <div class="hang" style="margin-top:8px"><div><label>Chế độ</label><select id="cd"><option value="HKD" ${c.che_do_kt === 'HKD' ? 'selected' : ''}>Hộ kinh doanh (Thông tư 152/2025)</option>
        <option value="TT133" ${c.che_do_kt === 'TT133' ? 'selected' : ''}>Doanh nghiệp (Thông tư 133)</option></select></div>
        <div><label>Cách nộp thuế</label><select id="pp"><option value="ty_le" ${c.phuong_phap_thue === 'ty_le' ? 'selected' : ''}>Theo tỷ lệ trên doanh thu</option>
          <option value="thu_nhap" ${c.phuong_phap_thue === 'thu_nhap' ? 'selected' : ''}>Trên thu nhập tính thuế</option><option value="mien" ${c.phuong_phap_thue === 'mien' ? 'selected' : ''}>Không phải nộp</option></select></div></div>
      <div class="hang" style="margin-top:8px"><div><label>Phụ tùng: % GTGT</label><input id="g1" value="${c.tl_gtgt_hang}"></div><div><label>Phụ tùng: % TNCN</label><input id="t1" value="${c.tl_tncn_hang}"></div>
        <div><label>Dịch vụ: % GTGT</label><input id="g2" value="${c.tl_gtgt_dv}"></div><div><label>Dịch vụ: % TNCN</label><input id="t2" value="${c.tl_tncn_dv}"></div></div>
      <p class="mo">Tỷ lệ mặc định chỉ là mức hay gặp. Nhờ kế toán xác nhận trước khi dùng để kê khai.</p>
      <div style="display:flex;justify-content:flex-end"><button class="nut chinh-nut" id="luuCd">Lưu cài đặt thuế</button></div></div>`;
  $('#luuCd', el).onclick = (e) => lam(e.target, async () => {
    const n = (id) => Number($('#' + id, el).value.replace(',', '.'));
    await api.rpc('set_accounting_mode', { p: { che_do: $('#cd', el).value, phuong_phap: $('#pp', el).value,
      tl_gtgt_hang: n('g1'), tl_tncn_hang: n('t1'), tl_gtgt_dv: n('g2'), tl_tncn_dv: n('t2') } });
    S.cai = (await api.doc('shop_settings', 'select=*'))[0]; bao('Đã lưu cài đặt thuế');
  });
}

khoiDong();
