// Kameraliste „Eifel & Mosel“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const BILD = (foto, seite, takt = 120, neu = "alle paar Minuten neu") => ({ foto, takt, neu, seite });
const RURSEE = (name) => BILD(`https://www.rursee-schifffahrt.de/webcam/rss/${name}.jpg`, "https://www.rursee-schifffahrt.de/webcams/");
const RING = (id) => BILD(`https://stefanfliss.de/cam.php?id=${id}`, "https://stefanfliss.de/#webcams", 180);
const RHEIN = "Koblenz & Mittelrhein", MOSEL = "Mosel & Saar", EIFEL = "Eifel", LAHN = "Lahn";

const KAMERAS = [
  { id: "ei-koblenz", gruppe: RHEIN, farben: ["#3a5490", "#f0b880"], ort: "Koblenz, Deutsches Eck", blick: "Von der Festung Ehrenbreitstein", ...FERATEL(3300) },
  { id: "ei-boppard", gruppe: RHEIN, farben: ["#4a6098", "#e0c8a8"], ort: "Boppard", blick: "Große Rheinschleife vom Gedeonseck", ...YT("rTR0fkzM-tI") },
  { id: "ei-kampbornhofen", gruppe: RHEIN, farben: ["#54588c", "#e8b898"], ort: "Kamp-Bornhofen", blick: "Schiffe auf dem Mittelrhein", ...YT("heh5yYqqCa0") },
  { id: "ei-oberwesel", gruppe: RHEIN, farben: ["#465a90", "#d8c0b0"], ort: "Oberwesel", blick: "Von der Schönburg ins Rheintal", ...FERATEL(3302) },
  { id: "ei-drachenfels", gruppe: RHEIN, farben: ["#5a5484", "#e0c0a0"], ort: "Drachenfels", blick: "Burgruine über Königswinter", ...FERATEL(3303) },

  { id: "ei-traben", gruppe: MOSEL, farben: ["#6a4a68", "#f0b070"], ort: "Traben-Trarbach", blick: "Von Starkenburg über die Moselschleife", ...BILD("https://terra-hd.com/starkenburg/img/current/1920.jpg", "https://terra-hd.com/starkenburg/", 180, "etwa alle 10 Minuten neu") },
  { id: "ei-nittel", gruppe: MOSEL, farben: ["#4a6098", "#d8ccb8"], ort: "Nittel", blick: "Weinberge an der südlichen Mosel", ...FERATEL(3316) },
  { id: "ei-saarburg", gruppe: MOSEL, farben: ["#3f5888", "#f0b078"], ort: "Saarburg", blick: "Saarbrücke und Altstadt", ...FERATEL(3315) },
  { id: "ei-kell", gruppe: MOSEL, farben: ["#46608c", "#d4d4e0"], ort: "Kell am See", blick: "Stausee im Hochwald", ...FERATEL(3317) },

  { id: "ei-schwammenauel", gruppe: EIFEL, farben: ["#3c5a98", "#d0ccd8"], ort: "Rursee, Schwammenauel", blick: "Die Ausflugsschiffe am Anleger", ...RURSEE("schwammenauel") },
  { id: "ei-rurberg", gruppe: EIFEL, farben: ["#44629c", "#d8c8b8"], ort: "Rursee, Rurberg", blick: "Schiffsanleger", ...RURSEE("rurberg") },
  { id: "ei-rurseezeit", gruppe: EIFEL, farben: ["#3f5c94", "#e0d0c0"], ort: "Rursee, RurseeZeit", blick: "Über den See", ...RURSEE("rurseezeit") },
  { id: "ei-nordschleife", gruppe: EIFEL, farben: ["#54587c", "#d8d0d8"], ort: "Döttinger Höhe", blick: "Von der Nordschleife zur Hohen Acht", ...BILD("https://www.doettinger-hoehe.de/Webcam/webcam.jpg", "https://www.doettinger-hoehe.de/", 180, "etwa alle 10 Minuten neu") },
  { id: "ei-nordschleife2", gruppe: EIFEL, farben: ["#4a5484", "#c8c4d4"], ort: "Döttinger Höhe, Nürburg", blick: "Von der Nordschleife zur Nürburg", ...BILD("https://www.doettinger-hoehe.de/Webcam/webcam_02.jpg", "https://www.doettinger-hoehe.de/") },
  { id: "ei-eifeldorf", gruppe: EIFEL, farben: ["#4c5484", "#f0d0a0"], ort: "Nürburgring, Eifeldorf", blick: "Der Platz vor den Lokalen", ...RING("adenau") },
  { id: "ei-rennhotel", gruppe: EIFEL, farben: ["#5a3c68", "#f0a080"], ort: "Nürburgring, Rennhotel", blick: "Auf den Vorplatz am Ring", ...RING("rennhotel") },
  { id: "ei-effelsberg", gruppe: EIFEL, farben: ["#4c5c90", "#e0e0ec"], ort: "Radioteleskop Effelsberg", blick: "Die 100 Meter große Schüssel", ...BILD("https://effwebcam.mpifr-bonn.mpg.de/EffObs/Main_files/effbgview2.jpg", "https://www.mpifr-bonn.mpg.de/effelsberg/webcam", 60, "jede Minute neu") },
  { id: "ei-astropeiler", gruppe: EIFEL, farben: ["#5a5a88", "#d8c8c0"], ort: "Astropeiler Stockert", blick: "Radioteleskop bei Bad Münstereifel", ...BILD("https://webcam.astropeiler.de/kamera2.jpg", "https://www.astropeiler.de/astropeiler-webcam/") },
  { id: "ei-weisserstein", gruppe: EIFEL, farben: ["#4a68a4", "#e0e4f0"], ort: "Weißer Stein", blick: "Wetterpark auf fast 700 Metern Höhe", ...BILD("https://www.weisserstein.info/wetter/station/webcams/eifel82.jpg", "http://weisserstein.info/pgs/webcam-rundblick-vom-weissen-stein.php") },

  { id: "ei-wetzlar-dom", gruppe: LAHN, farben: ["#5a4a70", "#f0c070"], ort: "Wetzlar, Domplatz", blick: "Altstadt am Wetzlarer Dom", ...BILD("https://webcam.wetzlar.de/Domplatz.jpg", "https://www.wetzlar.de/", 180) },
  { id: "ei-wetzlar-schiller", gruppe: LAHN, farben: ["#6a5068", "#f0c880"], ort: "Wetzlar, Schillerplatz", blick: "Fachwerkhäuser in der Altstadt", ...BILD("https://webcam.wetzlar.de/Schillerplatz.jpg", "https://www.wetzlar.de/", 180) },
  { id: "ei-aartalsee", gruppe: LAHN, farben: ["#3c5a94", "#d0c8cc"], ort: "Aartalsee", blick: "Segelrevier bei Bischoffen", ...BILD("https://webcam.aartalsee.de/images/bild.jpg", "https://webcam.aartalsee.de/") },
];
const EXTERN = [
  { ort: "Mosel von Mehring bis Zell", blick: "Steuerbare Kameras, nur auf der Seite des Betreibers", seite: "https://www.mosel-webcams.de/" },
  { ort: "Cochem", blick: "Mosel und Reichsburg, mit Werbung", seite: "https://www.hotel-noss-cochem.de/de/kontakt-service/webcam-wetter/" },
  { ort: "Kröv", blick: "Von der Bergkapelle auf die Mosel", seite: "http://www.webcam-kroev.de/bergkapelle.htm" },
  { ort: "Limburg an der Lahn", blick: "Domplatz, zeitweise nicht erreichbar", seite: "https://www.limburg.de/Freizeit-Tourismus/Webcams/" },
  { ort: "Nürburgring, Grand-Prix-Strecke", blick: "360°-Panorama", seite: "https://nuerburgring.panomax.com/grand-prix" },
];
