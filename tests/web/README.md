# Chạy thử trang web với máy chủ thử

Không đụng tới máy chủ Supabase thật. Cần PostgreSQL (socket `/tmp/pg`, cổng 5433), [PostgREST](https://github.com/PostgREST/postgrest/releases) và Playwright.

```bash
bash tests/web/setup.sh                    # tạo cơ sở dữ liệu tpt_web, ba tài khoản thử, dữ liệu mẫu
postgrest tests/web/pgrst.conf &           # API ở cổng 3000
node tests/web/server.mjs &                # trang web và đăng nhập giả ở cổng 8787
node tests/web/e2e.cjs                     # đi hết quy trình bằng trình duyệt
```

Mở tay: http://localhost:8787/app/?api=local. Cơ sở dữ liệu thử chưa có ai nên trang hiện màn hình tạo Admin đầu tiên; `e2e.cjs` đi từ bước đó.
