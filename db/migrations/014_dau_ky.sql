-- 014 · Số dư đầu kỳ: Admin nhập tồn kho, tiền mặt, tiền gửi ngân hàng trước khi tiệm bắt đầu ghi sổ.
-- Lưu lại là thay toàn bộ số đầu kỳ cũ, nên nhập sai cứ sửa rồi lưu lại. Khi đã có nghiệp vụ thật
-- (bán hàng, nhập hàng, sửa xe, thu chi) thì khóa, muốn chỉnh tồn kho phải dùng kiểm kê.

create or replace function app.da_bat_dau() returns boolean
language sql stable security definer set search_path = public, app, pg_temp as $$
  select exists (select 1 from journal_entries where nguon <> 'dau_ky')
      or exists (select 1 from stock_moves where nguon <> 'dau_ky')
$$;

create or replace function app.require_toan_quyen() returns void
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
begin
  if not coalesce((select r.toan_quyen from staff s join roles r on r.ma = s.role where s.id = app.me()), false) then
    raise exception 'Chỉ Admin hoặc chủ tiệm được nhập số dư đầu kỳ' using errcode = '42501';
  end if;
end $$;

-- Số đầu kỳ đang có, để màn hình hiện lại
create or replace function public.opening_status() returns jsonb
language plpgsql stable security definer set search_path = public, app, pg_temp as $$
declare kq jsonb;
begin
  perform app.require_toan_quyen();
  select jsonb_build_object(
    'da_bat_dau', app.da_bat_dau(),
    'ngay', (select min(ngay) from journal_entries where nguon = 'dau_ky'),
    'tien_mat', (select coalesce(sum(l.so_tien), 0) from journal_lines l join journal_entries e on e.id = l.entry_id
                 where e.nguon = 'dau_ky' and l.tk_no = '111'),
    'ngan_hang', (select coalesce(sum(l.so_tien), 0) from journal_lines l join journal_entries e on e.id = l.entry_id
                  where e.nguon = 'dau_ky' and l.tk_no = '112'),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('part_id', p.id, 'ma', p.ma, 'ten', p.ten, 'dvt', p.dvt, 'nhom', p.nhom,
                 'gia_ban', p.gia_ban, 'gia_si', p.gia_si, 'sl', m.sl, 'gia_von', round(m.gia_tri / m.sl)) order by p.ten)
               from (select part_id, sum(sl) sl, sum(gia_tri) gia_tri from stock_moves where nguon = 'dau_ky' group by part_id) m
               join parts p on p.id = m.part_id where m.sl > 0), '[]'::jsonb)
  ) into kq;
  return kq;
end $$;

-- p: {"ngay":"2027-01-01","tien_mat":5000000,"ngan_hang":20000000,
--     "lines":[{"ma":"NHOT-1L","ten":"Nhớt 1L","dvt":"chai","nhom":"Dầu nhớt","gia_ban":120000,"sl":24,"gia_von":85000}]}
-- Hàng chưa có trong danh mục (theo mã) thì tạo mới; hàng đã có thì cập nhật tên, nhóm, giá bán nếu có gửi lên.
create or replace function public.set_opening_balances(p jsonb) returns jsonb
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare
  d date := coalesce((p->>'ngay')::date, current_date);
  tm bigint := coalesce((p->>'tien_mat')::bigint, 0);
  nh bigint := coalesce((p->>'ngan_hang')::bigint, 0);
  x jsonb; pid uuid; ma_ text; sl_ numeric; gv bigint; tong_kho bigint := 0; n_moi int := 0; n_hang int := 0;
begin
  perform app.require_toan_quyen();
  if app.da_bat_dau() then
    raise exception 'Tiệm đã bắt đầu ghi sổ nên không sửa số đầu kỳ được nữa. Muốn chỉnh tồn kho thì dùng kiểm kê.' using errcode = 'P0001';
  end if;
  if d > current_date then raise exception 'Ngày đầu kỳ không được sau hôm nay'; end if;
  if tm < 0 or nh < 0 then raise exception 'Số tiền đầu kỳ không được âm'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(p->'lines', '[]')) v
             group by lower(trim(v->>'ma')) having count(*) > 1) then
    raise exception 'Có mã hàng bị trùng: %', (select string_agg(m, ', ') from (select lower(trim(v->>'ma')) m
      from jsonb_array_elements(p->'lines') v group by 1 having count(*) > 1) t);
  end if;

  -- Bỏ số đầu kỳ cũ. Chưa có nghiệp vụ nào khác nên tồn kho hiện tại chính là tồn đầu kỳ.
  delete from journal_entries where nguon = 'dau_ky';
  delete from stock_moves where nguon = 'dau_ky';
  update parts set ton = 0, gia_tri_ton = 0 where ton <> 0 or gia_tri_ton <> 0;

  for x in select value from jsonb_array_elements(coalesce(p->'lines', '[]')) loop
    ma_ := nullif(trim(x->>'ma'), '');
    sl_ := coalesce((x->>'sl')::numeric, 0);
    gv := coalesce(round((x->>'gia_von')::numeric), 0);
    if ma_ is null then raise exception 'Có dòng chưa có mã hàng (%)', coalesce(x->>'ten', ''); end if;
    if sl_ < 0 or gv < 0 then raise exception 'Mã %: số lượng và giá vốn không được âm', ma_; end if;
    select id into pid from parts where lower(ma) = lower(ma_);
    if pid is null then
      if nullif(trim(x->>'ten'), '') is null then raise exception 'Mã % chưa có trong danh mục, cần nhập tên hàng', ma_; end if;
      insert into parts (ma, ten, dvt, nhom, gia_ban, gia_si)
      values (ma_, trim(x->>'ten'), coalesce(nullif(trim(x->>'dvt'), ''), 'cái'), nullif(trim(x->>'nhom'), ''),
              coalesce((x->>'gia_ban')::bigint, 0), (x->>'gia_si')::bigint)
      returning id into pid;
      n_moi := n_moi + 1;
    else
      update parts set ten = coalesce(nullif(trim(x->>'ten'), ''), ten), dvt = coalesce(nullif(trim(x->>'dvt'), ''), dvt),
        nhom = coalesce(nullif(trim(x->>'nhom'), ''), nhom), gia_ban = coalesce((x->>'gia_ban')::bigint, gia_ban),
        gia_si = coalesce((x->>'gia_si')::bigint, gia_si), ngung_ban = false
      where id = pid;
    end if;
    if sl_ > 0 then
      insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id)
      values (d, pid, sl_, round(sl_ * gv)::bigint, 'DK', 'dau_ky', pid);
      tong_kho := tong_kho + round(sl_ * gv)::bigint;
      n_hang := n_hang + 1;
    end if;
  end loop;

  perform app.journal(d, 'DK', 'Số dư đầu kỳ', 'dau_ky', null, jsonb_build_array(
    jsonb_build_object('no', '156', 'co', '411', 'tien', tong_kho, 'dg', 'Tồn kho đầu kỳ'),
    jsonb_build_object('no', '111', 'co', '411', 'tien', tm, 'dg', 'Tiền mặt đầu kỳ'),
    jsonb_build_object('no', '112', 'co', '411', 'tien', nh, 'dg', 'Tiền gửi ngân hàng đầu kỳ')));
  return jsonb_build_object('mat_hang', n_hang, 'hang_moi', n_moi, 'gia_tri_kho', tong_kho, 'tien_mat', tm, 'ngan_hang', nh);
end $$;

revoke execute on function app.da_bat_dau(), app.require_toan_quyen() from public;
revoke execute on function public.opening_status(), public.set_opening_balances(jsonb) from public;
grant execute on function public.opening_status(), public.set_opening_balances(jsonb) to app_user;
