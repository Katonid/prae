// Kameraliste „Berchtesgaden & Salzburg“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const BLICKFIX = (server, kamera) => ({ stream: `https://stream0${server}.blickfix.com/${kamera}/1080p.m3u8` });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FOTOWEBCAM = (name) => ({ foto: `https://www.foto-webcam.eu/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.eu/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.eu/webcam/${name}/` });
const PANOMAX = (nr, seite) => ({ foto: `https://live-image.panomax.com/cams/${nr}/recent_hd.jpg`, klein: `https://live-image.panomax.com/cams/${nr}/recent_reduced.jpg`,
  rundblick: true, takt: 300, neu: "etwa alle 10 Minuten neu", seite });
const BGD = "Berchtesgaden & Königssee", RAMSAU = "Ramsau & Bischofswiesen", REICHENHALL = "Bad Reichenhall",
  SALZBURG = "Salzburg", TENNENGAU = "Hallein & Golling";

const KAMERAS = [
  { id: "bg-edelweiss", farben: ["#8a6a3a", "#f0c070"], ort: "Berchtesgaden, Ortsmitte", blick: "Vom Hotel Edelweiss über den Markt", ...BLICKFIX(2, "BI08CAM01"),
    seite: "https://www.blickfix.eu/live-streams/livestream-webcam-in-berchtesgaden-am-hotel-edelweiss/" },
  { id: "bg-schoenau", farben: ["#3f5f9c", "#c8d4ec"], ort: "Schönau am Königssee", blick: "Zum Hohen Göll, Brett und Jenner", ...BLICKFIX(1, "BI02CAM04"),
    seite: "https://www.blickfix.eu/live-streams/livestream-webcam-in-schoenau-am-koenigssee-bayern/" },
  { id: "bg-zechmeisterlehen", farben: ["#4a5a94", "#d8b8a0"], ort: "Schönau, Zechmeisterlehen", blick: "Vom Wellnesshotel zu den Bergen am Königssee", ...BLICKFIX(2, "BI10CAM01"),
    seite: "https://www.blickfix.eu/live-streams/livestream-webcam-in-schoenau-am-wellnesshotel-zechmeisterlehen/" },
  { id: "bg-allweglehen", farben: ["#5a5484", "#e0b080"], ort: "Berchtesgaden, Allweglehen", blick: "Vom Campingplatz über das Tal", ...BLICKFIX(2, "BI01CAM02"),
    seite: "https://www.blickfix.eu/live-streams/livestream-webcam-am-campingplatz-allweglehen-in-bayern-berchtesgaden/" },

  { id: "bg-lockstein", gruppe: BGD, farben: ["#6a5a84", "#f0c088"], ort: "Berchtesgaden, Lockstein", blick: "Auf Stiftskirche und Königliches Schloss", ...FERATEL(3007) },
  { id: "bg-windbeutelbaron", gruppe: BGD, farben: ["#3f5a94", "#e0c0a8"], ort: "Obersalzberg", blick: "Über Berchtesgaden zum Watzmann", ...FOTOWEBCAM("windbeutelbaron") },
  { id: "bg-kehlstein", gruppe: BGD, farben: ["#4a64a8", "#c8d0e8"], ort: "Kehlstein", blick: "Panorama vom Kehlsteinhaus", ...FERATEL(3003) },
  { id: "bg-jenner-berg", gruppe: BGD, farben: ["#3f6ab0", "#d0dcf0"], ort: "Jenner, Bergstation", blick: "Alpenpanorama über dem Königssee", ...FERATEL(3009) },
  { id: "bg-jennerbahn", gruppe: BGD, farben: ["#466aa8", "#b8c8e8"], ort: "Jennerbahn", blick: "Zum Jennergipfel und den Nachbarbergen", ...FERATEL(3004) },
  { id: "bg-jenner-ost", gruppe: BGD, farben: ["#54608c", "#d8c8b8"], ort: "Jenner, Ostblick", blick: "Zum Hohen Brett", ...FOTOWEBCAM("jenner-ost") },
  { id: "bg-stahlhaus", gruppe: BGD, farben: ["#4f5f90", "#d0d4e4"], ort: "Carl-von-Stahl-Haus", blick: "Vom Torrener Joch ins Hagengebirge", ...FOTOWEBCAM("stahlhaus") },
  { id: "bg-funtenseetauern", gruppe: BGD, farben: ["#35588f", "#c4d0e8"], ort: "Funtenseetauern", blick: "Hoch über dem Königssee nach Norden", ...FOTOWEBCAM("funtenseetauern") },
  { id: "bg-funtensee", gruppe: BGD, farben: ["#5a6a98", "#dcd8dc"], ort: "Funtensee", blick: "Am Kärlingerhaus, bekannt als Kälteloch", ...FOTOWEBCAM("funtensee") },
  { id: "bg-stoehrhaus", gruppe: BGD, farben: ["#4a5c94", "#d4c8c8"], ort: "Untersberg, Stöhrhaus", blick: "Über Berchtesgaden nach Süden", ...FOTOWEBCAM("stoehrhaus") },
  { id: "bg-rossfeld", gruppe: BGD, farben: ["#3f66a4", "#c8d8ec"], ort: "Rossfeld", blick: "Rundblick von der Panoramastraße", ...PANOMAX(1028, "https://rossfeld.panomax.com/") },
  { id: "bg-rossfeld-lift", gruppe: BGD, farben: ["#4f6498", "#d8dcea"], ort: "Rossfeld, Skilift", blick: "Piste am Großen Lift",
    foto: "https://webcam.rossfeld.info/webcam/rossfeld2.jpg", takt: 300, neu: "etwa alle 15 Minuten neu", seite: "https://www.rossfeld.info/" },
  { id: "bg-kaelberstein", gruppe: BGD, farben: ["#54507c", "#d8b898"], ort: "Kälberstein", blick: "Vom Oberkälberstein über Berchtesgaden",
    foto: "https://oberkaelberstein.de/webcam/oberkaelberstein.jpg", takt: 300, neu: "etwa alle 15 Minuten neu", seite: "https://oberkaelberstein.de/" },
  { id: "bg-toni-lenz", gruppe: BGD, farben: ["#46508a", "#c8c4d8"], ort: "Untersberg, Toni-Lenz-Hütte", blick: "Aus der Höhe ins Salzachtal",
    foto: "https://www.rauter-it.at/webcam-upload/tonilenz/tonilenz.jpg", takt: 60, neu: "jede Minute neu", seite: "https://www.rauter-it.at/webcam-upload/tonilenz/webcam3.html" },

  { id: "bg-ramsau-kirche", gruppe: RAMSAU, farben: ["#7a5048", "#f0c080"], ort: "Ramsau, Kirche", blick: "St. Sebastian an der Ramsauer Ache",
    foto: "https://www.ramsau.de/webcam/ramsau-kirche.jpg", takt: 60, neu: "jede Minute neu", seite: "https://www.ramsau.de/" },
  { id: "bg-hintersee", gruppe: RAMSAU, farben: ["#3a5a90", "#e4b890"], ort: "Ramsau, Hintersee", blick: "Über den See zum Hochkalter",
    foto: "https://www.terra-hd.com/hintersee/img/current/1920.jpg", klein: "https://www.terra-hd.com/hintersee/img/current/1200.jpg", takt: 300, neu: "mehrmals je Stunde neu", seite: "https://www.terra-hd.com/hintersee/" },
  { id: "bg-vorderloiplsau", gruppe: RAMSAU, farben: ["#465c94", "#dcc4b0"], ort: "Ramsau, Loipl", blick: "Zum Hochkalter und zur Reiteralm", ...FOTOWEBCAM("vorderloiplsau") },
  { id: "bg-hochschwarzeck", gruppe: RAMSAU, farben: ["#4f5ca0", "#ccd0ec"], ort: "Ramsau, Hochschwarzeck", blick: "Skigebiet und Bergpanorama", ...FERATEL(3006) },
  { id: "bg-goetschen", gruppe: RAMSAU, farben: ["#5468a0", "#dce0ee"], ort: "Bischofswiesen, Götschen", blick: "Skihang an der Talstation", ...FERATEL(3345) },

  { id: "bg-hochstaufen", gruppe: REICHENHALL, farben: ["#3c5490", "#f0c48c"], ort: "Bad Reichenhall", blick: "Vom Hochstaufen auf die Stadt", ...FOTOWEBCAM("hochstaufen") },
  { id: "bg-predigtstuhl", gruppe: REICHENHALL, farben: ["#4666a4", "#c8d4ec"], ort: "Predigtstuhl", blick: "Bergstation der alten Seilbahn", ...FERATEL(3180) },
  { id: "bg-predigtstuhl-tal", gruppe: REICHENHALL, farben: ["#44508c", "#d8b0a0"], ort: "Predigtstuhl, Talblick", blick: "Hinunter auf Bad Reichenhall", ...FERATEL(3182) },
  { id: "bg-rupertustherme", gruppe: REICHENHALL, farben: ["#3f6a9c", "#e0b8a0"], ort: "RupertusTherme", blick: "Außenbecken vor den Bergen", ...FERATEL(3085) },
  { id: "bg-hoegl", gruppe: REICHENHALL, farben: ["#6a5c98", "#d8c4dc"], ort: "Anger, Högl", blick: "Über den Rupertiwinkel", ...FERATEL(3005) },

  { id: "sa-mirabell", gruppe: SALZBURG, farben: ["#7a5a50", "#f4cc88"], ort: "Salzburg, Mirabell", blick: "Über den Garten zu Dom und Festung", ...FERATEL(5281) },
  { id: "sa-moenchsberg", gruppe: SALZBURG, farben: ["#5a4f80", "#f0c090"], ort: "Salzburg, Altstadt", blick: "Vom Mönchsberg zur Festung Hohensalzburg", ...FERATEL(5282) },
  { id: "sa-moderne", gruppe: SALZBURG, farben: ["#54588c", "#e8bc8c"], ort: "Salzburg, Mönchsberg", blick: "Rundblick vom Museum der Moderne", ...PANOMAX(3159, "https://salzburg.panomax.com/mdm") },
  { id: "sa-festungsbahn", gruppe: SALZBURG, farben: ["#605484", "#dcb090"], ort: "Salzburg, Festungsbahn", blick: "Rundblick von der Festung", ...PANOMAX(913, "https://festungsbahn.panomax.com/") },
  { id: "sa-gaisberg", gruppe: SALZBURG, farben: ["#3f5c9c", "#e0c4a8"], ort: "Gaisberg", blick: "Rundblick vom Salzburger Hausberg", ...PANOMAX(2227, "https://gaisberg.panomax.com/") },
  { id: "sa-untersberg", gruppe: SALZBURG, farben: ["#4668a8", "#ccd8ec"], ort: "Untersberg, Geiereck", blick: "Rundblick vom Gipfelkreuz",
    foto: "https://untersbergbahn.panocloud.webcam/panorama1.jpg", rundblick: true, takt: 300, neu: "etwa alle 15 Minuten neu", seite: "https://untersbergbahn.panocloud.webcam/" },
  { id: "sa-hochstaufen", gruppe: SALZBURG, farben: ["#465084", "#f0c890"], ort: "Salzburg aus der Ferne", blick: "Vom Hochstaufen nach Osten", ...FOTOWEBCAM("salzburg") },

  // Gibt es nur ohne HTTPS; die App hat dafür eine Ausnahme (Info.plist).
  { id: "te-hallein", gruppe: TENNENGAU, farben: ["#48609c", "#dcc0a8"], ort: "Hallein, Dürrnberg", blick: "Vom Zinkenkogel über Hallein nach Salzburg",
    foto: "http://skyone.at/template/images/webcam/upcam01.jpg", takt: 300, neu: "mehrmals je Stunde neu", seite: "https://xn--zinkenstberl-klb.at/webcam/" },
  { id: "te-golling", gruppe: TENNENGAU, farben: ["#7a5c60", "#f4c888"], ort: "Golling", blick: "Rundblick von der Burg über den Markt", ...PANOMAX(10000, "https://golling.panomax.com/") },
  { id: "te-pass-lueg", gruppe: TENNENGAU, farben: ["#54587c", "#d8c8c4"], ort: "Golling, Pass Lueg", blick: "Felsenge der Salzach", ...FOTOWEBCAM("passlueg") },
];

const EXTERN = [
  { ort: "Königssee", blick: "Livebild der Bootshütten, nur auf der Seite des Betreibers", seite: "https://www.berchtesgaden.de/webcams/webcam-koenigssee" },
];
