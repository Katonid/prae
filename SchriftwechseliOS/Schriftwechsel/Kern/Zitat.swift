import Foundation

/// Trennt das neu Geschriebene vom mitgeschickten früheren Schriftwechsel.
/// Im Verlauf steht die zitierte Mail ohnehin direkt daneben.
enum Zitat {
    static func trennen(_ text: String, betreff: String = "") -> (neu: String, zitat: String) {
        // Bei Weiterleitungen IST der angehängte Teil der Inhalt.
        let b = betreff.lowercased()
        if ["wg:", "fwd:", "fw:"].contains(where: b.hasPrefix) { return (text, "") }

        let zeilen = text.components(separatedBy: "\n")
        guard let schnitt = anfang(zeilen) else { return (text, "") }
        let neu = zeilen[..<schnitt].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        // Antworten unter oder zwischen dem Zitat: nichts wegschneiden.
        if neu.isEmpty || antwortetImZitat(zeilen[schnitt...]) { return (text, "") }
        return (neu, zeilen[schnitt...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func anfang(_ z: [String]) -> Int? {
        for i in z.indices {
            let s = z[i].trimmingCharacters(in: .whitespaces)
            if s.isEmpty { continue }
            if s.hasPrefix(">") { return i }
            let k = s.lowercased()
            if k.hasPrefix("--"), k.contains("ursprüngliche nachricht") || k.contains("original message") || k.contains("originalnachricht") { return i }
            if k.hasPrefix("________") , i + 1 < z.count, istKopfblock(z, i + 1) { return i }
            if istKopfblock(z, i) { return i }
            if istEinleitung(z, i) { return i }
        }
        return nil
    }

    /// „Am 3. Mai 2026 um 10:12 schrieb Erika Muster <…>:“ — oft umbrochen.
    private static func istEinleitung(_ z: [String], _ i: Int) -> Bool {
        let erste = z[i].trimmingCharacters(in: .whitespaces)
        guard ["Am ", "On ", "Le ", "Gesendet: "].contains(where: erste.hasPrefix), erste.contains(where: \.isNumber) else { return false }
        var ganz = ""
        for j in i..<min(i + 4, z.count) {
            let s = z[j].trimmingCharacters(in: .whitespaces)
            if s.isEmpty && !ganz.hasSuffix(":") { if j > i { break } }
            ganz += (ganz.isEmpty ? "" : " ") + s
            if s.hasSuffix(":") {
                return ganz.count < 400 && (ganz.contains("schrieb") || ganz.contains("wrote") || ganz.contains("a écrit") || ganz.contains("geschrieben"))
            }
        }
        return false
    }

    /// Outlook: Von: / Gesendet: / An: / Betreff: untereinander.
    private static func istKopfblock(_ z: [String], _ i: Int) -> Bool {
        func bereinigt(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " *\t")).lowercased() }
        let erste = bereinigt(z[i])
        guard erste.hasPrefix("von:") || erste.hasPrefix("from:") else { return false }
        let folge = z[i..<min(i + 8, z.count)].map(bereinigt)
        let datum = folge.contains { s in ["gesendet:", "sent:", "datum:", "date:"].contains(where: s.hasPrefix) }
        let ziel = folge.contains { s in ["an:", "to:", "betreff:", "subject:"].contains(where: s.hasPrefix) }
        return datum && ziel
    }

    private static func antwortetImZitat(_ rest: ArraySlice<String>) -> Bool {
        guard let erstes = rest.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix(">") }) else { return false }
        for zeile in rest[erstes...] {
            let s = zeile.trimmingCharacters(in: .whitespaces)
            if s == "--" { return false } // Signatur
            if !s.isEmpty && !s.hasPrefix(">") { return true }
        }
        return false
    }
}
