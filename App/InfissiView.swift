import PiantaCore
import SwiftUI

/// Porte e finestre del piano: come sono fatte lo dice l'utente, una volta per tutte quelle uguali (R56).
struct InfissiView: View {
    let proprietaID, pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var scelto: Scelto?
    private struct Scelto: Identifiable { let id: UUID }

    var body: some View {
        NavigationStack {
            Group {
                if let p = modello.trova(proprietaID), let f = p.edifici.flatMap(\.piani).first(where: { $0.id == pianoID }) { contenuto(f, p.nord(su: pianoID)?.gradi) } else { ContentUnavailableView("Piano non trovato", systemImage: "square.dashed") }
            }
            .navigationTitle("Porte e finestre").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } } }
        }
        .sheet(item: $scelto) { InfissoView(proprietaID: proprietaID, pianoID: pianoID, vanoID: $0.id) }
    }

    @ViewBuilder private func contenuto(_ f: Piano, _ nord: Double?) -> some View {
        let vani = f.vani
        VStack(spacing: 0) {
            GeometryReader { geo in
                PiantaCanvas(piano: f, soloAperture: true, nord: nord).contentShape(.rect)
                    .onTapGesture { p in
                        guard let v = Inquadratura(f, geo.size, altri: [], nord: nord) else { return }
                        func distanza(_ e: Disegno.Elemento) -> Double {
                            let a = v.schermo(e.a), b = v.schermo(e.b), dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy
                            let t = l > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l)) : 0
                            return hypot(a.x + t * dx - p.x, a.y + t * dy - p.y)
                        }
                        if let x = vani.map({ ($0, distanza($0.faccia)) }).filter({ $0.1 <= 24 }).min(by: { $0.1 < $1.1 }) { scelto = Scelto(id: x.0.id) }
                    }
                    .accessibilityElement().accessibilityLabel("Pianta di \(f.nome): tocca una porta o una finestra").accessibilityIdentifier("pianta-infissi")
            }.frame(height: 280)
            List {
                gruppo("Finestre", vani.filter { $0.tipo == .finestra })
                gruppo("Porte verso l'esterno", vani.filter { $0.tipo != .finestra && $0.esterno })
                gruppo("Porte interne", vani.filter { $0.tipo != .finestra && !$0.esterno })
                Section { Text("Descrivine una, poi scegli se vale anche per le altre. È una descrizione: le misure non cambiano.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }
    @ViewBuilder private func gruppo(_ titolo: String, _ v: [Piano.Vano]) -> some View {
        if !v.isEmpty {
            Section(titolo) {
                ForEach(v) { x in
                    Button { scelto = Scelto(id: x.id) } label: {
                        VStack(alignment: .leading) {
                            Text("\(x.faccia.sigla), \(x.faccia.stanza)").foregroundStyle(Color.primary)
                            Text(x.infisso?.descrizione ?? "Da descrivere").font(.footnote).foregroundStyle(Color(.secondaryLabel))
                        }
                    }.accessibilityElement(children: .combine).accessibilityIdentifier("infisso-\(x.faccia.sigla)")
                }
            }
        }
    }
}

/// Un infisso. Ogni risposta può restare "Non so".
private struct InfissoView: View {
    let proprietaID, pianoID, vanoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var i = Infisso(.finestra, indicato: .distantPast)
    @State private var u = ""
    @State private var vale = Vale.questo
    @State private var letto = false
    @State private var fallito = false
    @FocusState private var scrive: Bool
    private enum Vale: Hashable { case questo, piano, casa }

    private var piano: Piano? { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    private var numero: Double? { Double(u.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    private var sbagliato: Bool { !u.trimmingCharacters(in: .whitespaces).isEmpty && numero.map(Infisso.possibili.contains) != true }

    var body: some View {
        let v = piano?.vani.first { $0.facce.contains(vanoID) }, p = modello.trova(proprietaID)
        let qui = p?.vaniSimili(a: vanoID, genere: i.genere, piano: pianoID, ovunque: false).count ?? 0, tutti = p?.vaniSimili(a: vanoID, genere: i.genere, piano: pianoID, ovunque: true).count ?? 0
        let nome = v?.tipo == .finestra ? "finestre" : "porte interne"
        NavigationStack {
            Form {
                Section {
                    Picker("Che cos'è", selection: $i.genere) { ForEach(Infisso.Genere.allCases, id: \.self) { Text($0.nome).tag($0) } }.accessibilityIdentifier("infisso-genere")
                    Picker("Telaio", selection: $i.telaio) { Text("Non so").tag(Infisso.Telaio?.none); ForEach(Infisso.Telaio.allCases, id: \.self) { Text($0.nome).tag(Optional($0)) } }.accessibilityIdentifier("infisso-telaio")
                    if i.genere.haVetri { Picker("Vetri", selection: $i.vetri) { Text("Non so").tag(Int?.none); ForEach([0, 1, 2, 3], id: \.self) { Text(Infisso.nome(vetri: $0)).tag(Optional($0)) } }.accessibilityIdentifier("infisso-vetri") }
                    if i.genere != .portone { Picker("Oscuramento", selection: $i.oscurante) { Text("Non so").tag(Infisso.Oscurante?.none); ForEach(Infisso.Oscurante.allCases, id: \.self) { Text($0.nome).tag(Optional($0)) } }.accessibilityIdentifier("infisso-oscurante") }
                    if i.genere.haPannello { Picker("Coibentazione", selection: $i.coibentato) { Text("Non so").tag(Bool?.none); Text("Coibentato").tag(Optional(true)); Text("Non coibentato").tag(Optional(false)) }.accessibilityIdentifier("infisso-coibentato") }
                } footer: { Text("Per contare i vetri avvicina una piccola luce: ogni lastra fa due riflessi.") }
                Section {
                    HStack { Text("Trasmittanza"); TextField("Non so", text: $u).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($scrive).accessibilityIdentifier("infisso-u"); Text("W/m²K").foregroundStyle(.secondary) }
                    if sbagliato { Text("Scrivi un numero da 0,1 a 8.").font(.footnote).foregroundStyle(.red) }
                } footer: { Text("Facoltativa. È il valore Uw o Ud sul documento del produttore: l'app non lo stima.") }
                if tutti > 0 {
                    Section {
                        Picker("Vale per", selection: $vale) {
                            Text("Solo questa").tag(Vale.questo)
                            if qui > 0 { Text("Tutte le \(nome) di \(piano?.nome ?? "")").tag(Vale.piano) }
                            if tutti > qui { Text("Tutte le \(nome) della casa").tag(Vale.casa) }
                        }.pickerStyle(.inline).labelsHidden()
                    } header: { Text("Vale per") } footer: { Text("Chi è già descritta resta com'è. La trasmittanza non si passa: dipende dalla grandezza.") }
                }
                if v?.infisso != nil { Button("Togli la descrizione", role: .destructive) { salva(nil) } }
            }
            .navigationTitle(v.map { "\($0.faccia.sigla), \($0.faccia.stanza)" } ?? "Infisso").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva") { salva(scritto) }.disabled(sbagliato).accessibilityIdentifier("infisso-salva") }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
            }
        }
        .onChange(of: i.genere) { vale = .questo }
        .onAppear {
            guard !letto, let v else { return }; letto = true
            i = v.infisso ?? Infisso(v.genereProposto, indicato: .distantPast)
            u = i.trasmittanza.map { $0.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "it_IT"))) } ?? ""
        }
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "Controlla i valori.") }
    }
    /// Ciò che per questo genere non si vede sullo schermo non si salva di nascosto.
    private var scritto: Infisso {
        var r = i; r.trasmittanza = numero; r.indicato = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())
        if !r.genere.haVetri { r.vetri = nil }; if r.genere == .portone { r.oscurante = nil }; if !r.genere.haPannello { r.coibentato = nil }
        return r
    }
    private func salva(_ n: Infisso?) {
        var fatto = false
        if modello.modifica(proprietaID, { p in fatto = p.indica(n, vano: vanoID, piano: pianoID); if fatto, n != nil, vale != .questo { _ = p.estendiInfisso(da: vanoID, piano: pianoID, ovunque: vale == .casa) } }), fatto { chiudi() } else { fallito = true }
    }
}
