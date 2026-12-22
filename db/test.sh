#!/usr/bin/env bash
# Tạo cơ sở dữ liệu trống, chạy migration và bộ kiểm tra. Cần PostgreSQL 14+.
# Ví dụ: PGHOST=localhost PGUSER=postgres ./db/test.sh
set -euo pipefail
cd "$(dirname "$0")"
DB=${TEST_DB:-tpt_test}
psql -q -v ON_ERROR_STOP=1 -d postgres -c "drop database if exists $DB" -c "create database $DB"
for f in migrations/*.sql tests/*.sql; do
  psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null 2>/tmp/tpt_test_err || { cat /tmp/tpt_test_err; echo "LỖI khi chạy $f"; exit 1; }
  grep -v '^$' /tmp/tpt_test_err || true
done
psql -q -d "$DB" -At -c "select case when dat then 'ĐẠT  ' else 'SAI  ' end || ten || coalesce('  (' || ghi_chu || ')','') from t.ketqua order by id"
FAIL=$(psql -q -d "$DB" -At -c "select count(*) from t.ketqua where not dat")
TOTAL=$(psql -q -d "$DB" -At -c "select count(*) from t.ketqua")
echo "---- $((TOTAL-FAIL))/$TOTAL kiểm tra đạt"
[ "$FAIL" = "0" ]
