// Kameraliste „Nürnberg & Franken“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const FERATEL = (nr) => ({ foto: `https://wtvpict.feratel.com/picture/36/${nr}.jpeg`, klein: `https://wtvpict.feratel.com/picture/37/${nr}.jpeg`,
  takt: 300, neu: "etwa alle 20 Minuten neu", seite: `https://webtv.feratel.com/webtv/?design=v5&cam=${nr}` });
const PANOMAX = (nr, seite) => ({ foto: `https://live-image.panomax.com/cams/${nr}/recent_hd.jpg`, klein: `https://live-image.panomax.com/cams/${nr}/recent_reduced.jpg`,
  rundblick: true, takt: 300, neu: "etwa alle 10 Minuten neu", seite });
const BILD = (foto, seite, takt = 300, neu = "etwa alle 10 Minuten neu") => ({ foto, takt, neu, seite });
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });

const KAMERAS = [
  { id: "nb-fuerth", farben: ["#4a5a94", "#d8b8a0"], ort: "Fürth, Rathausturm", blick: "Stadtblick mit Laufband des Senders NEWS5", ...YT("XyLQwrkmvyk") },
  { id: "nb-kaiserburg", gruppe: "Nürnberg & Fürth", farben: ["#3f5f9c", "#c8d4ec"], ort: "Nürnberg, Kaiserburg", blick: "Burg über den Dächern der Altstadt", ...FERATEL(3020) },
  { id: "nb-fernmeldeturm", gruppe: "Nürnberg & Fürth", farben: ["#6a5a84", "#f0c088"], ort: "Nürnberg, Fernmeldeturm", blick: "Die ganze Stadt von oben", ...PANOMAX(1090, "https://nuernberg.panomax.com/") },
  { id: "nb-zirndorf", gruppe: "Nürnberg & Fürth", farben: ["#54608c", "#d8c8b8"], ort: "Zirndorf", blick: "Vom Kirchturm St. Rochus über die Dächer", ...BILD("https://webcam.zirndorf.de/rochus/weit/gross-1920.jpg", "https://www.zirndorf.de/webcam", 120, "alle paar Minuten neu") },

  { id: "nb-erlangen", gruppe: "Erlangen & Bamberg", farben: ["#7a5a80", "#e8b098"], ort: "Erlangen", blick: "Vom Schornstein der Stadtwerke auf die Innenstadt", ...BILD("https://www.funklust.de/webcam/estw.jpg", "https://www.visit-erlangen.de/webcams/3/", 180) },
  { id: "nb-storchennest", gruppe: "Erlangen & Bamberg", farben: ["#35588f", "#c4d0e8"], ort: "Erlangen, Storchennest", blick: "Auf dem Dach des Steinbach Bräu, Störche ab Februar", ...BILD("https://jabaru.dyndns.org/pics/aktuell.jpg", "https://www.visit-erlangen.de/webcams/2/", 120, "jede Minute neu") },
  { id: "nb-bamberg", gruppe: "Erlangen & Bamberg", farben: ["#8a6a5a", "#f0c890"], ort: "Bamberg, Flugplatz", blick: "Hügel östlich der Stadt", ...BILD("https://media.aeroclub-bamberg.de/webcam/cam3.jpg", "https://aeroclub-bamberg.de/webcams/", 120, "jede Minute neu") },

  { id: "nb-brombachsee", gruppe: "Fränkisches Seenland & Umland", farben: ["#5a5484", "#e0b080"], ort: "Großer Brombachsee", blick: "Strand und Steg in Allmannsdorf", ...BILD("https://www.addicted-sports.com/fileadmin/webcam/brombachsee/current/1200.jpg", "https://www.addicted-sports.com/webcam/brombachsee/allmannsdorf/") },
  { id: "nb-neumarkt", gruppe: "Fränkisches Seenland & Umland", farben: ["#4a5a94", "#d8b8a0"], ort: "Neumarkt, Münster St. Johannes", blick: "Vom Turm auf den Marktplatz", ...FERATEL(3046) },
  { id: "nb-wolfstein", gruppe: "Fränkisches Seenland & Umland", farben: ["#3f5f9c", "#c8d4ec"], ort: "Neumarkt, Burgruine Wolfstein", blick: "Weit über das Tal", ...FERATEL(3045) },
  { id: "nb-treuchtlingen", gruppe: "Fränkisches Seenland & Umland", farben: ["#6a5a84", "#f0c088"], ort: "Treuchtlingen", blick: "Rathausplatz mit Kirche", ...BILD("https://webcam.treuchtlingen.de/Rathausplatz.jpg", "https://www.treuchtlingen.de/webcam") },
  { id: "nb-pottenstein", gruppe: "Fränkisches Seenland & Umland", farben: ["#54608c", "#d8c8b8"], ort: "Pottenstein", blick: "Sommerrodelbahn in der Fränkischen Schweiz", ...FERATEL(3060) },
  { id: "nb-klausenlift", gruppe: "Fränkisches Seenland & Umland", farben: ["#7a5a80", "#e8b098"], ort: "Mehlmeisel, Klausenlift", blick: "Skihang im Fichtelgebirge", ...FERATEL(3101) },
];

const EXTERN = [
  { ort: "Flughafen Nürnberg", blick: "Livevideo vom Vorfeld", seite: "https://www.airport-nuernberg.de/de/webcam" },
  { ort: "Rothenburg ob der Tauber", blick: "Livevideo vom Rathausturm", seite: "https://www.rothenburg-tourismus.de/webcam/" },
  { ort: "Bamberg, Altstadt", blick: "Livevideo von der Regnitz", seite: "https://www.wetter.com/hd-live-webcams/deutschland/bamberg-altstadt-regnitz/5162d06027256/" },
  { ort: "Dechsendorfer Weiher", blick: "Badesee bei Erlangen", seite: "https://www.visit-erlangen.de/webcam/dechsendorfer-weiher/" },
];
