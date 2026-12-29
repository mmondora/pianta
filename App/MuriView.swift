import PiantaCore
import SwiftUI

extension RuoloMuro {
    var colore: Color { switch self { case .portante: .red; case .perimetrale: .brown; case .entrambi: .purple } }
    var spessore: Double { regge ? 8 : 5 }
}

/// Censimento dei muri perimetrali e portanti, piano per piano, e sovrapposizione dei piani su quei muri.
struct MuriView: View {
    let proprietaID: UUID
    @State var pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    /// Ruoli in modifica, per piano. Assente finché non si guarda quel piano.
    @State private var ruoli: [UUID: [UUID: RuoloMuro]] = [:]
    @State private var proposti: Set<UUID> = []
    @State private var altri = true
    @State private var sovrapponi: Coppia?
    @State private var spessore: MuroScelto?
    @State private var strati: MuroScelto?
    @State private var tramezzi: Tramezzo?
    struct Tramezzo: Identifiable { let id: UUID }
    @State private var fallito = false
    @State private var visti: Set<UUID> = []
    /// Il piano appena aperto perché va controllato prima di sovrapporre.
    @State private var daControllare: String?

    struct MuroScelto: Identifiable { let piano, id: UUID }
    struct Coppia: Identifiable { let mosso, fisso: UUID; var id: UUID { mosso } }

    private var piani: [Piano] { (modello.trova(proprietaID)?.edifici ?? []).flatMap(\.piani).filter { f in f.stanze.contains { !$0.allAperto } }.sorted { $0.indice > $1.indice } }

    /// Il piano con i ruoli come sono ora sullo schermo.
    private func vista(_ f: Piano) -> Piano {
        guard let r = ruoli[f.id] else { return f }
        return f.con(r)
    }

    var body: some View {
        let tutti = piani, piano = (tutti.first { $0.id == pianoID } ?? tutti.first).map(vista)
        NavigationStack {
            Group {
                if let piano { contenuto(piano, tutti) } else { ContentUnavailableView("Nessuna stanza", systemImage: "square.dashed") }
            }
            .navigationTitle("Muri della casa").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva") { if salva() { chiudi() } else { fallito = true } } }
            }
            .alert("Muri non salvati", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "") }
        }
        .alert("Controlla prima i muri di \(daControllare ?? "")", isPresented: Binding { daControllare != nil } set: { if !$0 { daControllare = nil } }) { Button("OK") {} } message: { Text("Li vedi ora sulla pianta: sono una proposta. Correggili se serve, poi torna sull'altro piano e ripeti la sovrapposizione.") }
        .onAppear(perform: prepara).onChange(of: pianoID) { prepara() }
        .fullScreenCover(item: $spessore) { SpessoreView(proprietaID: proprietaID, pianoID: $0.piano, muroID: $0.id, ruoli: ruoli) }
        .fullScreenCover(item: $tramezzi) { TramezziView(proprietaID: proprietaID, pianoID: $0.id) }
        .fullScreenCover(item: $strati) { StratiView(proprietaID: proprietaID, pianoID: $0.piano, muroID: $0.id, ruoli: ruoli) }
        .fullScreenCover(item: $sovrapponi) { SovrapponiView(proprietaID: proprietaID, mossoID: $0.mosso, fissoID: $0.fisso) }
    }

    @ViewBuilder private func contenuto(_ piano: Piano, _ tutti: [Piano]) -> some View {
        let sotto = altri ? tutti.filter { $0.id != piano.id }.flatMap { vista($0).tracciaMaestri } : []
        VStack(spacing: 0) {
            if tutti.count > 1 { Picker("Piano", selection: $pianoID) { ForEach(tutti) { Text($0.nome).tag($0.id) } }.pickerStyle(.segmented).padding(.horizontal) }
            GeometryReader { geo in
                PiantaCanvas(piano: piano, sigle: false, ruoli: true, traccia: sotto, nord: nord(piano.id)).contentShape(.rect)
                    .onTapGesture { tocca($0, geo.size, piano, sotto) }
                    .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome): tocca un muro per cambiarne il ruolo").accessibilityValue(conteggio(piano)).accessibilityIdentifier("pianta-muri")
            }.frame(height: 330)
            List {
                Section {
                    HStack { segno(.perimetrale); Text("Perimetrale"); Spacer(); segno(.portante); Text("Portante") }.font(.callout)
                    HStack { segno(.entrambi); Text("Perimetrale e portante") }.font(.callout)
                    Text((proposti.contains(piano.id) ? "Questa è una proposta: controllala. " : "") + "Tocca un muro per cambiarlo: normale, perimetrale, portante, tutti e due.").font(.footnote)
                    if tutti.count > 1 { Toggle("In grigio, i muri degli altri piani", isOn: $altri) }
                }
                Section("Su questo piano") {
                    ForEach(piano.muriMaestri.filter { !$0.ruolo.esterno } + piano.muriMaestri.filter(\.ruolo.esterno)) { m in
                        VStack(alignment: .leading, spacing: 2) {
                            LabeledContent(m.ruolo.nome, value: "\(Disegno.metri(m.lunghezza)) m")
                            if let d = piano.descrizioneSpessore(m) { Text("Spessore: \(d)").font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("spessore-noto") }
                        }
                        Button(piano.indicato(per: m) == nil ? "Indica lo spessore" : "Cambia lo spessore", systemImage: "arrow.left.and.right") { spessore = MuroScelto(piano: piano.id, id: m.id) }.accessibilityIdentifier(m.ruolo == .portante ? "spessore" : "spessore-perimetrale")
                        Button(piano.strati(di: m).map { "Strati: \($0.strati.count)" } ?? "Com'è fatto dentro", systemImage: "square.3.layers.3d") { strati = MuroScelto(piano: piano.id, id: m.id) }.accessibilityIdentifier(m.ruolo == .portante ? "strati" : "strati-perimetrale")
                    }
                    if piano.muriMaestri.isEmpty { Text("Nessun muro segnato.").foregroundStyle(.secondary) }
                    if piano.muriMaestri.contains(where: { $0.ruolo == .perimetrale }) {
                        // Quanti reggono la casa lo sa chi ci abita, non l'app: si dice con un tocco, senza ripassarli tutti (M12, M15).
                        Button("I perimetrali sono anche portanti", systemImage: "square.dashed.inset.filled") { ruoli[piano.id] = (ruoli[piano.id] ?? [:]).mapValues { $0 == .perimetrale ? .entrambi : $0 } }.accessibilityIdentifier("muri-entrambi")
                    }
                    Button("Ripeti la proposta", systemImage: "wand.and.stars") { ruoli[piano.id] = piano.ruoliProposti; proposti.insert(piano.id) }
                }
                Section("Muri non segnati") {
                    Button { tramezzi = Tramezzo(id: piano.id) } label: { Label { VStack(alignment: .leading) { Text("Tramezzi"); Text(piano.tramezzi?.descrizione ?? "Indica spessore e strati").font(.footnote).foregroundStyle(Color(.secondaryLabel)) } } icon: { Image(systemName: "square.split.2x1") } }.accessibilityElement(children: .combine).accessibilityIdentifier("tramezzi")
                }
                if tutti.count > 1 {
                    Section {
                        ForEach(tutti.filter { $0.id != piano.id }) { f in
                            Button("Sovrapponi \(piano.nome) a \(f.nome)", systemImage: "square.2.layers.3d") {
                                // Una proposta mai vista non si salva come se l'avesse indicata l'utente.
                                guard visti.contains(f.id) || !f.tracciaMaestri.isEmpty else { daControllare = f.nome; pianoID = f.id; return }
                                if salva() { sovrapponi = Coppia(mosso: piano.id, fisso: f.id) } else { fallito = true }
                            }
                        }
                    } footer: { Text("Prima controlla i muri di tutti e due i piani. Si salvano e poi l'app cerca come farli coincidere: vedi il risultato prima di applicarlo.") }
                }
                Section { Text("I ruoli li indichi tu: l'app non può sapere se un muro è davvero portante. Prima di demolire o forare chiedi a un tecnico.").font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    private func nord(_ f: UUID) -> Double? { modello.trova(proprietaID)?.nord(su: f)?.gradi }
    private func conteggio(_ f: Piano) -> String {
        let m = f.muriMaestri, n = m.count(where: \.ruolo.regge)
        return "Perimetrali: \(m.count(where: \.ruolo.esterno)), portanti: \(n)"
    }

    private func segno(_ r: RuoloMuro) -> some View { RoundedRectangle(cornerRadius: 2).fill(r.colore).frame(width: 34, height: r.spessore).accessibilityHidden(true) }

    private func prepara() { if let f = piani.first(where: { $0.id == pianoID }) ?? piani.first { prepara(f); visti.insert(f.id) } }
    private func prepara(_ f: Piano) {
        guard ruoli[f.id] == nil else { return }
        if f.id != pianoID, piani.first(where: { $0.id == pianoID }) == nil { pianoID = f.id }
        let suoi = Dictionary(f.stanze.flatMap(\.superfici).compactMap { s in s.ruolo.map { (s.id, $0) } }, uniquingKeysWith: { a, _ in a })
        if suoi.isEmpty { ruoli[f.id] = f.ruoliProposti; proposti.insert(f.id) } else { ruoli[f.id] = suoi }
    }

    private func tocca(_ p: CGPoint, _ size: CGSize, _ piano: Piano, _ sotto: [[Punto]]) {
        guard let v = Inquadratura(piano, size, altri: sotto.flatMap { $0 }, nord: nord(piano.id)) else { return }
        func distanza(_ e: Disegno.Elemento) -> Double {
            let a = v.schermo(e.a), b = v.schermo(e.b), dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy
            let t = l > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l)) : 0
            return hypot(a.x + t * dx - p.x, a.y + t * dy - p.y)
        }
        guard let m = Disegno(piano).elementi.filter({ $0.superficie.tipo == .muro }).map({ ($0, distanza($0)) }).filter({ $0.1 <= 24 }).min(by: { $0.1 < $1.1 })?.0 else { return }
        let nuovo: RuoloMuro? = switch m.superficie.ruolo { case nil: .perimetrale; case .perimetrale: .portante; case .portante: .entrambi; case .entrambi: nil }
        for id in piano.gemelle(di: m.id) { ruoli[piano.id, default: [:]][id] = nuovo }
    }

    private func salva() -> Bool {
        let cambiati = piani.filter { vista($0) != $0 }
        guard !cambiati.isEmpty else { return true }
        return modello.modifica(proprietaID) { p in for f in cambiati { p.segnaMuri(ruoli[f.id] ?? [:], piano: f.id) } }
    }
}

/// Anteprima della sovrapposizione: niente si sposta finché non si tocca Applica.
struct SovrapponiView: View {
    let proprietaID, mossoID, fissoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var proposte: [Sovrapposizione]?
    @State private var scelta = 0
    /// Proposte già guardate: se si equivalgono, l'app non ne applica una a caso.
    @State private var viste: Set<Int> = [0]
    @State private var fallito = false

    private func piano(_ id: UUID) -> Piano? { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == id } }

    var body: some View {
        NavigationStack {
            if let mosso = piano(mossoID), let fisso = piano(fissoID) {
                VStack(spacing: 12) {
                    if let p = proposte, p.indices.contains(scelta) {
                        let s = p[scelta]
                        PiantaCanvas(piano: spostato(mosso, s.trasformata), sigle: false, nomi: true, ruoli: true, traccia: fisso.tracciaMaestri, nord: modello.trova(proprietaID)?.nord(su: fissoID)?.gradi).accessibilityLabel("\(mosso.nome) sopra \(fisso.nome)")
                        Text("A colori \(mosso.nome), in grigio i muri di \(fisso.nome).").font(.footnote).foregroundStyle(.secondary)
                        Text("Coincidono \(Disegno.metri(s.coincidenti)) m di muri su \(Disegno.metri(s.totale))").font(.headline).accessibilityIdentifier("sovrapponi-esito")
                        Text(abs(s.gradi) < 1 ? "\(mosso.nome) non gira." : "\(mosso.nome) gira di \(Int(abs(s.gradi).rounded()))°.").font(.callout)
                        if p.count > 1 { Button("Altra proposta, \(scelta + 1) di \(p.count)") { scelta = (scelta + 1) % p.count; viste.insert(scelta) }.buttonStyle(.bordered).controlSize(.large) }
                        let pari = Sovrapposizione.equivalenti(p)
                        if pari > 1 { Label("I muri non bastano a distinguere le prime \(pari) proposte: guardale tutte e scegli quella giusta.", systemImage: "hand.point.up.left").font(.footnote).accessibilityIdentifier("sovrapponi-pari") }
                        Button { applica(s) } label: { Text(pari > 1 ? "Applica questa" : "Applica").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.extraLarge).disabled(!viste.isSuperset(of: 0..<pari))
                    } else if proposte != nil {
                        ContentUnavailableView("Non trovo muri da far coincidere", systemImage: "square.2.layers.3d", description: Text("Servono muri perimetrali o portanti segnati su entrambi i piani, in due direzioni."))
                    } else { ProgressView("Confronto i muri") }
                }
                .padding()
                .navigationTitle("\(mosso.nome) su \(fisso.nome)").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } } }
                .task { if proposte == nil { proposte = await Task.detached { Sovrapposizione.proposte(mosso, su: fisso) }.value } }
                .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "") }
            }
        }
    }

    private func spostato(_ f: Piano, _ t: Trasformata) -> Piano { var f = f; for i in f.stanze.indices { Allineamento.colloca(&f.stanze[i], t, come: nil) }; return f }
    private func applica(_ s: Sovrapposizione) {
        if modello.modifica(proprietaID, { $0.collocaPiano(mossoID, s.trasformata, su: fissoID) }) { chiudi() } else { fallito = true }
    }
}
