// Hàm máy chủ tạo và quản lý tài khoản nhân viên bằng quyền quản trị của Supabase.
// Khóa quản trị (service role) chỉ nằm trên máy chủ Supabase, không bao giờ gửi về trình duyệt.
// hanh_dong: khoi_tao (tạo Admin đầu tiên, chỉ khi tiệm chưa có Admin), tao, dat_mat_khau, khoa, mo_khoa
import { createClient } from 'npm:@supabase/supabase-js@2';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const tra = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });
const dich = (m: string) =>
  /already been registered|already exists/i.test(m) ? 'Tên đăng nhập hoặc email này đã có tài khoản'
  : /password/i.test(m) ? 'Mật khẩu chưa hợp lệ (ít nhất 6 ký tự)'
  : /email/i.test(m) ? 'Email chưa hợp lệ' : m;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return tra({ error: 'Chỉ nhận POST' }, 405);
  const url = Deno.env.get('SUPABASE_URL')!;
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
  const quanTri = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
  const auth = req.headers.get('Authorization') ?? '';
  const nguoiGoi = createClient(url, anonKey, { global: { headers: auth ? { Authorization: auth } : {} }, auth: { persistSession: false } });

  let b: Record<string, string>;
  try { b = await req.json(); } catch { return tra({ error: 'Dữ liệu gửi lên không đúng' }, 400); }
  const hd = b.hanh_dong;

  if (hd === 'khoi_tao') {
    const { data: co } = await quanTri.rpc('co_admin');
    if (co) return tra({ error: 'Tiệm đã có Admin. Nhờ Admin tạo tài khoản cho bạn.' }, 403);
  } else {
    const { data: toi } = await nguoiGoi.rpc('my_profile');
    if (!toi?.toan_quyen) return tra({ error: 'Chỉ Admin hoặc chủ tiệm được làm việc này' }, 403);
  }

  if (hd === 'khoi_tao' || hd === 'tao') {
    const tdn = String(b.ten_dang_nhap ?? '').trim().toLowerCase();
    if (!/^[a-z0-9._-]{3,30}$/.test(tdn)) return tra({ error: 'Tên đăng nhập 3 đến 30 ký tự: chữ không dấu, số, dấu chấm, gạch' }, 400);
    if (String(b.mat_khau ?? '').length < 6) return tra({ error: 'Mật khẩu ít nhất 6 ký tự' }, 400);
    const email = String(b.email ?? '').trim().toLowerCase() || `${tdn}@tpt.local`;
    const { data: trung } = await quanTri.from('staff').select('id').eq('ten_dang_nhap', tdn).limit(1);
    if (trung?.length) return tra({ error: 'Tên đăng nhập này đã có người dùng' }, 400);
    const { data, error } = await quanTri.auth.admin.createUser({
      email, password: b.mat_khau, email_confirm: true, user_metadata: { full_name: b.ho_ten || tdn },
    });
    if (error || !data.user) return tra({ error: dich(error?.message ?? 'Không tạo được tài khoản') }, 400);
    const uid = data.user.id;
    const thongTin = { ho_ten: b.ho_ten || tdn, ten_dang_nhap: tdn, sdt: b.sdt || null, email };
    // khoi_tao: trigger trên auth.users đã cho người đầu tiên làm Admin; chỉ cần điền thêm tên đăng nhập, SĐT
    const { error: e2 } = hd === 'khoi_tao'
      ? await quanTri.from('staff').update(thongTin).eq('auth_user_id', uid)
      : await nguoiGoi.rpc('admin_setup_staff', { p_uid: uid, p: { ...thongTin, role: b.role || 'cho_cap_quyen' } });
    if (e2) {
      await quanTri.auth.admin.deleteUser(uid);
      await quanTri.from('staff').delete().eq('auth_user_id', uid);
      return tra({ error: e2.message }, 400);
    }
    return tra({ ok: true, ten_dang_nhap: tdn });
  }

  const uid = String(b.auth_user_id ?? '');
  const { data: nv } = await quanTri.from('staff').select('id').eq('auth_user_id', uid).limit(1);
  if (!nv?.length) return tra({ error: 'Không tìm thấy nhân viên' }, 404);

  if (hd === 'dat_mat_khau') {
    if (String(b.mat_khau ?? '').length < 6) return tra({ error: 'Mật khẩu ít nhất 6 ký tự' }, 400);
    const { error } = await quanTri.auth.admin.updateUserById(uid, { password: b.mat_khau });
    return error ? tra({ error: dich(error.message) }, 400) : tra({ ok: true });
  }
  if (hd === 'khoa' || hd === 'mo_khoa') {
    const { error: e1 } = await nguoiGoi.rpc('set_staff_active', { p_staff: nv[0].id, p_dang_lam: hd === 'mo_khoa' });
    if (e1) return tra({ error: e1.message }, 400);
    const { error } = await quanTri.auth.admin.updateUserById(uid, { ban_duration: hd === 'khoa' ? '876000h' : 'none' });
    return error ? tra({ error: error.message }, 400) : tra({ ok: true });
  }
  return tra({ error: 'Không rõ việc cần làm' }, 400);
});
