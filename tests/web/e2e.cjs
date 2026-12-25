const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const errs = [];
  const ctx = await b.newContext({ viewport: { width: 1300, height: 900 } }); const pg = await ctx.newPage();
  pg.on('pageerror', (e) => errs.push('pageerror ' + e.message)); pg.on('console', (m) => m.type() === 'error' && errs.push('console ' + m.text()));
  const toast = async () => (await pg.locator('#thongbao').innerText()).trim();
  const step = async (name, fn) => { try { await fn(); console.log('OK  ', name); } catch (e) { console.log('FAIL', name, e.message.split('\n')[0]); await pg.screenshot({ path: 'fail-' + name.replace(/\W+/g, '_') + '.png' }); } };
  const login = async (email, mk) => {
    await pg.goto('http://localhost:8787/app/?api=local'); await pg.evaluate(() => { localStorage.clear(); sessionStorage.clear(); });
    await pg.goto('http://localhost:8787/app/?api=local');
    await pg.fill('input[name=email]', email); await pg.fill('input[name=mk]', mk || (email === 'han' ? 'matkhau-admin' : 'matkhau123')); await pg.click('button:has-text("Đăng nhập")');
    await pg.waitForSelector('nav.ben', { timeout: 5000 });
  };
  const moCd = async (muc) => { await pg.click('nav >> text=Tài khoản, cài đặt'); await pg.waitForSelector('.muc-cd'); await pg.click(`.muc-cd:has-text("${muc}")`); };
  const pick = async (scope, text, choose) => { const i = pg.locator(scope + ' .goiy input').last(); await i.fill(text); await pg.waitForTimeout(150); await pg.locator(scope + ' .goiy li', { hasText: choose }).first().click(); };

  await step('tạo Admin đầu tiên trên trang', async () => {
    await pg.goto('http://localhost:8787/app/?api=local'); await pg.waitForSelector('#fKT');
    await pg.fill('#fKT [name=ten]', 'Hân'); await pg.fill('#fKT [name=tdn]', 'Han'); await pg.fill('#fKT [name=sdt]', '0912 345 678');
    await pg.fill('#fKT [name=mk]', 'matkhau-admin'); await pg.click('#fKT button'); await pg.waitForSelector('nav.ben >> text=Admin');
  });
  await step('admin tạo tài khoản thu ngân, thợ', async () => {
    await moCd('Nhân viên, tài khoản'); await pg.waitForSelector('#nvThem');
    for (const [ten, tdn, sdt, vt] of [['Chị Lan', 'lan', '0909111000', 'thungan'], ['Thợ Minh', 'minh', '', 'tho']]) {
      await pg.fill('#nvTen', ten); await pg.fill('#nvTdn', tdn); await pg.fill('#nvSdt', sdt); await pg.fill('#nvMk', 'matkhau123');
      await pg.selectOption('#nvVt', vt); await pg.click('#nvThem'); await pg.waitForSelector(`td:has-text("${ten}")`);
    }
  });
  await step('đăng xuất, sai mật khẩu', async () => {
    await pg.click('#dx'); await pg.waitForSelector('#fDN');
    await pg.fill('input[name=email]', 'han'); await pg.fill('input[name=mk]', 'sai'); await pg.click('button:has-text("Đăng nhập")');
    await pg.waitForSelector('#dnLoi:has-text("Sai tên đăng nhập")');
  });
  await step('admin đăng nhập bằng số điện thoại', async () => {
    await pg.fill('input[name=email]', '0912345678'); await pg.fill('input[name=mk]', 'matkhau-admin'); await pg.click('button:has-text("Đăng nhập")');
    await pg.waitForSelector('nav.ben');
  });
  await step('thông tin tiệm', async () => {
    await moCd('Thông tin tiệm'); await pg.waitForSelector('#ttT');
    await pg.fill('#ttM', '0312345678'); await pg.fill('#ttD', '12 Lê Lợi, Q.1'); await pg.click('#luuTT');
    await pg.waitForSelector('#thongbao >> text=Đã lưu thông tin tiệm');
  });
  await step('số dư đầu kỳ: dán từ Excel, lưu', async () => {
    await moCd('Số dư đầu kỳ'); await pg.waitForSelector('#dkLuu');
    if (await pg.locator('input[data-k="ma"]').count() !== 3) throw new Error('chưa hiện 3 dòng tồn có sẵn');
    if ((await pg.inputValue('#dkTm')) !== '5.000.000') throw new Error('tiền mặt đầu kỳ ' + await pg.inputValue('#dkTm'));
    await pg.click('#dkDan'); await pg.fill('#dkTxt', 'Mã\tTên\tĐVT\tNhóm\tGiá bán\tSL\tGiá vốn\nLOC-GIO\tLọc gió\tcái\tLọc\t90.000\t5\t60.000\nNHOT-1L\tNhớt Castrol 1 lít\tchai\tDầu nhớt\t120000\t20\t80000');
    await pg.click('#dkNhan');
    if (await pg.locator('input[data-k="ma"]').count() !== 4) throw new Error('dán xong phải có 4 dòng');
    await pg.fill('#dkNh', '2000000');
    const tong = await pg.locator('#dkTong').innerText(); if (tong !== '3.050.000') throw new Error('tổng kho ' + tong);
    pg.once('dialog', (d) => d.accept()); await pg.click('#dkLuu');
    await pg.waitForSelector('#thongbao >> text=thêm 1 hàng mới');
    await pg.click('nav >> text=Hàng hóa, dịch vụ'); await pg.waitForSelector('td:has-text("Lọc gió")');
  });
  await step('tiếp nhận xe', async () => {
    await pg.click('nav >> text=Xưởng sửa chữa'); await pg.click('#tiepNhan');
    await pg.fill('#sdt', '0909 111 222'); await pg.press('#sdt', 'Tab'); await pg.waitForSelector('#khTT >> text=Khách mới');
    await pg.fill('#kh', 'Anh Hùng'); await pg.fill('#bs', '59x1-123.45'); await pg.fill('#mt', 'Phanh kêu, muốn thay nhớt');
    await pg.selectOption('#xang', '1/2');
    await pick('.hop', 'nhot', 'Thay nhớt');
    const nh = await pg.locator('.hop tr:has(input[value="Thay nhớt"]) [data-nhan]').innerText(); if (!nh.includes('1 phụ tùng')) throw new Error('nhãn nhóm ' + nh);
    if (await pg.locator('.hop input[value="Nhớt Castrol 1 lít"]').count()) throw new Error('phụ tùng chưa thu gọn');
    await pg.locator('.hop tr:has(input[value="Thay nhớt"]) [data-mo]').click(); await pg.waitForSelector('.hop tr.dong-con input[value="Nhớt Castrol 1 lít"]');
    await pick('.hop', 'phanh', 'Má phanh trước');
    // dòng ghi tự do, không có trong danh mục
    await pg.locator('.hop input[data-ten]').last().fill('Kiểm tra điện'); await pg.locator('.hop input[data-gia]').last().fill('40000');
    const t = await pg.locator('#tg').innerText(); if (t !== '350.000') throw new Error('tổng ' + t);
    if ((await pg.locator('.hop [data-nhan]').last().innerText()) !== 'Tiền công, việc khác') throw new Error('nhãn dòng tự do'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/1-tiep-nhan.png' });
    await pg.click('#luu'); await pg.waitForSelector('.hop >> text=Khách đồng ý giá thì giao thợ'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/2-bao-gia-vua-luu.png' });
    if (await pg.locator('.hop >> text=Nên làm').count()) throw new Error('còn cột Nên làm');
  });
  await step('khách xem báo giá, bớt má phanh, in báo giá', async () => {
    await pg.locator('.hop tr:has(input[value="Má phanh trước"]) [data-xoa]').click();
    await pg.locator('.hop tr:has(input[value="Kiểm tra điện"]) input[data-gia]').fill('30000');
    const bt = await pg.locator('#bgTong').innerText(); if (bt !== '180.000') throw new Error('tổng báo giá ' + bt); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/3-khach-bot-viec.png' });
    await pg.click('#bgIn'); await pg.waitForSelector('#inBG'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/4-in-bao-gia.png' });
    const s = await pg.locator('#inBG').innerText();
    if (!s.includes('BÁO GIÁ SỬA CHỮA') || !s.includes('180.000') || s.includes('Má phanh') || !s.includes('59X1-123.45')) throw new Error(s.slice(0, 300));
    await pg.screenshot({ path: 'baogia.png' }); await pg.locator('.mo-nen').last().locator('[data-dong]').click();
  });
  await step('khách đồng ý, giao thợ, hẹn giờ lấy, bắt đầu sửa', async () => {
    await pg.selectOption('.hop #tho', { label: 'Thợ Minh' }); await pg.fill('.hop #hen', '2026-12-31T17:30'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/5-dong-y-hen-gio.png' });
    await pg.click('#dyl'); await pg.waitForSelector('.hop >> text=Kiểm tra chất lượng');
    await pg.waitForSelector('.hop >> text=Hẹn lấy xe');
    const tg = await pg.locator('.hop .tong').innerText(); if (!tg.includes('180.000')) throw new Error(tg);
  });
  await step('phát sinh vá săm và má phanh, rồi bỏ má phanh', async () => {
    await pick('.hop', 'va', 'Vá săm'); await pg.waitForSelector('.hop td:has-text("Vá săm")');
    let tg = await pg.locator('.hop .tong').innerText(); if (!tg.includes('210.000')) throw new Error(tg);
    await pg.locator('.hop [data-nhom]').nth(1).click();   // mở nhóm "Kiểm tra điện"
    const o = pg.locator('.hop [data-ptcho] input'); await o.nth(1).fill('phanh'); await pg.waitForTimeout(150);
    await pg.locator('.hop [data-ptcho] li', { hasText: 'Má phanh trước' }).first().click();
    await pg.waitForSelector('.hop tr.dong-con:not([hidden]) td:has-text("Má phanh trước")');
    pg.once('dialog', (d) => d.accept('Khách đổi ý'));
    await pg.locator('.hop tr:has(td:has-text("Má phanh trước")) [data-bo]').click(); await pg.waitForSelector('.hop >> text=Đã bỏ'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/6-dang-sua-phat-sinh-bo-dong.png' });
    tg = await pg.locator('.hop .tong').innerText(); if (!tg.includes('210.000')) throw new Error(tg);
  });
  await step('QC đạt, thu tiền, hóa đơn bán hàng', async () => {
    await pg.click('#dat'); await pg.waitForSelector('#giao');
    await pg.fill('#kt', '250000'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/7-thanh-toan.png' }); if ((await pg.inputValue('#thoi')) !== '40.000') throw new Error('thối ' + await pg.inputValue('#thoi'));
    await pg.click('#giao'); await pg.waitForSelector('#inHD'); await pg.evaluate(() => { document.querySelectorAll('#thongbao > *').forEach((x) => x.remove()); document.querySelectorAll('.goiy ul, .goiy-kh ul').forEach((u) => { u.hidden = true; }); }); await pg.screenshot({ path: 'demo/8-hoa-don.png' });
    const s = await pg.locator('#inHD').innerText();
    if (!s.includes('HÓA ĐƠN BÁN HÀNG') || !s.includes('210.000') || !s.includes('Kiểm tra điện') || s.includes('Má phanh') || s.includes('Thuế GTGT') || !s.includes('Hai trăm mười nghìn đồng')) throw new Error(s.slice(0, 300));
    await pg.screenshot({ path: 'hoadon.png' }); await pg.click('.hop [data-dong]');
  });
  await step('sửa nhanh', async () => {
    await pg.click('#suaNhanh'); await pg.fill('#sdt', '0909111222'); await pg.press('#sdt', 'Tab'); await pg.waitForSelector('#khTT >> text=Khách cũ');
    await pg.waitForFunction(() => document.querySelector('.mo-nen:last-of-type #kh')?.value === 'Anh Hùng', null, { timeout: 5000 })
      .catch(async () => { throw new Error('không điền tên khách cũ: ' + (await pg.locator('#kh').count()) + ' ô'); });
    await pick('.hop', 'va', 'Vá săm'); await pg.fill('#kt', '50000'); await pg.screenshot({ path: 'suanhanh.png' }); await pg.click('#luu');
    await pg.waitForSelector('#inHD >> text=30.000'); await pg.click('.hop [data-dong]');
  });
  await step('danh sách xổ xuống, thêm mới phụ tùng và khách ngay trên phiếu', async () => {
    await pg.click('#suaNhanh'); await pg.click('.hop .co-xo:has(#sdt) .nut-xo'); await pg.waitForSelector('.goiy-kh li:has-text("Anh Hùng")');
    await pg.fill('#sdt', '0977 888 999'); await pg.click('.goiy-kh li.them-moi');
    const hk = pg.locator('.mo-nen').last(); await hk.locator('#fTen').fill('Chị Mai'); await hk.locator('#fLuu').click();
    await pg.waitForSelector('#khTT >> text=Chị Mai'); if ((await pg.inputValue('#sdt')) !== '0977888999') throw new Error('sđt khách mới');
    await pg.locator('.hop input[data-ten]').last().click(); await pg.waitForSelector('.hop .goiy li:has-text("Vá săm")');
    await pg.locator('.hop input[data-ten]').last().fill('Bugi NGK'); await pg.click('.hop .goiy li.them-moi:has-text("phụ tùng")');
    const hh = pg.locator('.mo-nen').last(); if ((await hh.locator('#ten').inputValue()) !== 'Bugi NGK') throw new Error('chưa điền tên');
    await hh.locator('#gb').fill('45000'); await hh.locator('#luu').click(); await pg.waitForSelector('.hop [data-nhan]:has-text("Phụ tùng")');
    const t = await pg.locator('#tg').innerText(); if (t !== '45.000') throw new Error('tổng ' + t);
    await pg.click('.hop [data-dong]');
  });
  await step('danh mục đối tượng: khách tự lưu, thêm khách gara', async () => {
    await pg.click('nav >> text=Danh mục đối tượng'); await pg.waitForSelector('#loc');
    await pg.fill('#loc', '0909 111'); await pg.waitForSelector('#bang td:has-text("Anh Hùng")');
    if (!(await pg.locator('#bang tr', { hasText: 'Anh Hùng' }).innerText()).includes('59X1-123.45')) throw new Error('chưa gắn xe');
    await pg.click('#them'); await pg.fill('#fTen', 'Gara Minh Phát'); await pg.fill('#fSdt', '0911 222 333'); await pg.selectOption('#fLoai', 'gara');
    await pg.click('#fLuu'); await pg.waitForSelector('#thongbao >> text=Đã lưu khách hàng');
    await pg.click('#them'); await pg.fill('#fTen', 'Trùng số'); await pg.fill('#fSdt', '0911222333'); await pg.click('#fLuu');
    await pg.waitForSelector('#fLoi >> text=Gara Minh Phát'); await pg.click('.hop [data-dong]');
    await pg.click('.tab >> text=Nhà cung cấp'); await pg.waitForSelector('#them');
  });
  await step('bán quầy giá sỉ', async () => {
    await pg.click('nav >> text=Bán tại quầy'); await pg.fill('#kh', 'Gara Minh'); await pg.click('.goiy-kh li >> text=Gara Minh Phát');
    if ((await pg.inputValue('#lg')) !== 'si' || (await pg.inputValue('#sdt')) !== '0911222333') throw new Error('chưa tự điền khách gara');
    await pick('.chinh', 'castrol', 'Nhớt Castrol'); await pick('.chinh', 'castrol', 'Nhớt Castrol');
    const t = await pg.locator('#tg').innerText(); if (t !== '220.000') throw new Error(t);
    await pg.click('#ban'); await pg.waitForSelector('#inHD >> text=220.000'); await pg.click('.hop [data-dong]');
  });
  await step('nhập hàng NCC mới', async () => {
    await pg.click('nav >> text=Nhập hàng'); await pg.fill('#ncc', 'Đại lý Phát Đạt'); await pg.press('#ncc', 'Tab');
    await pg.waitForSelector('#nccTT >> text=Nhà cung cấp mới');
    await pg.fill('#nccSdt', '028 3838 1234'); await pg.fill('#nccMst', '0301234567'); await pg.fill('#nccDc', '45 Trần Hưng Đạo');
    await pick('.chinh', 'phanh', 'Má phanh');
    await pg.fill('[data-sl="0"]', '5'); await pg.locator('[data-sl="0"]').dispatchEvent('change');
    await pg.fill('[data-gia="0"]', '95000'); await pg.locator('[data-gia="0"]').dispatchEvent('change');
    await pg.click('#cpThem'); await pg.fill('[data-ct="0"]', 'Xe chở hàng'); await pg.fill('[data-cs="0"]', '22000');
    await pg.selectOption('[data-cv="0"]', '10');
    await pg.waitForSelector('[data-cvt="0"] >> text=2.000');
    await pg.click('#cpThem'); pg.once('dialog', (d) => d.accept('Phí kiểm định')); await pg.selectOption('[data-cl="1"]', '__moi');
    await pg.waitForSelector('#thongbao >> text=Đã thêm loại chi phí');
    await pg.fill('[data-cs="1"]', '10000'); await pg.selectOption('[data-cg="1"]', '0'); await pg.selectOption('[data-cv="1"]', '8');
    await pg.waitForSelector('[data-ctt="1"] >> text=10.800'); await pg.waitForSelector('#tCp >> text=32.800');
    await pg.waitForSelector('#tg >> text=507.800');
    await pg.click('#luu'); await pg.waitForSelector('#thongbao >> text=Đã nhập kho');
    await pg.waitForSelector('text=Đại lý Phát Đạt');
  });
  await step('nhập hàng lần sau: NCC cũ tự điền thông tin', async () => {
    await pg.fill('#ncc', 'phát đạt'); await pg.click('.goiy-kh li >> text=Đại lý Phát Đạt');
    if ((await pg.inputValue('#nccMst')) !== '0301234567' || (await pg.inputValue('#nccDc')) !== '45 Trần Hưng Đạo' || (await pg.inputValue('#nccSdt')) !== '02838381234')
      throw new Error('chưa tự điền NCC');
    await pg.click('nav >> text=Danh mục đối tượng'); await pg.click('.tab >> text=Nhà cung cấp');
    await pg.waitForSelector('#bang td:has-text("0301234567")');
  });
  await step('thêm phụ tùng và dịch vụ kèm vật tư', async () => {
    await pg.click('nav >> text=Hàng hóa, dịch vụ'); await pg.click('#them');
    await pg.fill('.hop #ma', 'BUGI-NGK'); await pg.fill('.hop #ten', 'Bugi NGK'); await pg.fill('.hop #gb', '45000'); await pg.click('.hop #luu');
    await pg.waitForSelector('td:has-text("Bugi NGK")');
    await pg.click('.tab >> text=Dịch vụ sửa chữa'); await pg.click('#them');
    await pg.fill('.hop #ma', 'C-BUGI'); await pg.fill('.hop #ten', 'Thay bugi'); await pg.fill('.hop #gia', '15000');
    await pick('.hop', 'bugi', 'Bugi NGK'); await pg.click('.hop #luu'); await pg.waitForSelector('td:has-text("Bugi NGK × 1")');
  });
  await step('sổ hộ kinh doanh', async () => {
    await pg.click('nav >> text=Sổ hộ kinh doanh'); await pg.waitForSelector('#so h3');
    const s = await pg.locator('#so').innerText(); if (!s.includes('Dịch vụ sửa chữa') || !s.includes('Tổng cộng')) throw new Error(s.slice(0, 200));
    await pg.screenshot({ path: 's2a.png', fullPage: true });
    for (const t of ['S2c', 'S2d', 'S2e · Tiền mặt', 'S2e · Tiền gửi']) { await pg.click(`.tab >> text=${t}`); await pg.waitForSelector('#so table'); }
    const s2e = await pg.locator('#so').innerText(); if (!s2e.includes('Số tồn đầu kỳ')) throw new Error('S2e');
  });
  await step('hóa đơn tháng', async () => {
    await pg.click('nav >> text=Hóa đơn'); await pg.waitForSelector('text=Số hóa đơn:');
    const s = await pg.locator('.the').innerText(); if (!s.includes('Số hóa đơn: 3')) throw new Error(s.slice(0, 100));
  });
  await step('số dư đầu kỳ khóa sau khi bán hàng', async () => {
    await moCd('Số dư đầu kỳ'); await pg.waitForSelector('text=số đầu kỳ đã khóa');
    if (await pg.locator('#dkLuu').count()) throw new Error('vẫn còn nút lưu');
    await pg.waitForSelector('text=2.000.000');
  });
  await step('admin gán vai trò', async () => {
    await moCd('Nhân viên, tài khoản'); await pg.waitForSelector('[data-nv]');
  });
  await step('admin đặt lại mật khẩu, khóa tài khoản', async () => {
    await login('han'); await moCd('Nhân viên, tài khoản'); await pg.waitForSelector('[data-khoa]');
    pg.once('dialog', (d) => d.accept('matkhau-moi'));
    await pg.locator('tr', { hasText: 'Chị Lan' }).locator('[data-mk]').click(); await pg.waitForSelector('#thongbao >> text=Đã đặt lại mật khẩu');
    pg.once('dialog', (d) => d.accept());
    await pg.locator('tr', { hasText: 'Thợ Minh' }).locator('[data-khoa]').click(); await pg.waitForSelector('#thongbao >> text=Đã khóa tài khoản');
    await login('minh').then(() => { throw new Error('thợ bị khóa vẫn vào được'); }, () => {});
    await pg.waitForSelector('#dnLoi:not(:empty)');
    await login('han'); await moCd('Nhân viên, tài khoản');
    pg.once('dialog', (d) => d.accept());
    await pg.locator('tr', { hasText: 'Thợ Minh' }).locator('[data-khoa]').click(); await pg.waitForSelector('#thongbao >> text=Đã mở khóa');
  });
  await step('thu ngân: menu', async () => {
    await login('0909111000', 'matkhau-moi');
    const m = await pg.locator('nav.ben').innerText();
    if (m.includes('Sổ hộ kinh doanh') || m.includes('Nhập hàng') || !m.includes('Bán tại quầy')) throw new Error(m);
  });
  await step('thợ: chỉ thấy xe của mình', async () => {
    await login('minh');
    const n = await pg.locator('.phieu').count(); const m = await pg.locator('nav.ben').innerText();
    if (m.includes('Bán tại quầy') || m.includes('Hóa đơn')) throw new Error(m);
    await pg.click('.tab >> text=Đã giao'); await pg.waitForTimeout(300);
    const k = await pg.locator('.phieu').count(); if (k !== 1) throw new Error('thợ thấy ' + k + ' phiếu đã giao');
  });
  await step('mobile', async () => { await pg.setViewportSize({ width: 390, height: 800 }); await pg.screenshot({ path: 'mobile.png' }); });
  console.log('LỖI TRANG:', errs.length ? errs.join('\n') : 'không');
  await b.close();
})();
