import LocalAuthentication

/// Face ID beim Öffnen. Gefragt wird nach „Gerätebesitzer" und nicht nur
/// nach Biometrie: Klappt Face ID nicht (Maske, Sonnenbrille), bietet iOS
/// den Gerätecode an — niemand wird von seinen eigenen Rechnungen
/// ausgesperrt.
enum Sperre {
    static func entsperren() async -> Bool {
        let kontext = LAContext()
        kontext.localizedCancelTitle = "Abbrechen"
        var fehler: NSError?
        guard kontext.canEvaluatePolicy(.deviceOwnerAuthentication, error: &fehler) else {
            // Kein Code gesetzt — dann gibt es nichts, womit sich sperren ließe.
            return true
        }
        do {
            return try await kontext.evaluatePolicy(.deviceOwnerAuthentication,
                                                    localizedReason: "Arztrechnungen entsperren")
        } catch {
            return false
        }
    }

    static var verfahren: (name: String, symbol: String) {
        let kontext = LAContext()
        _ = kontext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch kontext.biometryType {
        case .faceID: return ("Face ID", "faceid")
        case .touchID: return ("Touch ID", "touchid")
        case .opticID: return ("Optic ID", "opticid")
        default: return ("Gerätecode", "lock.fill")
        }
    }
}
