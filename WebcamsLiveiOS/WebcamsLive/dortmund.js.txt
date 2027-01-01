// Kameraliste „Dortmund“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const BILD = (foto, seite, takt = 120, neu = "alle paar Minuten neu") => ({ foto, takt, neu, seite });
const RUHR = (name) => BILD(`https://ruhrverband.de/fileadmin/import/tlz/webcam/webcam_${name}.jpg`, "https://www.ruhrverband.de/fluesse-seen/webcams/", 300, "etwa jede Stunde neu");
const FLUSS = "An der Ruhr", LAND = "Sauerland & Talsperren";

const KAMERAS = [
  { id: "do-hansaplatz", farben: ["#54487c", "#f0c070"], ort: "Hansaplatz", blick: "Marktplatz in der Dortmunder Innenstadt", ...YT("wGWFEpQ46QE") },
  { id: "do-hagen", farben: ["#465a90", "#e8b890"], ort: "Hagen", blick: "Weiter Blick über die Stadt", ...YT("JOh4duUK5J0") },

  { id: "do-hengsteysee", gruppe: FLUSS, farben: ["#3c5a94", "#d0c8d0"], ort: "Hengsteysee", blick: "Auf das Koepchenwerk bei Herdecke", ...RUHR("hengstey") },
  { id: "do-harkortsee", gruppe: FLUSS, farben: ["#44629c", "#e0c0a8"], ort: "Harkortsee", blick: "Über das Wasser auf Wetter", ...RUHR("harkort") },
  { id: "do-wetter", gruppe: FLUSS, farben: ["#4a5c8c", "#d8c8b8"], ort: "Wetter an der Ruhr", blick: "Flussufer am Pegel", ...RUHR("2769133000200") },
  { id: "do-hattingen", gruppe: FLUSS, farben: ["#50588c", "#d0c0b0"], ort: "Hattingen", blick: "Ruhrwiesen am Pegel", ...RUHR("2769510000100") },
  { id: "do-wildwasser", gruppe: FLUSS, farben: ["#6a4a60", "#f0a860"], ort: "Wildwasserpark Hohenlimburg", blick: "Kanustrecke auf der Lenne", ...BILD("https://www.hagen.de/web/webcam/kanustrecke.jpg", "http://www.kc-hohenlimburg.de/wildwasserpark/webcam/") },

  { id: "do-moehnesee", gruppe: LAND, farben: ["#3a5a9c", "#d8ccd0"], ort: "Möhnesee, Sperrmauer", blick: "Von der Mauerkrone", ...RUHR("moehne") },
  { id: "do-moehne-luft", gruppe: LAND, farben: ["#46587c", "#c8c8d4"], ort: "Möhnetalsperre", blick: "Von unten auf die Mauer", ...RUHR("moehne_ls") },
  { id: "do-sorpesee", gruppe: LAND, farben: ["#3f6098", "#d8d0b8"], ort: "Sorpesee", blick: "Damm und Ufer bei Langscheid", ...RUHR("sorpe") },
  { id: "do-hennesee", gruppe: LAND, farben: ["#44609c", "#d0c8c8"], ort: "Hennesee", blick: "Stausee bei Meschede", ...RUHR("henne") },
  { id: "do-ennepe", gruppe: LAND, farben: ["#4a5a8c", "#c8ccd8"], ort: "Ennepetalsperre", blick: "Stausee bei Breckerfeld", ...RUHR("ennepe") },
  { id: "do-verse", gruppe: LAND, farben: ["#505c90", "#d4c8cc"], ort: "Versetalsperre", blick: "Stausee bei Lüdenscheid", ...RUHR("verse") },
  { id: "do-menden", gruppe: LAND, farben: ["#5a4c78", "#f0c888"], ort: "Menden", blick: "Vom Alten Rathaus auf den Marktplatz", ...BILD("https://menden.info/webcam/marktplatz-current-672x378.jpg", "https://www.menden.de/aktuelles/webcam", 300, "tagsüber regelmäßig neu") },
  { id: "do-halver", gruppe: LAND, farben: ["#5a6088", "#e0d0c0"], ort: "Halver", blick: "Über die Dächer der Stadt", ...BILD("https://www.halver-online.de/images/halver.jpg", "https://www.halver-online.de/") },
  { id: "do-kierspe", gruppe: LAND, farben: ["#4a5484", "#d8c4c0"], ort: "Kierspe", blick: "Ort und Höhenzüge", ...BILD("https://www.kierspe-webcam.de/kierspe-webcam/Snapshot/kierspe-webcam.jpg", "https://www.kierspe-webcam.de/") },
  { id: "do-nordhelle", gruppe: LAND, farben: ["#4868a0", "#dce0ec"], ort: "Nordhelle", blick: "Auf dem höchsten Berg des Ebbegebirges", ...BILD("https://www.ipcamlive.com/player/snapshot.php?alias=nordhelle", "https://www.ipcamlive.com/nordhelle", 60, "jede Minute neu") },
  { id: "do-kahlerasten", gruppe: LAND, farben: ["#4664a4", "#e0e4f0"], ort: "Kahler Asten", blick: "Vom Astenturm nach Südwesten", ...BILD("https://sauerland.camera/webcam/kahler-asten-sw/current/1920.jpg", "https://sauerland.camera/webcam/kahler-asten-sw/", 180, "etwa alle 10 Minuten neu"), klein: "https://sauerland.camera/webcam/kahler-asten-sw/current/720.jpg" },
];
const EXTERN = [
  { ort: "Dortmund, Friedensplatz", blick: "Rathausplatz als Video, mit Werbung", seite: "https://www.skylinewebcams.com/de/webcam/deutschland/north-rhine-westphalia/dortmund/friedensplatz.html" },
  { ort: "Phoenix-See", blick: "Hafen und Hörder Burg als Video, mit Werbung", seite: "https://www.skylinewebcams.com/de/webcam/deutschland/north-rhine-westphalia/dortmund/hafen.html" },
  { ort: "Burg Altena", blick: "Über das Lennetal auf die Burg", seite: "https://www.maerkisches-sauerland.com/das-maerkische-sauerland/unsere-webcams" },
];
