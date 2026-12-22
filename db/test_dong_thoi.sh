#!/usr/bin/env bash
# Kiểm tra nhiều máy bán cùng lúc: số hóa đơn không trùng, kho không âm. Chạy sau db/test.sh.
set -euo pipefail
DB=${TEST_DB:-tpt_test}; N=${N:-20}
psql -q -d "$DB" -c "update parts set ton = ton where false"   # kiểm tra kết nối
for i in $(seq 1 "$N"); do
  psql -q -d "$DB" -At -c "set role app_user; select set_config('app.user_id','10000000-0000-0000-0000-000000000003',false);
    select public.post_sale('{\"hinh_thuc\":\"tien_mat\",\"lines\":[{\"part_id\":\"20000000-0000-0000-0000-000000000004\",\"sl\":1}]}')->>'so_hoa_don';" >/dev/null &
done
wait
psql -d "$DB" -At -c "select 'Hóa đơn: ' || count(*) || ' cái, ' || count(distinct so) || ' số khác nhau, lớn nhất ' || max(so) from invoices"
psql -d "$DB" -At -c "select 'Miếng vá còn ' || ton from parts where ma = 'MIENG-VA'"
