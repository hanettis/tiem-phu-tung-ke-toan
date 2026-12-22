// Máy chủ thử giống Supabase: phục vụ trang web, chuyển /rest/v1 sang PostgREST, giả lập đăng nhập (/auth/v1)
// và hàm máy chủ tai-khoan (/functions/v1/tai-khoan). Chỉ dùng để chạy thử trên máy.
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, ''), SECRET = 'thu-nghiem-bi-mat-dai-hon-32-ky-tu-1234567890';
const USERS = {};   // email -> { id, pw, khoa }
const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
const jwt = (sub) => { const h = b64({ alg: 'HS256', typ: 'JWT' }), p = b64({ sub, role: 'authenticated', exp: Math.floor(Date.now() / 1000) + 3600 });
  return h + '.' + p + '.' + crypto.createHmac('sha256', SECRET).update(h + '.' + p).digest('base64url'); };
const sql = (q) => execFileSync('psql', ['-q', '-At', '-v', 'ON_ERROR_STOP=1', '-d', 'tpt_web', '-c', q], { env: { ...process.env, PGHOST: '/tmp/pg', PGPORT: '5433', PGUSER: 'postgres' } }).toString().trim();
const lit = (s) => "'" + String(s ?? '').replace(/'/g, "''") + "'";
const rest = async (p, body, auth) => {
  const r = await fetch('http://localhost:3000' + p, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(auth ? { Authorization: auth } : {}) }, body: JSON.stringify(body) });
  const t = await r.text(); const d = t ? JSON.parse(t) : null; if (!r.ok) throw new Error(d.message); return d;
};
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };

async function taiKhoan(b, auth) {
  if (b.hanh_dong === 'khoi_tao') { if (await rest('/rpc/co_admin', {})) return [403, { error: 'Tiệm đã có Admin' }]; }
  else { const toi = await rest('/rpc/my_profile', {}, auth); if (!toi?.toan_quyen) return [403, { error: 'Chỉ Admin hoặc chủ tiệm được làm việc này' }]; }
  if (b.hanh_dong === 'khoi_tao' || b.hanh_dong === 'tao') {
    const tdn = String(b.ten_dang_nhap || '').trim().toLowerCase();
    if (!/^[a-z0-9._-]{3,30}$/.test(tdn)) return [400, { error: 'Tên đăng nhập 3 đến 30 ký tự' }];
    if (String(b.mat_khau || '').length < 6) return [400, { error: 'Mật khẩu ít nhất 6 ký tự' }];
    const email = `${tdn}@tpt.local`; if (USERS[email]) return [400, { error: 'Tên đăng nhập này đã có người dùng' }];
    const id = crypto.randomUUID(); USERS[email] = { id, pw: b.mat_khau };
    sql(`insert into auth.users values (${lit(id)}, ${lit(email)}, ${lit(JSON.stringify({ full_name: b.ho_ten }))})`);
    if (b.hanh_dong === 'khoi_tao') sql(`update staff set ho_ten=${lit(b.ho_ten)}, ten_dang_nhap=${lit(tdn)}, sdt=${lit(b.sdt)}, email=${lit(email)} where auth_user_id=${lit(id)}`);
    else await rest('/rpc/admin_setup_staff', { p_uid: id, p: { ho_ten: b.ho_ten, ten_dang_nhap: tdn, sdt: b.sdt || null, role: b.role } }, auth);
    return [200, { ok: true, ten_dang_nhap: tdn }];
  }
  const u = Object.values(USERS).find((x) => x.id === b.auth_user_id); if (!u) return [404, { error: 'Không tìm thấy nhân viên' }];
  if (b.hanh_dong === 'dat_mat_khau') { u.pw = b.mat_khau; return [200, { ok: true }]; }
  const sid = sql(`select id from staff where auth_user_id=${lit(u.id)}`);
  await rest('/rpc/set_staff_active', { p_staff: sid, p_dang_lam: b.hanh_dong === 'mo_khoa' }, auth);
  u.khoa = b.hanh_dong === 'khoa'; return [200, { ok: true }];
}

http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://x'); let body = ''; for await (const c of req) body += c;
  const json = (st, d) => { res.writeHead(st, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(d)); };
  try {
    if (u.pathname === '/functions/v1/tai-khoan') { const [st, d] = await taiKhoan(JSON.parse(body), req.headers.authorization); return json(st, d); }
    if (u.pathname.startsWith('/auth/v1/')) {
      if (u.pathname === '/auth/v1/token') {
        const b = JSON.parse(body || '{}'); let sub;
        if (u.searchParams.get('grant_type') === 'password') {
          const x = USERS[b.email];
          if (!x || b.password !== x.pw) return json(400, { error_description: 'Invalid login credentials' });
          if (x.khoa) return json(400, { error_description: 'User is banned' });
          sub = x.id;
        } else sub = b.refresh_token;
        return json(200, { access_token: jwt(sub), refresh_token: sub, expires_in: 3600, token_type: 'bearer' });
      }
      return json(200, {});
    }
    if (u.pathname.startsWith('/rest/v1/')) {
      const r = await fetch('http://localhost:3000' + u.pathname.slice(8) + u.search, { method: req.method,
        headers: { 'Content-Type': 'application/json', ...(req.headers.authorization ? { Authorization: req.headers.authorization } : {}), ...(req.headers.prefer ? { Prefer: req.headers.prefer } : {}) },
        body: ['GET', 'HEAD'].includes(req.method) ? undefined : body });
      res.writeHead(r.status, { 'Content-Type': 'application/json' }); return res.end(await r.text());
    }
  } catch (e) { return json(400, { error: e.message }); }
  const f = path.join(ROOT, u.pathname.endsWith('/') ? u.pathname + 'index.html' : u.pathname);
  if (!f.startsWith(ROOT) || !fs.existsSync(f)) { res.writeHead(404); return res.end('404'); }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' }); fs.createReadStream(f).pipe(res);
}).listen(8787);
