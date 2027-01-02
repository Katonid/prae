// Kameraliste „Zugspitzregion“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FOTOWEBCAM = (name) => ({ foto: `https://www.foto-webcam.eu/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.eu/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.eu/webcam/${name}/` });
const PANOMAX = (nr, seite, rundblick = true) => ({ foto: `https://live-image.panomax.com/cams/${nr}/recent_hd.jpg`, klein: `https://live-image.panomax.com/cams/${nr}/recent_reduced.jpg`,
  rundblick, takt: 300, neu: "etwa alle 10 Minuten neu", seite: `https://${seite}` });
const BILD = (foto, seite) => ({ foto, takt: 180, neu: "etwa alle 10 Minuten neu", seite });
const GAP = "Garmisch-Partenkirchen", KARWENDEL = "Mittenwald & Wetterstein", AMMER = "Ammergauer Alpen & Murnau",
  ARENA = "Ehrwald, Lermoos & Berwang", SEEFELD = "Seefeld & Leutasch";

const KAMERAS = [
  { id: "zs-gipfel", farben: ["#3f5f9c", "#d4dcf0"], ort: "Zugspitze, Gipfel", blick: "Von der Wetterwarte über die Gipfelstation", ...FOTOWEBCAM("zugspitze") },
  { id: "zs-rundblick", farben: ["#4a68a8", "#d0d8f0"], ort: "Zugspitze, Rundblick", blick: "Vom Gipfelkreuz bis zu den Alpen rundum", ...PANOMAX(128, "zugspitze.panomax.com") },
  { id: "zs-eibsee", farben: ["#35588f", "#c4d8e8"], ort: "Eibsee", blick: "Aus der Höhe von der Seilbahnstütze", ...FOTOWEBCAM("eibsee-nord") },
  { id: "zs-eibsee-hotel", farben: ["#3a4a78", "#c8d0e0"], ort: "Eibsee, am Ufer", blick: "Über das Wasser zur Zugspitze", ...FOTOWEBCAM("eibsee-hotel") },
  { id: "zs-sonnalpin", farben: ["#4664a4", "#dce4f4"], ort: "Zugspitzplatt", blick: "Sonnalpin mit Kapelle und Schneefernerkopf", ...FOTOWEBCAM("sonnalpin") },
  { id: "zs-nord", farben: ["#3c5ea0", "#ccd8ee"], ort: "Zugspitze, Nordblick", blick: "Vom Gipfel ins Alpenvorland", ...FOTOWEBCAM("zugspitze-nord") },
  { id: "zs-ost", farben: ["#54608c", "#d8c8c8"], ort: "Zugspitze, Ostblick", blick: "Über das Höllental", ...FOTOWEBCAM("zugspitze-ost") },
  { id: "zs-sued", farben: ["#4868a8", "#dce4f4"], ort: "Zugspitze, Südblick", blick: "Über das Zugspitzplatt", ...FOTOWEBCAM("zugspitze-sued") },
  { id: "zs-west", farben: ["#5a5a8c", "#e0c8c0"], ort: "Zugspitze, von Westen", blick: "Gipfelstation der Seilbahn", ...FOTOWEBCAM("bzb-gipfel") },
  { id: "zs-talstation", farben: ["#54507c", "#f0c890"], ort: "Seilbahn Zugspitze, Talstation", blick: "Station am Eibsee", ...FOTOWEBCAM("bzb-tal") },

  { id: "zs-kreuzeck", gruppe: GAP, farben: ["#3f5590", "#d8dcec"], ort: "Kreuzeck", blick: "Alpspitze und Zugspitze", ...FOTOWEBCAM("kreuzeck") },
  { id: "zs-alpspix", gruppe: GAP, farben: ["#4a68a8", "#c8d4f0"], ort: "AlpspiX", blick: "Aussichtsplattform vor der Alpspitze", ...PANOMAX(150, "alpspix.panomax.com") },
  { id: "zs-gsteig", gruppe: GAP, farben: ["#4a5a94", "#d8c8b8"], ort: "Gsteig", blick: "Vom Ortsrand zur Zugspitze", ...FOTOWEBCAM("gsteig") },
  { id: "zs-wank", gruppe: GAP, farben: ["#35548c", "#c8ccdc"], ort: "Wank", blick: "Vom Wankhaus über Garmisch-Partenkirchen", ...FOTOWEBCAM("wank") },
  { id: "zs-wank-rundblick", gruppe: GAP, farben: ["#6a5a84", "#f0d0a8"], ort: "Wank, Rundblick", blick: "Panorama über dem Loisachtal", ...PANOMAX(149, "wank.panomax.com") },
  { id: "zs-hausberg", gruppe: GAP, farben: ["#44629c", "#dce0ee"], ort: "Hausberg", blick: "Skigebiet Garmisch-Classic", ...FOTOWEBCAM("hausberg") },
  { id: "zs-kandahar", gruppe: GAP, farben: ["#3f4f88", "#d0d4e8"], ort: "Kreuzjoch", blick: "Am Kandahar-Express über das Tal", ...FOTOWEBCAM("kandahar-express") },

  { id: "zs-mittenwald", gruppe: KARWENDEL, farben: ["#5a5484", "#e0b080"], ort: "Mittenwald, Kranzberg", blick: "Rundblick über den Ort zum Karwendel", ...PANOMAX(717, "alpenwelt-karwendel.panomax.com") },
  { id: "zs-dammkar", gruppe: KARWENDEL, farben: ["#4a5a98", "#d4d8ec"], ort: "Mittenwald, Dammkar", blick: "Hochgebirge an der Karwendelbahn", ...BILD("https://karwendelbahn.garmisch.net/webcam/dammkar/image.jpg", "https://www.karwendelbahn.de/aktuelles/webcam/") },
  { id: "zs-kruen", gruppe: KARWENDEL, farben: ["#3a5a9c", "#d0d0e4"], ort: "Alpenwelt Karwendel", blick: "Golfplatz vor Karwendel und Wetterstein", ...BILD("https://www.alpenwelt-karwendel.de/data/upload/awk-webcam/current.jpg", "https://www.alpenwelt-karwendel.de/webcams") },
  { id: "zs-meilerhuette", gruppe: KARWENDEL, farben: ["#4664a4", "#c8d4ec"], ort: "Meilerhütte", blick: "Schutzhaus in den Felsen des Wettersteins", ...FOTOWEBCAM("meilerhuette-haus") },
  { id: "zs-meilerhuette-west", gruppe: KARWENDEL, farben: ["#54588c", "#e0b090"], ort: "Meilerhütte, Westblick", blick: "Über das Wetterstein zur Zugspitze", ...FOTOWEBCAM("meilerhuette") },
  { id: "zs-meilerhuette-nord", gruppe: KARWENDEL, farben: ["#3f5498", "#c8d0e8"], ort: "Meilerhütte, Nordostblick", blick: "Vom Wetterstein ins Vorland", ...FOTOWEBCAM("meilerhuette-nord") },

  { id: "zs-laber", gruppe: AMMER, farben: ["#6a5a80", "#f0d8a8"], ort: "Oberammergau, Laber", blick: "Rundblick von der Bergbahn", ...PANOMAX(1566, "oberammergau.panomax.com/laber") },
  { id: "zs-kolbensattel", gruppe: AMMER, farben: ["#54507c", "#e8c8a0"], ort: "Oberammergau, Kolbensattel", blick: "Rundblick an der Hütte", ...PANOMAX(1720, "oberammergau.panomax.com/kolbensattel") },
  { id: "zs-steckenberg", gruppe: AMMER, farben: ["#4a4a80", "#e0b8b0"], ort: "Unterammergau, Steckenberg", blick: "Skihang am Ortsrand", ...PANOMAX(1719, "oberammergau.panomax.com/steckenberg", false) },
  { id: "zs-unterammergau", gruppe: AMMER, farben: ["#3f5a90", "#d8c0a8"], ort: "Unterammergau", blick: "Über das Ammertal", ...FOTOWEBCAM("unterammergau") },
  { id: "zs-hoernle", gruppe: AMMER, farben: ["#4a6098", "#e0c8c0"], ort: "Bad Kohlgrub, Hörnle", blick: "Gipfelkreuz über dem Blauen Land", ...FERATEL(3145) },
  { id: "zs-murnau", gruppe: AMMER, farben: ["#7a5a80", "#e8b098"], ort: "Murnau, Kurpark", blick: "Über den Ort zu den Bergen", ...PANOMAX(1721, "oberammergau.panomax.com/murnau", false) },

  { id: "zs-ehrwald-zugspitze", gruppe: ARENA, farben: ["#4a5a94", "#d0c8d0"], ort: "Ehrwald, Zugspitzblick", blick: "Die Felswände von der Tiroler Seite", ...FERATEL(5742) },
  { id: "zs-ehrwalder-alm", gruppe: ARENA, farben: ["#3f5898", "#e8c8b0"], ort: "Ehrwalder Alm", blick: "Skigebiet unter der Sonnenspitze", ...FERATEL(5741) },
  { id: "zs-feldernalm", gruppe: ARENA, farben: ["#466098", "#c8d4ec"], ort: "Ehrwald, Feldernalm", blick: "Almgelände im Gaistal", ...FERATEL(5743) },
  { id: "zs-tiroler-bahn", gruppe: ARENA, farben: ["#4868a8", "#d4dcf0"], ort: "Tiroler Zugspitzbahn", blick: "Von der Bergstation", ...FERATEL(5740) },
  { id: "zs-grubigstein", gruppe: ARENA, farben: ["#35588f", "#c4d0e8"], ort: "Lermoos, Grubigstein", blick: "Tiefblick auf Lermoos und Ehrwald", ...FERATEL(5617) },
  { id: "zs-hochmoos", gruppe: ARENA, farben: ["#6a5a84", "#f0c8a8"], ort: "Lermoos, Hochmoos", blick: "Treffpunkt im Skigebiet", ...FERATEL(5619) },
  { id: "zs-grubigalm", gruppe: ARENA, farben: ["#54608c", "#d8d0d8"], ort: "Lermoos, Grubigalm", blick: "An der Mittelstation", ...FERATEL(5615) },
  { id: "zs-marienberg", gruppe: ARENA, farben: ["#5a5484", "#e0c0b0"], ort: "Biberwier, Marienberg", blick: "Talstation und Piste", ...FERATEL(5616) },
  { id: "zs-biberwier", gruppe: ARENA, farben: ["#7a5a80", "#f0b8a0"], ort: "Biberwier, Bergstation", blick: "Über die Lechtaler Alpen", ...FERATEL(5626) },
  { id: "zs-heiterwang", gruppe: ARENA, farben: ["#5a4f8c", "#d8b8d8"], ort: "Heiterwanger See", blick: "Vom Schiffsanleger über den See", ...FERATEL(5621) },
  { id: "zs-berwang", gruppe: ARENA, farben: ["#3c5a98", "#c8d8ec"], ort: "Berwang", blick: "Von der Sonnalmbahn auf das Dorf", ...FERATEL(5515) },
  { id: "zs-berwang-karbahn", gruppe: ARENA, farben: ["#4f5a98", "#e0c8d4"], ort: "Berwang, Obere Karbahn", blick: "Gipfel der Lechtaler Alpen", ...FERATEL(5518) },
  { id: "zs-thaneller", gruppe: ARENA, farben: ["#2f5090", "#b8d0e8"], ort: "Berwang, Thanellerbahn", blick: "Talblick zu den Gipfeln", ...FERATEL(5517) },

  { id: "zs-seefeld", gruppe: SEEFELD, farben: ["#54507c", "#f0b888"], ort: "Seefeld", blick: "Dorfplatz, Rundblick", ...PANOMAX(409, "seefeld.panomax.com") },
  { id: "zs-brunschkopf", gruppe: SEEFELD, farben: ["#4a5a90", "#d8c8c8"], ort: "Seefeld, Brunschkopf", blick: "Aussichtsturm über dem Plateau", ...FOTOWEBCAM("seefeld") },
  { id: "zs-moesern", gruppe: SEEFELD, farben: ["#504c94", "#d0c4f0"], ort: "Mösern", blick: "Friedensglocke hoch über dem Inntal", ...FOTOWEBCAM("moesern") },
  { id: "zs-leutasch", gruppe: SEEFELD, farben: ["#6a5a84", "#e8ccb0"], ort: "Leutasch", blick: "Rundblick über das Hochtal", ...PANOMAX(654, "leutasch.panomax.com") },
  { id: "zs-leutasch-suedost", gruppe: SEEFELD, farben: ["#35548c", "#c8d4e4"], ort: "Leutasch, Südostblick", blick: "Loipen und Wälder im Tal", ...FOTOWEBCAM("leutasch") },
];
const EXTERN = [
  { ort: "Karwendelbahn, Bergstation", blick: "Rundblick über Mittenwald", seite: "https://karwendelbahn.panocloud.webcam/" },
  { ort: "Grainau", blick: "Rundblick über das Zugspitzdorf", seite: "https://grainau.panomax.com/" },
  { ort: "Alpenwelt Karwendel", blick: "Livevideo", seite: "https://www.wetter.com/hd-live-webcams/deutschland/webcam-alpenwelt-karwendel/5d6506cda5b4b90cb2639c27/" },
];
