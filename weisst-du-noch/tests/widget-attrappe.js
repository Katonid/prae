const ablageDateien = new Map();
let netz = true, server = {}, letztes = null, geholt = [];
const FileManager = { local: () => ({ joinPath: (a, b) => a + '/' + b, documentsDirectory: () => '/d',
  fileExists: (p) => ablageDateien.has(p), readString: (p) => ablageDateien.get(p), writeString: (p, s) => ablageDateien.set(p, s),
  write: (p, d) => ablageDateien.set(p, d), readImage: (p) => 'BILD:' + ablageDateien.get(p) }) };
class Request { constructor(u) { this.u = u; }
  async load() { geholt.push(this.u); if (!netz) throw new Error('weg'); const d = server[this.u]; this.response = { statusCode: d === undefined ? 404 : 200 }; return d; }
  async loadJSON() { const d = await this.load(); return JSON.parse(d); } }
class Color { constructor(h, a) { this.h = h; this.a = a; } static white() { return new Color('#fff'); } }
class LinearGradient {}
const Font = { boldRoundedSystemFont: () => 1, systemFont: () => 1 };
class ListWidget { constructor() { this.texte = []; } addSpacer() {} addText(t) { const o = { text: t }; this.texte.push(o); return o; } async presentLarge() { letztes = this; } }
const config = { runsInWidget: true, widgetFamily: 'small' };
const Script = { setWidget: (w) => { letztes = w; }, complete() {} };
async function pruefe() {
  let fehler = 0;
  const gleich = (was, ist, soll) => { const ok = JSON.stringify(ist) === JSON.stringify(soll); if (!ok) fehler++; print((ok ? 'ok   ' : 'FEHLER ') + was + (ok ? '' : ': ' + JSON.stringify(ist))); };
  const texte = () => letztes.texte.map((t) => t.text);
  const j = new Date().getFullYear() - 3, m = new Date().getMonth() + 1, t = Math.min(new Date().getDate(), 28);
  const zeit = `${j}-${String(m).padStart(2, '0')}-${String(t).padStart(2, '0')}T10:00`;
  const setze = (l) => { server = { 'http://test/x/daten.json': JSON.stringify({ eintraege: l }), 'http://test/x/medien/a.jpg': 'A', 'http://test/x/medien/p.jpg': 'P' }; };
  netz = false; await los(); gleich('ohne Netz, nie geladen', texte()[1], 'Keine Verbindung. Ist Tailscale eingeschaltet?');
  netz = true; setze([]); await los(); gleich('leer', texte()[1], 'Noch keine Aufnahmen aus früheren Jahren.');
  setze([{ zeit, art: 'bild', datei: 'a.jpg', b: 2048, h: 1536 }]); await los();
  gleich('Bild', [letztes.backgroundImage, texte()[1], letztes.url], ['BILD:A', `${t}.${m}.${j}`, 'http://test/x/']);
  gleich('Überschrift', texte()[0].startsWith('Vor 3 Jahren'), true);
  geholt = []; await los(); gleich('nicht doppelt laden', geholt.length, 1);
  netz = false; await los(); gleich('ohne Netz letztes Bild', letztes.backgroundImage, 'BILD:A');
  netz = true; setze([{ zeit, art: 'video', datei: 'v.mp4', poster: 'p.jpg', b: 1280, h: 720 }]); await los(); gleich('Video zeigt Standbild', letztes.backgroundImage, 'BILD:P');
  setze([{ zeit, art: 'bild', datei: 'a.jpg' }]); await los(); gleich('Original bleibt draußen', [letztes.backgroundImage, texte()[1].endsWith('antippen zum Ansehen')], [undefined, true]);
  setze([{ zeit, art: 'bild', datei: 'fehlt.jpg', b: 9, h: 9 }]); await los(); gleich('404 behält letztes Bild', letztes.backgroundImage, 'BILD:P');
  const w = waehle({ eintraege: ['a', 'b', 'c'].map((d) => ({ zeit, art: 'bild', datei: d, b: 9, h: 9 })) }, new Date(j + 3, m - 1, t, 4)); gleich('stündlicher Wechsel', w.e.datei, 'b');
  gleich('Aktualisierung in der Zukunft', letztes.refreshAfterDate > new Date(), true);
  print(fehler ? fehler + ' FEHLER' : 'ALLES OK'); if (fehler) quit(1);
}
