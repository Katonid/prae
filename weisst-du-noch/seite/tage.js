// Welche Aufnahmen gehören zu welchem Tag? Reine Rechnung, ohne Oberfläche.
'use strict';
const TAG_MS = 86400000;

// Kalendertage als UTC-Mitternacht: So verschiebt keine Sommerzeit einen Tag.
function tagNr(jahr, monat, tag) { return Date.UTC(jahr, monat - 1, tag) / TAG_MS; }

function jahrestag(jahr, monat, tag) {
  const schaltjahr = new Date(Date.UTC(jahr, 1, 29)).getUTCMonth() === 1;
  // Aufnahmen vom 29. Februar erscheinen in anderen Jahren am 28.
  if (monat === 2 && tag === 29 && !schaltjahr) tag = 28;
  return tagNr(jahr, monat, tag);
}

// heute = [Jahr, Monat, Tag]. Liefert { abstand, gruppen: [{ jahre, versatz, eintraege }] },
// jüngste Erinnerung zuerst. versatz > 0: Die Aufnahme entstand später im Jahr.
function erinnerungen(eintraege, heute) {
  const nrHeute = tagNr(...heute);
  let abstand = Infinity;
  let gruppen = new Map();
  for (const e of eintraege) {
    const [j, m, t] = e.zeit.slice(0, 10).split('-').map(Number);
    let bester = null;
    for (const jahr of [heute[0] - 1, heute[0], heute[0] + 1]) {
      const jahre = jahr - j;
      if (jahre < 1) continue;
      const versatz = jahrestag(jahr, m, t) - nrHeute;
      if (!bester || Math.abs(versatz) < Math.abs(bester.versatz)) bester = { jahre, versatz };
    }
    // Über ein halbes Jahr: Aufnahme aus dem laufenden Jahr, noch keine Erinnerung.
    if (!bester || Math.abs(bester.versatz) > Math.min(abstand, 183)) continue;
    if (Math.abs(bester.versatz) < abstand) {
      abstand = Math.abs(bester.versatz);
      gruppen = new Map();
    }
    const schluessel = bester.jahre + '/' + bester.versatz;
    if (!gruppen.has(schluessel)) gruppen.set(schluessel, { ...bester, eintraege: [] });
    gruppen.get(schluessel).eintraege.push(e);
  }
  return {
    abstand,
    gruppen: [...gruppen.values()].sort((a, b) => a.jahre - b.jahre || a.versatz - b.versatz),
  };
}

function ueberschrift({ jahre, versatz }) {
  let text = jahre === 1 ? 'Vor einem Jahr' : `Vor ${jahre} Jahren`;
  const n = Math.abs(versatz);
  if (n) text += `, ${n === 1 ? 'einen Tag' : n + ' Tage'} ${versatz > 0 ? 'später' : 'früher'}`;
  return text;
}
