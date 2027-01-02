// Kameraliste „Prag“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const PANOMAX = (nr, seite) => ({ foto: `https://live-image.panomax.com/cams/${nr}/recent_hd.jpg`, klein: `https://live-image.panomax.com/cams/${nr}/recent_reduced.jpg`,
  rundblick: true, takt: 300, neu: "etwa alle 10 Minuten neu", seite });
const STADT = (nr) => ({ foto: `https://bezpecnost.praha.eu/Intens.CrisisPortalInfrastructureApp/cameras/${nr}/image`,
  takt: 120, neu: "alle paar Minuten neu", seite: "https://bezpecnost.praha.eu/mapy/kamery" });

const KAMERAS = [
  { id: "pr-mozart", farben: ["#4a5a94", "#d8b8a0"], ort: "Moldau und Kleinseite", blick: "Vom Hotel Mozart zum Petřín und zur Burg", ...YT("kvYMIaXclIE") },
  { id: "pr-hauptbahnhof", farben: ["#3f5f9c", "#c8d4ec"], ort: "Hauptbahnhof", blick: "Züge vor der großen Bahnsteighalle", ...YT("tmlE1ct0cYk") },
  { id: "pr-dvorecky", farben: ["#6a5a84", "#f0c088"], ort: "Dvorecký-Brücke", blick: "Neue Brücke über die Moldau", ...YT("7AjCwy00mJY") },
  { id: "pr-zentrum", farben: ["#54608c", "#d8c8b8"], ort: "Prag von oben", blick: "Über die Dächer zum Zentrum", ...YT("3C8W4Rlgiog") },
  { id: "pr-vrsovice", farben: ["#7a5a80", "#e8b098"], ort: "Vršovice", blick: "Stadtteil mit Stadion im Südosten", ...YT("RecTp45_lSg") },
  { id: "pr-flughafen", farben: ["#35588f", "#c4d0e8"], ort: "Flughafen Václav Havel", blick: "Starts und Landungen", ...YT("Deo_lcwn8lk") },
  { id: "pr-karlsbruecke-ost", gruppe: "Karlsbrücke & Altstadt", farben: ["#8a6a5a", "#f0c890"], ort: "Karlsbrücke, Kleinseitner Turm", blick: "Über die Brücke auf die Altstadt", ...STADT(101201) },
  { id: "pr-karlsbruecke-west", gruppe: "Karlsbrücke & Altstadt", farben: ["#5a5484", "#e0b080"], ort: "Karlsbrücke, Altstädter Turm", blick: "Über die Brücke zur Burg", ...STADT(101200) },
  { id: "pr-burg", gruppe: "Karlsbrücke & Altstadt", farben: ["#4a5a94", "#d8b8a0"], ort: "Prager Burg", blick: "Burg, Karlsbrücke und Moldau", ...{ ...PANOMAX(4516, "https://www.themozart.com/"), rundblick: false } },
  { id: "pr-petrin", gruppe: "Karlsbrücke & Altstadt", farben: ["#3f5f9c", "#c8d4ec"], ort: "Aussichtsturm Petřín", blick: "Die ganze Stadt im Rundblick", ...PANOMAX(4341, "https://prague.eu/en/prague-towers") },
  { id: "pr-rudolfinum", gruppe: "Karlsbrücke & Altstadt", farben: ["#6a5a84", "#f0c088"], ort: "Rudolfinum", blick: "Jan-Palach-Platz am Konzerthaus", ...STADT(101195) },
  { id: "pr-marienplatz", gruppe: "Karlsbrücke & Altstadt", farben: ["#54608c", "#d8c8b8"], ort: "Marienplatz", blick: "Mariánské náměstí am Neuen Rathaus", ...STADT(101164) },

  { id: "pr-hlavkuv", gruppe: "Rund um das Zentrum", farben: ["#7a5a80", "#e8b098"], ort: "Hlávka-Brücke", blick: "Moldau und Uferstraße", ...STADT(500062) },
  { id: "pr-kinsky", gruppe: "Rund um das Zentrum", farben: ["#35588f", "#c4d0e8"], ort: "Kinský-Platz", blick: "Straßenbahnen in Smíchov", ...STADT(500508) },
  { id: "pr-zizkov", gruppe: "Rund um das Zentrum", farben: ["#8a6a5a", "#f0c890"], ort: "Žižkov", blick: "Straßenbahngleise in der Seifertova", ...STADT(303026) },
  { id: "pr-negrelli", gruppe: "Rund um das Zentrum", farben: ["#5a5484", "#e0b080"], ort: "Am Negrelli-Viadukt", blick: "Uferstraße in Holešovice", ...STADT(107048) },
];

const EXTERN = [
  { ort: "Altstädter Ring", blick: "Livevideo mit Rathausuhr und Teynkirche", seite: "https://www.skylinewebcams.com/de/webcam/czech-republic/prague/prague/old-town.html" },
  { ort: "Karlsbrücke und Burg", blick: "Livevideo", seite: "https://www.skylinewebcams.com/de/webcam/czech-republic/prague/prague/prague.html" },
];
