// Kameraliste „Köln“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FOTOWEBCAM = (name) => ({ foto: `https://www.foto-webcam.eu/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.eu/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.eu/webcam/${name}/` });
const FLUGHAFEN = (kennung) => ({ stream: `https://stream-5gw.1000eyes.de/cupertino/${kennung}.stream/playlist.m3u8`,
  seite: "https://www.koeln-bonn-airport.de/fluggaeste/flughafen-erleben/webcams.html" });
const PLATZ = (nr) => ({ foto: `https://assets.koeln.de/stadtinfo/verkehr/webcams/live/verkehrscam-${nr}.jpg`, takt: 180, neu: "etwa alle 10 Minuten neu",
  seite: "https://www.koeln.de/verkehr/verkehrskameras/" });
const BILD = (foto, seite, takt = 60, neu = "etwa jede Minute neu") => ({ foto, takt, neu, seite });
const FLUG = "Flughafen Köln/Bonn", PLAETZE = "Plätze & Brücken", UMLAND = "Bonn & Umgebung";

const KAMERAS = [
  { id: "kl-rhein", farben: ["#54507c", "#f0a890"], ort: "Dom und Rhein", blick: "Vom Lanxess-Turm über Altstadt und Hohenzollernbrücke", ...BILD("https://g0.ipcamlive.com/player/snapshot.php?alias=towercamcologne", "https://towercam.cologne/") },
  { id: "kl-hohenzollern", farben: ["#3f4f88", "#e8b8a0"], ort: "Hohenzollernbrücke", blick: "Vom Hyatt Regency auf Brücke und Dom", ...FERATEL(3275) },
  { id: "kl-domcam", farben: ["#6a5a84", "#f4d0a0"], ort: "Kölner Dom, WDR-Domcam", blick: "Vom Dach des WDR-Archivhauses", ...BILD("https://www.wdr.de/themen/global/webcams/domcam/domcam_960_live.jpg", "https://www1.wdr.de/domcam102.html") },

  { id: "kl-flug-terminal1", gruppe: FLUG, farben: ["#4a5a94", "#e8b0a0"], ort: "Terminal 1", blick: "Vorfeld und Tower", ...FLUGHAFEN("cgnE37062") },
  { id: "kl-flug-terminal2", gruppe: FLUG, farben: ["#54608c", "#d8c8b8"], ort: "Terminal 2", blick: "Flugzeuge auf dem Vorfeld", ...FLUGHAFEN("cgn3B87AE") },
  { id: "kl-flug-fracht", gruppe: FLUG, farben: ["#5a5084", "#f0b080"], ort: "Frachtflughafen", blick: "Frachtmaschinen vor den Hallen", ...FLUGHAFEN("cgnCDB73A") },

  { id: "kl-neumarkt", gruppe: PLAETZE, farben: ["#6a5a84", "#f0c088"], ort: "Neumarkt", blick: "Stadtbahn und Einkaufsstraße", ...PLATZ("02") },
  { id: "kl-rudolfplatz", gruppe: PLAETZE, farben: ["#7a5a80", "#e8b098"], ort: "Rudolfplatz", blick: "An den Kölner Ringen", ...PLATZ("03") },
  { id: "kl-barbarossaplatz", gruppe: PLAETZE, farben: ["#54608c", "#e8a878"], ort: "Barbarossaplatz", blick: "Straßenbahnen am Platz", ...PLATZ("05") },
  { id: "kl-christophstrasse", gruppe: PLAETZE, farben: ["#4a5a94", "#d8b8a0"], ort: "Christophstraße", blick: "Kreuzung mit den Ringen", ...PLATZ("12") },
  { id: "kl-ebertplatz", gruppe: PLAETZE, farben: ["#5a5484", "#e0b080"], ort: "Ebertplatz", blick: "Nördliches Ende der Ringe", ...PLATZ("14") },
  { id: "kl-deutzer-bruecke", gruppe: PLAETZE, farben: ["#3f5f9c", "#c8d4ec"], ort: "Deutzer Brücke", blick: "Stadtbahn und Auffahrt über den Rhein", ...PLATZ("20") },
  { id: "kl-arena", gruppe: PLAETZE, farben: ["#8a5a5a", "#f0b890"], ort: "Deutz, an der Arena", blick: "Opladener Straße und Bahnbrücke", ...PLATZ("11") },
  { id: "kl-muelheim", gruppe: PLAETZE, farben: ["#35588f", "#c4d0e8"], ort: "Mülheimer Brücke", blick: "Haltestelle und Brückenkopf", ...PLATZ("13") },

  { id: "kl-drachenfels", gruppe: UMLAND, farben: ["#3c4a80", "#b8b8d8"], ort: "Königswinter, Drachenfels", blick: "Burgruine über dem Rhein", ...FERATEL(3303) },
  { id: "kl-bonn", gruppe: UMLAND, farben: ["#35588f", "#c4d0e8"], ort: "Bonn", blick: "Rhein und Friedrich-Ebert-Brücke", ...FOTOWEBCAM("wetteronline-bonn") },
  { id: "kl-bornheim", gruppe: UMLAND, farben: ["#4a5a94", "#d8c0b0"], ort: "Bornheim", blick: "Über die Felder nach Alfter", ...FOTOWEBCAM("wetteronline-bornheim") },
  { id: "kl-bergischgladbach", gruppe: UMLAND, farben: ["#54608c", "#f0c890"], ort: "Bergisch Gladbach", blick: "Konrad-Adenauer-Platz mit St. Laurentius", ...BILD("https://www.bergischgladbach.de/img/upload/webcam/current.jpg", "https://www.bergischgladbach.de/webcam.aspx", 180, "alle paar Minuten neu") },
  { id: "kl-monheim", gruppe: UMLAND, farben: ["#4a6090", "#c8ccd8"], ort: "Monheim am Rhein", blick: "Livevideo, wechselnde Blicke über die Stadt", ...YT("3ewiL8c-qaw") },
];
const EXTERN = [
  { ort: "Köln, KölnTurm", blick: "Livevideo zum Dom und über den Rhein", seite: "https://www.wetter.com/hd-live-webcams/deutschland/koeln-koelnturm/5977288734b55/" },
  { ort: "Bonn, Kennedybrücke", blick: "Livevideo vom Rhein", seite: "https://www.wetter.com/hd-live-webcams/deutschland/bonn-kennedybruecke/534d43b0bb260/" },
  { ort: "Düsseldorf, Burgplatz", blick: "Livevideo vom Rheinufer", seite: "https://www.wetter.com/hd-live-webcams/deutschland/duesseldorf-burgplatz-am-rheinufer/663109f6de7ede301c043375/" },
  { ort: "Wuppertal", blick: "Livevideo über Stadt und Schwebebahn", seite: "https://www.wetter.com/hd-live-webcams/deutschland/wuppertal-bergisches-land-barmenia/533fc33ade0d3/" },
];
