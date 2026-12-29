import PiantaCore
import SwiftUI

extension Mancanza {
    var icona: String {
        switch tipo { case .parete: "rectangle.dashed"; case .pavimento: "square.dashed"; case .accesso: "door.left.hand.closed"; case .incerte: "questionmark.diamond"; case .nonViste: "eye.slash"; case .provvisoria: "move.3d"; case .doppia, .ripetuta: "square.on.square"; case .spessore: "arrow.left.and.right"; case .strati: "square.3.layers.3d"; case .scala: "stairs"; case .altezza: "arrow.up.and.down"; case .nord, .nordPiani: "location.north.line"; case .muroAlto: "arrow.down.to.line" }
    }
    var titolo: String {
        switch tipo {
        case .parete: "\(stanza): \(Disegno.metri(lunghezza)) m senza parete"
        case .pavimento: "\(stanza): manca il pavimento"
        case .accesso: "\(stanza): nessuna porta"
        case .incerte: tratti.count == 1 ? "\(stanza): 1 parete incerta" : "\(stanza): \(tratti.count) pareti incerte"
        case .nonViste: tratti.count == 1 ? "\(stanza): 1 parete vista solo in parte" : "\(stanza): \(tratti.count) pareti viste solo in parte"
        case .provvisoria: "\(stanza): posizione provvisoria"
        case .doppia: "\(stanza): comprende un pezzo di \(altra ?? "un'altra stanza")"
        case .ripetuta: "\(stanza): già tutta in \(altra ?? "un'altra stanza")"
        case .strati: "\(ruolo == .perimetrale ? "Muro perimetrale" : "Muro portante"): \(dettaglio ?? "strati da controllare")"
        case .spessore: "\(ruolo == .perimetrale ? "Muro perimetrale" : "Muro portante"): \(dettaglio ?? "spessore da misurare")"
        case .muroAlto: "\(stanza): muro di \(Disegno.metri(lunghezza)) m troppo alto"
        case .scala: dettaglio.map { "Scala: \($0)" } ?? "Nessuna scala completa"
        case .altezza: "Altezza dei piani: \(dettaglio ?? "da controllare")"
        case .nordPiani: "Il nord di \(stanza) \(dettaglio ?? "non concorda con gli altri piani")"
        case .nord: dettaglio.map { "Nord incerto: \($0)" } ?? "Nord non indicato"
        }
    }
    var consiglio: String {
        switch tipo {
        case .parete: "Tocca per dire che cosa c'è."
        case .pavimento: "Senza pavimento non c'è l'area. Puoi riprenderla: poi tocca qui per eliminare questa."
        case .accesso: "La scansione non ha visto da dove si entra."
        case .incerte: "Riconosciute con poca sicurezza. Se sono giuste, tocca per confermarle."
        case .nonViste: "Le misure possono essere imprecise. Prendile con il metro, oppure tocca se le pareti sono giuste."
        case .provvisoria: "Sistemala in Correggi la pianta, Allinea stanze."
        case .doppia: "Toglilo in Correggi la pianta, Dividi una stanza."
        case .ripetuta: "Sembra ripresa due volte. Tocca per eliminare questa."
        case .strati: "Controlla strati e spessore in Correggi la pianta, Muri perimetrali e portanti."
        case .spessore: "Misuralo in un passaggio e scrivilo in Correggi la pianta, Muri perimetrali e portanti."
        case .muroAlto: "L'altezza era stimata dall'app. I muri accanto: \(dettaglio ?? ""). Tocca per farlo continuare."
        case .scala: "In Scale segna partenza e arrivo, anche sulla pianta, poi conta i gradini e misurane uno: danno il dislivello fra i piani."
        case .altezza:
            switch contrasto?.rimedio {
            case .scala: "Tocca per usare il dislivello della scala."
            case .allontana: "Tocca per allontanare i piani finché si toccano. Per l'altezza vera, solaio compreso, conta e misura i gradini in Scale."
            case .controlla, nil: "I dati si contraddicono. Ricontrolla in Scale numero e altezza dei gradini, e la sovrapposizione dei piani in Allinea stanze."
            }
        case .nordPiani: "Una lettura è sbagliata, oppure un piano è girato. Rileggi la bussola su due o tre muri ed elimina la lettura sbagliata in Metti il nord in alto; se è giusta, gira il piano in Allinea stanze. Se la differenza è vicina a 180°, forse il telefono era al contrario: contro il muro va il bordo in alto."
        case .nord: dettaglio == nil ? "Leggi la bussola in Metti il nord in alto." : "Ripeti la lettura lontano dal metallo o aggiungi bandierine distanti, poi elimina quella sbagliata."
        }
    }
}

/// Ciò che nel rilievo di un piano manca o va controllato. I tratti senza parete si possono completare qui, a parole dell'utente.
struct MancanzeView: View {
    let proprietaID, pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var scelta: Mancanza?
    @State private var fallito = false
    @State private var elimina: Mancanza?
    @State private var altezza: ContrastoAltezza?
    @State private var muro: Mancanza?

    var body: some View {
        let p = modello.trova(proprietaID), piano = p?.edifici.flatMap(\.piani).first { $0.id == pianoID }, tutte = p?.mancanze(su: pianoID) ?? [], nord = p?.nord(su: pianoID)?.gradi
        // I numeri sulla pianta sono quelli dell'elenco.
        let segnate = Array(tutte.enumerated()).filter { !$0.element.tratti.isEmpty }
        NavigationStack {
            VStack(spacing: 0) {
                if let piano {
                    GeometryReader { geo in
                        ZStack(alignment: .topLeading) {
                            PiantaCanvas(piano: piano, sigle: false, nomi: true, nord: nord)
                            if let v = Inquadratura(piano, geo.size, nord: nord) {
                                ForEach(segnate, id: \.element.id) { n, m in
                                    let colore: Color = m.tipo == .parete ? .red : .orange
                                    Path { t in for l in m.tratti { t.move(to: v.schermo(l[0])); t.addLine(to: v.schermo(l[1])) } }.stroke(colore, style: StrokeStyle(lineWidth: 5, dash: [7, 4])).allowsHitTesting(false)
                                    ForEach(Array(m.tratti.enumerated()), id: \.offset) { _, l in
                                        let a = v.schermo(l[0]), b = v.schermo(l[1])
                                        Text("\(n + 1)").font(.caption.bold()).foregroundStyle(.white).frame(width: 24, height: 24).background(colore, in: .circle)
                                            .position(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2).onTapGesture { tocca(m) }
                                    }
                                }
                            }
                        }
                        .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome)").accessibilityValue("Cose da controllare: \(tutte.count)").accessibilityIdentifier("pianta-manca")
                    }.frame(height: 330)
                }
                List {
                    Section {
                        ForEach(Array(tutte.enumerated()), id: \.element.id) { n, m in
                            if toccabile(m) { Button { tocca(m) } label: { riga(n, m) }.foregroundStyle(.primary).accessibilityIdentifier("manca-\(n + 1)") } else { riga(n, m) }
                        }
                        if tutte.isEmpty { Label("Non risulta mancare nulla.", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                    } footer: { Text("L'app confronta i dati salvati: una stanza mai ripresa o un muro visto male possono non comparire qui.") }
                }
            }
            .navigationTitle("Cosa manca").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { chiudi() } } }
            .alert(scelta.map { $0.tipo == .incerte || $0.tipo == .nonViste ? $0.titolo : "\($0.stanza), \(Disegno.metri($0.lunghezza)) m" } ?? "", isPresented: Binding { scelta != nil } set: { if !$0 { scelta = nil } }, presenting: scelta) { m in
                if m.tipo == .incerte || m.tipo == .nonViste { Button("Sono giuste") { if let s = m.stanzaID, !modello.modifica(proprietaID, { $0.confermaIncerte(s, nonViste: m.tipo == .nonViste) }) { fallito = true } } }
                else {
                    Button("Un muro") { completa(m, .muro) }
                    Button("Una vetrata") { completa(m, .vetrata) }
                    Button("È aperto") { completa(m, .aperto) }
                }
                Button("Annulla", role: .cancel) {}
            } message: { m in Text(m.tipo == .incerte || m.tipo == .nonViste ? "Le vedi tratteggiate in arancione sulla pianta. Se le loro posizioni sono giuste non le segnalo più." : "Che cosa c'è in questo tratto? Sarà segnato come indicato da te, non misurato. Una vetrata è disegnata a tutta altezza.") }
        }
        .alert(elimina.map { "Eliminare \($0.stanza)?" } ?? "", isPresented: Binding { elimina != nil } set: { if !$0 { elimina = nil } }, presenting: elimina) { m in
            Button("Elimina", role: .destructive) { if let s = m.stanzaID, !modello.elimina(s, di: proprietaID) { fallito = true } }
            Button("Annulla", role: .cancel) {}
        } message: { _ in Text(ModelloApp.avvisoElimina) }
        .alert("Cambiare l'altezza dei piani?", isPresented: Binding { altezza != nil } set: { if !$0 { altezza = nil } }, presenting: altezza) { c in
            Button("Cambia altezza") { if !modello.modifica(proprietaID, { $0.applica(c) }) { fallito = true } }
            Button("Annulla", role: .cancel) {}
        } message: { c in Text(effetto(c)) }
        .alert("Correggere l'altezza del muro?", isPresented: Binding { muro != nil } set: { if !$0 { muro = nil } }, presenting: muro) { m in
            Button("Correggi") { if let s = m.stanzaID, let k = m.superficieID { var fatto = false; if !(modello.modifica(proprietaID) { fatto = $0.abbassa(muro: k, in: s) } && fatto) { fallito = true } } }
            Button("Annulla", role: .cancel) {}
        } message: { m in Text("Passa all'altezza dei muri a cui si attacca: \(m.dettaglio ?? ""). In pianta non cambia nulla.") }
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "In questa stanza non ci sono pareti da cui prendere l'altezza.") }
    }

    private func effetto(_ c: ContrastoAltezza) -> String {
        switch c.rimedio {
        case .scala(let s): "\(c.alto) e i piani sopra si spostano di \(Disegno.metri(modello.trova(proprietaID)?.correzione(s) ?? 0)) m in altezza. In pianta non cambia nulla."
        case .allontana(let d): "\(c.basso) e i piani sotto scendono di \(Disegno.metri(d)) m. Lo spessore del solaio resta da misurare. In pianta non cambia nulla."
        case .controlla: ""
        }
    }
    private func toccabile(_ m: Mancanza) -> Bool { if let c = m.contrasto { return c.rimedio != .controlla }; return [.parete, .incerte, .nonViste, .pavimento, .ripetuta, .muroAlto].contains(m.tipo) }
    private func tocca(_ m: Mancanza) {
        switch m.tipo {
        case .parete, .incerte, .nonViste: scelta = m
        case .pavimento, .ripetuta: elimina = m
        case .altezza: altezza = m.contrasto
        case .muroAlto: muro = m
        default: break
        }
    }

    private func riga(_ n: Int, _ m: Mancanza) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(n + 1)").font(.callout.monospacedDigit().bold()).foregroundStyle(m.tipo == .parete ? .red : .secondary)
            Image(systemName: m.icona).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { Text(m.titolo); Text(m.consiglio).font(.footnote).foregroundStyle(.secondary) }
        }.accessibilityElement(children: .combine)
    }

    private func completa(_ m: Mancanza, _ c: Completamento) {
        guard let s = m.stanzaID, let t = m.tratti.first else { return }
        var fatto = false
        if !(modello.modifica(proprietaID) { fatto = $0.completa(s, tratto: t, come: c) } && fatto) { fallito = true }
    }
}
