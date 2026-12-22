-- 004 · Sổ cái, thẻ kho, khóa sổ. Bút toán và thẻ kho chỉ được ghi qua hàm nghiệp vụ, không sửa tay.

create table period_locks (
  thang     char(7) primary key,          -- 'YYYY-MM'
  khoa_luc  timestamptz not null default now(),
  khoa_boi  uuid references staff(id)
);

create table journal_entries (
  id          uuid primary key default gen_random_uuid(),
  ngay        date not null,
  so_ct       text not null,
  dien_giai   text,
  nguon       text not null,      -- sua_chua, ban_quay, nhap_mua, thu_chi, ...
  ref_id      uuid,
  created_by  uuid references staff(id),
  created_at  timestamptz not null default now()
);
create index on journal_entries (ngay);
create index on journal_entries (ref_id);

-- Mỗi dòng là một cặp Nợ / Có nên sổ luôn cân.
create table journal_lines (
  id         bigserial primary key,
  entry_id   uuid not null references journal_entries(id) on delete cascade,
  tk_no      text not null references accounts(so_tk),
  tk_co      text not null references accounts(so_tk),
  so_tien    bigint not null check (so_tien > 0),
  dien_giai  text,
  check (tk_no <> tk_co)
);
create index on journal_lines (entry_id);
create index on journal_lines (tk_no);
create index on journal_lines (tk_co);

create table stock_moves (
  id          bigserial primary key,
  ngay        date not null,
  part_id     uuid not null references parts(id),
  sl          numeric(12,3) not null check (sl <> 0),   -- dương: nhập, âm: xuất
  gia_tri     bigint not null,                          -- cùng dấu với sl
  so_ct       text not null,
  nguon       text not null,
  ref_id      uuid,
  created_at  timestamptz not null default now()
);
create index on stock_moves (part_id, ngay);

-- Cập nhật tồn kho khi có thẻ kho
create or replace function app.trg_stock_move() returns trigger language plpgsql as $$
declare p parts;
begin
  update parts set ton = ton + new.sl, gia_tri_ton = gia_tri_ton + new.gia_tri where id = new.part_id returning * into p;
  if p.ton < 0 and not (select cho_am_kho from shop_settings) then
    raise exception 'Không đủ hàng trong kho: % (còn %)', p.ten, p.ton - new.sl using errcode = 'P0001';
  end if;
  if p.ton = 0 and p.gia_tri_ton <> 0 then   -- xuất hết thì dọn phần lẻ do làm tròn
    update parts set gia_tri_ton = 0 where id = p.id;
  end if;
  return new;
end $$;
create trigger stock_move_apply after insert on stock_moves for each row execute function app.trg_stock_move();

-- Không cho ghi, sửa, xóa vào tháng đã khóa sổ
create or replace function app.trg_check_lock() returns trigger language plpgsql as $$
declare d date;
begin
  d := case when tg_op = 'DELETE' then old.ngay else new.ngay end;
  if exists (select 1 from period_locks where thang = to_char(d, 'YYYY-MM')) then
    raise exception 'Tháng % đã khóa sổ, không ghi thêm được', to_char(d, 'MM/YYYY') using errcode = 'P0001';
  end if;
  if tg_op = 'UPDATE' and exists (select 1 from period_locks where thang = to_char(old.ngay, 'YYYY-MM')) then
    raise exception 'Tháng % đã khóa sổ', to_char(old.ngay, 'MM/YYYY') using errcode = 'P0001';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger journal_lock before insert or update or delete on journal_entries for each row execute function app.trg_check_lock();
create trigger stock_lock   before insert or update or delete on stock_moves     for each row execute function app.trg_check_lock();

-- Bảng cân đối tài khoản trong khoảng ngày
create or replace function public.trial_balance(tu date, den date)
returns table (so_tk text, ten text, du_dau_ky bigint, ps_no bigint, ps_co bigint, du_cuoi_ky bigint)
language sql stable as $$
  with l as (
    select e.ngay, jl.tk_no, jl.tk_co, jl.so_tien from journal_lines jl join journal_entries e on e.id = jl.entry_id
  ), m as (
    select a.so_tk, a.ten,
      coalesce(sum(case when l.ngay < tu and l.tk_no = a.so_tk then l.so_tien end),0)
        - coalesce(sum(case when l.ngay < tu and l.tk_co = a.so_tk then l.so_tien end),0) as dk,
      coalesce(sum(case when l.ngay between tu and den and l.tk_no = a.so_tk then l.so_tien end),0) as no,
      coalesce(sum(case when l.ngay between tu and den and l.tk_co = a.so_tk then l.so_tien end),0) as co
    from accounts a left join l on a.so_tk in (l.tk_no, l.tk_co)
    group by a.so_tk, a.ten
  )
  select so_tk, ten, dk::bigint, no::bigint, co::bigint, (dk + no - co)::bigint from m
  where dk <> 0 or no <> 0 or co <> 0 order by so_tk
$$;  -- số dư dương là dư Nợ, âm là dư Có

-- Đối chiếu: số dư TK 156 phải bằng giá trị tồn kho
create or replace view stock_check as
  select (select coalesce(sum(case when tk_no='156' then so_tien else 0 end) - sum(case when tk_co='156' then so_tien else 0 end),0)
            from journal_lines where '156' in (tk_no, tk_co))::bigint as so_du_156,
         (select coalesce(sum(gia_tri_ton),0) from parts)::bigint as gia_tri_ton_kho;
