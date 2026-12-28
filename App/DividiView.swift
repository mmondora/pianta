import PiantaCore
import SwiftUI

/// Divide una stanza rilevata tutta insieme. L'app propone gli ambienti dai muri interni; si possono unire o tagliare a mano.
/// I pezzi che un'altra stanza comprende già si possono togliere, così non si contano due volte.
struct DividiView: View {
    let proprietaID, pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var stanzaID: UUID?
    @State private var divisione: Divisione?
    @State private var nomi: [String] = []
    /// La stanza come verrà, da mostrare sulla pianta.
    @State private var anteprima: [Stanza] = []
    @State private var passate: [(Divisione, [String])] = []
    /// Punti del taglio in corso; nil se non si sta tagliando.
    @State private var taglio: [Punto]?
    @State private var avviso: String?
    @State private var fallito = false
    @State private var togli = true
    /// Ambienti già compresi in un'altra stanza, con il suo nome.
    @State private var doppie: [Int: String] = [:]
    private static let colori: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .brown]

    private var piano: Piano? { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    private var nord: Double? { modello.trova(proprietaID)?.nord(su: pianoID)?.gradi }
    private var stanza: Stanza? { piano?.stanze.first { $0.id == stanzaID } }
    private func colore(_ i: Int) -> Color { Self.colori[i % Self.colori.count] }

    private var tolte: Set<Int> { togli && doppie.count < anteprima.count ? Set(doppie.keys) : [] }
    private var restano: Int { anteprima.count - tolte.count }

    /// Stanze che i muri interni dividono già in più ambienti, o con un pezzo già compreso in un'altra.
    static func daDividere(_ f: Piano) -> [(stanza: Stanza, ambienti: Int, comprese: [String])] {
        f.stanze.compactMap { s in
            guard let d = Divisione(s, altre: f.stanze) else { return nil }
            let c = d.aree.indices.compactMap { d.doppia($0)?.nome }, n = d.aree.count - c.count
            // Una stanza ripresa due volte per intero non ha un pezzo da togliere.
            return n > 0 && !c.isEmpty || (s.divisaDa == nil && d.aree.count > 1) ? (s, n, n > 0 ? c : []) : nil
        }
    }
    static func riassunto(_ x: (stanza: Stanza, ambienti: Int, comprese: [String])) -> String {
        ((x.ambienti > 1 ? ["\(x.ambienti) ambienti"] : []) + (x.comprese.isEmpty ? [] : ["un pezzo è già in " + x.comprese.formatted(.list(type: .and).locale(Locale(identifier: "it_IT")))])).joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            Group { if let piano { if let stanza { modifica(stanza) } else { scegli(piano) } } }
                .navigationTitle(stanza.map { "Dividi \($0.nome)" } ?? "Dividi una stanza").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { if stanza == nil { Button("Chiudi") { chiudi() } } else { Button("Annulla") { stanzaID = nil } } }
                    if stanza != nil { ToolbarItem(placement: .confirmationAction) { Button(restano == 1 && anteprima.count > 1 ? "Togli" : "Dividi", action: salva).disabled(anteprima.count < 2 || restano < 1) } }
                }
        }
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "") }
    }

    private func scegli(_ piano: Piano) -> some View {
        let pronte = Self.daDividere(piano)
        return VStack(spacing: 0) {
            GeometryReader { geo in
                PiantaCanvas(piano: piano, tinte: Dictionary(pronte.map { ($0.stanza.id, .orange) }, uniquingKeysWith: { a, _ in a }), sigle: false, nomi: true, nord: nord).contentShape(.rect)
                    .onTapGesture { p in if let v = Inquadratura(piano, geo.size, nord: nord), let s = piano.stanza(in: v.punto(p, quota: piano.quota)) { apri(s) } }
                    .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome): tocca la stanza da dividere").accessibilityIdentifier("pianta-scegli")
            }.frame(height: 320)
            List {
                if !pronte.isEmpty {
                    Section("Da controllare") {
                        ForEach(pronte, id: \.stanza.id) { x in Button { apri(x.stanza) } label: { LabeledContent(x.stanza.nome, value: Self.riassunto(x)) }.accessibilityIdentifier("dividi-\(x.stanza.nome)") }
                    }
                }
                let altre = piano.stanze.filter { s in !s.allAperto && !pronte.contains { $0.stanza.id == s.id } }
                if !altre.isEmpty { Section("Altre stanze") { ForEach(altre) { s in Button(s.nome) { apri(s) } } } }
                Section { Text("Tocca una stanza sulla pianta o nell'elenco.").font(.footnote); if let avviso { Label(avviso, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red) } }
            }
        }
    }

    private func modifica(_ stanza: Stanza) -> some View {
        let vista = Piano(nome: stanza.nome, indice: 0, quota: 0, stanze: anteprima)
        return VStack(spacing: 0) {
            GeometryReader { geo in
                if let v = Inquadratura(vista, geo.size, nord: nord) {
                    ZStack(alignment: .topLeading) {
                        PiantaCanvas(piano: vista, tinte: Dictionary(uniqueKeysWithValues: anteprima.enumerated().map { ($1.id, tolte.contains($0) ? Color.gray : colore($0)) }), sigle: false, nomi: true, nord: nord).contentShape(.rect)
                            .onTapGesture { p in if taglio != nil { segna(v.punto(p, quota: 0)) } }
                            .accessibilityElement().accessibilityLabel("Pianta di \(stanza.nome)").accessibilityValue("Ambienti: \(restano)" + (tolte.isEmpty ? "" : ", da togliere: \(tolte.count)")).accessibilityIdentifier("pianta-dividi")
                        ForEach(Array((taglio ?? []).enumerated()), id: \.offset) { _, q in Circle().fill(.red).frame(width: 14, height: 14).position(v.schermo(q)).allowsHitTesting(false) }
                    }
                }
            }.frame(height: 340)
            List {
                Section {
                    if let taglio {
                        Label(taglio.isEmpty ? "Tocca un punto dove deve passare il taglio." : "Tocca un secondo punto: il taglio è dritto e arriva fino ai muri.", systemImage: taglio.isEmpty ? "1.circle.fill" : "2.circle.fill")
                        Button("Lascia perdere il taglio", systemImage: "xmark") { self.taglio = nil }
                    } else {
                        Text(restano == 1 && anteprima.count > 1 ? "In grigio c'è il pezzo che un'altra stanza comprende già: togliendolo non si conta due volte." : anteprima.count > 1 ? "Controlla gli ambienti e dai un nome a ciascuno." : "È un ambiente solo: per dividerlo traccia un taglio.").font(.footnote)
                        Button("Traccia un taglio", systemImage: "scissors") { taglio = []; avviso = nil }
                    }
                    if !passate.isEmpty { Button("Torna indietro", systemImage: "arrow.uturn.backward") { indietro() } }
                    if let avviso { Label(avviso, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red) }
                }
                if !doppie.isEmpty, doppie.count == anteprima.count { Section { Label("\(stanza.nome) è già tutta in \(Set(doppie.values).sorted().formatted(.list(type: .and).locale(Locale(identifier: "it_IT")))): qui si può togliere solo un pezzo.", systemImage: "info.circle").font(.footnote) } }
                else if !doppie.isEmpty {
                    Section { Toggle("Togli ciò che è già in " + Set(doppie.values).sorted().formatted(.list(type: .and).locale(Locale(identifier: "it_IT"))), isOn: $togli).onChange(of: togli) { aggiorna() }.accessibilityIdentifier("togli-doppie") }
                    footer: { Text("Muri e mobili del pezzo tolto spariscono da questa stanza, perché l'altra ha i suoi. Note, misure Wi-Fi e scale passano all'altra.") }
                }
                Section("Ambienti") {
                    ForEach(anteprima.indices, id: \.self) { i in
                        HStack {
                            Circle().fill(tolte.contains(i) ? .gray : colore(i)).frame(width: 14, height: 14).accessibilityHidden(true)
                            if tolte.contains(i) { Text("Già in \(doppie[i] ?? ""), si toglie").foregroundStyle(.secondary); Spacer() }
                            else { TextField("Nome", text: nome(i)).submitLabel(.done).accessibilityIdentifier("ambiente-\(i + 1)") }
                            Text(Geometria.areaPavimento(anteprima[i]).map(metriQuadri) ?? "").font(.footnote).foregroundStyle(.secondary)
                            if anteprima.count > 1 {
                                Menu("Unisci \(etichetta(i))", systemImage: "arrow.triangle.merge") {
                                    ForEach(divisione?.confinanti(i) ?? [], id: \.self) { j in Button("Unisci a \(etichetta(j))") { cambia { $0.unisci(j, i); return true } } }
                                }.labelStyle(.iconOnly)
                            }
                        }
                    }
                }
                Section { Text("I muri fra due ambienti restano a entrambi. Oggetti, note, misure Wi-Fi e scale passano all'ambiente in cui si trovano. Per tornare indietro apri Note, impianti e versioni.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    private func etichetta(_ i: Int) -> String { tolte.contains(i) ? "il pezzo già in \(doppie[i] ?? "")" : nomi.indices.contains(i) ? nomi[i] : "" }
    private func nome(_ i: Int) -> Binding<String> {
        Binding { nomi.indices.contains(i) ? nomi[i] : "" } set: { if nomi.indices.contains(i) { nomi[i] = $0; if anteprima.indices.contains(i) { anteprima[i].nome = $0 } } }
    }

    private func apri(_ s: Stanza) {
        avviso = nil; taglio = nil; passate = []
        guard let d = Divisione(s, altre: piano?.stanze ?? []) else { avviso = s.allAperto ? "I terrazzi non si dividono." : "\(s.nome) non ha un pavimento rilevato per intero: non si può dividere."; return }
        divisione = d; stanzaID = s.id; togli = true
        // Il nome di oggi va al più grande fra quelli che restano.
        let primo = d.aree.indices.first { d.doppia($0) == nil } ?? 0
        var n = 1; nomi = d.aree.indices.map { i in if i == primo { return s.nome }; n += 1; return "\(s.nome) \(n)" }; aggiorna()
    }

    private func aggiorna() {
        guard let stanza, let divisione else { return }
        doppie = Dictionary(uniqueKeysWithValues: divisione.aree.indices.compactMap { i in divisione.doppia(i).map { (i, $0.nome) } })
        anteprima = stanza.divisa(in: divisione.aree, nomi: nomi)
        if anteprima.count == 1 { anteprima[0].nome = nomi.first ?? stanza.nome }
        for i in tolte where anteprima.indices.contains(i) { anteprima[i].nome = "già in \(doppie[i] ?? "")" }
    }

    /// I nomi già scritti restano all'ambiente che occupa lo stesso posto.
    private func cambia(_ f: (inout Divisione) -> Bool) {
        guard var d = divisione else { return }
        let prima = d.aree, scritti = nomi
        guard f(&d) else { avviso = "Il taglio non divide nessun ambiente: parti da un muro e arriva a quello opposto."; return }
        avviso = nil; passate.append((divisione!, scritti)); divisione = d
        nomi = riporta(scritti, da: prima, a: d.aree)
        aggiorna()
    }

    private func riporta(_ scritti: [String], da prima: [[Punto]], a aree: [[Punto]], riserva: [String] = []) -> [String] {
        var liberi = Set(scritti.indices), nuovi = [String?](repeating: nil, count: aree.count)
        for (i, a) in aree.enumerated() {
            let c = Geometria.puntoInterno(a)
            // Unendo vince il più grande, che viene per primo; tagliando il nome resta alla parte più grande.
            if let j = prima.indices.first(where: { liberi.contains($0) && (Geometria.contiene(prima[$0], c) || Geometria.contiene(a, Geometria.puntoInterno(prima[$0]))) }) { nuovi[i] = scritti[j]; liberi.remove(j) }
        }
        var n = 2
        for i in nuovi.indices where nuovi[i] == nil {
            if riserva.indices.contains(i), !nuovi.contains(riserva[i]) { nuovi[i] = riserva[i]; continue }
            while nuovi.contains("\(stanza?.nome ?? "") \(n)") { n += 1 }
            nuovi[i] = "\(stanza?.nome ?? "") \(n)"
        }
        return nuovi.map { $0! }
    }

    /// Torna alla divisione precedente, ma i nomi scritti nel frattempo restano.
    private func indietro() {
        guard let p = passate.popLast(), let ora = divisione else { return }
        nomi = riporta(nomi, da: ora.aree, a: p.0.aree, riserva: p.1); divisione = p.0; avviso = nil; aggiorna()
    }

    private func segna(_ p: Punto) {
        guard let primo = taglio?.first else { taglio = [p]; return }
        taglio = nil
        // Fra due punti dei muri il taglio è quello indicato; altrimenti, se è quasi parallelo ai muri, lo si raddrizza.
        let da = divisione?.aggancio(primo), fino = divisione?.aggancio(p)
        var a = da ?? primo, b = fino ?? p
        if da == nil || fino == nil, let s = stanza, let dir = Allineamento.parallela(a, b, a: s, attorno: da ?? fino) { (a, b) = dir }
        cambia { $0.taglia(a, b) }
    }

    private func salva() {
        guard let stanza, let divisione else { return }
        let puliti = nomi.enumerated().map { i, n in let t = n.trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? "\(stanza.nome) \(i + 1)" : t }
        var divisa = false
        if modello.modifica(proprietaID, { divisa = $0.dividi(stanza.id, in: divisione.aree, nomi: puliti, senza: tolte) }), divisa { stanzaID = nil } else { fallito = true }
    }
}
