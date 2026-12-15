import Foundation
import MetricKit

// DER ABSTURZBERICHT VON iOS SELBST (KAPITELWEISE, ab 1.0.80).
//
// Befunde des Nutzers 12/2026 beim Druck-PDF, alle mit reichlich
// Arbeitsspeicher und Platte: abgebrochen auf Seite 124 mitten in einem
// TEXTblock, auf Seite 209 beim LADEN eines gewöhnlichen Fotos (3024 × 4032
// auf 1974 px), davor auf 132, 160 und 177. Jedes Mal eine andere Stelle
// im Ablauf — die `Absturzspur` sagt also nur, wo die Seitenschleife
// GERADE stand, nicht, was die App beendet hat. Das kann ein anderer Faden
// gewesen sein oder iOS selbst.
//
// Was es war, weiß iOS: Es legt zu jedem Absturz einen Bericht an
// (abgestürzter Faden, Signal, Ausnahme, beteiligte Bibliotheken) und
// reicht ihn über MetricKit beim nächsten Start an die App. Hier wird er
// auf die Platte gelegt und neben der Absturzspur angezeigt, kopierbar.
// Dazu die Zählung der Beendigungen im Vordergrund aus dem täglichen
// Bericht (Speichergrenze, Wachhund, Speicherzugriff …) — die meldet auch
// einen Speichertod, der als `JetsamEvent` keinen Absturzbericht bekommt.
//
// **Adressen der App selbst sind nicht aufgelöst** (dafür bräuchte es die
// Symboldatei des Baus); die Namen der Systembibliotheken (CoreText,
// ImageIO, CoreGraphics, libswiftCore …) sagen meist schon genug.
final class Systembericht: NSObject, MXMetricManagerSubscriber {
    static let shared = Systembericht()
    static let geaendert = Notification.Name("kapitelweise.systembericht")

    private static let sperre = NSLock()
    private static let hoechstens = 4

    private static var datei: URL? {
        (try? FileManager.default.url(for: .applicationSupportDirectory,
                                      in: .userDomainMask,
                                      appropriateFor: nil, create: true))?
            .appendingPathComponent("systembericht.txt")
    }

    /// Einmal beim Start: anmelden. iOS liefert danach, was es hat.
    func starten() {
        Self.ausnahmeNachholen()
        NSSetUncaughtExceptionHandler { ausnahme in
            Systembericht.ausnahmeSichern(ausnahme)
        }
        MXMetricManager.shared.add(self)
    }

    // DER GRUND EINER AUSNAHME, IM AUGENBLICK DES ABSTURZES (ab 1.0.81).
    //
    // Bericht von iOS zu 1.0.80 (Druck-PDF, Seite 147): „EXC_CRASH ·
    // SIGABRT", Faden 3, CoreGraphics → CoreFoundation → Objective-C-
    // Ausnahme — aber OHNE ihren Grund und ohne Funktionsnamen. Beides
    // kennt die App selbst, solange sie noch lebt: `NSException` trägt
    // Name und Grund, `callStackSymbols` die Namen der Systemfunktionen.
    // Geschrieben wird sofort und ohne Sperre (wer die Sperre hielt,
    // könnte genau der abgestürzte Faden sein) in eine eigene Datei; beim
    // nächsten Start wandert sie zu den übrigen Berichten.
    private static var ausnahmedatei: URL? {
        datei?.deletingLastPathComponent().appendingPathComponent("ausnahme.txt")
    }

    static func ausnahmeSichern(_ ausnahme: NSException) {
        var zeilen = ["Ausnahme in der App \u{00B7} " + zeitpunkt(Date())
                      + " \u{00B7} " + Absturzspur.Fassung.text]
        zeilen.append("Name: " + ausnahme.name.rawValue)
        zeilen.append("Grund: " + (ausnahme.reason ?? "(keiner)"))
        if let info = ausnahme.userInfo, !info.isEmpty {
            zeilen.append("Info: " + String(String(describing: info).prefix(600)))
        }
        zeilen.append("Faden: " + (Thread.isMainThread ? "Hauptfaden" : "Nebenfaden"))
        zeilen += ausnahme.callStackSymbols.prefix(40).map { "  " + $0 }
        guard let ziel = ausnahmedatei else { return }
        try? Data(zeilen.joined(separator: "\n").utf8).write(to: ziel)
    }

    private static func ausnahmeNachholen() {
        guard let ziel = ausnahmedatei,
              let daten = try? Data(contentsOf: ziel),
              let text = String(data: daten, encoding: .utf8), !text.isEmpty
        else { return }
        try? FileManager.default.removeItem(at: ziel)
        ablegen([text])
    }

    // MARK: - Lesen und Weglegen

    static func aufgelesen() -> String? {
        sperre.lock()
        defer { sperre.unlock() }
        guard let datei, let daten = try? Data(contentsOf: datei),
              let text = String(data: daten, encoding: .utf8),
              !text.isEmpty
        else { return nil }
        return text
    }

    static func weglegen() {
        sperre.lock()
        defer { sperre.unlock() }
        guard let datei else { return }
        try? FileManager.default.removeItem(at: datei)
    }

    /// Neue Berichte VORN anfügen, höchstens `hoechstens` behalten.
    private static func ablegen(_ berichte: [String]) {
        guard !berichte.isEmpty else { return }
        sperre.lock()
        if let datei {
            let alt = (try? String(contentsOf: datei, encoding: .utf8)) ?? ""
            let trenner = "\n\n\u{2014}\u{2014}\u{2014}\n\n"
            var alle = berichte
            alle += alt.components(separatedBy: trenner).filter { !$0.isEmpty }
            let text = alle.prefix(hoechstens).joined(separator: trenner)
            try? Data(text.utf8).write(to: datei, options: .atomic)
        }
        sperre.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: geaendert, object: nil)
        }
    }

    // MARK: - MetricKit

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        var berichte: [String] = []
        for payload in payloads {
            for absturz in payload.crashDiagnostics ?? [] {
                berichte.append(Self.text(absturz, zeit: payload.timeStampBegin))
            }
        }
        Self.ablegen(berichte)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        var berichte: [String] = []
        for payload in payloads {
            guard let ende = payload.applicationExitMetrics?.foregroundExitData else { continue }
            let zahlen: [(String, Int)] = [
                ("Speichergrenze", ende.cumulativeMemoryResourceLimitExitCount),
                ("Wachhund", ende.cumulativeAppWatchdogExitCount),
                ("Speicherzugriff", ende.cumulativeBadAccessExitCount),
                ("Ung\u{00FC}ltiger Befehl", ende.cumulativeIllegalInstructionExitCount),
                ("Sonst abnormal", ende.cumulativeAbnormalExitCount),
                ("Normal", ende.cumulativeNormalAppExitCount),
            ]
            let auffaellig = zahlen.filter { $0.0 != "Normal" && $0.1 > 0 }
            guard !auffaellig.isEmpty else { continue }
            var zeilen = ["Beendigungen im Vordergrund (iOS, "
                + Self.zeitpunkt(payload.timeStampBegin) + " bis "
                + Self.zeitpunkt(payload.timeStampEnd) + ", Fassung "
                + payload.latestApplicationVersion + ")"]
            zeilen += zahlen.map { "\($0.0): \($0.1)" }
            berichte.append(zeilen.joined(separator: "\n"))
        }
        Self.ablegen(berichte)
    }

    // MARK: - Ein Absturz als Text

    private static func text(_ absturz: MXCrashDiagnostic, zeit: Date) -> String {
        var zeilen: [String] = []
        let meta = absturz.metaData
        zeilen.append("Absturzbericht von iOS \u{00B7} "
            + zeitpunkt(zeit)
            + " \u{00B7} Fassung \(absturz.applicationVersion) (\(meta.applicationBuildVersion))")
        var art: [String] = []
        if let typ = absturz.exceptionType { art.append("Ausnahme \(typ) (\(machName(typ.intValue)))") }
        if let code = absturz.exceptionCode { art.append("Code \(code)") }
        if let signal = absturz.signal { art.append("Signal \(signal) (\(signalName(signal.intValue)))") }
        if !art.isEmpty { zeilen.append(art.joined(separator: " \u{00B7} ")) }
        if let grund = absturz.terminationReason, !grund.isEmpty {
            zeilen.append("Grund: " + grund)
        }
        if let bereich = absturz.virtualMemoryRegionInfo, !bereich.isEmpty {
            zeilen.append("Speicherbereich: " + bereich)
        }
        if #available(iOS 17.0, *), let objc = absturz.exceptionReason {
            zeilen.append("Objective-C: \(objc.className) \u{2014} \(objc.composedMessage)")
        }
        zeilen += fadenzeilen(absturz.callStackTree.jsonRepresentation())
        return zeilen.joined(separator: "\n")
    }

    /// Der abgestürzte Faden, oberster Rahmen zuerst: Bibliothek + Versatz.
    private static func fadenzeilen(_ json: Data) -> [String] {
        guard let wurzel = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let staepel = wurzel["callStacks"] as? [[String: Any]]
        else { return ["(Aufrufstapel nicht lesbar)"] }
        let schuldig = staepel.firstIndex { ($0["threadAttributed"] as? Bool) == true }
        var zeilen: [String] = []
        if let schuldig {
            zeilen.append("Abgest\u{00FC}rzter Faden: \(schuldig) von \(staepel.count)"
                + (schuldig == 0 ? " (Hauptfaden)" : ""))
            zeilen += rahmen(staepel[schuldig], hoechstens: 40)
        } else {
            zeilen.append("Kein Faden als schuldig markiert (\(staepel.count) F\u{00E4}den)")
        }
        // Der Hauptfaden dazu, wenn es ein anderer war: Was tat die
        // Oberfläche im selben Augenblick?
        if let schuldig, schuldig != 0, !staepel.isEmpty {
            zeilen.append("Hauptfaden im selben Augenblick:")
            zeilen += rahmen(staepel[0], hoechstens: 15)
        }
        return zeilen
    }

    private static func rahmen(_ stapel: [String: Any], hoechstens: Int) -> [String] {
        var zeilen: [String] = []
        var naechster = (stapel["callStackRootFrames"] as? [[String: Any]])?.first
        while let r = naechster, zeilen.count < hoechstens {
            let name = r["binaryName"] as? String ?? "?"
            let versatz = (r["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0
            zeilen.append("  \(zeilen.count)  \(name) + \(versatz)")
            naechster = (r["subFrames"] as? [[String: Any]])?.first
        }
        return zeilen
    }

    private static func zeitpunkt(_ datum: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "dd.MM.yyyy HH:mm:ss"
        return f.string(from: datum)
    }

    private static func machName(_ typ: Int) -> String {
        switch typ {
        case 1: return "EXC_BAD_ACCESS"
        case 2: return "EXC_BAD_INSTRUCTION"
        case 3: return "EXC_ARITHMETIC"
        case 5: return "EXC_SOFTWARE"
        case 6: return "EXC_BREAKPOINT"
        case 10: return "EXC_CRASH"
        case 11: return "EXC_RESOURCE"
        case 12: return "EXC_GUARD"
        default: return "?"
        }
    }

    private static func signalName(_ signal: Int) -> String {
        switch signal {
        case 4: return "SIGILL"
        case 5: return "SIGTRAP"
        case 6: return "SIGABRT"
        case 9: return "SIGKILL"
        case 10: return "SIGBUS"
        case 11: return "SIGSEGV"
        default: return "?"
        }
    }
}
