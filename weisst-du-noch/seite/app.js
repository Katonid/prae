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

let daten = null;
let zurueck = 0;          // wie viele Tage vor heute
let geladen = 0;          // Zeitpunkt des letzten Abrufs
let gezeigterTag = null;  // Tag, für den die Seite zuletzt aufgebaut wurde
let sichtbare = [];       // Aufnahmen in der Reihenfolge der Seite

function heuteNr() {
  const j = new Date();
  return tagNr(j.getFullYear(), j.getMonth() + 1, j.getDate());
}

async function lade() {
  try {
    const antwort = await fetch('daten.json', { cache: 'no-store' });
    if (!antwort.ok) throw new Error(antwort.status);
    daten = await antwort.json();
    if (await veraltet()) return;
    geladen = Date.now();
    zeige();
  } catch (f) {
    if (daten) return;
    const kasten = neu('div', 'meldung');
    kasten.append(neu('p', '', 'Die Fotos sind gerade nicht erreichbar. Ist Tailscale auf diesem Gerät eingeschaltet?'));
    const knopf = neu('button', '', 'Noch einmal versuchen');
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

function zeige() {
  gezeigterTag = heuteNr();
  const nr = gezeigterTag - zurueck;
  const d = new Date(nr * TAG_MS);
  const { abstand, gruppen } =
    erinnerungen(daten.eintraege, [d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate()]);

  $('gruss').textContent = daten.name ? `Weißt du noch, ${daten.name}?` : 'Weißt du noch?';
  $('tag').textContent = datum(nr, { day: 'numeric', month: 'long' });
  $('hinweis').hidden = !(gruppen.length && abstand > 0);
  $('hinweis').textContent = 'Von diesem Tag gibt es keine Aufnahme. Das hier liegt am nächsten dran.';
  $('spaeter').hidden = zurueck < 2;
  $('heute').hidden = zurueck === 0;

  sichtbare = [];
  const teile = gruppen.map((g) => {
    const abschnitt = neu('section');
    abschnitt.append(neu('h2', '', ueberschrift(g)));
    const [j, m, t] = g.eintraege[0].zeit.slice(0, 10).split('-').map(Number);
    abschnitt.append(neu('p', 'wann', datum(tagNr(j, m, t),
      { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })));
    const reihe = neu('div', 'bilder');
    g.eintraege.forEach((e) => reihe.append(kachel(e, sichtbare.push(e) - 1)));
    abschnitt.append(reihe);
    return abschnitt;
  });
  if (!teile.length) teile.push(neu('p', 'meldung', 'Noch sind keine Aufnahmen aus früheren Jahren da.'));
  $('inhalt').replaceChildren(...teile);
}

const stempel = (e) => {
  const [j, m, t] = e.zeit.slice(0, 10).split('-').map(Number);
  return `${t} ${m} ’${String(j).slice(2)}`;
};

function kachel(e, stelle) {
  const k = neu('button', 'kachel');
  k.type = 'button';
  k.setAttribute('aria-label', `${e.art === 'video' ? 'Video' : 'Foto'} von ${e.zeit.slice(11)} Uhr öffnen`);
  const form = (b, h) => { if (b && h) k.style.setProperty('--form', Math.max(0.6, Math.min(2.2, b / h))); };
  let bild;
  if (e.art === 'video' && !e.poster) {
    bild = neu('video');
    bild.muted = true;
    bild.playsInline = true;
    bild.preload = 'metadata';
    bild.onloadedmetadata = () => form(bild.videoWidth, bild.videoHeight);
    bild.src = `medien/${e.datei}#t=0.1`;   // ohne #t bleibt die Vorschau in Safari leer
  } else {
    bild = neu('img');
    bild.alt = '';
    bild.loading = 'lazy';
    bild.onload = () => form(bild.naturalWidth, bild.naturalHeight);
    bild.src = `medien/${e.poster || e.datei}`;
  }
  form(e.b, e.h);
  k.append(bild, neu('span', 'stempel', stempel(e)));
  if (e.art === 'video') k.append(neu('span', 'abspielen'));
  k.onclick = () => oeffne(stelle);
  return k;
}

// ---------------------------------------------------------------- Große Ansicht
const band = $('band');
let gemerkt = 0;          // Stelle, die beim Drehen des Geräts erhalten bleibt
const stelleJetzt = () => Math.round(band.scrollLeft / (band.clientWidth || 1));

const waechter = new IntersectionObserver((liste) => {
  for (const { target, isIntersecting } of liste) {
    const film = target.querySelector('video');
    if (film && !isIntersecting) film.pause();
  }
  pfeile();
}, { root: band, threshold: 0.5 });

function oeffne(stelle) {
  band.replaceChildren(...sichtbare.map((e) => {
    const blatt = neu('figure');
    let bild;
    if (e.art === 'video') {
      bild = neu('video');
      bild.controls = true;
      bild.playsInline = true;
      bild.preload = 'metadata';
      if (e.poster) bild.poster = `medien/${e.poster}`;
      bild.src = `medien/${e.datei}` + (e.poster ? '' : '#t=0.1');
    } else {
      bild = neu('img');
      bild.alt = e.text || 'Foto';
      bild.loading = 'lazy';
      bild.src = `medien/${e.datei}`;
    }
    blatt.append(bild);
    const zeile = neu('figcaption');
    if (e.text) zeile.append(neu('span', '', e.text));
    zeile.append(neu('span', 'stempel', `${stempel(e)}  ${e.zeit.slice(11)}`));
    blatt.append(zeile);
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
const blaettere = (n) => band.scrollTo({ left: (stelleJetzt() + n) * band.clientWidth });

$('links').onclick = () => blaettere(-1);
$('rechts').onclick = () => blaettere(1);
$('zu').onclick = () => $('gross').close();
$('gross').addEventListener('close', () => {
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

// ---------------------------------------------------------------- Tage
const geheZu = (n) => { zurueck = n; if (daten) { zeige(); scrollTo(0, 0); } };
$('frueher').onclick = () => geheZu(zurueck + 1);
$('spaeter').onclick = () => geheZu(zurueck - 1);
$('heute').onclick = () => geheZu(0);

// Vom Home-Bildschirm geöffnet, lebt die Seite tagelang weiter: beim
// Zurückkehren auf den neuen Tag springen und frisch laden.
document.addEventListener('visibilitychange', () => {
  if (document.hidden || $('gross').open) return;
  const neuerTag = heuteNr() !== gezeigterTag;
  if (neuerTag) geheZu(0);
  if (neuerTag || Date.now() - geladen > 3600000) lade();
});
lade();
