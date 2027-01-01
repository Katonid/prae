// Kameraliste „London“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const TFL = (nr) => ({ foto: `https://s3-eu-west-1.amazonaws.com/jamcams.tfl.gov.uk/00001.${nr}.jpg`,
  takt: 120, neu: "alle paar Minuten neu", seite: "https://tfl.gov.uk/traffic/status/" });
const FLUG = "Flughäfen & Züge", STRASSEN = "Straßen & Plätze";

const KAMERAS = [
  { id: "lo-towerbridge", farben: ["#3f5a98", "#e8b890"], ort: "Tower Bridge", blick: "Vom Hausboot „The Harpy“ auf der Themse", ...YT("83sCcioKwWk") },
  { id: "lo-londonbridge", farben: ["#46608c", "#d8b0a0"], ort: "London Bridge", blick: "Themse und Hochhäuser der City, von der „Golden Hinde“", ...YT("P-NlDyi02LM") },
  { id: "lo-abbeyroad", farben: ["#6a4f78", "#e8d0b8"], ort: "Abbey Road", blick: "Der Zebrastreifen der Beatles", ...YT("zMCea32gpmg") },
  { id: "lo-nottinghill", farben: ["#8a4a50", "#f0b878"], ort: "Notting Hill Gate", blick: "Rote Busse an der U-Bahn-Station", ...YT("2o4fGPEcbhI") },
  { id: "lo-west", farben: ["#54508c", "#f0b080"], ort: "West-London", blick: "Über die Dächer", ...YT("FXnoXh01nDs") },

  { id: "lo-heathrow", gruppe: FLUG, farben: ["#3f64a8", "#d0c8d8"], ort: "Flughafen Heathrow", blick: "Starts und Landungen auf beiden Bahnen", ...YT("vCMwqUQ0QMA") },
  { id: "lo-city", gruppe: FLUG, farben: ["#4a68a0", "#e0b8a0"], ort: "London City Airport", blick: "Steile Anflüge zwischen den Docks", ...YT("ZrcscmsH9Io") },
  { id: "lo-barking", gruppe: FLUG, farben: ["#5a5078", "#d8a888"], ort: "Barking", blick: "Gleise im Osten der Stadt", ...YT("OE7Q7oxD5_w") },

  { id: "lo-piccadilly", gruppe: STRASSEN, farben: ["#7a3f70", "#f0a890"], ort: "Piccadilly Circus", blick: "Kreuzung unter den Leuchtreklamen", ...TFL("07450") },
  { id: "lo-regent", gruppe: STRASSEN, farben: ["#5f4888", "#f0c8a0"], ort: "Regent Street", blick: "Einkaufsstraße an der Conduit Street", ...TFL("07451") },
  { id: "lo-shaftesbury", gruppe: STRASSEN, farben: ["#8a4a60", "#f8c890"], ort: "Shaftesbury Avenue", blick: "Theaterviertel am Rand von Chinatown", ...TFL("07458") },
  { id: "lo-oxford", gruppe: STRASSEN, farben: ["#6a4a80", "#e0b0a0"], ort: "Oxford Street", blick: "An der Orchard Street", ...TFL("08858") },
  { id: "lo-stgiles", gruppe: STRASSEN, farben: ["#54589a", "#d8b8c0"], ort: "St Giles Circus", blick: "An der Tottenham Court Road", ...TFL("07301") },
  { id: "lo-westminster", gruppe: STRASSEN, farben: ["#3f5288", "#e0c098"], ort: "Westminster Bridge", blick: "An der York Road, nahe dem London Eye", ...TFL("04502") },
  { id: "lo-parliament", gruppe: STRASSEN, farben: ["#4a4a78", "#d8b080"], ort: "Parliament Square", blick: "Vor dem Parlament", ...TFL("06501") },
  { id: "lo-towerapproach", gruppe: STRASSEN, farben: ["#6a5068", "#e0a880"], ort: "Tower Bridge Approach", blick: "Nördliche Auffahrt zur Brücke", ...TFL("03500") },
  { id: "lo-albertbridge", gruppe: STRASSEN, farben: ["#4f4f90", "#e8c0d0"], ort: "Albert Bridge", blick: "Die Hängebrücke in Chelsea", ...TFL("06549") },
  { id: "lo-bakerstreet", gruppe: STRASSEN, farben: ["#70486a", "#e0b898"], ort: "Baker Street", blick: "Ecke Marylebone Road", ...TFL("07393") },
  { id: "lo-camden", gruppe: STRASSEN, farben: ["#8a5048", "#e8b888"], ort: "Camden Town", blick: "Camden High Street", ...TFL("09551") },
];
const EXTERN = [];
