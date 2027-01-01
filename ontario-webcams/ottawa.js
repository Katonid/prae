// Kameraliste „Ottawa & Gatineau“ der App „Webcams live“. Aufbau und Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
// Gezählt wird nach der Kameranummer („number“), nicht nach der Kennung („id“) der Stadtliste.
const STADT = (nr) => ({ foto: `https://traffic.ottawa.ca/camera?id=${nr}`, takt: 30, neu: "alle 30 Sekunden neu", seite: "https://traffic.ottawa.ca/en/traffic-map" });
const GATINEAU = "Gatineau und der Fluss";

const KAMERAS = [
  { id: "ot-stadion", farben: ["#5a5f88", "#c89088"], ort: "Ottawa, Lansdowne", blick: "Stadion und Hochhäuser", ...YT("lLYosWv_AwQ") },
  { id: "ot-rundblick", farben: ["#4f5a80", "#b8b0b8"], ort: "Ottawa, Rundblick", blick: "Über Fluss und Parkway zur Stadt", ...YT("ygedW8Q-pOc") },
  { id: "ot-algonquin", farben: ["#56688c", "#b0b8c8"], ort: "Algonquin Park", blick: "Wälder und Seen westlich von Ottawa", ...YT("QX9OfclWZuM") },

  { id: "ot-parlament", farben: ["#6a5a80", "#d8b090"], ort: "Parliament Hill", blick: "Parlament mit Peace Tower",
    foto: "https://www.tpsgc-pwgsc.gc.ca/citeparlementaire-parliamentaryprecinct/newhillcam.jpg", takt: 60, neu: "jede Minute neu",
    seite: "https://www.canada.ca/en/public-services-procurement/services/infrastructure-buildings/parliamentary-precinct/camera.html" },
  { id: "ot-laurier", farben: ["#70608c", "#e0b898"], ort: "Château Laurier", blick: "Wellington Street und Confederation Square", ...STADT(397) },
  { id: "ot-elgin", farben: ["#7a5a68", "#d8b8a0"], ort: "Elgin Street", blick: "Blick zum Parlament", ...STADT(34) },
  { id: "ot-wellington", farben: ["#6a6280", "#c8b0a0"], ort: "Wellington Street", blick: "Direkt vor dem Parlament", ...STADT(58) },
  { id: "ot-sussex", farben: ["#7a5048", "#c8b0b0"], ort: "Sussex Drive", blick: "Am ByWard Market", ...STADT(56) },
  { id: "ot-rideau", farben: ["#8a4a50", "#d8b8a8"], ort: "Rideau Street", blick: "Geschäfte und Busse in der Innenstadt", ...STADT(38) },
  { id: "ot-hogsback", farben: ["#56688c", "#d0c0b0"], ort: "Hog's Back", blick: "Brücke am Rideaukanal", ...STADT(294) },

  { id: "ga-hull", gruppe: GATINEAU, farben: ["#4f6488", "#c0a898"], ort: "Gatineau, Hull", blick: "Rue Eddy und Boulevard Alexandre-Taché", ...STADT(55) },
  { id: "ga-champlain", gruppe: GATINEAU, farben: ["#58709c", "#c8b0a8"], ort: "Champlain-Brücke", blick: "Über den Ottawa", ...STADT(248) },
  { id: "ga-champlain-sued", gruppe: GATINEAU, farben: ["#506890", "#b8a8a8"], ort: "Champlain-Brücke, Süd", blick: "Richtung Gatineau, dahinter die Hügel", ...STADT(249) },
  { id: "ga-sussex-fluss", gruppe: GATINEAU, farben: ["#5a6084", "#c8a898"], ort: "Sussex Drive am Fluss", blick: "Zwischen Gatineau und Parlament", ...STADT(214) },
  { id: "ga-parkway", gruppe: GATINEAU, farben: ["#5a6c94", "#c8b8a8"], ort: "Kichi Zībī Mīkan", blick: "Uferstraße mit Kriegsmuseum und Parlament", ...STADT(232) },
  { id: "ga-booth", gruppe: GATINEAU, farben: ["#58688c", "#b8b0b0"], ort: "LeBreton Flats", blick: "Uferstraße gegenüber von Gatineau", ...STADT(49) },
];

const EXTERN = [
  { ort: "Québec 511", blick: "Brücken und Autobahnen in Gatineau", seite: "https://www.quebec511.info/en/Carte/Default.aspx" },
  { ort: "Camp Fortune", blick: "Skigebiet im Gatineau-Park", seite: "https://campfortune.com/en/webcam/" },
];
