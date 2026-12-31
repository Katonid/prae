"use strict";
// Fotoshow: läuft als eigene Ebene über der Seite und nutzt bildquelle() und
// leere() aus app.js. Das nächste Bild lädt unsichtbar vor und wird erst
// übergeblendet, wenn es da ist. Kommt nichts, ist die nächste Kamera dran.
const show = $("show");
const dialog = $("show-wahl");
const formular = dialog.querySelector("form");
const SHOWMERKER = "harz-webcams.show";
const VORLAUF = 10000, GEDULD = 15000, BLENDE = 1800;
let s = null;                   // Zustand der laufenden Show, sonst null

const tauglich = (k) => !k.stoerung && !!(k.foto || k.mjpeg || (k.stream && KANN_HLS));
const passend = (art) => KAMERAS.filter((k) => tauglich(k) && (art === "alles" || istFoto(k) === (art === "fotos")));

function gemischt(liste) {
  const l = [...liste];
  for (let i = l.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [l[i], l[j]] = [l[j], l[i]];
  }
  return l;
}

function verwirf() {
  if (!s.vor) return;
  clearTimeout(s.vor.uhr);
  leere(s.vor.schicht);
  s.vor.schicht.remove();
  s.vor = null;
}

function lade(pos, richtung, vergeblich = 0) {
  verwirf();
  clearTimeout(s.vorlauf);
  const n = s.liste.length;
  if (vergeblich >= n) {
    meldung("Zurzeit kommt kein Bild an. Neuer Versuch in 30 Sekunden.");
    s.vorlauf = setTimeout(() => lade(pos, richtung), 30000);
    return;
  }
  const schicht = document.createElement("div");
  schicht.className = "show-schicht";
  const vor = { pos: (pos + n) % n, schicht, da: false };
  s.vor = vor;
  vor.weiter = () => { if (s?.vor === vor) lade(pos + richtung, richtung, vergeblich + 1); };
  vor.uhr = setTimeout(vor.weiter, GEDULD);
  const da = () => {
    if (s?.vor !== vor || vor.da) return;
    clearTimeout(vor.uhr);
    vor.da = true;
    if (s.faellig) blende();
  };
  schicht.addEventListener("playing", da, true);
  schicht.addEventListener("bild", da);
  schicht.append(bildquelle(s.liste[vor.pos]));
  $("show-bilder").append(schicht);
}

function blende() {
  const alt = s.schicht;
  const { pos, schicht } = s.vor;
  Object.assign(s, { pos, schicht, vor: null, faellig: false });
  schicht.classList.add("da");
  if (alt) setTimeout(() => { leere(alt); alt.remove(); }, BLENDE);
  const k = s.liste[pos];
  meldung("");
  $("show-ort").textContent = k.ort;
  $("show-blick").textContent = k.blick;
  const text = $("show-text");
  text.classList.remove("neu");
  void text.offsetWidth;
  text.classList.add("neu");
  wachhalten();                 // falls es beim Start noch nicht ging
  plane();
}

function plane() {
  clearTimeout(s.takt);
  clearTimeout(s.vorlauf);
  if (s.pause) return;
  s.vorlauf = setTimeout(() => { if (!s.vor) lade(s.pos + 1, 1); }, Math.max(BLENDE, s.dauer - VORLAUF));
  s.takt = setTimeout(() => { s.faellig = true; if (s.vor?.da) blende(); }, s.dauer);
}

function schritt(richtung) {
  clearTimeout(s.takt);
  const haengt = s.vor && s.faellig;
  s.faellig = true;
  if (!haengt && richtung === 1 && s.vor) { if (s.vor.da) blende(); return; }
  lade((haengt ? s.vor.pos : s.pos) + richtung, richtung);
}

function pause(an) {
  s.pause = an;
  show.classList.toggle("pause", an);
  $("show-pause").textContent = an ? "▶" : "❚❚";
  $("show-pause").setAttribute("aria-label", an ? "Weiterlaufen lassen" : "Anhalten");
  if (!s.schicht) return;       // das erste Bild soll auch dann noch kommen
  if (an) { verwirf(); s.faellig = false; }
  plane();
}

function meldung(text) { $("show-meldung").textContent = text; }

// Nur über HTTPS vorhanden. Der Browser gibt die Sperre beim Verdecken frei.
async function wachhalten() {
  if (!s || s.wach || document.hidden) return;
  const lauf = s;
  try {
    const sperre = await navigator.wakeLock?.request("screen");
    if (!sperre) return;
    if (s !== lauf || lauf.wach) { sperre.release(); return; }
    lauf.wach = sperre;
    sperre.addEventListener("release", () => { lauf.wach = null; });
  } catch { /* zum Beispiel im Stromsparmodus */ }
}

function regung() {
  show.classList.remove("ruhe");
  clearTimeout(s.ruhe);
  s.ruhe = setTimeout(() => show.classList.add("ruhe"), 3000);
}

function uhrzeit() {
  $("show-uhr").textContent = new Date().toLocaleTimeString("de-DE", { hour: "2-digit", minute: "2-digit" });
}

function beginne({ dauer, art, uhr }) {
  s = { liste: gemischt(passend(art)), pos: 0, dauer: dauer * 1000, faellig: true, pause: false };
  // Was unter der Show liegt, soll nicht weiterladen.
  waechter.disconnect();
  if (alleAn) document.querySelectorAll("#alle .bild").forEach(leere);
  else [...$("buehne").children].forEach((e) => { leere(e); e.remove(); });
  show.style.setProperty("--dauer", `${dauer + 6}s`);
  $("show-ort").textContent = $("show-blick").textContent = "";
  $("show-uhr").hidden = !uhr;
  uhrzeit();
  s.sekunde = setInterval(uhrzeit, 1000);
  show.hidden = false;
  document.documentElement.classList.add("show-an");
  const geht = show.requestFullscreen || show.webkitRequestFullscreen;
  try { geht?.call(show)?.catch?.(() => {}); } catch { /* CSS genügt */ }
  show.focus({ preventScroll: true });
  pause(false);
  regung();
  wachhalten();
  meldung("Lade das erste Bild …");
  lade(0, 1);
}

function beende() {
  if (!s) return;
  const lauf = s;
  verwirf();
  for (const t of [lauf.takt, lauf.vorlauf, lauf.ruhe]) clearTimeout(t);
  clearInterval(lauf.sekunde);
  lauf.wach?.release();
  s = null;
  [...$("show-bilder").children].forEach((e) => { leere(e); e.remove(); });
  show.hidden = true;
  document.documentElement.classList.remove("show-an");
  if (vollElement()) (document.exitFullscreen || document.webkitExitFullscreen).call(document);
  // Einzeln: bei der zuletzt gezeigten Kamera weitermachen.
  if (alleAn) document.querySelectorAll("#alle .bild").forEach((b) => waechter.observe(b));
  else zeige(lauf.schicht ? KAMERAS.indexOf(lauf.liste[lauf.pos]) : nr);
  $("knopf-show").focus({ preventScroll: true });
}

function wahl() {
  const d = new FormData(formular);
  return { dauer: Number(d.get("dauer")), art: d.get("art"), uhr: d.has("uhr") };
}
function zaehle() {
  const n = passend(wahl().art).length;
  $("show-anzahl").textContent = n === 1 ? "1 Kamera" : `${n} Kameras in zufälliger Reihenfolge`;
}

try {
  const alt = JSON.parse(localStorage.getItem(SHOWMERKER)) || {};
  for (const name of ["dauer", "art"]) {
    const feld = [...formular.elements[name]].find((f) => f.value === String(alt[name]));
    if (feld) feld.checked = true;
  }
  formular.elements.uhr.checked = !!alt.uhr;
} catch { /* privater Modus: Vorgaben behalten */ }
$("show-wachhinweis").hidden = "wakeLock" in navigator;

$("knopf-show").addEventListener("click", () => { zaehle(); dialog.showModal(); });
$("show-abbrechen").addEventListener("click", () => dialog.close());
dialog.addEventListener("click", (e) => { if (e.target === dialog) dialog.close(); });
formular.addEventListener("change", zaehle);
formular.addEventListener("submit", (e) => {
  e.preventDefault();
  const w = wahl();
  try { localStorage.setItem(SHOWMERKER, JSON.stringify(w)); } catch { /* privater Modus */ }
  dialog.close();
  beginne(w);
});

const tasten = { "show-zu": beende, "show-pause": () => pause(!s.pause), "show-zurueck": () => schritt(-1), "show-weiter": () => schritt(1) };
for (const [id, tun] of Object.entries(tasten)) {
  $(id).addEventListener("click", (e) => {
    tun();
    // Nach einem Mausklick soll die Leertaste wieder anhalten, nicht den Knopf drücken.
    if (s && e.detail) show.focus({ preventScroll: true });
  });
}
addEventListener("keydown", (e) => {
  if (!s || e.metaKey || e.ctrlKey || e.altKey) return;
  regung();
  if (e.key === "Escape") beende();
  else if (e.key === "ArrowLeft") schritt(-1);
  else if (e.key === "ArrowRight") schritt(1);
  else if (e.key === " " && !e.target.closest?.("button")) { e.preventDefault(); if (!e.repeat) pause(!s.pause); }
});
// Browser melden auch bei ruhender Maus Bewegungen, wenn sich darunter etwas ändert.
let zeiger = "";
show.addEventListener("pointermove", (e) => {
  const ort = `${e.screenX},${e.screenY}`;
  if (s && ort !== zeiger) { zeiger = ort; regung(); }
});
show.addEventListener("pointerdown", () => { if (s) regung(); });
let showWisch = null;
show.addEventListener("touchstart", (e) => { showWisch = e.touches.length === 1 ? e.touches[0] : null; }, { passive: true });
show.addEventListener("touchend", (e) => {
  if (!showWisch || !s) return;
  const x = e.changedTouches[0].clientX - showWisch.clientX, y = e.changedTouches[0].clientY - showWisch.clientY;
  showWisch = null;
  if (Math.abs(x) > 60 && Math.abs(x) > 2 * Math.abs(y)) schritt(x < 0 ? 1 : -1);
});
// Bricht ein Stream ab, kein fremder Player, sondern die nächste Kamera.
show.addEventListener("ausfall", (e) => {
  e.preventDefault();
  if (!s) return;
  if (s.vor?.schicht.contains(e.target)) s.vor.weiter();
  else if (s.schicht?.contains(e.target)) schritt(1);
});
for (const e of ["fullscreenchange", "webkitfullscreenchange"]) {
  document.addEventListener(e, () => { if (s && !vollElement()) beende(); });
}
document.addEventListener("visibilitychange", wachhalten);
