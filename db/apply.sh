#!/usr/bin/env bash
# Chạy toàn bộ migration vào một cơ sở dữ liệu. Ví dụ: DATABASE_URL=postgres://... ./db/apply.sh
set -euo pipefail
cd "$(dirname "$0")"
for f in migrations/*.sql; do
  echo "== $f"
  psql "${DATABASE_URL:?Cần biến DATABASE_URL}" -v ON_ERROR_STOP=1 -q -f "$f"
done
