import SwiftUI
import UniformTypeIdentifiers

struct VerfassenView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    @State var entwurf: Entwurf
    @State private var anfang: Entwurf?
    @State private var auswahl: TextSelection?
    @State private var anhaenge: [Dateianhang] = []
    @State private var mehrFelder = false
    @State private var dateien = false
    @State private var sendet = false
    @State private var fehler: String?
    @State private var ohneBetreff = false
    @State private var verwerfen = false
    @FocusState private var feld: Feld?
    private enum Feld { case an, kopie, blind, betreff, text }
    /// Darüber nehmen die meisten Anbieter Mails nicht mehr an.
    private static let grenze = 18_000_000

    private var geaendert: Bool {
        guard let a = anfang else { return false }
        return !anhaenge.isEmpty || a.text != entwurf.text || a.an != entwurf.an || a.kopie != entwurf.kopie || a.blindkopie != entwurf.blindkopie || a.betreff != entwurf.betreff
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    zeile("Von") {
                        Picker("Von", selection: $entwurf.absender) { ForEach(zentrale.absender) { Text($0.adresse).tag(Absender?.some($0)) } }.labelsHidden()
                            #if os(iOS)
                            .padding(.leading, -12)
                            #endif
                        Spacer(minLength: 0)
                    }
                    adressfeld("An", $entwurf.an, .an)
                    if mehrFelder {
                        adressfeld("Kopie", $entwurf.kopie, .kopie)
                        adressfeld("Blindkopie", $entwurf.blindkopie, .blind)
                    }
                    zeile("Betreff") { TextField("Betreff", text: $entwurf.betreff, prompt: Text("")).textFieldStyle(.plain).focused($feld, equals: .betreff) }
                    if !anhaenge.isEmpty {
                        Umbruch {
                            ForEach(anhaenge) { a in
                                HStack(spacing: 5) {
                                    Image(systemName: "paperclip"); Text(a.name).lineLimit(1)
                                    Text(Int64(a.daten.count).formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
                                    Button { anhaenge.removeAll { $0.id == a.id } } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless).accessibilityLabel("\(a.name) entfernen")
                                }.font(.caption).padding(.horizontal, 9).padding(.vertical, 5).background(.quaternary, in: .capsule)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal).padding(.vertical, 8)
                        Divider()
                    }
                }
                TextEditor(text: $entwurf.text, selection: $auswahl).font(.body).scrollContentBackground(.hidden).padding(.horizontal, 11).padding(.top, 8).focused($feld, equals: .text)
            }
            .disabled(sendet)
            .navigationTitle(entwurf.istAntwort ? "Antwort" : "Neue Mail")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { if geaendert { verwerfen = true } else { schliessen() } }.disabled(sendet) }
                ToolbarItem(placement: .automatic) { Button { dateien = true } label: { Label("Datei anhängen", systemImage: "paperclip") }.disabled(sendet) }
                ToolbarItem(placement: .confirmationAction) {
                    if sendet { ProgressView().controlSize(.small) }
                    else {
                        Button("Senden") { if entwurf.betreff.trimmingCharacters(in: .whitespaces).isEmpty { ohneBetreff = true } else { senden() } }
                            .keyboardShortcut("d", modifiers: [.command, .shift]).disabled(entwurf.an.isEmpty && entwurf.kopie.isEmpty && entwurf.blindkopie.isEmpty)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 620, idealWidth: 720, minHeight: 480, idealHeight: 600)
        #endif
        .interactiveDismissDisabled(geaendert || sendet)
        .onAppear {
            guard anfang == nil else { return }
            anfang = entwurf
            // Über dem Zitat beginnen, nicht an dessen Ende.
            auswahl = TextSelection(insertionPoint: entwurf.text.startIndex)
            mehrFelder = !entwurf.kopie.isEmpty
            feld = entwurf.an.isEmpty ? .an : (entwurf.istAntwort ? .text : .betreff)
        }
        .fileImporter(isPresented: $dateien, allowedContentTypes: [.item], allowsMultipleSelection: true) { anhaengen($0) }
        .confirmationDialog("Ohne Betreff senden?", isPresented: $ohneBetreff) { Button("Ohne Betreff senden") { senden() } }
        .confirmationDialog("Diese Mail verwerfen?", isPresented: $verwerfen) { Button("Verwerfen", role: .destructive) { schliessen() } } message: { Text("Der Text wird nicht gespeichert.") }
        .alert("Nicht verschickt", isPresented: .init(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {} message: { Text(fehler ?? "") }
    }

    private func zeile<V: View>(_ titel: String, @ViewBuilder _ inhalt: () -> V) -> some View {
        VStack(spacing: 0) {
            HStack { Text(titel).foregroundStyle(.secondary).frame(width: 82, alignment: .leading); inhalt() }.padding(.horizontal).padding(.vertical, 8)
            Divider()
        }
    }

    @ViewBuilder private func adressfeld(_ titel: String, _ text: Binding<String>, _ f: Feld) -> some View {
        zeile(titel) {
            TextField(titel, text: text, prompt: Text(""), axis: .vertical).lineLimit(1...5)
                .onChange(of: text.wrappedValue) { if text.wrappedValue.contains(where: \.isNewline) { text.wrappedValue.removeAll(where: \.isNewline); feld = .betreff } }
                .textFieldStyle(.plain).focused($feld, equals: f).autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never).keyboardType(.emailAddress)
                #endif
            if f == .an, !mehrFelder { Button("Kopie") { mehrFelder = true; feld = .kopie }.buttonStyle(.borderless).font(.caption) }
        }
        if feld == f {
            let v = vorschlaege(text.wrappedValue)
            if !v.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(v, id: \.adresse) { a in
                            Button { text.wrappedValue = Self.vorLetztem(text.wrappedValue) + a.feld + ", " } label: { Text(a.voll) }.buttonStyle(.bordered).controlSize(.small)
                        }
                    }.padding(.horizontal).padding(.vertical, 6)
                }
                Divider()
            }
        }
    }

    /// Alles bis einschließlich des letzten Kommas (das nicht in „“ steht).
    private static func vorLetztem(_ s: String) -> String {
        var inText = false, ende = s.startIndex
        for i in s.indices { if s[i] == "\"" { inText.toggle() } else if s[i] == ",", !inText { ende = s.index(after: i) } }
        let v = String(s[..<ende])
        return v.isEmpty ? "" : v + " "
    }

    private func vorschlaege(_ s: String) -> [Adresse] {
        let w = Verlaufsmodell.woerter(s.components(separatedBy: ",").last ?? "")
        guard let erstes = w.first, let letztes = w.last, erstes.count > 1, !letztes.hasSuffix(">") else { return [] }
        var passend: [(Person, Adresse)] = []
        for p in zentrale.personen {
            for adresse in p.adressen where adresse != letztes {
                if w.allSatisfy({ p.name.localizedStandardContains($0) || adresse.localizedStandardContains($0) }) { passend.append((p, Adresse(name: p.name, adresse: adresse))) }
            }
        }
        // Wem ich oft schreibe, der steht vorn.
        passend.sort { a, b in a.0.gesendet == b.0.gesendet ? a.0.zuletzt > b.0.zuletzt : a.0.gesendet > b.0.gesendet }
        return passend.prefix(6).map(\.1)
    }

    private func anhaengen(_ r: Result<[URL], Error>) {
        do {
            for u in try r.get() {
                let frei = u.startAccessingSecurityScopedResource(); defer { if frei { u.stopAccessingSecurityScopedResource() } }
                let d = try Data(contentsOf: u)
                guard anhaenge.reduce(d.count, { $0 + $1.daten.count }) <= Self.grenze else { fehler = "Die Anhänge sind zusammen zu groß (höchstens 18 MB). „\(u.lastPathComponent)“ wurde nicht angehängt."; return }
                var art = UTType(filenameExtension: u.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                // Angehängte Mails dürfen nicht base64-kodiert sein.
                if art.hasPrefix("message/") || art.hasPrefix("multipart/") { art = "application/octet-stream" }
                anhaenge.append(Dateianhang(name: u.lastPathComponent, art: art, daten: d))
            }
        } catch { fehler = "Die Datei ließ sich nicht lesen. \(error.localizedDescription)" }
    }

    private func lesen(_ s: String) throws -> [Adresse] {
        let a = Kopf.adressen(s)
        // Lieber nachfragen als jemanden stillschweigend auslassen.
        let erwartet = s.split(separator: ",").filter { $0.contains("@") }.count
        let rest = s.replacingOccurrences(of: "\"[^\"]*\"", with: "", options: .regularExpression).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let falsch = rest.first(where: { $0.range(of: "[^\\s<>@]+@[^\\s<>@]+\\.[^\\s<>@]+>?$", options: .regularExpression) == nil }) { throw Mailfehler.abgelehnt("„\(falsch)“ ist keine vollständige Mailadresse.") }
        if a.count < min(erwartet, rest.count) { throw Mailfehler.abgelehnt("Die Empfänger sind nicht eindeutig. Bitte mit Komma trennen.") }
        return a
    }

    private func senden() {
        guard let abs = entwurf.absender, let k = zentrale.konten.first(where: { $0.id == abs.konto }) else { fehler = "Bitte einen Absender wählen."; return }
        var a = Ausgang(von: Adresse(name: k.absendername, adresse: abs.adresse))
        do {
            a.an = try lesen(entwurf.an); a.kopie = try lesen(entwurf.kopie); a.blindkopie = try lesen(entwurf.blindkopie)
            guard !a.empfaenger.isEmpty else { throw Mailfehler.abgelehnt("Es fehlt ein Empfänger.") }
        } catch { if case Mailfehler.abgelehnt(let s) = error { fehler = s } else { fehler = error.localizedDescription }; return }
        a.betreff = entwurf.betreff; a.text = entwurf.text; a.bezug = entwurf.bezug; a.anhaenge = anhaenge
        sendet = true
        Task {
            do { try await zentrale.senden(a, konto: k.id); schliessen() }
            catch { fehler = error.localizedDescription }
            sendet = false
        }
    }
}
