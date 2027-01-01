// Kameraliste „Kingston & Picton“ der App „Webcams live“. Aufbau und Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const MTO = (nr, neu = "alle paar Minuten neu") => ({ foto: `https://511on.ca/map/Cctv/${nr}`, takt: 60, neu, seite: "https://511on.ca/cctv" });
const STADT = (id, neu = "alle 30 Sekunden neu") => ({ foto: `https://relay.ozolio.com/pub.api?cmd=poster&oid=${id}`, takt: 30, neu,
  seite: "https://www.cityofkingston.ca/news-and-notices/webcams/" });
const PICTON = "Picton und Umgebung", INSELN = "Tausend Inseln";

const KAMERAS = [
  { id: "ki-markt", farben: ["#5a6488", "#e0c098"], ort: "Springer Market Square", blick: "Rathaus von Kingston, im Winter mit Eisbahn", ...STADT("CID_YYOS00000071") },
  { id: "ki-confederation", farben: ["#4f6690", "#c8c0a8"], ort: "Confederation Park", blick: "Bogen, Jachthafen und Shoal Tower", ...STADT("CID_BHCF000008CC") },
  { id: "ki-breakwater", farben: ["#3a5c98", "#d8c8a8"], ort: "Breakwater Park", blick: "Gord-Edgar-Downie-Pier am Ontariosee", ...STADT("CID_JPAO000007F0") },
  { id: "ki-richardson", farben: ["#4a6aa8", "#d0a898"], ort: "Richardson Beach", blick: "Badestelle mit Blick auf den See", ...STADT("CID_QTGQ00001565") },
  { id: "ki-portsmouth", farben: ["#48689c", "#e0c8a8"], ort: "Olympiahafen", blick: "Portsmouth Olympic Harbour", ...STADT("CID_FBGO000008C7") },
  { id: "ki-waaban", farben: ["#5a6a88", "#c0b0b0"], ort: "Waaban Crossing", blick: "Brücke über den Cataraqui", ...STADT("CID_NWHO00001754", "alle paar Minuten neu") },
  { id: "ki-wolfe-dawson", farben: ["#3f649c", "#d0b070"], ort: "Wolfe Island, Dawson Point", blick: "Fähranleger mit Kingston am Horizont", ...MTO(1422) },
  { id: "ki-wolfe-marysville", farben: ["#4a6a98", "#c8b080"], ort: "Wolfe Island, Hafen", blick: "Fähranleger Marysville", ...MTO(1418) },
  { id: "ki-marysville", farben: ["#5f6a90", "#d8b088"], ort: "Marysville", blick: "Hauptstraße auf Wolfe Island", ...MTO(1419) },

  { id: "pi-glenora-see", gruppe: PICTON, farben: ["#5a7098", "#b89878"], ort: "Glenora", blick: "Straße an der Picton Bay, östlich von Picton", ...MTO(1366) },
  { id: "pi-glenora-faehre", gruppe: PICTON, farben: ["#58688c", "#c0a080"], ort: "Glenora, Fähre", blick: "Wartespur am Fähranleger", ...MTO(1368) },
  { id: "pi-adolphustown", gruppe: PICTON, farben: ["#4f688c", "#b0a090"], ort: "Adolphustown", blick: "Anderes Ufer der Glenora-Fähre", ...MTO(1370) },
  { id: "pi-bloomfield", gruppe: PICTON, farben: ["#5a74a8", "#c8a870"], ort: "Bloomfield", blick: "Landstraße durch Prince Edward County", ...MTO(336, "etwa alle 20 Minuten neu") },
  { id: "pi-sandhurst", gruppe: PICTON, farben: ["#48689c", "#d8b878"], ort: "Sandhurst", blick: "Loyalist Parkway direkt am Ontariosee", ...MTO(312, "etwa alle 20 Minuten neu") },
  { id: "pi-sandhurst-west", gruppe: PICTON, farben: ["#50709c", "#c8a878"], ort: "Sandhurst, Uferstraße", blick: "Loyalist Parkway, Gegenrichtung", ...MTO(314, "etwa alle 20 Minuten neu") },

  { id: "in-alexandria-steg", gruppe: INSELN, farben: ["#4f6cac", "#e8b888"], ort: "Alexandria Bay, Steg", blick: "Hafen am Sankt-Lorenz-Strom, US-Seite", ...YT("axLKjpzRcsI") },
  { id: "in-alexandria-fluss", gruppe: INSELN, farben: ["#5070b8", "#e0c8a0"], ort: "Alexandria Bay, Fluss", blick: "Blick auf die Tausend Inseln", ...YT("kO0yI7PA1yA") },
];

const EXTERN = [];
