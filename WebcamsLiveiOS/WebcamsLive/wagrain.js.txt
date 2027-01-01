// Kameraliste „Wagrain & Flachau“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FOTOWEBCAM = (name) => ({ foto: `https://www.foto-webcam.eu/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.eu/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.eu/webcam/${name}/` });
const PANOMAX = (nr, seite) => ({ foto: `https://live-image.panomax.com/cams/${nr}/recent_hd.jpg`, klein: `https://live-image.panomax.com/cams/${nr}/recent_reduced.jpg`,
  rundblick: true, takt: 300, neu: "etwa alle 10 Minuten neu", seite });
const SHUTTLE = (nr) => ({ foto: `https://api.shuttleberg.com/api/v1/webcams/cam${nr}.jpg`, takt: 300, neu: "tagsüber neu", seite: "https://www.shuttleberg.com/de/info-service/webcams/" });
const WAGRAIN = "Wagrain & Kleinarl", FLACHAU = "Flachau & Flachauwinkl", JOHANN = "St. Johann & Alpendorf", UMGEBUNG = "Umgebung";

const KAMERAS = [
  { id: "wa-kleinarl", gruppe: WAGRAIN, farben: ["#54608c", "#e0c4a4"], ort: "Kleinarl", blick: "Ortsblick vom Gästehaus Emmi",
    foto: "https://www.emmi.at/~webcam/~webcam/emmi.jpg", takt: 300, neu: "mehrmals je Stunde neu", seite: "https://www.emmi.at/" },
  { id: "wa-lumberjack", gruppe: WAGRAIN, farben: ["#6a649c", "#dcc8dc"], ort: "Kleinarl, Lumberjack", blick: "Zur Ennskraxn und zum Talschluss", ...SHUTTLE(5) },
  { id: "wa-grafenberg", gruppe: WAGRAIN, farben: ["#4464a4", "#c8d4ec"], ort: "Wagrain, Grafenberg", blick: "Bergstation und Tennengebirge", ...FERATEL(5292) },
  { id: "wa-mozart", gruppe: WAGRAIN, farben: ["#3c62a8", "#d0dcf0"], ort: "Wagrain, Flying Mozart", blick: "Rundblick von der Bergstation", ...PANOMAX(4296, "https://snow-space.panomax.com/flying-mozart") },

  { id: "fl-achterjet", gruppe: FLACHAU, farben: ["#4868a4", "#d0daec"], ort: "Flachau, Achterjet", blick: "Pisten an der Bergstation", ...FERATEL(5216) },
  { id: "fl-sunshine", gruppe: FLACHAU, farben: ["#6a5c88", "#f0c8a0"], ort: "Flachauwinkl, Sunshine Shuttle", blick: "Auf die Familienpiste", ...SHUTTLE(2) },
  { id: "fl-chillhouse", gruppe: FLACHAU, farben: ["#565c84", "#e0d0c4"], ort: "Flachauwinkl, Absolut Park", blick: "Vom ChillHouse zum Talschluss", ...SHUTTLE(1) },
  { id: "fl-powder", gruppe: FLACHAU, farben: ["#5a648c", "#dcd8dc"], ort: "Flachauwinkl, Powder Shuttle", blick: "Bergstation und Snowpark", ...SHUTTLE(3) },
  { id: "fl-absolut", gruppe: FLACHAU, farben: ["#2f5cb0", "#b8ccf0"], ort: "Flachauwinkl, Absolut Shuttle", blick: "Zur Ennskraxn und zum Faulkogel", ...SHUTTLE(4) },

  { id: "jo-gernkogel-nord", gruppe: JOHANN, farben: ["#3e4f84", "#f0c890"], ort: "St. Johann im Pongau", blick: "Von der Buchau-Hütte über Stadt und Salzachtal", ...FOTOWEBCAM("gernkogel") },
  { id: "jo-gernkogel", gruppe: JOHANN, farben: ["#4a5e98", "#dcd0cc"], ort: "Alpendorf, Gernkogel", blick: "Skigebiet vom Gipfel", ...FERATEL(5285) },
  { id: "jo-snowpark", gruppe: JOHANN, farben: ["#465a94", "#e4d0b0"], ort: "Alpendorf, Snowpark", blick: "Rundblick über die Pisten", ...PANOMAX(9110, "https://snow-space.panomax.com/snowpark") },

  { id: "um-zauchensee-ort", gruppe: UMGEBUNG, farben: ["#4c5c8c", "#ecc890"], ort: "Zauchensee", blick: "Rundblick vom Rosskopf auf den Ort", ...PANOMAX(1599, "https://2365.panomax.com/") },
  { id: "um-weltcuparena", gruppe: UMGEBUNG, farben: ["#5a5480", "#e8c498"], ort: "Zauchensee, Weltcuparena", blick: "Zielhang im Talschluss", ...FERATEL(5272) },
  { id: "um-gamskogel", gruppe: UMGEBUNG, farben: ["#4466a4", "#ccd8ec"], ort: "Zauchensee, Gamskogel", blick: "An der Gamskogelhütte", ...FERATEL(5270) },
  { id: "um-hohenwerfen", gruppe: UMGEBUNG, farben: ["#5c4c68", "#f0c070"], ort: "Burg Hohenwerfen", blick: "Festung über dem Salzachtal", ...FERATEL(5001) },
  { id: "um-hochkoenig", gruppe: UMGEBUNG, farben: ["#46588c", "#dcd0cc"], ort: "Hochkönig", blick: "Vom Matrashaus, 2941 Meter", ...FOTOWEBCAM("hochkoenig") },
];

const EXTERN = [
  { ort: "Wagrain, Ortspanorama", blick: "Nur auf der Seite des Betreibers", seite: "https://www.wagrain24.at/webcam-wagrain-ortspanorama/" },
  { ort: "Wagrain, Zentrum", blick: "Nur auf der Seite des Betreibers", seite: "https://www.wagrain24.at/webcam-wagrain-zentrum/" },
];
