// Gọi máy chủ Supabase: đăng nhập (GoTrue) và dữ liệu (PostgREST). Không cần thư viện ngoài.
import { cauHinh } from './config.js';

const { url: URL0, key: KEY } = cauHinh();
const LS = 'tpt-phien';
let phien = JSON.parse(localStorage.getItem(LS) || 'null');

function luu(p) { phien = p; if (p) localStorage.setItem(LS, JSON.stringify(p)); else localStorage.removeItem(LS); }

export class LoiMayChu extends Error {}

async function goi(path, { method = 'GET', body, headers = {}, auth = true } = {}) {
  if (auth) await lamMoi();
  const h = { apikey: KEY, 'Content-Type': 'application/json', ...headers };
  if (auth && phien) h.Authorization = 'Bearer ' + phien.access_token;
  let r;
  try { r = await fetch(URL0 + path, { method, headers: h, body: body === undefined ? undefined : JSON.stringify(body) }); }
  catch (e) { throw new LoiMayChu('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'); }
  const text = await r.text();
  const data = text ? JSON.parse(text) : null;
  if (!r.ok) {
    if (r.status === 401 && auth) { luu(null); location.reload(); }
    throw new LoiMayChu(dichLoi(data));
  }
  return data;
}

function dichLoi(d) {
  const m = (d && (d.message || d.msg || d.error_description || d.error)) || 'Máy chủ báo lỗi';
  if (/permission denied/i.test(m)) return 'Bạn chưa có quyền làm việc này';
  if (/Invalid login credentials/i.test(m)) return 'Sai email hoặc mật khẩu';
  if (/Email not confirmed/i.test(m)) return 'Email chưa được xác nhận';
  if (/duplicate key/i.test(m)) return 'Mã này đã có, chọn mã khác';
  return m;
}

async function lamMoi() {
  if (!phien || !phien.expires_at || phien.expires_at - 60 > Date.now() / 1000) return;
  try {
    const d = await goi('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: { refresh_token: phien.refresh_token }, auth: false });
    luu(d);
  } catch { luu(null); }
}

function nhanPhien(d) {
  if (!d.expires_at && d.expires_in) d.expires_at = Math.floor(Date.now() / 1000) + d.expires_in;
  luu(d); return d;
}

export const dangNhap = async (email, matKhau) =>
  nhanPhien(await goi('/auth/v1/token?grant_type=password', { method: 'POST', body: { email, password: matKhau }, auth: false }));
export async function dangXuat() { try { await goi('/auth/v1/logout', { method: 'POST' }); } catch {} luu(null); }
export const quenMatKhau = (email) =>
  goi('/auth/v1/recover', { method: 'POST', body: { email, redirect_to: location.origin + location.pathname }, auth: false });
export const doiMatKhau = (matKhau) => goi('/auth/v1/user', { method: 'PUT', body: { password: matKhau } });
export const coPhien = () => !!phien;

// Liên kết trong email mời hoặc đặt lại mật khẩu đưa phiên về trên phần # của địa chỉ
export function nhanPhienTuLienKet() {
  const h = new URLSearchParams(location.hash.slice(1));
  if (!h.get('access_token')) return null;
  nhanPhien({ access_token: h.get('access_token'), refresh_token: h.get('refresh_token'),
              expires_in: Number(h.get('expires_in') || 3600), expires_at: Number(h.get('expires_at')) || undefined });
  history.replaceState(null, '', location.pathname + location.search);
  return h.get('type');   // invite, recovery, signup, magiclink
}

export const rpc = (ten, thamSo = {}) => goi('/rest/v1/rpc/' + ten, { method: 'POST', body: thamSo });
export const doc = (bang, q = '') => goi('/rest/v1/' + bang + (q ? '?' + q : ''));
export const them = (bang, dong) => goi('/rest/v1/' + bang, { method: 'POST', body: dong, headers: { Prefer: 'return=representation' } });
export const sua = (bang, loc, thay) => goi('/rest/v1/' + bang + '?' + loc, { method: 'PATCH', body: thay, headers: { Prefer: 'return=representation' } });
export const xoa = (bang, loc) => goi('/rest/v1/' + bang + '?' + loc, { method: 'DELETE' });
