// Kameraliste „Bordeaux & Royan“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const VUE = "https://www.viewsurf.com/univers/";
// Bildname wechselt mit jeder Aufnahme: Die App sucht auf der Seite den neuesten in diesem Ordner.
const SUCHE = (pfad, ordner) => ({ bildseite: VUE + pfad, bildordner: `filmssite.viewsurf.com/${ordner}/`, takt: 300, neu: "etwa alle 30 Minuten neu", seite: VUE + pfad });
const FEST = (ordner, seite) => ({ foto: `https://filmspv.viewsurf.com/${ordner}/media.jpg`, klein: `https://filmspv.viewsurf.com/${ordner}/media_tn.jpg`, takt: 180, neu: "etwa alle 10 Minuten neu", seite });
const ROYAN = (ordner, name) => FEST(ordner, `https://www.royanatlantique.fr/webcam/${name}/`);
const STADT = "Bordeaux", MEDOC = "Médoc", KUESTE = "Royan & Umgebung", BUCHT = "Arcachon";

const KAMERAS = [
  { id: "bx-mornac", farben: ["#4a5a8c", "#e0c0a0"], ort: "Mornac-sur-Seudre", blick: "Kleiner Austernhafen", ...YT("CeWhfDliulQ") },
  { id: "bx-tremblade", farben: ["#3f5c94", "#e0c8b0"], ort: "La Tremblade", blick: "Austernhafen an der Seudre", ...YT("tYGBKZsADdk") },
  { id: "bx-chassiron", farben: ["#34609c", "#e8dcd0"], ort: "Île d’Oléron", blick: "Am Leuchtturm von Chassiron", ...YT("kpzKmQUMh4E") },

  { id: "bx-bourse", gruppe: STADT, farben: ["#3c64a8", "#f0c070"], ort: "Place de la Bourse", blick: "Prachtfassaden an der Garonne", ...SUCHE("ville/vue/890-france-aquitaine-bordeaux-place-de-la-bourse", "bordeaux04/place_de_la_bourse") },
  { id: "bx-ehrenponton", gruppe: STADT, farben: ["#54587c", "#d8c8d0"], ort: "Ponton d’Honneur", blick: "Altstadt über den Fluss", ...SUCHE("plage/vue/14712-france-aquitaine-bordeaux-ponton-dhonneur", "bordeaux04/ponton_honneur") },
  { id: "bx-panorama", gruppe: STADT, farben: ["#4860a4", "#d8c8e0"], ort: "Garonne im Rundblick", blick: "Flussbogen mit der ganzen Uferfront", rundblick: true, ...SUCHE("ville/vue/888-france-aquitaine-bordeaux-panoramique-ponton-dhonneur", "bordeaux04/panoramique") },
  { id: "bx-quinconces", gruppe: STADT, farben: ["#505c88", "#e0d4c4"], ort: "Place des Quinconces", blick: "Einer der größten Plätze Europas", ...SUCHE("ville/vue/1938-france-aquitaine-bordeaux-place-des-quinconces", "bordeaux04/place_des_quinconces") },
  { id: "bx-quinconces-fluss", gruppe: STADT, farben: ["#585c84", "#d8ccd0"], ort: "Quinconces und Chartrons", blick: "Uferfront mit Saint-Louis", ...SUCHE("ville/vue/19316-france-aquitaine-bordeaux-quinconces-et-fleuve", "bordeaux04/quinconces_et_fleuve") },
  { id: "bx-parlier", gruppe: STADT, farben: ["#4c4c78", "#f0ccb0"], ort: "Pont de Pierre", blick: "Steinbrücke und Boote am Ponton Yves Parlier", ...SUCHE("ville/vue/1937-france-aquitaine-bordeaux-ponton-yves-parlier", "bordeaux04/ponton_yves_parlier") },
  { id: "bx-chartrons", gruppe: STADT, farben: ["#3c6cac", "#e0dcd0"], ort: "Quai des Chartrons", blick: "Vom rechten Ufer auf das alte Weinhändlerviertel", ...SUCHE("ville/vue/18716-france-aquitaine-bordeaux-quai-des-chartrons", "bordeaux08/vue1") },
  { id: "bx-escale", gruppe: STADT, farben: ["#4c6094", "#f0e0c0"], ort: "Escale à Bordeaux", blick: "Häuserzeile, wo die Kreuzfahrtschiffe anlegen", ...SUCHE("ville/vue/18718-france-aquitaine-bordeaux-escale-a-bordeaux", "bordeaux08/vue2") },
  { id: "bx-hangars", gruppe: STADT, farben: ["#4c68a4", "#e0d4c8"], ort: "Hangars", blick: "Garonne flussabwärts zur Cité du Vin", ...SUCHE("ville/vue/18720-france-aquitaine-bordeaux-les-hangars-et-la-cite-du-vin", "bordeaux08/vue3") },
  { id: "bx-chartrons-rund", gruppe: STADT, farben: ["#5060a0", "#e0c0c0"], ort: "Chartrons im Rundblick", blick: "Vom rechten Garonneufer", rundblick: true, ...SUCHE("ville/vue/18714-france-aquitaine-bordeaux-les-quais-des-chartrons", "bordeaux08/panoramique") },
  { id: "bx-chaban", gruppe: STADT, farben: ["#54587c", "#d0c8d0"], ort: "Pont Chaban-Delmas", blick: "Hubbrücke mit ihren vier Türmen", ...SUCHE("ville/vue/17534-france-aquitaine-bordeaux-pont-chaban-delmas", "bordeaux05/16/25") },
  { id: "bx-citeduvin", gruppe: STADT, farben: ["#4c5480", "#ccc8d4"], ort: "Ponton de la Cité du Vin", blick: "Anleger der Flussfähre", ...SUCHE("ville/vue/17536-france-aquitaine-bordeaux-ponton-de-la-cite-du-vin", "bordeaux05/17/26") },
  { id: "bx-simoneveil", gruppe: STADT, farben: ["#4c4c74", "#d0b8c0"], ort: "Pont Simone Veil", blick: "Breite neue Brücke im Süden der Stadt", ...SUCHE("ville/vue/17394-france-aquitaine-bordeaux-pont-simone-veil-rive-gauche", "bordeaux06/video"), neu: "etwa jede Stunde neu" },

  { id: "bx-soulac", gruppe: MEDOC, farben: ["#4c6490", "#e0ccb8"], ort: "Soulac-sur-Mer", blick: "Hauptstrand an der Spitze des Médoc", ...SUCHE("plage/vue/15744-france-aquitaine-soulac-sur-mer-la-plage", "soulac01/plage") },
  { id: "bx-soulac-rund", gruppe: MEDOC, farben: ["#4870a8", "#f0dcb8"], ort: "Soulac im Rundblick", blick: "Strand und Promenade", rundblick: true, ...SUCHE("surf/vue/15742-france-aquitaine-soulac-sur-mer-panoramique-hd", "soulac01/panoramique") },
  { id: "bx-montalivet", gruppe: MEDOC, farben: ["#3c5484", "#e0c8a8"], ort: "Montalivet", blick: "Atlantikstrand mit Dünen", ...FEST("montalivet01_live", VUE + "plage/vue/13898-france-aquitaine-vendays-montalivet-live") },
  { id: "bx-montalivet-rund", gruppe: MEDOC, farben: ["#4c608c", "#dcccc0"], ort: "Montalivet im Rundblick", blick: "Brandung und Dünen", rundblick: true, ...SUCHE("plage/vue/13896-france-aquitaine-vendays-montalivet-panoramique-hd", "montalivet01/panoramique") },
  { id: "bx-hourtin", gruppe: MEDOC, farben: ["#50608c", "#f0dcb0"], ort: "Hourtin, Strand", blick: "Am größten Süßwassersee Frankreichs", ...SUCHE("plage/vue/11106-france-aquitaine-hourtin-plage", "hourtin01/plage") },
  { id: "bx-hourtin-hafen", gruppe: MEDOC, farben: ["#545880", "#e0d4d0"], ort: "Hourtin, Hafen", blick: "Segelboote am See", ...SUCHE("plage/vue/18164-france-aquitaine-hourtin-port", "hourtin01/port") },
  { id: "bx-carcans", gruppe: MEDOC, farben: ["#58587c", "#f0d8b8"], ort: "Carcans-Maubuisson", blick: "Seestrand unter Kiefern", ...SUCHE("plage/vue/1255-france-aquitaine-carcans-la-plage", "carcans02/la_plage") },
  { id: "bx-lacanau", gruppe: MEDOC, farben: ["#48608c", "#dcd8d8"], ort: "Lacanau-Océan", blick: "Wellen am Hauptstrand", ...FEST("viewsurf01_15_31", "https://www.medoc-atlantique.com/lacanau/webcam-et-meteo-de-lacanau/") },
  { id: "bx-lacanau-surfclub", gruppe: MEDOC, farben: ["#4c5c88", "#e0d0c0"], ort: "Lacanau, Surfclub", blick: "Brandung für Wellenreiter", ...SUCHE("surf/vue/658-france-aquitaine-lacanau-lacanau-surf-club", "viewsurf01/4/8") },
  { id: "bx-lacanau-nord", gruppe: MEDOC, farben: ["#485884", "#dcd4d0"], ort: "Lacanau, Nordstrand", blick: "Am Posten der Rettungsschwimmer", ...SUCHE("surf/vue/660-france-aquitaine-lacanau-poste-de-secours-nord", "viewsurf01/5/11") },

  { id: "bx-pontaillac", gruppe: KUESTE, farben: ["#505c84", "#f0d0a8"], ort: "Royan, Pontaillac", blick: "Badebucht mit Villen", ...ROYAN("royanpontaillac_live", "royan-plage-de-pontaillac") },
  { id: "bx-didonne", gruppe: KUESTE, farben: ["#4c68a0", "#e0c8a8"], ort: "Saint-Georges-de-Didonne", blick: "Langer Sandstrand an der Gironde", ...ROYAN("didonne01_2_2", "saint-georges-de-didonne-grande-plage") },
  { id: "bx-nauzan", gruppe: KUESTE, farben: ["#4868a0", "#e8d4b8"], ort: "Vaux-sur-Mer", blick: "Strand von Nauzan", ...ROYAN("vauxsurmer01_live", "vaux-sur-mer-plage-de-nauzan") },
  { id: "bx-grandecote", gruppe: KUESTE, farben: ["#4c78b8", "#f0dcd0"], ort: "Saint-Palais-sur-Mer", blick: "Felsen und Brandung an der Grande Côte", ...ROYAN("stpalais02_live", "saint-palais-sur-mer-grande-cote") },
  { id: "bx-palmyre", gruppe: KUESTE, farben: ["#4c5880", "#f0d090"], ort: "La Palmyre", blick: "Katamarane an der Bonne Anse", ...ROYAN("lapalmyre_live", "les-mathes-la-palmyre-bonne-anse") },
  { id: "bx-coubre", gruppe: KUESTE, farben: ["#3c5c9c", "#f0c8b8"], ort: "Phare de la Coubre", blick: "Wilde Küste am Leuchtturm", ...ROYAN("cotesauvage_live", "la-tremblade-phare-de-la-coubre") },
  { id: "bx-ronce", gruppe: KUESTE, farben: ["#486898", "#d8c088"], ort: "Ronce-les-Bains", blick: "Strand La Cèpe gegenüber der Insel Oléron", ...ROYAN("ronce_live.stream", "ronce-les-bains-plage-de-la-cepe") },
  { id: "bx-meschers", gruppe: KUESTE, farben: ["#5068a0", "#d8c8b8"], ort: "Meschers-sur-Gironde", blick: "Strand Les Nonnes unter den Kreidefelsen", ...ROYAN("meschers01_live", "meschers-sur-gironde-plage-des-nonnes") },

  { id: "bx-arcachon", gruppe: BUCHT, farben: ["#54689c", "#f0c880"], ort: "Arcachon", blick: "Strand und Seebrücke Thiers", ...FEST("arcachon01_live", "https://www.arcachon.com/tourisme/pratique/la-webcam/") },
  { id: "bx-arcachon-hafen", gruppe: BUCHT, farben: ["#50689c", "#dcd0dc"], ort: "Arcachon, Hafen", blick: "Großer Yachthafen", ...FEST("portarcachon02_live", VUE + "plage/vue/19410-france-aquitaine-arcachon-live") },
  { id: "bx-arcachon-einfahrt", gruppe: BUCHT, farben: ["#54609c", "#d8c8d4"], ort: "Arcachon, Hafeneinfahrt", blick: "Mole und Bucht", ...FEST("portarcachon01_live", VUE + "plage/vue/19408-france-aquitaine-arcachon-le-port") },
];
const EXTERN = [
  { ort: "Royan, Hafen", blick: "Livevideo beim Tourismusbüro", seite: "https://www.royanatlantique.fr/webcam/royan-port-de-royan/" },
  { ort: "Royan, Grande Conche", blick: "Livevideo beim Tourismusbüro", seite: "https://www.royanatlantique.fr/webcam/royan-plage-de-la-grande-conche/" },
];
