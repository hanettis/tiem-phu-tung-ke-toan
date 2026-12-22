import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import crypto from 'node:crypto';
const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, ''), SECRET = 'thu-nghiem-bi-mat-dai-hon-32-ky-tu-1234567890';
const USERS = { 'admin@tiem.vn': 'a0000000-0000-0000-0000-000000000001', 'lan@tiem.vn': 'a0000000-0000-0000-0000-000000000002', 'minh@tiem.vn': 'a0000000-0000-0000-0000-000000000003' };
const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
const jwt = (sub) => { const h = b64({ alg: 'HS256', typ: 'JWT' }), p = b64({ sub, role: 'authenticated', exp: Math.floor(Date.now() / 1000) + 3600 });
  return h + '.' + p + '.' + crypto.createHmac('sha256', SECRET).update(h + '.' + p).digest('base64url'); };
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };
http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://x'); let body = ''; for await (const c of req) body += c;
  if (u.pathname.startsWith('/auth/v1/')) {
    res.setHeader('Content-Type', 'application/json');
    if (u.pathname === '/auth/v1/token') {
      const b = JSON.parse(body || '{}'); let sub;
      if (u.searchParams.get('grant_type') === 'password') { sub = USERS[b.email]; if (!sub || b.password !== 'matkhau123') { res.writeHead(400); return res.end(JSON.stringify({ error_description: 'Invalid login credentials' })); } }
      else sub = b.refresh_token;
      return res.end(JSON.stringify({ access_token: jwt(sub), refresh_token: sub, expires_in: 3600, token_type: 'bearer' }));
    }
    return res.end('{}');
  }
  if (u.pathname.startsWith('/rest/v1/')) {
    const r = await fetch('http://localhost:3000' + u.pathname.slice(8) + u.search, { method: req.method,
      headers: { 'Content-Type': 'application/json', ...(req.headers.authorization ? { Authorization: req.headers.authorization } : {}), ...(req.headers.prefer ? { Prefer: req.headers.prefer } : {}) },
      body: ['GET', 'HEAD'].includes(req.method) ? undefined : body });
    res.writeHead(r.status, { 'Content-Type': 'application/json' }); return res.end(await r.text());
  }
  const f = path.join(ROOT, u.pathname.endsWith('/') ? u.pathname + 'index.html' : u.pathname);
  if (!f.startsWith(ROOT) || !fs.existsSync(f)) { res.writeHead(404); return res.end('404'); }
  res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' }); fs.createReadStream(f).pipe(res);
}).listen(8787);
