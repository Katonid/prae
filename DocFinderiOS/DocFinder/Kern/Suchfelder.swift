import Foundation

/// Die Suchanfrage in vier Feldern, wie sie die Eingabemaske zeigt. Heraus
/// kommt gewöhnlicher Suchtext — die Maske kann nichts, was man nicht auch
/// tippen kann.
struct Suchfelder: Equatable, Sendable {
    /// Müssen alle vorkommen.
    var alle = ""
    /// Genau diese Folge ganzer Wörter.
    var folge = ""
    /// Mindestens eines davon.
    var eines = ""
    /// Keines davon.
    var ohne = ""

    init(alle: String = "", folge: String = "", eines: String = "", ohne: String = "") {
        self.alle = alle; self.folge = folge; self.eines = eines; self.ohne = ohne
    }

    /// Verteilt eine vorhandene Eingabe auf die Felder; nil, wenn sie dafür zu
    /// verschachtelt ist.
    init?(_ text: String) {
        guard let ausdruck = Suchausdruck.lesen(text) else { return }
        var teile = [ausdruck]
        if case .und(let t) = ausdruck { teile = t }
        var a: [String] = [], f: [String] = [], e: [String] = [], o: [String] = []
        for t in teile {
            switch t {
            case .muster(let m): if m.exakt { f.append(m.original) } else { a.append(m.original) }
            case .oder(let innen):
                guard e.isEmpty, let w = Self.muster(innen) else { return nil }
                e = w
            case .nicht(.muster(let m)): o.append(Self.schreibweise(m))
            case .nicht(.oder(let innen)):
                guard let w = Self.muster(innen) else { return nil }
                o += w
            default: return nil
            }
        }
        alle = a.joined(separator: " ")
        folge = f.count == 1 ? f[0] : f.map { "\"\($0)\"" }.joined(separator: " ")
        eines = e.joined(separator: " ")
        ohne = o.joined(separator: " ")
    }

    var text: String {
        let e = Self.stuecke(eines)
        var teile = Self.stuecke(alle)
        teile += folge.split(whereSeparator: Suchausdruck.anfuehrung.contains).map(String.init).filter(Self.brauchbar)
            .map { "\"\($0.trimmingCharacters(in: .whitespaces))\"" }
        if e.count == 1 { teile += e } else if e.count > 1 { teile.append("(" + e.joined(separator: " ODER ") + ")") }
        teile += Self.stuecke(ohne).map { "-" + $0 }
        return teile.joined(separator: " ")
    }

    private static func schreibweise(_ m: Suchmuster) -> String { m.exakt ? "\"\(m.original)\"" : m.original }
    private static func muster(_ a: [Suchausdruck]) -> [String]? {
        var w: [String] = []
        for case .muster(let m) in a { w.append(schreibweise(m)) }
        return w.count == a.count ? w : nil
    }
    private static func brauchbar(_ s: some StringProtocol) -> Bool { !Textfaltung.woerter(String(s)).isEmpty }

    /// Wörter und Wortfolgen eines Feldes; Kommas und Verknüpfungen fallen weg.
    private static func stuecke(_ feld: String) -> [String] {
        Suchausdruck.zerlegen(feld).compactMap {
            switch $0 {
            case .wort(let w):
                let s = w.trimmingCharacters(in: CharacterSet(charactersIn: ",;"))
                return brauchbar(s) ? s : nil
            case .folge(let f): return brauchbar(f) ? "\"\(f)\"" : nil
            default: return nil
            }
        }
    }
}
