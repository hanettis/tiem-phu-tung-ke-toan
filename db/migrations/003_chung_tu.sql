-- 003 · Chứng từ: phiếu sửa chữa, bán quầy, hóa đơn, nhập mua, thu chi.

-- Bộ đếm số chứng từ theo ngày (SC261222-01) và số hóa đơn theo ký hiệu. Cấp số bằng một câu lệnh nên hai máy bấm cùng lúc không trùng số.
create table doc_counters (tien_to text, ngay date, so_cuoi integer not null default 0, primary key (tien_to, ngay));
create table invoice_series (ky_hieu text primary key, so_cuoi integer not null default 0);

create table repair_orders (
  id            uuid primary key default gen_random_uuid(),
  so            text not null unique,
  ngay_nhan     timestamptz not null default now(),
  vehicle_id    uuid references vehicles(id),
  customer_id   uuid references customers(id),
  bien_so       text,
  khach         text,
  sdt           text,
  km            integer,
  mo_ta         text,                      -- lời khách tả lỗi
  trang_thai    text not null default 'bao_gia'
                check (trang_thai in ('bao_gia','da_duyet','dang_sua','hoan_thanh','da_giao','huy')),
  nhanh         boolean not null default false,   -- sửa nhanh, khách đứng chờ
  bao_hanh_cua  uuid references repair_orders(id),
  tho_id        uuid references staff(id),
  nguoi_nhan    uuid references staff(id),
  giam_gia      bigint not null default 0 check (giam_gia >= 0),
  ly_do_giam    text,
  vat           numeric(5,2),               -- null = theo cài đặt tiệm
  bao_hanh_thang integer not null default 3,
  hen_xong      timestamptz,
  kiem_tra      jsonb,                      -- km, mức xăng, vết trầy, đồ để lại, lỗi thợ phát hiện
  qc            jsonb,                      -- kết quả kiểm tra chất lượng
  hinh_thuc_tt  text check (hinh_thuc_tt in ('tien_mat','chuyen_khoan','ghi_no')),
  da_thu        bigint not null default 0,
  xuat_kho_luc  timestamptz,
  giao_luc      timestamptz,
  created_by    uuid references staff(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index on repair_orders (trang_thai);
create index on repair_orders (bien_so);
create index on repair_orders (tho_id);

create table repair_order_lines (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid not null references repair_orders(id) on delete cascade,
  stt         integer not null default 0,
  loai        text not null check (loai in ('pt','cong')),
  part_id     uuid references parts(id),
  service_id  uuid references services(id),
  ten         text not null,
  sl          numeric(12,3) not null default 1 check (sl > 0),
  gia         bigint not null default 0 check (gia >= 0),
  bat_buoc    boolean not null default true,   -- false = việc nên làm
  phat_sinh   boolean not null default false,  -- thêm trong lúc sửa, cần khách đồng ý lần nữa
  dong_y      boolean,                         -- null = chưa hỏi khách
  lan_xac_nhan integer,
  ly_do_ps    text,
  da_xuat     boolean not null default false,  -- đã xuất kho dòng phụ tùng này
  gia_von     bigint not null default 0,       -- giá trị xuất kho thực tế của dòng
  check (loai = 'cong' or part_id is not null)
);
create index on repair_order_lines (order_id);

create table repair_order_events (   -- nhật ký hồ sơ
  id        bigserial primary key,
  order_id  uuid not null references repair_orders(id) on delete cascade,
  luc       timestamptz not null default now(),
  loai      text not null,
  noi_dung  text,
  chi_tiet  jsonb,
  staff_id  uuid references staff(id)
);
create index on repair_order_events (order_id);

create table sales (
  id           uuid primary key default gen_random_uuid(),
  so           text not null unique,
  ngay         timestamptz not null default now(),
  customer_id  uuid references customers(id),
  khach        text,
  loai_gia     text not null default 'le' check (loai_gia in ('le','si')),
  giam_gia     bigint not null default 0 check (giam_gia >= 0),
  ly_do_giam   text,
  vat          numeric(5,2) not null,
  hinh_thuc_tt text not null check (hinh_thuc_tt in ('tien_mat','chuyen_khoan','ghi_no')),
  da_thu       bigint not null default 0,
  trang_thai   text not null default 'da_ban' check (trang_thai in ('da_ban','tra_hang')),
  ngay_tra     timestamptz,
  created_by   uuid references staff(id)
);
create table sale_lines (
  id       uuid primary key default gen_random_uuid(),
  sale_id  uuid not null references sales(id) on delete cascade,
  part_id  uuid not null references parts(id),
  ten      text not null,
  sl       numeric(12,3) not null check (sl > 0),
  gia      bigint not null check (gia >= 0),
  gia_von  bigint not null default 0
);
create index on sale_lines (sale_id);

-- Hóa đơn bán ra: một phiếu sửa hoặc một lần bán quầy ra đúng một hóa đơn.
create table invoices (
  id              uuid primary key default gen_random_uuid(),
  ky_hieu         text not null,
  so              integer not null,
  ngay            date not null default current_date,
  repair_order_id uuid unique references repair_orders(id),
  sale_id         uuid unique references sales(id),
  nguoi_mua       text not null default 'Khách lẻ',
  mst_mua         text,
  dia_chi_mua     text,
  thue_suat       numeric(5,2) not null,
  tien_hang       bigint not null,   -- trước giảm giá
  giam_gia        bigint not null default 0,
  tien_thue       bigint not null,
  tong_tien       bigint not null,
  hinh_thuc_tt    text,
  trang_thai      text not null default 'da_lap' check (trang_thai in ('da_lap','can_dieu_chinh','huy')),
  ma_cqt          text,               -- mã của cơ quan thuế khi nối hóa đơn điện tử
  created_by      uuid references staff(id),
  created_at      timestamptz not null default now(),
  unique (ky_hieu, so),
  check ((repair_order_id is null) <> (sale_id is null))
);
create table invoice_lines (
  invoice_id uuid not null references invoices(id) on delete cascade,
  stt        integer not null,
  ten        text not null,
  dvt        text,
  sl         numeric(12,3) not null,
  don_gia    bigint not null,
  thanh_tien bigint not null,
  primary key (invoice_id, stt)
);

create table purchases (
  id           uuid primary key default gen_random_uuid(),
  so           text not null unique,
  ngay         date not null default current_date,
  supplier_id  uuid references suppliers(id),
  so_hd_ncc    text,
  chi_phi      bigint not null default 0 check (chi_phi >= 0),   -- vận chuyển, bốc xếp: cộng vào giá vốn
  vat          numeric(5,2) not null default 0,
  hinh_thuc_tt text not null check (hinh_thuc_tt in ('tien_mat','chuyen_khoan','ghi_no')),
  da_tra       bigint not null default 0,
  trang_thai   text not null default 'da_nhap' check (trang_thai in ('da_nhap','huy')),
  created_by   uuid references staff(id)
);
create table purchase_lines (
  id          uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references purchases(id) on delete cascade,
  part_id     uuid not null references parts(id),
  ten         text not null,
  sl          numeric(12,3) not null check (sl > 0),
  gia         bigint not null check (gia >= 0)
);
create table supplier_payments (
  id          uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references purchases(id),
  ngay        date not null default current_date,
  so_tien     bigint not null check (so_tien > 0),
  hinh_thuc   text not null check (hinh_thuc in ('tien_mat','chuyen_khoan')),
  created_by  uuid references staff(id)
);

create table cash_vouchers (   -- phiếu thu, phiếu chi khác (điện, nước, thuê nhà, bán phế liệu…)
  id          uuid primary key default gen_random_uuid(),
  so          text not null unique,
  loai        text not null check (loai in ('thu','chi')),
  ngay        date not null default current_date,
  noi_dung    text not null,
  doi_tuong   text,
  tk_doi_ung  text not null references accounts(so_tk),
  so_tien     bigint not null check (so_tien > 0),
  hinh_thuc   text not null check (hinh_thuc in ('tien_mat','chuyen_khoan')),
  created_by  uuid references staff(id)
);
