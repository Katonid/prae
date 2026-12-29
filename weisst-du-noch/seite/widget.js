// Ab hier: Widget für die App „Scriptable". BASIS setzt widget.html davor,
// ebenso den Inhalt von tage.js – so rechnen Seite und Widget gleich.
const fm = FileManager.local();
const ablage = (name) => fm.joinPath(fm.documentsDirectory(), 'weisst-du-noch-' + name);

async function anfrage(pfad) {
  const r = new Request(BASIS + pfad);
  r.timeoutInterval = 15;
  return r;
}

// Frische Daten, sonst die zuletzt geholten (Tailscale aus, kein Netz).
async function holeDaten() {
  const datei = ablage('daten.json');
  try {
    const r = await anfrage('daten.json');
    const daten = await r.loadJSON();
    if (!Array.isArray(daten.eintraege)) throw new Error('keine Daten');
    fm.writeString(datei, JSON.stringify(daten));
    return daten;
  } catch (f) {
    return fm.fileExists(datei) ? JSON.parse(fm.readString(datei)) : null;
  }
}

// iOS bricht Widgets ab etwa 30 MB Arbeitsspeicher ab. Ein Original vom iPhone
// belegt entpackt fast 50 MB, die iCloud-Fassung (2048 Pixel) rund 12 MB.
// Größe unbekannt heißt: Original aus dem Ordner „fotos" – lieber auslassen.
const passt = (e) => e.b > 0 && Math.max(e.b, e.h) <= 2600 && (e.art !== 'video' || e.poster);

// Stündlich das nächste Bild des Tages.
function waehle(daten, jetzt) {
  const { gruppen } = erinnerungen(daten.eintraege,
    [jetzt.getFullYear(), jetzt.getMonth() + 1, jetzt.getDate()]);
  const alle = gruppen.flatMap((g) => g.eintraege.map((e) => ({ titel: ueberschrift(g), e })));
  const bilder = alle.filter((x) => passt(x.e));
  if (bilder.length) return bilder[jetzt.getHours() % bilder.length];
  return alle.length ? { titel: alle[0].titel, e: alle[0].e, ohneBild: true } : null;
}

async function holeBild(wahl) {
  const name = wahl.e.poster || wahl.e.datei;
  const bild = ablage('bild');
  const merker = ablage('bild.json');
  const alt = fm.fileExists(merker) && fm.fileExists(bild) ? JSON.parse(fm.readString(merker)) : null;
  if (!alt || alt.name !== name) {
    try {
      const r = await anfrage('medien/' + name);
      const inhalt = await r.load();
      if (r.response.statusCode !== 200) throw new Error('Status ' + r.response.statusCode);
      fm.write(bild, inhalt);
      fm.writeString(merker, JSON.stringify({ name, titel: wahl.titel, zeit: wahl.e.zeit }));
    } catch (f) {
      // Lieber das letzte Bild mit SEINER Beschriftung als ein leeres Widget.
      return alt ? { bild: fm.readImage(bild), titel: alt.titel, zeit: alt.zeit } : null;
    }
  }
  return { bild: fm.readImage(bild), titel: wahl.titel, zeit: wahl.e.zeit };
}

function baue(inhalt, hinweis) {
  const klein = config.widgetFamily === 'small';
  const w = new ListWidget();
  w.url = BASIS;
  w.backgroundColor = new Color('#1b1450');
  if (inhalt && inhalt.bild) {
    w.backgroundImage = inhalt.bild;
    const verlauf = new LinearGradient();
    verlauf.colors = [new Color('#000000', 0), new Color('#000000', 0.7)];
    verlauf.locations = [0.45, 1];
    w.backgroundGradient = verlauf;
  }
  w.addSpacer();
  const titel = w.addText(inhalt ? inhalt.titel : 'Weißt du noch?');
  titel.font = Font.boldRoundedSystemFont(klein ? 15 : 20);
  titel.textColor = Color.white();
  titel.lineLimit = 2;
  titel.minimumScaleFactor = 0.7;
  let text = hinweis;
  if (inhalt) {
    const [j, m, t] = inhalt.zeit.slice(0, 10).split('-').map(Number);
    text = `${t}.${m}.${j}` + (inhalt.bild ? '' : ' – antippen zum Ansehen');
  }
  const zeile = w.addText(text);
  zeile.font = Font.systemFont(klein ? 11 : 13);
  zeile.textColor = new Color('#ffffff', 0.85);
  return w;
}

async function los() {
  const jetzt = new Date();
  const daten = await holeDaten();
  const wahl = daten && waehle(daten, jetzt);
  let w;
  if (!daten) w = baue(null, 'Keine Verbindung. Ist Tailscale eingeschaltet?');
  else if (!wahl) w = baue(null, 'Noch keine Aufnahmen aus früheren Jahren.');
  else {
    const fertig = wahl.ohneBild ? null : await holeBild(wahl);
    w = baue(fertig || { titel: wahl.titel, zeit: wahl.e.zeit });
  }
  // Zur nächsten vollen Stunde, damit nach Mitternacht der neue Tag erscheint.
  w.refreshAfterDate = new Date(jetzt.getFullYear(), jetzt.getMonth(), jetzt.getDate(), jetzt.getHours() + 1, 1);
  if (config.runsInWidget) Script.setWidget(w);
  else await w.presentLarge();
  Script.complete();
}
await los();
