"use strict";
const FASSUNG = "1.4.0";
const $ = (id) => document.getElementById(id);
const MERKER = "harz-webcams.letzte";

function lies() { try { return localStorage.getItem(MERKER); } catch { return null; } }
function merke(id) { try { localStorage.setItem(MERKER, id); } catch { /* privater Modus */ } }

function rahmen(k) {
  const f = document.createElement("iframe");
  f.src = k.player;
  f.title = `Livestream ${k.ort}: ${k.blick}`;
  f.allow = "autoplay; fullscreen; picture-in-picture";
  f.allowFullscreen = true;
  f.loading = "lazy";
  return f;
}

const KANN_HLS = document.createElement("video").canPlayType("application/vnd.apple.mpegurl") !== "";

function istFoto(k) { return !!k.foto; }

// Holt das Foto im Takt neu und blendet erst über, wenn es ganz geladen ist.
// Hinter Bildern in anderem Format liegt dasselbe Bild weichgezeichnet.
function fotoquelle(k, klein) {
  const el = document.createElement("div");
  el.className = "foto";
  const hole = async () => {
    if (document.hidden && el.children.length) return;
    const neu = new Image();
    neu.alt = `Aktuelles Foto ${k.ort}: ${k.blick}`;
    neu.src = `${klein && k.klein || k.foto}?t=${Date.now()}`;
    try { await neu.decode(); } catch { return; }   // altes Bild bleibt stehen
    const alt = [...el.children];
    const blatt = document.createElement("figure");
    const grund = neu.cloneNode();
    grund.alt = "";
    grund.className = "grund";
    blatt.append(grund, neu);
    el.append(blatt);
    el.dispatchEvent(new Event("bild", { bubbles: true }));
    setTimeout(() => alt.forEach((b) => b.remove()), 1300);
  };
  el.uhr = setInterval(hole, k.takt * 1000);   // beendet leere()
  hole();
  return el;
}

function mjpegquelle(k) {
  const el = document.createElement("img");
  el.className = "mjpeg";
  el.alt = `Livebild ${k.ort}: ${k.blick}`;
  el.src = k.mjpeg;
  // Ob ein Dauerbild „load“ meldet, ist je nach Browser verschieden.
  const uhr = setInterval(() => {
    if (!el.naturalWidth) return;
    clearInterval(uhr);
    el.dispatchEvent(new Event("bild", { bubbles: true }));
  }, 200);
  setTimeout(() => clearInterval(uhr), 20000);
  return el;
}

function bildquelle(k, klein) {
  if (k.foto) return fotoquelle(k, klein);
  if (k.mjpeg) return mjpegquelle(k);
  if (!k.stream || !KANN_HLS) return rahmen(k);
  const v = document.createElement("video");
  v.muted = true;               // ohne Ton erlauben Browser den Selbststart
  v.autoplay = true;
  v.playsInline = true;
  v.setAttribute("aria-label", `Livestream ${k.ort}: ${k.blick}`);
  // Bei Fehlern zweimal neu versuchen, danach (oder wenn nach 12 Sekunden kein
  // Bild da ist) auf den Player des Betreibers ausweichen.
  let versuche = 0;
  const ausweichen = () => {
    clearTimeout(uhr);
    if (!v.isConnected) return;
    // Die Fotoshow fängt den Ausfall ab und nimmt lieber die nächste Kamera.
    if (!v.dispatchEvent(new Event("ausfall", { bubbles: true, cancelable: true }))) return;
    v.replaceWith(rahmen(k));
    stoppe(v);
  };
  const uhr = setTimeout(() => { if (v.readyState < 2) ausweichen(); }, 12000);
  v.addEventListener("error", () => {
    if (++versuche > 2) { ausweichen(); return; }
    setTimeout(() => { if (v.isConnected) v.src = k.stream; }, 1000);
  });
  v.src = k.stream;
  return v;
}

// Ein entferntes <video> lädt sonst im Hintergrund weiter.
function stoppe(v) { v.pause(); v.removeAttribute("src"); v.load(); }
function leere(el) {
  const videos = [...el.querySelectorAll("video")];
  el.querySelectorAll(".foto").forEach((f) => clearInterval(f.uhr));
  el.querySelectorAll(".mjpeg").forEach((b) => b.removeAttribute("src"));
  el.replaceChildren();
  videos.forEach(stoppe);
}

function quelle(k) {
  const a = document.createElement("a");
  a.href = k.seite; a.target = "_blank"; a.rel = "noopener";
  a.textContent = "Seite des Betreibers";
  return a;
}

KAMERAS.sort((a, b) => istFoto(a) - istFoto(b));

let nr = 0;
let alleAn = false;

function stand(text, an = false) {
  $("stand").textContent = text;
  $("stand").classList.toggle("an", an);
}

// Legt die Quelle als neue Schicht über die alte und blendet erst über, wenn
// sie ein Bild hat. So gibt es beim Wechsel kein schwarzes Loch.
function ladeBuehne(vorhanden) {
  const b = $("buehne");
  const sichtbar = [...b.querySelectorAll(".schicht.da")].pop();
  [...b.children].forEach((s) => { if (s !== sichtbar) { leere(s); s.remove(); } });
  const schicht = document.createElement("div");
  schicht.className = "schicht";
  const k = KAMERAS[nr];
  const el = vorhanden || bildquelle(k);
  schicht.append(el);
  b.append(schicht);
  b.classList.add("laedt");
  stand("Verbinde …");

  const da = () => {
    if (!schicht.isConnected || schicht.classList.contains("da")) return;
    clearTimeout(spaetestens);
    schicht.classList.add("da");
    b.classList.remove("laedt");
    const live = !!schicht.querySelector("video, .mjpeg");
    stand(live ? "Live" : istFoto(k) ? `Foto, ${k.neu}` : "Player des Betreibers", live);
    if (sichtbar) setTimeout(() => { leere(sichtbar); sichtbar.remove(); }, 950);
  };
  // load und playing steigen nicht auf, deshalb in der Fangphase lauschen. So
  // zählt auch der Player, der ein gescheitertes <video> ersetzt.
  schicht.addEventListener("load", da, true);
  schicht.addEventListener("playing", da, true);
  schicht.addEventListener("bild", da);
  const spaetestens = setTimeout(da, 15000);
  if (vorhanden) { el.play().catch(() => {}); da(); }
}

function zeige(i, vorhanden) {
  nr = (i + KAMERAS.length) % KAMERAS.length;
  const k = KAMERAS[nr];
  ladeBuehne(vorhanden);
  himmel(k.farben);
  $("ort").textContent = k.ort;
  $("blick").textContent = k.blick;
  $("voll-titel").textContent = k.ort;
  const titel = document.querySelector(".titel");
  titel.classList.remove("neu");
  void titel.offsetWidth;       // Neustart der Einblendung erzwingen
  titel.classList.add("neu");
  const text = k.stoerung || (k.tippen ? "Startet das Bild nicht von selbst, einmal darauf tippen." : "");
  $("hinweis").replaceChildren(text ? text + " " : "", quelle(k));
  [...$("auswahl").querySelectorAll("button")].forEach((b, j) => {
    if (j === nr) b.setAttribute("aria-current", "true"); else b.removeAttribute("aria-current");
  });
  merke(k.id);
  history.replaceState(null, "", "#" + k.id);
}

function himmel([a, b]) {
  document.body.style.setProperty("--a", a);
  document.body.style.setProperty("--b", b);
}

// Umgebungslicht: das laufende Bild winzig auf eine Leinwand malen, CSS macht
// daraus den weichen Schein. Nur Malen, kein Auslesen, daher ohne CORS.
// Bei fremden Playern geht das nicht, dort bleiben die Farben der Kamera.
const leinwand = $("licht");
const stift = leinwand.getContext("2d");
setInterval(() => {
  const v = alleAn ? null : [...$("buehne").querySelectorAll(".schicht.da:last-child :is(video, .mjpeg, .foto figure img)")].pop();
  const geht = !!v && (v.readyState >= 2 || v.naturalWidth > 0);
  leinwand.classList.toggle("an", geht);
  if (!geht || document.hidden) return;
  stift.globalAlpha = 0.14;     // neue Farben ziehen langsam ein
  stift.drawImage(v, 0, 0, leinwand.width, leinwand.height);
}, 120);

const RUHIG = matchMedia("(prefers-reduced-motion: reduce)");
function mitUebergang(tun) {
  if (!document.startViewTransition || RUHIG.matches) { tun(); return null; }
  return document.startViewTransition(tun);
}

// Ein laufendes <video> wandert mit, damit es nicht neu verbinden muss.
function nimmVideo(el) {
  const v = el?.querySelector("video");
  if (!v || v.readyState < 2) return undefined;
  v.remove();
  return v;
}

// Viele Kameras: Nur was zu sehen ist, lädt. Beim Hinausrollen wird geleert.
const waechter = new IntersectionObserver((liste) => {
  liste.forEach(({ target, isIntersecting }) => {
    if (!isIntersecting) leere(target);
    else if (!target.firstChild && target.isConnected) target.append(bildquelle(target.kamera, true));
  });
}, { rootMargin: "120px" });

function kachel(k, i, vorhanden) {
  const karte = document.createElement("article");
  const bild = document.createElement("div");
  bild.className = "bild";
  bild.kamera = k;
  if (vorhanden) { bild.append(vorhanden); vorhanden.play().catch(() => {}); }
  waechter.observe(bild);
  const gross = document.createElement("button");
  gross.type = "button";
  gross.textContent = istFoto(k) ? `${k.ort} · Foto` : k.ort;
  gross.setAttribute("aria-label", `${k.ort} groß zeigen`);
  // Tippen aufs Bild wirkt wie der Knopf (für die Tastatur reicht der Knopf).
  for (const e of [bild, gross]) e.addEventListener("click", () => ansicht(false, i, bild));
  karte.append(bild, gross);
  return karte;
}

function ansicht(alle, i = nr, bild = null) {
  if (bild) bild.style.viewTransitionName = "buehne";
  let ziel = null;
  const lauf = mitUebergang(() => {
    alleAn = alle;
    $("knopf-alle").setAttribute("aria-pressed", String(alle));
    $("knopf-einzeln").setAttribute("aria-pressed", String(!alle));
    // Die jeweils andere Ansicht leeren, sonst laufen ihre Streams unsichtbar weiter.
    if (alle) {
      const v = nimmVideo($("buehne").querySelector(".schicht.da:last-child"));
      leere($("buehne"));
      KAMERAS.forEach((k, j) => {
        if (k.stoerung) return;
        const karte = kachel(k, j, j === nr ? v : undefined);
        $("alle").append(karte);
        if (j === nr) { ziel = karte.firstChild; ziel.style.viewTransitionName = "buehne"; }
      });
      himmel(["#4a5fae", "#c9785a"]);
    } else {
      const v = nimmVideo(bild);
      waechter.disconnect();
      leere($("alle"));
      zeige(i, v);
      scrollTo(0, 0);
    }
    $("einzeln").hidden = alle;
    $("alle").hidden = !alle;
  });
  const fertig = () => { if (ziel) ziel.style.viewTransitionName = ""; };
  if (lauf) lauf.finished.finally(fertig); else fertig();
}

const gruppen = [["Livevideo", (k) => !istFoto(k)], ["Aktuelle Fotos", istFoto]].map(([name, passt]) => {
  const h = document.createElement("h3");
  h.textContent = name;
  const gitter = document.createElement("div");
  gitter.className = "gitter";
  $("auswahl").append(h, gitter);
  return { passt, gitter };
});

KAMERAS.forEach((k, i) => {
  const b = document.createElement("button");
  b.type = "button";
  const ort = document.createElement("strong");
  ort.textContent = k.ort;
  const blick = document.createElement("span");
  blick.textContent = k.stoerung ? "zurzeit ohne Bild" : k.blick;
  if (k.stoerung) b.className = "gestoert";
  b.style.setProperty("--ka", k.farben[0]);
  b.style.setProperty("--kb", k.farben[1]);
  b.append(ort, blick);
  b.addEventListener("click", () => { zeige(i); scrollTo({ top: 0, behavior: "smooth" }); });
  gruppen.find((g) => g.passt(k)).gitter.append(b);
});

EXTERN.forEach((k) => {
  const li = document.createElement("li");
  const a = quelle(k);
  a.textContent = k.ort;
  li.append(a, ` ${k.blick}`);
  $("extern").append(li);
});

// Bildschirmfüllend. Das iPhone kennt Vollbild nur für <video>, deshalb legt
// sich die Hülle per CSS über alles; wo es echtes Vollbild gibt, kommt es dazu.
const huelle = $("huelle");
const vollElement = () => document.fullscreenElement || document.webkitFullscreenElement;
function vollbild(an) {
  document.documentElement.classList.toggle("voll", an);
  if (an) {
    const geht = huelle.requestFullscreen || huelle.webkitRequestFullscreen;
    try { geht?.call(huelle)?.catch?.(() => {}); } catch { /* CSS genügt */ }
    $("voll-zu").focus({ preventScroll: true });
  } else {
    if (vollElement()) (document.exitFullscreen || document.webkitExitFullscreen).call(document);
    $("voll").focus({ preventScroll: true });
  }
}
const istVoll = () => document.documentElement.classList.contains("voll");
for (const e of ["fullscreenchange", "webkitfullscreenchange"]) {
  document.addEventListener(e, () => { if (!vollElement() && istVoll()) vollbild(false); });
}
$("voll").addEventListener("click", () => vollbild(true));
$("voll-zu").addEventListener("click", () => vollbild(false));
$("voll-zurueck").addEventListener("click", () => zeige(nr - 1));
$("voll-weiter").addEventListener("click", () => zeige(nr + 1));
$("buehne").addEventListener("click", () => {
  // Im Stromsparmodus startet das iPhone kein Video von selbst; der Tipp darf es.
  $("buehne").querySelector(".schicht:last-child video")?.play().catch(() => {});
  vollbild(!istVoll());
});
addEventListener("keydown", (e) => {
  if (!istVoll()) return;
  if (e.key === "Escape") vollbild(false);
  if (e.key === "ArrowLeft") zeige(nr - 1);
  if (e.key === "ArrowRight") zeige(nr + 1);
});
let wisch = null;
huelle.addEventListener("touchstart", (e) => { wisch = e.touches.length === 1 ? e.touches[0] : null; }, { passive: true });
huelle.addEventListener("touchend", (e) => {
  if (!wisch || !istVoll()) return;
  const x = e.changedTouches[0].clientX - wisch.clientX, y = e.changedTouches[0].clientY - wisch.clientY;
  wisch = null;
  if (Math.abs(x) > 60 && Math.abs(x) > 2 * Math.abs(y)) zeige(nr + (x < 0 ? 1 : -1));
});

$("zurueck").addEventListener("click", () => zeige(nr - 1));
$("weiter").addEventListener("click", () => zeige(nr + 1));
$("neu").addEventListener("click", () => ladeBuehne());
$("knopf-alle").addEventListener("click", () => { if (!alleAn) ansicht(true); });
$("knopf-einzeln").addEventListener("click", () => { if (alleAn) ansicht(false); });
addEventListener("hashchange", () => {
  const i = KAMERAS.findIndex((k) => k.id === location.hash.slice(1));
  if (i < 0) return;
  if (alleAn) ansicht(false, i); else zeige(i);
});

$("fassung").textContent = FASSUNG;
const start = [location.hash.slice(1), lies()].map((id) => KAMERAS.findIndex((k) => k.id === id)).find((i) => i >= 0);
zeige(start ?? 0);
