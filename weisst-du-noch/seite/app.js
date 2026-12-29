'use strict';
const $ = (id) => document.getElementById(id);
const neu = (art, klasse, text) => {
  const e = document.createElement(art);
  if (klasse) e.className = klasse;
  if (text) e.textContent = text;
  return e;
};
const datum = (nr, wahl) =>
  new Date(nr * TAG_MS).toLocaleDateString('de-DE', { timeZone: 'UTC', ...wahl });
const teile = (e) => e.zeit.slice(0, 10).split('-').map(Number);
const ruhig = matchMedia('(prefers-reduced-motion: reduce)');

let daten = null;
let zurueck = 0;          // wie viele Tage vor heute
let geladen = 0;          // Zeitpunkt des letzten Abrufs
let gezeigterTag = null;  // Tag, für den die Seite zuletzt aufgebaut wurde
let sichtbare = [];       // Aufnahmen in der Reihenfolge der Seite

function heuteNr() {
  const j = new Date();
  return tagNr(j.getFullYear(), j.getMonth() + 1, j.getDate());
}

// ---------------------------------------------------------------- Daten
async function lade() {
  try {
    const antwort = await fetch('daten.json', { cache: 'no-store' });
    if (!antwort.ok) throw new Error(antwort.status);
    const vorher = daten && JSON.stringify(daten);
    daten = await antwort.json();
    if (await veraltet()) return;
    geladen = Date.now();
    // Unverändert: nicht neu aufbauen, sonst liefe der Auftakt jede Stunde.
    if (vorher !== JSON.stringify(daten) || gezeigterTag !== heuteNr()) zeige();
  } catch (f) {
    if (daten) return;
    const kasten = neu('div', 'meldung');
    kasten.append(neu('p', '', 'Die Fotos sind gerade nicht erreichbar. Ist Tailscale auf diesem Gerät eingeschaltet?'));
    const knopf = neu('button', 'knopf', 'Noch einmal versuchen');
    knopf.type = 'button';
    knopf.onclick = lade;
    kasten.append(knopf);
    $('inhalt').replaceChildren(kasten);
  }
}

// Der Server gibt keine Haltbarkeit an, Safari behält die Seite deshalb gern in
// einer alten Fassung. Weicht sie von den Daten ab: einmal frisch holen.
async function veraltet() {
  const hier = document.documentElement.dataset.fassung;
  if (!daten.fassung || daten.fassung === hier) return false;
  if (sessionStorage.getItem('erneuert') === daten.fassung) return false;
  sessionStorage.setItem('erneuert', daten.fassung);
  await fetch(location.href, { cache: 'reload' });
  location.reload();
  return true;
}

// ---------------------------------------------------------------- Licht
// Der Hintergrund leuchtet in den Farben des Bildes: das Bild auf 32 Punkte
// verkleinert, weichgezeichnet und übergeblendet. Winzig, deshalb auch auf
// älteren iPhones flüssig.
function lichtquelle(kasten) {
  let vorn = null;
  return (bild) => {
    const b = bild.naturalWidth || bild.videoWidth;
    if (!b) return;
    const c = neu('canvas');
    c.width = c.height = 32;
    try { c.getContext('2d').drawImage(bild, 0, 0, 32, 32); } catch (f) { return; }
    kasten.append(c);
    const alt = vorn;
    vorn = c;
    requestAnimationFrame(() => requestAnimationFrame(() => {
      c.classList.add('an');
      if (alt) { alt.classList.remove('an'); setTimeout(() => alt.remove(), 1300); }
    }));
  };
}
const seitenlicht = lichtquelle($('licht'));
const grosslicht = lichtquelle($('glimmen'));

// Ruft fertig(bild) auf, sobald es etwas zu malen gibt.
function sobaldBild(bild, fertig) {
  if (bild.tagName === 'VIDEO') {
    if (bild.poster) {
      const p = new Image();
      p.onload = () => fertig(p);
      p.src = bild.poster;
    } else if (bild.readyState >= 2) fertig(bild);
    else bild.addEventListener('loadeddata', () => fertig(bild), { once: true });
  } else if (bild.complete && bild.naturalWidth) fertig(bild);
  else bild.addEventListener('load', () => fertig(bild), { once: true });
}

// ---------------------------------------------------------------- Stimme
// Höchstens eine Sprachnachricht läuft; sie läuft weiter, während man blättert.
let stimme = null;
const stimmeAus = () => { if (stimme) stimme.pause(); };
const minuten = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;

function sprecher(s) {
  const kasten = neu('div', 'stimme');
  const knopf = neu('button', 'hoeren');
  knopf.type = 'button';
  const wellen = neu('span', 'wellen');
  wellen.append(neu('i'), neu('i'), neu('i'), neu('i'));
  knopf.append(wellen);
  const name = daten.von ? `${daten.von} erzählt` : 'Die Geschichte dazu';
  const uhr = neu('span', 'uhr');
  const lauf = neu('input');
  lauf.type = 'range';
  lauf.min = lauf.value = 0;
  lauf.max = 1;
  lauf.step = 'any';
  lauf.setAttribute('aria-label', 'Stelle in der Aufnahme');
  const ton = new Audio();
  ton.preload = 'metadata';
  ton.src = `medien/${s.datei}`;
  const stand = () => {
    const ganz = Number.isFinite(ton.duration) ? ton.duration : 0;
    const anteil = ganz ? ton.currentTime / ganz : 0;
    lauf.value = anteil;
    lauf.style.setProperty('--anteil', anteil);
    uhr.textContent = ganz ? minuten(ton.currentTime ? ganz - ton.currentTime : ganz) : '';
    kasten.classList.toggle('spricht', !ton.paused);
    knopf.setAttribute('aria-label', `${name}${s.titel ? ': ' + s.titel : ''}, ${ton.paused ? 'anhören' : 'anhalten'}`);
  };
  for (const art of ['loadedmetadata', 'durationchange', 'timeupdate', 'play', 'pause']) ton.addEventListener(art, stand);
  ton.addEventListener('ended', () => { ton.currentTime = 0; stand(); });
  const kaputt = () => { uhr.textContent = 'nicht erreichbar'; kasten.classList.remove('spricht'); };
  ton.addEventListener('error', kaputt);
  knopf.onclick = () => {
    if (!ton.paused) { ton.pause(); return; }
    if (stimme !== ton) stimmeAus();
    stimme = ton;
    if (ton.error) ton.load();
    ton.play().catch((f) => { if (f.name !== 'AbortError') kaputt(); });
  };
  lauf.oninput = () => { if (Number.isFinite(ton.duration)) { ton.currentTime = lauf.value * ton.duration; stand(); } };
  const text = neu('div', 'worte');
  text.append(neu('strong', '', name));
  if (s.titel) text.append(neu('span', '', s.titel));
  text.append(lauf);
  kasten.append(knopf, text, uhr);
  stand();
  return kasten;
}

// Sprachnachrichten gehören zum Tag der Aufnahme.
function erzaehlt(g) {
  const tage = new Set(g.eintraege.map((e) => e.zeit.slice(0, 10)));
  return (daten.stimmen || []).filter((s) => tage.has(s.tag)).map(sprecher);
}

// ---------------------------------------------------------------- Seite
const inSicht = new IntersectionObserver((liste) => {
  for (const { target, isIntersecting } of liste) {
    if (isIntersecting) target.classList.add('da');
    const film = target.querySelector('video');
    if (!film) continue;
    // Das Auftaktbild bewegt sich erst, wenn die Blende offen ist (siehe auftakt).
    if (film.matches('.bewegt') && target.matches('.buehne:not(.bereit)')) continue;
    // Stumme Vorschau, solange die Kachel zu sehen ist. Im Stromsparmodus
    // lehnt iOS das ab; dann bleibt das Standbild.
    if (isIntersecting && !ruhig.matches && !$('gross').open) film.play().catch(() => {});
    else film.pause();
  }
}, { threshold: 0.25 });

const mitte = new IntersectionObserver((liste) => {
  for (const { target, isIntersecting } of liste) {
    if (isIntersecting) sobaldBild(target.querySelector('img, video'), seitenlicht);
  }
}, { rootMargin: '-45% 0px -45% 0px' });

// Der kurze Film eines Live-Fotos liegt unsichtbar über dem Bild, blendet sich beim
// Abspielen ein und danach wieder aus.
function livefilm(e) {
  const film = neu('video', 'bewegt');
  film.muted = film.playsInline = true;
  film.setAttribute('muted', '');
  film.preload = 'none';
  film.src = `medien/${e.film}`;
  film.addEventListener('playing', () => film.classList.add('laeuft'));
  for (const art of ['pause', 'ended', 'error']) film.addEventListener(art, () => film.classList.remove('laeuft'));
  return film;
}

function vorschau(e, dringend) {
  let bild;
  if (e.art === 'video') {
    bild = neu('video');
    bild.muted = bild.loop = bild.playsInline = true;
    bild.setAttribute('muted', '');
    bild.preload = 'metadata';
    if (e.poster) bild.poster = `medien/${e.poster}`;
    bild.src = `medien/${e.datei}` + (e.poster ? '' : '#t=0.1');   // ohne #t bleibt Safari leer
  } else {
    bild = neu('img');
    bild.alt = '';
    if (!dringend) bild.loading = 'lazy';
    bild.src = `medien/${e.datei}`;
  }
  return bild;
}

function kachel(e, stelle, dringend) {
  const k = neu('button', 'kachel');
  k.type = 'button';
  k.setAttribute('aria-label', `${e.art === 'video' ? 'Video' : 'Foto'} von ${e.zeit.slice(11)} Uhr öffnen`);
  const form = (b, h) => { if (b && h) k.style.setProperty('--form', Math.max(0.6, Math.min(2.2, b / h))); };
  form(e.b, e.h);
  const bild = vorschau(e, dringend);
  bild.addEventListener(e.art === 'video' ? 'loadedmetadata' : 'load',
    () => form(bild.naturalWidth || bild.videoWidth, bild.naturalHeight || bild.videoHeight));
  k.append(bild);
  if (e.film) k.append(livefilm(e), neu('span', 'livemarke', 'LIVE'));
  if (e.art === 'video') k.append(neu('span', 'film'));
  k.onclick = () => oeffne(stelle);
  inSicht.observe(k);
  return k;
}

const genauer = (g) => datum(tagNr(...teile(g.eintraege[0])),
  { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });

function auftakt(g, vonJahr, abstand) {
  const [erstes, ...rest] = g.eintraege;
  const held = neu('section', 'held');
  const buehne = kachel(erstes, 0, true);
  buehne.classList.add('buehne');
  const jahr = teile(erstes)[0];
  const text = neu('div', 'titel');
  const zahl = neu('p', 'jahr', String(jahr));
  text.append(zahl, neu('h2', '', ueberschrift(g)), neu('p', 'wann', genauer(g)));
  if (abstand > 0) text.append(neu('p', 'hinweis', 'Von diesem Tag gibt es keine Aufnahme. Das hier liegt am nächsten dran.'));
  if (erstes.text) text.append(neu('p', 'notiz', erstes.text));
  text.append(...erzaehlt(g));
  held.append(buehne, text);
  mitte.observe(held);
  // Blende auf und Jahre zurück, sobald das Bild wirklich da ist.
  const auf = () => {
    if (held.classList.contains('offen')) return;
    held.classList.add('offen');
    const film = buehne.querySelector('.bewegt');
    if (film && !ruhig.matches) {
      setTimeout(() => {
        buehne.classList.add('bereit');
        if (film.isConnected && !$('gross').open) film.play().catch(() => {});
      }, 1500);
    }
    if (!ruhig.matches) zaehle(zahl, vonJahr, jahr);
  };
  sobaldBild(buehne.querySelector('img, video'), auf);
  setTimeout(auf, 5000);   // Bild kaputt oder Netz zäh: Text trotzdem zeigen
  if (rest.length) held.append(reihe(rest));
  return held;
}

function zaehle(feld, von, bis) {
  const dauer = 1300;
  const start = performance.now();
  feld.setAttribute('aria-label', bis);
  const schritt = (t) => {
    const x = Math.min(1, Math.max(0, (t - start) / dauer));
    feld.textContent = Math.round(von + (bis - von) * (1 - (1 - x) ** 3));
    if (x < 1 && feld.isConnected) requestAnimationFrame(schritt);
  };
  requestAnimationFrame(schritt);
}

function reihe(eintraege) {
  const r = neu('div', 'bilder');
  eintraege.forEach((e) => {
    const k = kachel(e, sichtbare.indexOf(e));
    if (!e.text) { r.append(k); return; }
    // Mit Geschichte: eigene Zeile, der Text steht wie handgeschrieben daneben.
    const seite = neu('div', 'mitnotiz');
    seite.append(k, neu('p', 'notiz', e.text));
    r.append(seite);
  });
  return r;
}

function weiteresJahr(g) {
  const abschnitt = neu('section', 'rueckschau');
  const zahl = neu('p', 'jahr', String(teile(g.eintraege[0])[0]));
  const kopf = neu('div', 'titel');
  kopf.append(zahl, neu('h2', '', ueberschrift(g)), neu('p', 'wann', genauer(g)), ...erzaehlt(g));
  const bilder = reihe(g.eintraege);
  abschnitt.append(kopf, bilder);
  // Die Jahreszahl ist mit dem Foto dieses Jahres gefüllt.
  sobaldBild(bilder.querySelector('img, video'), (bild) => {
    const c = neu('canvas');
    c.width = 480; c.height = 160;
    const b = bild.naturalWidth || bild.videoWidth, h = bild.naturalHeight || bild.videoHeight;
    const hoehe = Math.min(h, b / 3);
    try {
      c.getContext('2d').drawImage(bild, 0, (h - hoehe) / 2, b, hoehe, 0, 0, 480, 160);
      zahl.style.setProperty('--foto', `url(${c.toDataURL('image/jpeg', 0.8)})`);
      zahl.classList.add('gefuellt');
    } catch (f) { /* bleibt einfarbig */ }
  });
  mitte.observe(abschnitt);
  return abschnitt;
}

function zeige() {
  stimmeAus();
  stimme = null;
  gezeigterTag = heuteNr();
  const nr = gezeigterTag - zurueck;
  const d = new Date(nr * TAG_MS);
  const { abstand, gruppen } =
    erinnerungen(daten.eintraege, [d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate()]);

  $('gruss').textContent = daten.name ? `Weißt du noch, ${daten.name}?` : 'Weißt du noch?';
  $('tag').textContent = datum(nr, { day: 'numeric', month: 'long' });
  $('spaeter').disabled = $('heute').disabled = zurueck === 0;

  inSicht.disconnect();
  mitte.disconnect();
  sichtbare = gruppen.flatMap((g) => g.eintraege);
  if (!gruppen.length) {
    $('inhalt').replaceChildren(neu('p', 'meldung', 'Noch sind keine Aufnahmen aus früheren Jahren da.'));
    return;
  }
  const [erste, ...weitere] = gruppen;
  const held = auftakt(erste, d.getUTCFullYear(), abstand);
  if (sichtbare.length > 1) {
    const knopf = neu('button', 'knopf abspielen', 'Rückblick abspielen');
    knopf.type = 'button';
    knopf.onclick = starteLauf;
    held.querySelector('.titel').append(knopf);
  }
  $('inhalt').replaceChildren(held, ...weitere.map(weiteresJahr));
}

// ---------------------------------------------------------------- Große Ansicht
const band = $('band');
let gemerkt = 0;          // Stelle, die beim Drehen des Geräts erhalten bleibt
const stelleJetzt = () => Math.round(band.scrollLeft / (band.clientWidth || 1));

const waechter = new IntersectionObserver((liste) => {
  for (const { target, isIntersecting } of liste) {
    const bild = target.querySelector('img, video');
    target.classList.toggle('aktiv', isIntersecting);
    if (isIntersecting) sobaldBild(bild, grosslicht);
    else target.querySelectorAll('video').forEach((v) => v.pause());
  }
  pfeile();
}, { root: band, threshold: 0.5 });

function oeffne(stelle) {
  document.querySelectorAll('main video').forEach((v) => v.pause());
  band.replaceChildren(...sichtbare.map((e) => {
    const blatt = neu('figure');
    let bild;
    if (e.art === 'video') {
      bild = neu('video');
      bild.controls = true;
      bild.playsInline = true;
      bild.preload = 'metadata';
      // Zwei Stimmen auf einmal versteht niemand.
      bild.addEventListener('play', stimmeAus);
      if (e.poster) bild.poster = `medien/${e.poster}`;
      bild.src = `medien/${e.datei}` + (e.poster ? '' : '#t=0.1');
    } else {
      bild = neu('img');
      bild.alt = e.text || 'Foto';
      bild.loading = 'lazy';
      bild.src = `medien/${e.datei}`;
    }
    const zeile = neu('figcaption');
    if (e.text) zeile.append(neu('strong', '', e.text));
    zeile.append(neu('span', '', `${datum(tagNr(...teile(e)), { day: 'numeric', month: 'long', year: 'numeric' })}, ${e.zeit.slice(11)} Uhr`));
    if (e.film) {
      const film = livefilm(e);
      const knopf = neu('button', 'live', 'Live');
      knopf.type = 'button';
      knopf.setAttribute('aria-label', 'Live-Foto mit Ton abspielen');
      const huelle = neu('div', 'lebendig');
      huelle.onclick = knopf.onclick = () => {
        if (!film.paused && !film.muted) { film.pause(); return; }
        stimmeAus();
        film.muted = false;
        film.currentTime = 0;
        film.play().catch(() => {});
      };
      huelle.append(bild, film);
      zeile.append(knopf);
      bild = huelle;
    }
    blatt.append(bild, zeile);
    waechter.observe(blatt);
    return blatt;
  }));
  gemerkt = stelle;
  $('gross').showModal();
  document.documentElement.classList.add('fest');
  band.scrollTo({ left: stelle * band.clientWidth, behavior: 'instant' });
  pfeile();
}

function pfeile() {
  $('links').hidden = stelleJetzt() <= 0;
  $('rechts').hidden = stelleJetzt() >= sichtbare.length - 1;
}
const blaettere = (n) => { stoppeLauf(); band.scrollTo({ left: (stelleJetzt() + n) * band.clientWidth }); };

$('links').onclick = () => blaettere(-1);
$('rechts').onclick = () => blaettere(1);
$('zu').onclick = () => $('gross').close();
$('gross').addEventListener('close', () => {
  stoppeLauf();
  waechter.disconnect();
  band.replaceChildren();   // beendet auch laufende Videos
  document.documentElement.classList.remove('fest');
});
$('gross').addEventListener('keydown', (e) => {
  if (e.target.tagName === 'VIDEO') return;
  if (e.key === 'ArrowLeft') blaettere(-1);
  if (e.key === 'ArrowRight') blaettere(1);
});
// „scrollend" kennt älteres Safari nicht, deshalb kurz abwarten.
let ruhe = 0;
band.addEventListener('scroll', () => {
  clearTimeout(ruhe);
  ruhe = setTimeout(() => { gemerkt = stelleJetzt(); pfeile(); }, 150);
});
addEventListener('resize', () => {
  if ($('gross').open) band.scrollTo({ left: gemerkt * band.clientWidth, behavior: 'instant' });
});

// ---------------------------------------------------------------- Rückblick
// Läuft von selbst durch: Fotos 5 Sekunden, Videos bis zum Ende. Jede
// Berührung hält ihn an, danach wird normal geblättert.
const FOTOZEIT = 5000;
let lauf = null;

function starteLauf() {
  oeffne(0);
  $('balken').replaceChildren(...sichtbare.map(() => neu('i')));
  $('balken').hidden = false;
  $('gross').classList.add('lauf');
  lauf = { stelle: 0, uhr: 0 };
  laufSchritt();
}

function laufSchritt() {
  const dieser = lauf;
  const { stelle } = lauf;
  const blatt = band.children[stelle];
  band.scrollTo({ left: stelle * band.clientWidth });
  [...$('balken').children].forEach((b, i) => {
    b.className = i < stelle ? 'voll' : i === stelle ? 'jetzt' : '';
  });
  const weiter = () => {
    if (lauf !== dieser || dieser.stelle !== stelle) return;
    clearTimeout(dieser.uhr);
    if (stelle + 1 >= sichtbare.length) { $('gross').close(); return; }
    dieser.stelle++;
    laufSchritt();
  };
  const strich = $('balken').children[stelle];
  const film = blatt.querySelector('video:not(.bewegt)');
  if (!film) {
    const live = blatt.querySelector('.bewegt');
    if (live && !ruhig.matches) { live.muted = true; live.play().catch(() => {}); }
    strich.style.setProperty('--dauer', FOTOZEIT + 'ms');
    dieser.uhr = setTimeout(weiter, FOTOZEIT);
    return;
  }
  const dauer = () => strich.style.setProperty('--dauer', (film.duration || 10) + 's');
  if (film.readyState) dauer(); else film.addEventListener('loadedmetadata', dauer, { once: true });
  film.addEventListener('ended', weiter, { once: true });
  // Mit Ton erlaubt iOS nicht immer; dann eben stumm, sonst weiter zum nächsten.
  film.play().catch(() => { film.muted = true; return film.play(); })
    .catch(() => { if (lauf === dieser) dieser.uhr = setTimeout(weiter, FOTOZEIT); });
}

function stoppeLauf() {
  if (!lauf) return;
  clearTimeout(lauf.uhr);
  lauf = null;
  $('balken').hidden = true;
  $('gross').classList.remove('lauf');
}
band.addEventListener('pointerdown', stoppeLauf);

// ---------------------------------------------------------------- Tage
const geheZu = (n) => { zurueck = n; if (daten) { scrollTo(0, 0); zeige(); } };
$('frueher').onclick = () => geheZu(zurueck + 1);
$('spaeter').onclick = () => geheZu(Math.max(0, zurueck - 1));
$('heute').onclick = () => geheZu(0);

// Vom Home-Bildschirm geöffnet, lebt die Seite tagelang weiter: beim
// Zurückkehren auf den neuen Tag springen und frisch laden.
document.addEventListener('visibilitychange', () => {
  if (document.hidden) { stoppeLauf(); return; }
  if ($('gross').open) return;
  const neuerTag = heuteNr() !== gezeigterTag;
  if (neuerTag) geheZu(0);
  if (neuerTag || Date.now() - geladen > 3600000) lade();
});
lade();
