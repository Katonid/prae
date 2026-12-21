const { chromium } = require('playwright'); const fs = require('fs');
const D = process.argv[2];
(async () => {
  const b = await chromium.launch(); const p = await b.newPage();
  for (const [n, f] of [['symbol', 'symbol.svg'], ['symbol-demo', 'symbol-demo.svg']]) {
    for (const g of (process.argv[3] || '180,192,512,32').split(',').map(Number)) {
      await p.setViewportSize({ width: g, height: g });
      await p.setContent(`<html><body style="margin:0">${fs.readFileSync(D + '/' + f, 'utf8').replace('<svg ', `<svg width="${g}" height="${g}" `)}</body></html>`);
      await p.screenshot({ path: `${D}/${n}-${g}.png`, omitBackground: false });
    }
  }
  // Vorschau mit iOS-Rundung
  await p.setViewportSize({ width: 560, height: 300 });
  const img = n => 'data:image/png;base64,' + fs.readFileSync(`${D}/${n}-180.png`).toString('base64');
  await p.setContent(`<body style="margin:0;background:#cfd8e3;display:flex;gap:60px;padding:50px;font:15px -apple-system,Helvetica">
   ${['symbol','symbol-demo'].map((n,i)=>`<div style="text-align:center"><img src="${img(n)}" style="width:180px;border-radius:40px;box-shadow:0 4px 14px #0003"><div style="margin-top:10px">${i?'Vereinsdemo':'Verein'}</div></div>`).join('')}</body>`);
  await p.screenshot({ path: `${D}/vorschau.png` });
  await b.close();
})();
