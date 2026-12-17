import LocalAuthentication

/// Face ID beim Öffnen. Gefragt wird nach „Gerätebesitzer" und nicht nur
/// nach Biometrie: Klappt Face ID nicht (Maske, Sonnenbrille), bietet iOS
/// den Gerätecode an — niemand wird von seinen eigenen Rechnungen
/// ausgesperrt.
enum Sperre {
    /// Wie eine Abfrage ausging.
    enum Ergebnis {
        /// Entsperrt (oder gar keine Sperre möglich, weil kein Gerätecode gesetzt ist).
        case ok
        /// Abgebrochen oder nicht erkannt — jetzt hilft nur der Knopf.
        case abgebrochen
        /// Die App war gerade nicht vorn (oder iOS hat die Abfrage selbst
        /// abgebrochen): beim nächsten Aktivwerden still erneut versuchen.
        case nichtJetzt
    }

    static func entsperren() async -> Ergebnis {
        let kontext = LAContext()
        kontext.localizedCancelTitle = "Abbrechen"
        var fehler: NSError?
        guard kontext.canEvaluatePolicy(.deviceOwnerAuthentication, error: &fehler) else {
            // Kein Code gesetzt — dann gibt es nichts, womit sich sperren ließe.
            return .ok
        }
        do {
            let ok = try await kontext.evaluatePolicy(.deviceOwnerAuthentication,
                                                      localizedReason: "Arztrechnungen entsperren")
            return ok ? .ok : .abgebrochen
        } catch let fehler as LAError {
            switch fehler.code {
            case .notInteractive, .systemCancel, .appCancel: return .nichtJetzt
            default: return .abgebrochen
            }
        } catch {
            return .abgebrochen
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
