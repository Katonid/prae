import Foundation

/// Die Übertragungssitzung des Systems. Sie gehört nicht der App: Was ihr
/// übergeben ist, läuft weiter, wenn die App geschlossen oder von iOS
/// beendet wird; danach weckt iOS die App für die Ergebnisse.
final class Bote: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    static let geteilt = Bote()
    static let kennung = "de.familie.fotohafen.uebertragung"

    enum Ereignis {
        case ergebnis(auftrag: String, sid: String?, status: Int, daten: Data, fehler: Error?)
        case allesZugestellt
    }

    /// Kommt der Reihe nach bei `Sicherung` an.
    let ereignisse: AsyncStream<Ereignis>
    private let melden: AsyncStream<Ereignis>.Continuation
    private let schloss = NSLock()
    private var empfangen: [Int: Data] = [:]
    private var gesendet: [String: Int64] = [:]

    private(set) lazy var sitzung: URLSession = {
        let k = URLSessionConfiguration.background(withIdentifier: Self.kennung)
        k.isDiscretionary = false
        k.sessionSendsLaunchEvents = true
        k.httpMaximumConnectionsPerHost = 3
        k.timeoutIntervalForResource = 2 * 24 * 3600
        return URLSession(configuration: k, delegate: self, delegateQueue: nil)
    }()

    private override init() {
        (ereignisse, melden) = AsyncStream.makeStream()
        super.init()
    }

    /// Schon übertragene Bytes je laufendem Auftrag.
    var fortschritt: [String: Int64] { schloss.withLock { gesendet } }

    func senden(_ anfrage: URLRequest, datei: URL, auftrag: String) {
        let aufgabe = sitzung.uploadTask(with: anfrage, fromFile: datei)
        aufgabe.taskDescription = auftrag
        aufgabe.resume()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        schloss.withLock { empfangen[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard let auftrag = task.taskDescription else { return }
        schloss.withLock { gesendet[auftrag] = totalBytesSent }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let auftrag = task.taskDescription else { return }
        let daten = schloss.withLock {
            gesendet[auftrag] = nil
            return empfangen.removeValue(forKey: task.taskIdentifier) ?? Data()
        }
        let sid = task.originalRequest?.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
            .queryItems?.first { $0.name == "_sid" }?.value
        melden.yield(.ergebnis(auftrag: auftrag, sid: sid, status: (task.response as? HTTPURLResponse)?.statusCode ?? 0,
                               daten: daten, fehler: error))
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) { melden.yield(.allesZugestellt) }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let (urteil, ausweis) = Vertrauen.geteilt.pruefen(challenge)
        completionHandler(urteil, ausweis)
    }
}
