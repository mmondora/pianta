import PiantaCore
import SwiftUI

/// Tutti i nomi di un piano insieme, con la pianta sopra per capire quale stanza è.
struct NomiView: View {
    let proprietaID: UUID
    let piano: Piano
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var nomi: [UUID: String]
    @State private var fallito = false
    @FocusState private var attiva: UUID?
    private static let comuni = ["Ingresso", "Corridoio", "Soggiorno", "Cucina", "Sala da pranzo", "Camera", "Camera matrimoniale", "Cameretta", "Studio", "Ufficio", "Bagno", "Lavanderia", "Ripostiglio", "Cabina armadio", "Cantina", "Garage", "Terrazzo", "Veranda", "Balcone"]

    init(proprietaID: UUID, piano: Piano) {
        self.proprietaID = proprietaID; self.piano = piano
        _nomi = State(initialValue: Dictionary(piano.stanze.map { ($0.id, $0.nome) }, uniquingKeysWith: { a, _ in a }))
    }
    private var nord: Double? { modello.trova(proprietaID)?.nord(su: piano.id)?.gradi }
    private var conNomi: Piano { var f = piano; for i in f.stanze.indices { f.stanze[i].nome = nomi[f.stanze[i].id] ?? f.stanze[i].nome }; return f }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    PiantaCanvas(piano: conNomi, tinte: attiva.map { [$0: .blue] } ?? [:], sigle: false, nomi: true, nord: nord).contentShape(.rect)
                        .onTapGesture { p in
                            guard let v = Inquadratura(piano, geo.size, nord: nord), let s = piano.stanza(in: v.punto(p, quota: piano.quota)) else { return }
                            attiva = s.id
                        }
                        .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome): tocca una stanza per darle un nome").accessibilityIdentifier("pianta-nomi")
                }.frame(height: 260)
                ScrollViewReader { scorri in
                    List(piano.stanze) { s in
                        HStack {
                            TextField(s.nome, text: testo(s.id)).focused($attiva, equals: s.id).submitLabel(.done).accessibilityIdentifier("nome-\(s.nome)")
                            Text(Geometria.areaPavimento(s).map(metriQuadri) ?? "").font(.footnote).foregroundStyle(.secondary)
                            Menu("Nomi comuni", systemImage: "list.bullet") { ForEach(Self.comuni, id: \.self) { n in Button(n) { nomi[s.id] = libero(n, per: s.id) } } }.labelStyle(.iconOnly)
                        }.id(s.id)
                    }
                    .onChange(of: attiva) { if let attiva { withAnimation { scorri.scrollTo(attiva, anchor: .center) } } }
                }
            }
            .navigationTitle("Nomi delle stanze").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva", action: salva) }
            }
            .alert("Nomi non salvati", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "") }
        }
        .interactiveDismissDisabled(piano.stanze.contains { nomi[$0.id] != $0.nome })
    }

    private func testo(_ id: UUID) -> Binding<String> { Binding { nomi[id] ?? "" } set: { nomi[id] = $0 } }

    /// Due bagni restano distinguibili: "Bagno", "Bagno 2".
    private func libero(_ n: String, per id: UUID) -> String {
        let usati = Set(nomi.filter { $0.key != id }.values)
        return usati.contains(n) ? (2...).lazy.map { "\(n) \($0)" }.first { !usati.contains($0) }! : n
    }
    private func salva() {
        let nuovi = nomi.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard piano.stanze.contains(where: { s in nuovi[s.id].map { !$0.isEmpty && $0 != s.nome } ?? false }) else { chiudi(); return }
        let ok = modello.modifica(proprietaID) { p in
            for e in p.edifici.indices { for f in p.edifici[e].piani.indices { for s in p.edifici[e].piani[f].stanze.indices {
                if let n = nuovi[p.edifici[e].piani[f].stanze[s].id], !n.isEmpty { p.edifici[e].piani[f].stanze[s].nome = n }
            } } }
        }
        if ok { chiudi() } else { fallito = true }
    }
}
