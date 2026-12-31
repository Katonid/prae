"use strict";
const FASSUNG = "1.0.1";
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

function bildquelle(k) {
  if (!k.stream || !KANN_HLS) return rahmen(k);
  const v = document.createElement("video");
  v.muted = true;               // ohne Ton erlauben Browser den Selbststart
  v.autoplay = true;
  v.playsInline = true;
  v.controls = true;
  v.setAttribute("aria-label", `Livestream ${k.ort}: ${k.blick}`);
  // Bei Fehlern zweimal neu versuchen, danach (oder wenn nach 12 Sekunden kein
  // Bild da ist) auf den Player des Betreibers ausweichen.
  let versuche = 0;
  const ausweichen = () => { clearTimeout(uhr); if (v.isConnected) { v.replaceWith(rahmen(k)); stoppe(v); } };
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
  el.replaceChildren();
  videos.forEach(stoppe);
}

function quelle(k) {
  const a = document.createElement("a");
  a.href = k.seite; a.target = "_blank"; a.rel = "noopener";
  a.textContent = "Seite des Betreibers";
  return a;
}

let nr = 0;
let alleAn = false;

function ladeBuehne() { leere($("buehne")); $("buehne").append(bildquelle(KAMERAS[nr])); }

function zeige(i) {
  nr = (i + KAMERAS.length) % KAMERAS.length;
  const k = KAMERAS[nr];
  ladeBuehne();
  $("ort").textContent = k.ort;
  $("blick").textContent = k.blick;
  const text = k.stoerung || (k.tippen ? "Startet das Bild nicht von selbst, einmal darauf tippen." : "");
  $("hinweis").replaceChildren(text ? text + " " : "", quelle(k));
  [...$("auswahl").children].forEach((b, j) => {
    if (j === nr) b.setAttribute("aria-current", "true"); else b.removeAttribute("aria-current");
  });
  merke(k.id);
  history.replaceState(null, "", "#" + k.id);
}

function ansicht(alle) {
  alleAn = alle;
  $("knopf-alle").setAttribute("aria-pressed", String(alle));
  $("knopf-einzeln").setAttribute("aria-pressed", String(!alle));
  $("einzeln").hidden = alle;
  $("alle").hidden = !alle;
  // Die jeweils andere Ansicht leeren, sonst laufen ihre Streams unsichtbar weiter.
  if (alle) {
    leere($("buehne"));
    $("alle").replaceChildren(...KAMERAS.map((k, i) => {
      if (k.stoerung) return null;
      const karte = document.createElement("article");
      const bild = document.createElement("div");
      bild.className = "bild";
      bild.append(bildquelle(k));
      const gross = document.createElement("button");
      gross.type = "button";
      gross.textContent = k.ort;
      gross.setAttribute("aria-label", `${k.ort} groß zeigen`);
      gross.addEventListener("click", () => { nr = i; ansicht(false); scrollTo(0, 0); });
      karte.append(bild, gross);
      return karte;
    }).filter(Boolean));
  } else {
    leere($("alle"));
    zeige(nr);
  }
}

KAMERAS.forEach((k, i) => {
  const b = document.createElement("button");
  b.type = "button";
  const ort = document.createElement("strong");
  ort.textContent = k.ort;
  const blick = document.createElement("span");
  blick.textContent = k.stoerung ? "zurzeit ohne Bild" : k.blick;
  if (k.stoerung) b.className = "gestoert";
  b.append(ort, blick);
  b.addEventListener("click", () => { zeige(i); scrollTo({ top: 0, behavior: "smooth" }); });
  $("auswahl").append(b);
});

EXTERN.forEach((k) => {
  const li = document.createElement("li");
  const a = quelle(k);
  a.textContent = k.ort;
  li.append(a, ` ${k.blick}`);
  $("extern").append(li);
});

$("zurueck").addEventListener("click", () => zeige(nr - 1));
$("weiter").addEventListener("click", () => zeige(nr + 1));
$("neu").addEventListener("click", ladeBuehne);
$("knopf-alle").addEventListener("click", () => { if (!alleAn) ansicht(true); });
$("knopf-einzeln").addEventListener("click", () => { if (alleAn) ansicht(false); });
addEventListener("hashchange", () => {
  const i = KAMERAS.findIndex((k) => k.id === location.hash.slice(1));
  if (i >= 0) { nr = i; ansicht(false); }
});

$("fassung").textContent = FASSUNG;
const start = [location.hash.slice(1), lies()].map((id) => KAMERAS.findIndex((k) => k.id === id)).find((i) => i >= 0);
zeige(start ?? 0);
