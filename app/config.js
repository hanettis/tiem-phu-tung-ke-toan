// Địa chỉ máy chủ Supabase và khóa công khai (publishable key).
// Khóa này được phép để trong trang web: mọi quyền đều do máy chủ kiểm tra theo tài khoản đăng nhập.
export const SUPABASE_URL = 'https://vbjxdldzeqvzsjrrxzmx.supabase.co';
export const SUPABASE_KEY = 'sb_publishable_DBmcO51crZECmWgy5dLldA_GxH5kMl0';
// Khi chạy thử trên máy: http://localhost:8787/app/?api=local dùng máy chủ thử.
export function cauHinh() {
  const q = new URLSearchParams(location.search);
  if (q.get('api') === 'local') return { url: location.origin, key: 'local' };
  return { url: SUPABASE_URL, key: SUPABASE_KEY };
}
