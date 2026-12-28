import PiantaCore
import SwiftUI

/// Il tetto nella pagina della casa, come gli altri piani (R47): visto dall'alto, con le sue falde. Si guarda soltanto, perché viene dai muri.
struct TettoView: View {
    let tetto: TettoInCasa
    let sotto: Piano?
    let nord: Double?
    let vista3D: () -> Void

    private static func gradi(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0))) + "°" }
    private static func metri(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(2))) + " m" }

    var body: some View {
        let pianta = tetto.pianta
        Section {
            // Sotto le falde, in grigio, i muri del piano coperto.
            PiantaCanvas(piano: pianta, tinte: Dictionary(uniqueKeysWithValues: pianta.stanze.enumerated().map { ($1.id, $0 % 2 == 0 ? Color.brown : Color.orange) }), sigle: false, nomi: true, traccia: (sotto?.interne ?? []).flatMap(\.superfici).filter { $0.tipo == .muro }.map { let b = Geometria.base($0); return [b.0, b.1] }, nord: nord)
                .frame(height: 220).accessibilityElement().accessibilityLabel("Tetto visto dall'alto" + (nord == nil ? "" : ", nord in alto")).accessibilityIdentifier("pianta-tetto")
            Button("Vista 3D", systemImage: "house.and.flag", action: vista3D)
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
