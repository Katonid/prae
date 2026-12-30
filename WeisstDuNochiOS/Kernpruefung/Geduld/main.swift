// Wiederholt die App, was iCloud nur für den Augenblick ablehnt?
import CloudKit
func ck(_ c: CKError.Code, _ u: [String: Any] = [:]) -> Error { CKError(_nsError: NSError(domain: CKErrorDomain, code: c.rawValue, userInfo: u)) }
var fehler = 0
func ok(_ b: Bool, _ t: String) { if !b { fehler += 1 }; print(b ? "ok     \(t)" : "FEHLER \(t)") }
var n = 0, pausen: [Double] = []
let r = try await Geduld.mit(warte: { pausen.append($0) }) { () -> Int in n += 1; if n < 4 { throw ck(.zoneBusy) }; return 7 }
ok(r == 7 && n == 4 && pausen.count == 3, "Fehler 23 wird wiederholt")
n = 0; do { _ = try await Geduld.mit(warte: { _ in }) { n += 1; throw ck(.zoneBusy) }; ok(false, "gibt auf") } catch { ok(n == 8, "gibt nach acht Versuchen auf") }
n = 0; do { _ = try await Geduld.mit(warte: { _ in }) { n += 1; throw ck(.quotaExceeded) } } catch { ok(n == 1, "voller Speicher wird sofort gemeldet") }
n = 0; _ = try await Geduld.mit(warte: { _ in }) { n += 1; if n == 1 { try Geduld.pruefe(["a": Result<Int, Error>.failure(ck(.batchRequestFailed)), "b": .failure(ck(.zoneBusy))]) } }
ok(n == 2, "Fehler je Datensatz wird wiederholt")
ok(Geduld.voruebergehend(ck(.partialFailure, [CKPartialErrorsByItemIDKey: ["x": ck(.batchRequestFailed), "y": ck(.zoneBusy)]])), "Teilfehler erkannt")
ok(!Geduld.voruebergehend(ck(.partialFailure, [CKPartialErrorsByItemIDKey: ["x": ck(.batchRequestFailed), "y": ck(.quotaExceeded)]])), "Teilfehler mit vollem Speicher bleibt ein Fehler")
ok(Geduld.pause(ck(.requestRateLimited, [CKErrorRetryAfterKey: 9.0]), versuch: 1) >= 9, "Wartezeit der iCloud gilt")
exit(fehler == 0 ? 0 : 1)
