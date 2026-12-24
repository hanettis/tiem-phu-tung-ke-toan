-- 017 · Bảng chi phí khi nhập hàng: tên chi phí, loại chi phí, số tiền, đã gồm VAT hay chưa, % VAT, thành tiền.
-- Hộ kinh doanh không được khấu trừ thuế GTGT đầu vào nên toàn bộ thành tiền (gồm VAT) cộng vào giá vốn hàng nhập.

create table cost_types (
  id    uuid primary key default gen_random_uuid(),
  ten   text not null,
  ngung boolean not null default false
);
create unique index on cost_types (lower(ten));
insert into cost_types (ten) values ('Vận chuyển'), ('Bốc xếp'), ('Phí giao hàng'), ('Phí cầu đường, bến bãi'), ('Chi phí khác');

create table purchase_costs (
  id           uuid primary key default gen_random_uuid(),
  purchase_id  uuid not null references purchases(id) on delete cascade,
  stt          integer not null default 0,
  cost_type_id uuid references cost_types(id),
  ten          text not null,
  so_tien      bigint not null check (so_tien >= 0),   -- số tiền ghi trên chứng từ
  gom_vat      boolean not null default true,          -- số tiền đã gồm VAT chưa
  vat_pct      numeric(5,2) not null default 0 check (vat_pct >= 0 and vat_pct <= 100),
  tien_vat     bigint not null default 0,
  thanh_tien   bigint not null                         -- số phải trả, đã gồm VAT
);
create index on purchase_costs (purchase_id);

alter table cost_types enable row level security;
alter table purchase_costs enable row level security;
create policy doc_chung on cost_types for select using (app.me() is not null);
create policy them on cost_types for insert with check (app.has_perm('nhapkho') or app.has_perm('thuchi') or app.has_perm('gia'));
create policy sua on cost_types for update using (app.has_perm('nhapkho') or app.has_perm('thuchi') or app.has_perm('gia'));
create policy doc on purchase_costs for select using (exists (select 1 from purchases p where p.id = purchase_id));
grant select, insert, update on cost_types to app_user;
grant select on purchase_costs to app_user;

-- Tính một dòng chi phí: trả về tiền VAT và thành tiền
create or replace function app.tinh_chi_phi(so_tien bigint, gom_vat boolean, vat_pct numeric, out tien_vat bigint, out thanh_tien bigint)
language sql immutable set search_path = public, app, pg_temp as $$
  select case when gom_vat then (so_tien - round(so_tien / (1 + vat_pct / 100)))::bigint else round(so_tien * vat_pct / 100)::bigint end,
         case when gom_vat then so_tien else (so_tien + round(so_tien * vat_pct / 100))::bigint end
$$;

-- Nhập hàng: p.costs = [{"cost_type_id":"...","ten":"Xe ôm chở hàng","so_tien":55000,"gom_vat":true,"vat_pct":10}]
-- Có p.costs thì chi phí = tổng thành tiền các dòng; không có thì dùng p.chi_phi như trước.
create or replace function public.receive_purchase(p jsonb) returns uuid
language plpgsql security definer set search_path = public, app, pg_temp as $$
declare pid uuid; so_ text; x record; hang bigint; cp bigint; rest bigint; share bigint; v bigint;
        rate numeric := coalesce((p->>'vat')::numeric, 0); vat bigint; tong bigint; ht text := coalesce(p->>'hinh_thuc', 'ghi_no');
        tra bigint; payers jsonb := '[]'; targets jsonb; n integer; ncc text; c jsonb; k integer := 0; t record;
begin
  perform app.require_perm('nhapkho');
  if jsonb_array_length(coalesce(p->'lines', '[]')) = 0 then raise exception 'Phiếu nhập chưa có hàng'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(p->'costs', '[]')) e
             where coalesce((e->>'so_tien')::bigint, 0) < 0 or coalesce((e->>'vat_pct')::numeric, 0) not between 0 and 100) then
    raise exception 'Chi phí không được âm, thuế VAT từ 0 đến 100%%';
  end if;
  if p ? 'costs' then
    select coalesce(sum((app.tinh_chi_phi(coalesce((e->>'so_tien')::bigint, 0), coalesce((e->>'gom_vat')::boolean, true),
                                          coalesce((e->>'vat_pct')::numeric, 0))).thanh_tien), 0)::bigint
      into cp from jsonb_array_elements(p->'costs') e;
  else cp := coalesce((p->>'chi_phi')::bigint, 0);
  end if;
  perform app.fn_on();
  so_ := app.next_no('NK');
  select coalesce(sum(round((y->>'sl')::numeric * (y->>'gia')::bigint)), 0)::bigint into hang from jsonb_array_elements(p->'lines') y;
  vat := round(hang * rate / 100)::bigint; tong := hang + cp + vat;
  tra := case when ht = 'ghi_no' then 0 else least(coalesce((p->>'da_tra')::bigint, tong), tong) end;
  insert into purchases (so, supplier_id, so_hd_ncc, chi_phi, vat, hinh_thuc_tt, da_tra, created_by)
  values (so_, (p->>'supplier_id')::uuid, p->>'so_hd_ncc', cp, rate, ht, tra, app.me()) returning id into pid;
  for c in select value from jsonb_array_elements(coalesce(p->'costs', '[]')) loop
    k := k + 1;
    select * into t from app.tinh_chi_phi(coalesce((c->>'so_tien')::bigint, 0), coalesce((c->>'gom_vat')::boolean, true), coalesce((c->>'vat_pct')::numeric, 0));
    insert into purchase_costs (purchase_id, stt, cost_type_id, ten, so_tien, gom_vat, vat_pct, tien_vat, thanh_tien)
    values (pid, k, (c->>'cost_type_id')::uuid,
            coalesce(nullif(trim(c->>'ten'), ''), (select ten from cost_types where id = (c->>'cost_type_id')::uuid), 'Chi phí'),
            coalesce((c->>'so_tien')::bigint, 0), coalesce((c->>'gom_vat')::boolean, true), coalesce((c->>'vat_pct')::numeric, 0),
            t.tien_vat, t.thanh_tien);
  end loop;
  n := jsonb_array_length(p->'lines'); rest := cp;
  for x in select value as v, ordinality as i from jsonb_array_elements(p->'lines') with ordinality order by ordinality loop
    insert into purchase_lines (purchase_id, part_id, ten, sl, gia)
    values (pid, (x.v->>'part_id')::uuid, (select ten from parts where id = (x.v->>'part_id')::uuid), (x.v->>'sl')::numeric, (x.v->>'gia')::bigint);
    v := round((x.v->>'sl')::numeric * (x.v->>'gia')::bigint)::bigint;
    share := case when x.i = n then rest when hang > 0 then round(cp::numeric * v / hang)::bigint else 0 end;   -- chia chi phí theo giá trị
    rest := rest - share;
    insert into stock_moves (ngay, part_id, sl, gia_tri, so_ct, nguon, ref_id)
    values (current_date, (x.v->>'part_id')::uuid, (x.v->>'sl')::numeric, v + share, so_, 'nhap_mua', pid);
    if x.v ? 'gia_ban' then update parts set gia_ban = (x.v->>'gia_ban')::bigint where id = (x.v->>'part_id')::uuid; end if;
  end loop;
  if tra > 0 then payers := payers || jsonb_build_array(jsonb_build_array(app.tk_tien(ht), tra)); end if;
  if tong - tra > 0 then payers := payers || jsonb_build_array(jsonb_build_array('331', tong - tra)); end if;
  select coalesce(jsonb_agg(y), '[]') into targets from jsonb_array_elements(jsonb_build_array(
      jsonb_build_array('156', hang + cp, 'Nhập kho phụ tùng'), jsonb_build_array('1331', vat, 'Thuế GTGT đầu vào'))) y where (y->>1)::numeric > 0;
  ncc := coalesce((select ten from suppliers where id = (p->>'supplier_id')::uuid), 'nhà cung cấp');
  perform app.journal(current_date, so_, 'Nhập mua hàng', 'nhap_mua', pid, app.split(payers, targets, tong, ' · ' || ncc, false));
  perform app.fn_off();
  return pid;
end $$;
revoke execute on function public.receive_purchase(jsonb) from public;
grant execute on function public.receive_purchase(jsonb) to app_user;
revoke execute on function app.tinh_chi_phi(bigint, boolean, numeric) from public;
grant execute on function app.tinh_chi_phi(bigint, boolean, numeric) to app_user;
