import Foundation

/// Macht aus dem, was jemand in ein Adressfeld tippt, eine brauchbare URL.
enum Adresse {
    enum Fehler: Error, Equatable {
        case leer, quickConnect, unlesbar
        var text: String {
            switch self {
            case .leer: return "Bitte eine Adresse eintragen."
            case .quickConnect:
                return "QuickConnect geht nur mit den Apps von Synology. Trage die Adresse der DiskStation im Heimnetz ein (z. B. 192.168.178.20) und für unterwegs deine DDNS-Adresse."
            case .unlesbar: return "Diese Adresse ist nicht lesbar."
            }
        }
    }

    /// Ohne Angabe gilt HTTPS; ohne Port gelten wie bei den Apps von
    /// Synology 5001 (HTTPS) und 5000 (HTTP).
    static func lesen(_ eingabe: String) -> Result<URL, Fehler> {
        var text = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .failure(.leer) }
        if text.lowercased().contains("quickconnect.") { return .failure(.quickConnect) }
        if !text.contains("://") { text = "https://" + text }
        guard let teile = URLComponents(string: text),
              let schema = teile.scheme?.lowercased(), ["http", "https"].contains(schema),
              let host = teile.host, !host.isEmpty else { return .failure(.unlesbar) }
        var ziel = URLComponents()
        ziel.scheme = schema
        ziel.host = host
        ziel.port = teile.port ?? (schema == "https" ? 5001 : 5000)
        guard let url = ziel.url else { return .failure(.unlesbar) }
        return .success(url)
    }
}
