import PiantaCore
import SwiftUI

/// Il tetto nella pagina della casa, come gli altri piani (R47): visto dall'alto, con le sue falde. Si guarda soltanto, perché viene dai muri.
struct TettoView: View {
    let proprietaID: UUID
    let strati: StratiTetto?
    let tetto: TettoInCasa
    let sotto: Piano?
    let nord: Double?
    let vista3D: () -> Void
    @Environment(ModelloApp.self) private var modello
    @State private var apre = false

    private static func gradi(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0))) + "°" }
    private static func metri(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(2))) + " m" }

    var body: some View {
        let pianta = tetto.pianta
        Section {
            // Sotto le falde, in grigio, i muri del piano coperto.
            PiantaCanvas(piano: pianta, tinte: Dictionary(uniqueKeysWithValues: pianta.stanze.enumerated().map { ($1.id, $0 % 2 == 0 ? Color.brown : Color.orange) }), sigle: false, nomi: true, traccia: (sotto?.interne ?? []).flatMap(\.superfici).filter { $0.tipo == .muro }.map { let b = Geometria.base($0); return [b.0, b.1] }, nord: nord)
                .frame(height: 220).accessibilityElement().accessibilityLabel("Tetto visto dall'alto" + (nord == nil ? "" : ", nord in alto")).accessibilityIdentifier("pianta-tetto")
            Button("Vista 3D", systemImage: "house.and.flag", action: vista3D)
            if modello.soloLettura(proprietaID) { if let strati { LabeledContent("Com'è fatto il tetto", value: strati.descrizione) } }
            else { Button { apre = true } label: { Label { VStack(alignment: .leading) { Text("Com'è fatto il tetto"); Text(strati?.descrizione ?? "Indica gli strati").font(.footnote).foregroundStyle(Color(.secondaryLabel)) } } icon: { Image(systemName: "square.3.layers.3d") } }
                .accessibilityElement(children: .combine).accessibilityIdentifier("tetto-strati")
                .fullScreenCover(isPresented: $apre) { StratiTettoView(proprietaID: proprietaID) } }
        }
        Section {
            ForEach(tetto.falde.indices, id: \.self) { i in
                let f = tetto.falde[i]
                LabeledContent { Text(metriQuadri(f.area)) } label: { Text(f.nome); Text("Pendenza " + Self.gradi(f.pendenza)) }
            }
            LabeledContent("Colmo, dal pavimento di \(tetto.nomeCoperto)", value: Self.metri(tetto.colmo))
            LabeledContent("Gronda, dal pavimento di \(tetto.nomeCoperto)", value: Self.metri(tetto.gronda))
        } header: { Text("Falde") } footer: {
            Text("Ricavato dai muri inclinati di \(tetto.nomeCoperto): si aggiorna quando li correggi. La sporgenza oltre i muri non si vede da dentro: \(Int((tetto.sporgenza * 100).rounded())) cm è un valore abituale, compreso nelle aree e nella gronda. Indicativo, non per lavori sul tetto.")
        }
    }
}

/// Gli strati del tetto, da fuori a dentro: li dichiara l'utente, ognuno con la sua origine (R57).
struct StratiTettoView: View {
    let proprietaID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var strati: [Strato] = []
    @State private var letto = false
    @State private var fallito = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ElencoStrati(strati: $strati, primo: .tegoleLaterizio)
                    if !strati.isEmpty { LabeledContent("In tutto", value: StratiTetto(strati: strati, indicati: .distantPast).descrizione).accessibilityIdentifier("tetto-somma") }
                } header: { Text("Da fuori a dentro") } footer: { Text("Comincia dalle tegole. Vale per tutte le falde.") }
                Section { Text("È una descrizione: il disegno del tetto non cambia. La dispersione qui non si calcola, perché dipende anche da come passa l'aria sotto le tegole.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Com'è fatto il tetto").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva") { salva() }.accessibilityIdentifier("tetto-salva") }
            }
        }
        .onAppear { if !letto { letto = true; strati = modello.trova(proprietaID)?.tetto?.strati ?? [] } }
        .alert("Non salvato", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "Controlla gli strati.") }
    }
    private func salva() {
        let t = strati.isEmpty ? nil : StratiTetto(strati: strati, indicati: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()))
        if modello.modifica(proprietaID, { $0.tetto = t }) { chiudi() } else { fallito = true }
    }
}
