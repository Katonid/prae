// Kameraliste „Südtirol“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const FOTOWEBCAM = (name) => ({ foto: `https://www.foto-webcam.eu/webcam/${name}/current/1920.jpg`, klein: `https://www.foto-webcam.eu/webcam/${name}/current/720.jpg`,
  takt: 180, neu: "etwa alle 10 Minuten neu", seite: `https://www.foto-webcam.eu/webcam/${name}/` });
const PANOMAX = (nr, seite) => ({ foto: `https://live-image.panomax.com/cams/${nr}/recent_hd.jpg`, klein: `https://live-image.panomax.com/cams/${nr}/recent_reduced.jpg`,
  rundblick: true, takt: 300, neu: "etwa alle 10 Minuten neu", seite });
const LAND = (nr, name) => ({ foto: `https://www.suedtirolerland.it/external/webcam/-x-/${nr}/`, takt: 300, neu: "etwa alle 10 Minuten neu",
  seite: `https://www.suedtirolerland.it/de/webcam/${name}/` });
const BILD = (foto, seite, takt = 300, neu = "etwa alle 10 Minuten neu") => ({ foto, takt, neu, seite });
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const RAS = "https://www.ras.bz.it/fileadmin/Webcams/sorted/";

const KAMERAS = [
  { id: "sr-dreizinnen", farben: ["#4a5a94", "#d8b8a0"], ort: "Drei Zinnen", blick: "Die berühmten Felstürme aus der Nähe", ...YT("i01hobM_hGA") },
  { id: "sr-langkofel", farben: ["#3f5f9c", "#c8d4ec"], ort: "Wolkenstein, Langkofel", blick: "Von der Villa al Bosco zum Langkofel", ...YT("nRelWmEPVCo") },
  { id: "sr-sellajoch", farben: ["#6a5a84", "#f0c088"], ort: "Sellajoch", blick: "Langkofel über der Passstraße", ...YT("4pLrU9toJHU") },
  { id: "sr-waltherplatz", gruppe: "Bozen & Weinstraße", farben: ["#54608c", "#d8c8b8"], ort: "Bozen, Waltherplatz", blick: "Vom Stadt Hotel auf den Platz", ...FERATEL(6257) },
  { id: "sr-kohlern", gruppe: "Bozen & Weinstraße", farben: ["#7a5a80", "#e8b098"], ort: "Bozen, Kohlerer Bahn", blick: "Von der Bergstation über den Talkessel", ...FERATEL(6259) },
  { id: "sr-gantkofel", gruppe: "Bozen & Weinstraße", farben: ["#35588f", "#c4d0e8"], ort: "Gantkofel", blick: "Über Bozen in die Dolomiten", ...FOTOWEBCAM("gantkofel") },
  { id: "sr-eppan", gruppe: "Bozen & Weinstraße", farben: ["#8a6a5a", "#f0c890"], ort: "Eppan, Girlan", blick: "Weinberge und Mendelkamm", ...FOTOWEBCAM("eppan") },
  { id: "sr-eppan-berg", gruppe: "Bozen & Weinstraße", farben: ["#5a5484", "#e0b080"], ort: "Eppan Berg", blick: "Über das Überetsch nach Osten", ...FOTOWEBCAM("eppan-berg") },
  { id: "sr-kaltern", gruppe: "Bozen & Weinstraße", farben: ["#4a5a94", "#d8b8a0"], ort: "Kaltern", blick: "Marktplatz", ...LAND(10, "marktplatz-kaltern") },
  { id: "sr-penegal", gruppe: "Bozen & Weinstraße", farben: ["#3f5f9c", "#c8d4ec"], ort: "Penegal", blick: "Tiefblick über Kaltern und das Etschtal", ...LAND(16, "penegal") },
  { id: "sr-laag", gruppe: "Bozen & Weinstraße", farben: ["#6a5a84", "#f0c088"], ort: "Laag", blick: "Obstgärten im Südtiroler Unterland", ...LAND(57, "laag-suedtiroler-unterland") },
  { id: "sr-fennberg", gruppe: "Bozen & Weinstraße", farben: ["#54608c", "#d8c8b8"], ort: "Fennberg", blick: "Hochebene über Margreid", ...LAND(168, "margreid-fennberger-see") },
  { id: "sr-ritten", gruppe: "Bozen & Weinstraße", farben: ["#7a5a80", "#e8b098"], ort: "Ritten", blick: "Vom Berggasthof Plörr zum Schlern", ...FOTOWEBCAM("ritten") },

  { id: "sr-meran", gruppe: "Meran & Umgebung", farben: ["#35588f", "#c4d0e8"], ort: "Meran", blick: "Die Stadt vom Marlinger Berg", ...FOTOWEBCAM("meran") },
  { id: "sr-meran-stadt", gruppe: "Meran & Umgebung", farben: ["#8a6a5a", "#f0c890"], ort: "Meran, Obermais", blick: "Von der Saxifraga auf die Altstadt", ...FERATEL(6227) },
  { id: "sr-hochmuth", gruppe: "Meran & Umgebung", farben: ["#5a5484", "#e0b080"], ort: "Dorf Tirol, Hochmuth", blick: "Tiefblick auf Meran und das Etschtal", ...FOTOWEBCAM("hochmuth") },
  { id: "sr-mutspitze", gruppe: "Meran & Umgebung", farben: ["#4a5a94", "#d8b8a0"], ort: "Mutspitze", blick: "Meran und Etschtal von oben", ...LAND(14, "mutspitze-meran") },
  { id: "sr-marling", gruppe: "Meran & Umgebung", farben: ["#3f5f9c", "#c8d4ec"], ort: "Marling", blick: "Dorfplatz mit Kirche", ...LAND(52, "marling-dorfzentrum") },
  { id: "sr-schenna", gruppe: "Meran & Umgebung", farben: ["#6a5a84", "#f0c088"], ort: "Schenna", blick: "Schloss Schenna über dem Meraner Becken", ...LAND(170, "schenna-schloss-schenna") },
  { id: "sr-meran2000", gruppe: "Meran & Umgebung", farben: ["#54608c", "#d8c8b8"], ort: "Meran 2000", blick: "Skigebiet Piffing", ...FERATEL(6229) },
  { id: "sr-naturns", gruppe: "Meran & Umgebung", farben: ["#7a5a80", "#e8b098"], ort: "Naturns", blick: "Apfelwiesen mit Blick Richtung Meran", ...FOTOWEBCAM("naturns") },
  { id: "sr-passeier", gruppe: "Meran & Umgebung", farben: ["#35588f", "#c4d0e8"], ort: "St. Leonhard in Passeier", blick: "Das Tal von oben", ...LAND(56, "st-leonhard-in-passeier") },

  { id: "sr-reschensee", gruppe: "Vinschgau & Ortler", farben: ["#8a6a5a", "#f0c890"], ort: "Reschensee", blick: "Versunkener Kirchturm und Graun", ...BILD(RAS + "gra/cam1/latest.webp", "https://www.suedtirol.com/webcam/vinschgau/graun") },
  { id: "sr-melag", gruppe: "Vinschgau & Ortler", farben: ["#5a5484", "#e0b080"], ort: "Langtaufers, Melag", blick: "Talschluss vor der Weißkugel", ...BILD(RAS + "mel/cam1/latest.webp", "https://www.suedtirol.com/webcam/vinschgau/graun") },
  { id: "sr-mals", gruppe: "Vinschgau & Ortler", farben: ["#4a5a94", "#d8b8a0"], ort: "Mals, Watles", blick: "Über den Obervinschgau", ...FOTOWEBCAM("mals") },
  { id: "sr-montoni", gruppe: "Vinschgau & Ortler", farben: ["#3f5f9c", "#c8d4ec"], ort: "Montoni", blick: "Der Vinschgau von oben", ...LAND(3, "obervinschgau") },
  { id: "sr-stilfs", gruppe: "Vinschgau & Ortler", farben: ["#6a5a84", "#f0c088"], ort: "Stilfs", blick: "Bergdorf am Hang", ...PANOMAX(5641, "https://www.suedtirol.info/de/de/information/ueber-suedtirol/wetter-und-webcams/webcams-vinschgau") },
  { id: "sr-stilfserjoch", gruppe: "Vinschgau & Ortler", farben: ["#54608c", "#d8c8b8"], ort: "Stilfser Joch", blick: "Kehren der Passstraße und Ortler", ...PANOMAX(5339, "https://www.suedtirol.info/de/de/information/ueber-suedtirol/wetter-und-webcams/webcams-vinschgau") },
  { id: "sr-sulden", gruppe: "Vinschgau & Ortler", farben: ["#7a5a80", "#e8b098"], ort: "Sulden", blick: "Dorf unter König, Zebrù und Ortler", ...PANOMAX(10175, "https://www.suedtirol.info/de/de/information/ueber-suedtirol/wetter-und-webcams/webcams-vinschgau") },
  { id: "sr-trafoi", gruppe: "Vinschgau & Ortler", farben: ["#35588f", "#c4d0e8"], ort: "Trafoi, Furkelhütte", blick: "Gegenüber dem Ortler", ...PANOMAX(6522, "https://www.suedtirol.info/de/de/information/ueber-suedtirol/wetter-und-webcams/webcams-vinschgau") },
  { id: "sr-grawand", gruppe: "Vinschgau & Ortler", farben: ["#8a6a5a", "#f0c890"], ort: "Schnalstal, Grawand", blick: "Gletscher auf 3200 Metern", ...PANOMAX(2649, "https://valsenales.panomax.com/grawand") },

  { id: "sr-brixen", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#5a5484", "#e0b080"], ort: "Brixen, Domplatz", blick: "Dom mit zwei Türmen", ...FERATEL(6265) },
  { id: "sr-sterzing", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#4a5a94", "#d8b8a0"], ort: "Sterzing, Stadtplatz", blick: "Zwölferturm in der Altstadt", ...FERATEL(6266) },
  { id: "sr-sterzing-tal", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#3f5f9c", "#c8d4ec"], ort: "Sterzing, Talblick", blick: "Die Stadt im Wipptal", ...LAND(19, "sterzing") },
  { id: "sr-plose", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#6a5a84", "#f0c088"], ort: "Plose", blick: "Brixen und das Eisacktal von oben", ...LAND(2, "plose-brixen") },
  { id: "sr-luesen", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#54608c", "#d8c8b8"], ort: "Lüsen", blick: "In die Sarntaler Alpen", ...FOTOWEBCAM("luesen") },
  { id: "sr-barbian", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#7a5a80", "#e8b098"], ort: "Barbian", blick: "Eisacktal und Dolomiten", ...LAND(55, "barbian-eisacktal") },
  { id: "sr-natz", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#35588f", "#c4d0e8"], ort: "Viums", blick: "Hochebene von Natz-Schabs", ...LAND(211, "viums-natz-schabs") },
  { id: "sr-pflersch", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#8a6a5a", "#f0c890"], ort: "Pflerschtal", blick: "St. Anton unter dem Tribulaun", ...FERATEL(6269) },
  { id: "sr-ratschings", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#5a5484", "#e0b080"], ort: "Ratschings", blick: "Skigebiet im Ridnauntal", ...FERATEL(6030) },
  { id: "sr-sarnthein", gruppe: "Brixen, Sterzing & Eisacktal", farben: ["#4a5a94", "#d8b8a0"], ort: "Sarnthein", blick: "Hauptort im Sarntal", ...LAND(101, "sarntal") },

  { id: "sr-seiseralm", gruppe: "Gröden & Seiser Alm", farben: ["#3f5f9c", "#c8d4ec"], ort: "Seiser Alm", blick: "Rundblick mit Lang- und Plattkofel", ...PANOMAX(1389, "https://seiseralm.panomax.com/") },
  { id: "sr-puflatsch", gruppe: "Gröden & Seiser Alm", farben: ["#6a5a84", "#f0c088"], ort: "Seiser Alm, Puflatsch", blick: "Über die größte Hochalm Europas", ...FERATEL(6216) },
  { id: "sr-seis", gruppe: "Gröden & Seiser Alm", farben: ["#54608c", "#d8c8b8"], ort: "Seis am Schlern", blick: "Dorf unter der Santnerspitze", ...PANOMAX(10250, "https://seiseralm.panomax.com/") },
  { id: "sr-kastelruth", gruppe: "Gröden & Seiser Alm", farben: ["#7a5a80", "#e8b098"], ort: "Kastelruth", blick: "Wiesen und Schlern", ...LAND(104, "kastelruth") },
  { id: "sr-voels", gruppe: "Gröden & Seiser Alm", farben: ["#35588f", "#c4d0e8"], ort: "Völs am Schlern", blick: "Schlern über dem Dorf", ...LAND(193, "voels-am-schlern") },
  { id: "sr-christina", gruppe: "Gröden & Seiser Alm", farben: ["#8a6a5a", "#f0c890"], ort: "St. Christina", blick: "Dorf in Gröden", ...FOTOWEBCAM("st-christina") },
  { id: "sr-seceda", gruppe: "Gröden & Seiser Alm", farben: ["#5a5484", "#e0b080"], ort: "Seceda", blick: "Steile Zacken der Geislergruppe", ...FERATEL(6344) },
  { id: "sr-seceda-rund", gruppe: "Gröden & Seiser Alm", farben: ["#4a5a94", "#d8b8a0"], ort: "Seceda, Rundblick", blick: "Geisler, Sella und Langkofel", ...PANOMAX(1044, "https://valgardena.panomax.com/seceda") },
  { id: "sr-raschoetz", gruppe: "Gröden & Seiser Alm", farben: ["#3f5f9c", "#c8d4ec"], ort: "St. Ulrich, Raschötz", blick: "Gegenüber dem Langkofel", ...FERATEL(6343) },
  { id: "sr-ciampinoi", gruppe: "Gröden & Seiser Alm", farben: ["#6a5a84", "#f0c088"], ort: "Wolkenstein, Ciampinoi", blick: "Start der Saslong-Abfahrt", ...FERATEL(6341) },
  { id: "sr-dantercepies", gruppe: "Gröden & Seiser Alm", farben: ["#54608c", "#d8c8b8"], ort: "Dantercepies", blick: "Cirspitzen und Sella", ...FERATEL(6340) },

  { id: "sr-groednerjoch", gruppe: "Alta Badia & Rosengarten", farben: ["#7a5a80", "#e8b098"], ort: "Kolfuschg, Grödner Joch", blick: "Passhöhe unter den Felswänden", ...FERATEL(6322) },
  { id: "sr-kassian", gruppe: "Alta Badia & Rosengarten", farben: ["#35588f", "#c4d0e8"], ort: "St. Kassian", blick: "Abtei und La Villa", ...FOTOWEBCAM("st-kassian") },
  { id: "sr-lacrusc", gruppe: "Alta Badia & Rosengarten", farben: ["#8a6a5a", "#f0c890"], ort: "Abtei, Heilig Kreuz", blick: "Wallfahrtsort unter dem Kreuzkofel", ...FERATEL(6326) },
  { id: "sr-pizlaila", gruppe: "Alta Badia & Rosengarten", farben: ["#5a5484", "#e0b080"], ort: "Piz La Ila", blick: "Skiberg über La Villa", ...FERATEL(6323) },
  { id: "sr-bioch", gruppe: "Alta Badia & Rosengarten", farben: ["#4a5a94", "#d8b8a0"], ort: "Biok-Hütte", blick: "Marmolata und Sella im Rundblick", ...PANOMAX(1134, "https://bioch.panomax.com/") },
  { id: "sr-laurin", gruppe: "Alta Badia & Rosengarten", farben: ["#3f5f9c", "#c8d4ec"], ort: "Karersee, König Laurin", blick: "Skigebiet unter dem Rosengarten", ...FERATEL(6243) },
  { id: "sr-tiers", gruppe: "Alta Badia & Rosengarten", farben: ["#6a5a84", "#f0c088"], ort: "Tiers", blick: "Seilbahn am Rosengarten", ...FERATEL(6247) },
  { id: "sr-obereggen", gruppe: "Alta Badia & Rosengarten", farben: ["#54608c", "#d8c8b8"], ort: "Obereggen", blick: "Skihang unter dem Latemar", ...FERATEL(6212) },

  { id: "sr-bruneck", gruppe: "Pustertal & Drei Zinnen", farben: ["#7a5a80", "#e8b098"], ort: "Bruneck", blick: "Stadt mit Schloss", ...FOTOWEBCAM("bruneck") },
  { id: "sr-kronplatz", gruppe: "Pustertal & Drei Zinnen", farben: ["#35588f", "#c4d0e8"], ort: "Kronplatz", blick: "Glocke Concordia auf dem Gipfel", ...FERATEL(6124) },
  { id: "sr-vigil", gruppe: "Pustertal & Drei Zinnen", farben: ["#8a6a5a", "#f0c890"], ort: "St. Vigil in Enneberg", blick: "Dorf und Dolomiten", ...LAND(96, "st-vigil-in-enneberg") },
  { id: "sr-antholz", gruppe: "Pustertal & Drei Zinnen", farben: ["#5a5484", "#e0b080"], ort: "Antholz", blick: "Biathlon-Stadion", ...LAND(194, "antholzer-tal") },
  { id: "sr-welsberg", gruppe: "Pustertal & Drei Zinnen", farben: ["#4a5a94", "#d8b8a0"], ort: "Welsberg", blick: "Rundblick über das Dorf", ...PANOMAX(8731, "https://welsberg.panomax.com/") },
  { id: "sr-gsies", gruppe: "Pustertal & Drei Zinnen", farben: ["#3f5f9c", "#c8d4ec"], ort: "Gsieser Tal, St. Martin", blick: "Rundblick vom Talboden", ...PANOMAX(8751, "https://gsiesertal.panomax.com/st-martin") },
  { id: "sr-toblach", gruppe: "Pustertal & Drei Zinnen", farben: ["#6a5a84", "#f0c088"], ort: "Toblach", blick: "Vom Ratsberg in die Dolomiten", ...FOTOWEBCAM("toblach") },
  { id: "sr-toblachersee", gruppe: "Pustertal & Drei Zinnen", farben: ["#54608c", "#d8c8b8"], ort: "Toblacher See", blick: "See am Eingang des Höhlensteintals", ...LAND(210, "toblacher-see") },
  { id: "sr-dreizinnenblick", gruppe: "Pustertal & Drei Zinnen", farben: ["#7a5a80", "#e8b098"], ort: "Drei-Zinnen-Blick", blick: "Höhlensteintal mit den Drei Zinnen", ...FOTOWEBCAM("dreizinnenblick") },
  { id: "sr-innichen", gruppe: "Pustertal & Drei Zinnen", farben: ["#35588f", "#c4d0e8"], ort: "Innichen", blick: "Ort und Haunold", ...LAND(74, "innichen-hochpustertal") },
  { id: "sr-sexten", gruppe: "Pustertal & Drei Zinnen", farben: ["#8a6a5a", "#f0c890"], ort: "Sexten", blick: "Sextner Sonnenuhr", ...FOTOWEBCAM("sexten-sued") },
  { id: "sr-fischleintal", gruppe: "Pustertal & Drei Zinnen", farben: ["#5a5484", "#e0b080"], ort: "Fischleintal", blick: "Talschluss der Sextner Dolomiten", ...LAND(94, "sexten-fischleintal") },
  { id: "sr-stiergarten", gruppe: "Pustertal & Drei Zinnen", farben: ["#4a5a94", "#d8b8a0"], ort: "Sexten, Stiergarten", blick: "Skiberg vor den Dolomiten", ...FERATEL(6201) },

  { id: "sr-taufers", gruppe: "Ahrntal", farben: ["#3f5f9c", "#c8d4ec"], ort: "Mühlen in Taufers", blick: "Talboden des Tauferer Tals", ...FOTOWEBCAM("amonti") },
  { id: "sr-rein", gruppe: "Ahrntal", farben: ["#6a5a84", "#f0c088"], ort: "Rein in Taufers", blick: "Hochtal unter der Rieserfernergruppe", ...FOTOWEBCAM("rein") },
  { id: "sr-luttach", gruppe: "Ahrntal", farben: ["#54608c", "#d8c8b8"], ort: "Ahrntal, Luttach", blick: "Rundblick über das Tal", ...PANOMAX(7774, "https://ahrntal.panomax.com/") },
  { id: "sr-speikboden", gruppe: "Ahrntal", farben: ["#7a5a80", "#e8b098"], ort: "Speikboden", blick: "Talstation der Seilbahn", ...PANOMAX(8053, "https://speikboden.panomax.com/") },
  { id: "sr-prettau", gruppe: "Ahrntal", farben: ["#35588f", "#c4d0e8"], ort: "Prettau", blick: "Nördlichste Gemeinde Italiens", ...LAND(103, "prettau-ahrntal") },
];

const EXTERN = [
  { ort: "Meran, Kurhaus", blick: "Livevideo von der Passerpromenade", seite: "https://www.skylinewebcams.com/webcam/italia/trentino-alto-adige/bolzano/merano-passeggiata-lungo-passirio.html" },
  { ort: "Kalterer See", blick: "Foto-Webcam, zurzeit außer Betrieb", seite: "https://www.foto-webcam.eu/webcam/kalterersee/" },
];
