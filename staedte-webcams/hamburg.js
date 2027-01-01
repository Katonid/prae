// Kameraliste „Hamburg“ der App „Webcams live“. Herkunft: CLAUDE.md in diesem Ordner.
const YT = (id) => ({ youtube: id, seite: `https://www.youtube.com/watch?v=${id}` });
const LIVESPOTTING = (ordner, id) => ({ stream: `https://cdn.livespotting.com/vpu/${ordner}/${id}.m3u8`, seite: `https://livespotting.tv/deutschland/hamburg/${id}` });
const ELBE = (kennung, seite) => ({ stream: `https://webcam.solutionshosted.de/memfs/${kennung}.m3u8`, seite: `https://grassau.com/webcams/${seite}` });
const WEDEL = "Elbabwärts & Wedel";

const KAMERAS = [
  { id: "hh-michel", farben: ["#3f5490", "#e8b880"], ort: "Hamburger Michel", blick: "Rundblick über Hafen, Elbphilharmonie und Stadt", ...LIVESPOTTING("8p96b3b9", "l2mucuq9") },
  { id: "hh-cruisecenter", farben: ["#3a5c98", "#d8b8a8"], ort: "Cruise Center Altona", blick: "Schwenk über Elbe und Werften", ...LIVESPOTTING("snvfy5ws", "8o4b2fw4") },
  { id: "hh-kontorhaus", farben: ["#6a4a60", "#e0a888"], ort: "Kontorhausviertel", blick: "Über die Dächer zu den Kirchtürmen", ...LIVESPOTTING("ae9twnah", "0rv6h4hx") },
  { id: "hh-hafenlive", farben: ["#44689c", "#f0b890"], ort: "Hamburger Hafen", blick: "Wechselnde Blicke auf die Schiffe", ...YT("AKgGrHtSOWo") },
  { id: "hh-elbblick", farben: ["#4a5a8c", "#d0b0b8"], ort: "Hafenpanorama", blick: "Weiter Blick über die Elbe", ...YT("P1A1b3R3Se4") },
  { id: "hh-altona-rund", farben: ["#54588c", "#f0b078"], ort: "Altona, Rundblick", blick: "Vom Augustinum am Elbufer", ...ELBE("4017981d-2fa7-4d32-bfe2-4693242019b7", "altona/altona_ptz") },
  { id: "hh-altona-sued", farben: ["#3f5088", "#e8a880"], ort: "Altona, Containerhafen", blick: "Auf die Kräne am anderen Ufer", ...ELBE("6de6d0eb-e8a1-4ee3-8f18-3ad68a68d6ed", "altona/altona_sueden") },

  { id: "hh-willkomm", gruppe: WEDEL, farben: ["#3a6098", "#e0c0a0"], ort: "Willkomm-Höft", blick: "Anleger und Schiffsbegrüßung in Wedel", ...ELBE("1b487698-4bd0-4e28-8e84-469b3300cc57", "faehrhaus/wsf4") },
  { id: "hh-faehrhaus-rund", gruppe: WEDEL, farben: ["#46609c", "#d8c0b8"], ort: "Schulauer Fährhaus", blick: "Promenade, Hafen und Strandbad", ...ELBE("3e9a2a2a-095a-4cb6-ba89-a27dd2e8effb", "faehrhaus/wsf1") },
  { id: "hh-faehrhaus-ost", gruppe: WEDEL, farben: ["#5a5a8c", "#e8b090"], ort: "Elbe bei Wedel", blick: "Flussaufwärts in Richtung Hamburg", ...ELBE("20e30e12-e2d5-474f-9462-cbf5c96e3988", "faehrhaus/wsf3") },
  { id: "hh-schulau-sued", gruppe: WEDEL, farben: ["#4a5484", "#d0b8a0"], ort: "Schulauer Hafen", blick: "Auf die Hafeneinfahrt", ...ELBE("8d4b2999-8980-4f9e-899e-9989e5afcc76", "schneider/schneider_sued") },
  { id: "hh-schulau-west", gruppe: WEDEL, farben: ["#40588c", "#c8b8c0"], ort: "Schulauer Hafen, Westmole", blick: "Ostkai, Hafenbecken und Elbe", ...ELBE("6cebdcf3-b115-48ad-a718-25a944f42159", "schneider/schneider_west") },
  { id: "hh-strandbad", gruppe: WEDEL, farben: ["#4a6ca4", "#f0d0a0"], ort: "Strandbad Wedel", blick: "Bucht und vorbeiziehende Schiffe", ...ELBE("ea4d3af5-260c-4a04-88d3-7b33441050a0", "strandbad/strandbad") },
  { id: "hh-wasserturm-elbe", gruppe: WEDEL, farben: ["#54648c", "#d8b8a8"], ort: "Wasserturm Wedel", blick: "Über die Dächer zur Elbe", ...ELBE("b423783c-7975-4f18-8351-4f6a0a357e19", "wasserturm/wasserturm_elbe") },
  { id: "hh-wasserturm-stadt", gruppe: WEDEL, farben: ["#6a5478", "#e8b890"], ort: "Wedel, Innenstadt", blick: "Vom Wasserturm über die Stadt", ...ELBE("44601ca6-d93c-4f8f-ae55-ae167559b9b2", "wasserturm/wasserturm_stadt") },
  { id: "hh-luehe", gruppe: WEDEL, farben: ["#3f6aa4", "#e8c098"], ort: "Lühe-Anleger", blick: "Fähre und große Schiffe vor dem Alten Land", ...YT("sFCKinW4SZs") },
];
const EXTERN = [];
