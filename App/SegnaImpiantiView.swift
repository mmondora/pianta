import PiantaCore
import SwiftUI

/// Prese, luci e riscaldamento indicati sulla pianta: si sceglie la stanza e si tocca dove stanno. Non serve dire dove si è (R41).
struct SegnaImpiantiView: View {
    let proprietaID: UUID
    let pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var stanzaID: UUID?
    @State private var aperto: Tocco?
    /// Oggetto nuovo nel punto toccato e quelli che lì ci sono già: prima di cambiarne uno si chiede quale.
    private struct Tocco: Identifiable { let id = UUID(); let nuovo: Impianto?; let vicini: [Impianto] }
    /// Oggetto già segnato che aspetta il punto nuovo.
    @State private var sposta: Impianto?
    @State private var messaggio: String?
    @State private var ripresa: RipresaEsterna?

    private var proprieta: Proprieta? { modello.trova(proprietaID) }
    private var piano: Piano? { proprieta?.edifici.flatMap(\.piani).first { $0.id == pianoID } }

    var body: some View {
        NavigationStack {
            if let piano {
                let stanza = piano.stanze.first { $0.id == stanzaID } ?? (piano.stanze.count == 1 ? piano.stanze[0] : nil)
                let tutti = (proprieta?.impianti ?? []).filter { $0.pianoID == pianoID }, sciolti = tutti.filter { i in !piano.stanze.contains { $0.id == i.stanzaID } }
                let suoi = stanza.map { s in tutti.filter { $0.stanzaID == s.id } + (piano.stanze.count == 1 ? sciolti : []) } ?? tutti
                let nord = proprieta?.nord(su: pianoID)?.gradi
                // Una stanza per volta: più grande, e un muro in comune è quello visto da lì.
                let vista = stanza.map { Piano(id: piano.id, nome: piano.nome, indice: piano.indice, quota: piano.quota, stanze: [$0]) } ?? piano
                VStack(spacing: 10) {
                    Label(sposta.map { "Tocca il punto giusto per \($0.titolo)" } ?? (stanza == nil ? "In quale stanza? Toccala" : "Tocca il punto in cui si trova"), systemImage: "hand.tap").font(.headline).accessibilityIdentifier("segna-istruzione")
                    GeometryReader { geo in
                        PiantaCanvas(piano: vista, sigle: false, impianti: suoi, mobili: stanza != nil, nomi: true, nord: nord).contentShape(.rect)
                            .onTapGesture { t in
                                guard let v = Inquadratura(vista, geo.size, nord: nord) else { return }
                                let p = v.punto(t, quota: piano.quota)
                                guard let stanza else {
                                    // Un oggetto fuori dalle stanze si apre da qui: in una stanza non si vedrebbe.
                                    let v = sposta == nil ? sotto(t, sciolti, v) : []
                                    if v.isEmpty { stanzaID = piano.stanza(vicina: p)?.id } else { aperto = Tocco(nuovo: nil, vicini: v) }
                                    messaggio = nil; return
                                }
                                tocca(p, stanza, piano, sposta == nil ? sotto(t, suoi, v) : [])
                            }
                            .accessibilityElement().accessibilityLabel(stanza.map { "Pianta di \($0.nome)" } ?? "Pianta di \(piano.nome)").accessibilityIdentifier("pianta-impianti")
                    }
                    Text(messaggio ?? " ").font(.subheadline).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center).opacity(messaggio == nil ? 0 : 1).accessibilityHidden(messaggio == nil).accessibilityIdentifier("segna-esito")
                    Text(stanza == nil ? "Per l'altezza vale quella abituale, che poi puoi correggere." : "Arancione porte, blu finestre. Tocca un oggetto già segnato per cambiarlo.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    HStack {
                        if sposta != nil { Button { sposta = nil } label: { Text("Non spostarlo").frame(maxWidth: .infinity) }.buttonStyle(.bordered) }
                        if stanza != nil, piano.stanze.count > 1 { Button { stanzaID = nil; messaggio = nil } label: { Text("Altra stanza").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent) }
                    }.controlSize(.large)
                    if sposta == nil, proprieta?.dimostrativa == false || ProprietaView.simulatore {
                        Button { ripresa = RipresaEsterna(modello: modello, proprietaID: proprietaID, pianoID: pianoID, scopo: .impianti) } label: { Label("Misura con la fotocamera", systemImage: "camera.viewfinder").frame(maxWidth: .infinity) }.buttonStyle(.bordered).controlSize(.large)
                    }
                }
                .padding()
                .navigationTitle(stanza?.nome ?? piano.nome).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } } }
                .sheet(item: $aperto) { t in FoglioTocco(nuovo: t.nuovo, vicini: t.vicini) { foglio($0, piano) } }
                .fullScreenCover(item: $ripresa) { EsternoView(ripresa: $0) }
            }
        }
    }

    /// Gli oggetti già segnati sotto il dito, dal più vicino.
    private func sotto(_ t: CGPoint, _ v: [Impianto], _ q: Inquadratura) -> [Impianto] {
        func d(_ i: Impianto) -> Double { let c = q.schermo(i.posizione); return hypot(c.x - t.x, c.y - t.y) }
        return v.filter { d($0) < 18 }.sorted { d($0) < d($1) }
    }
    private func tocca(_ p: Punto, _ s: Stanza, _ piano: Piano, _ vicini: [Impianto]) {
        guard var i = piano.impianto(sullaPianta: p, stanza: s.id, adesso: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())) else {
            if vicini.isEmpty { messaggio = "Quel punto è fuori dalla stanza." } else { messaggio = nil; aperto = Tocco(nuovo: nil, vicini: vicini) }
            return
        }
        guard let v = sposta else { messaggio = nil; aperto = Tocco(nuovo: i, vicini: vicini); return }
        // Cambia il punto, non ciò che si sa dell'oggetto: un'altezza misurata resta, contata dal pavimento della stanza in cui va.
        i.id = v.id; i.creato = v.creato; i.nota = v.nota; i.casa = v.casa; i.altezzaTipica = v.altezzaTipica; i.posizione.y += piano.altezza(v) - piano.altezza(i)
        if salva(piano.con(v.tipo, energia: v.energia, i), piano) == nil { sposta = nil }
    }
    private func salva(_ i: Impianto, _ piano: Piano) -> String? {
        let e = modello.modificaImpianti(proprietaID) { v in if let k = v.firstIndex(where: { $0.id == i.id }) { v[k] = i } else { v.append(i) } }
        messaggio = e ?? "\(i.titolo): \(luogoImpianto(i, in: piano))"
        return e
    }
    private func foglio(_ i: Impianto, _ piano: Piano) -> some View {
        let gia = proprieta?.impianti?.contains { $0.id == i.id } == true
        return SceltaImpianto(esistente: gia ? i : nil, dove: gia ? luogoImpianto(i, in: piano) : piano.stanze.first { $0.id == i.stanzaID }?.nome ?? "", connessi: modello.connessi(proprietaID, stanza: i.stanzaID, tranne: i.id),
                              sposta: gia ? { n, c in var j = i; j.nota = n; j.casa = c; messaggio = nil; sposta = j } : nil) { t, e, n, c in
            var j = piano.con(t, energia: e, i); j.nota = n; j.casa = c; return salva(j, piano)
        } elimina: { messaggio = nil; return modello.modificaImpianti(proprietaID) { $0.removeAll { $0.id == i.id } } }
    }
}

private struct FoglioTocco<Foglio: View>: View {
    let nuovo: Impianto?
    let vicini: [Impianto]
    @ViewBuilder let foglio: (Impianto) -> Foglio
    @State private var scelto: Impianto?
    @Environment(\.dismiss) private var chiudi
    var body: some View {
        if let i = scelto ?? (vicini.isEmpty ? nuovo : nuovo == nil && vicini.count == 1 ? vicini[0] : nil) { foglio(i) } else {
            NavigationStack {
                List {
                    if let nuovo { Section { Button("Aggiungi un altro oggetto qui", systemImage: "plus") { scelto = nuovo } } }
                    Section("Già segnati qui") { ForEach(vicini) { v in Button { scelto = v } label: { Label(v.titolo + (v.nota.map { ": \($0)" } ?? ""), systemImage: v.tipo.icona) } } }
                }
                .navigationTitle("Qui c'è già qualcosa").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } } }
            }.presentationDetents([.medium, .large])
        }
    }
}
