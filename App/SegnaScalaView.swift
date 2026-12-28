import PiantaCore
import SwiftUI

/// Un capo della scala indicato sulla pianta, senza fotocamera: dal telefono un pianerottolo più in alto non si può inquadrare.
struct SegnaScalaView: View {
    struct Scopo: Identifiable { let scala: Scala; let alto: Bool; var id: String { "\(scala.id) \(alto)" } }
    let proprietaID: UUID
    let scopo: Scopo
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    /// Prima i due estremi del gradino e un punto sulla rampa, poi dove gira.
    @State private var punti: [Punto] = []
    /// Capo preso da una rampa riconosciuta: allora i punti sono soltanto i giri.
    @State private var daRampa: Scala.Capo?
    /// Le rampe riconosciute sono sbagliate, o coprono il gradino vero.
    @State private var aMano = false
    @State private var errore: String?

    private var pianoID: UUID { scopo.alto ? scopo.scala.altoID : scopo.scala.bassoID }
    private var piano: Piano? { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    private var capo: Scala.Capo? {
        if var c = daRampa { c.giri = punti.map { Punto($0.x, c.a.y, $0.z) }; return c }
        return punti.count >= 3 ? piano?.capo(bordo: punti[0], punti[1], sopra: punti[2], giri: Array(punti.dropFirst(3))) : nil
    }
    /// L'altro capo com'è ora: i suoi giri valgono già.
    private var altro: Scala.Capo? { modello.trova(proprietaID)?.scale?.first { $0.id == scopo.scala.id }.flatMap { scopo.alto ? $0.partenza : $0.arrivo } }
    private var gradino: String { scopo.alto ? "dell'ultimo gradino, dove il pavimento finisce" : "del primo gradino" }

    var body: some View {
        NavigationStack {
            if let piano {
                let nord = modello.trova(proprietaID)?.nord(su: pianoID)?.gradi, rampe = aMano ? [] : piano.rampe, giaGirati = altro?.giri ?? []
                VStack(spacing: 0) {
                    GeometryReader { geo in
                        if let v = Inquadratura(piano, geo.size, nord: nord) {
                            ZStack(alignment: .topLeading) {
                                PiantaCanvas(piano: piano, sigle: false, nomi: true, nord: nord).contentShape(.rect)
                                    .onTapGesture { tocca(v.punto($0, quota: piano.quota), rampe) }
                                    .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome)").accessibilityValue(stato).accessibilityIdentifier("pianta-scala")
                                Group {
                                    ForEach(rampe) { r in Path { $0.addLines(r.angoli.map(v.schermo)); $0.closeSubpath() }.fill(.purple.opacity(0.25)); Path { $0.addLines(r.angoli.map(v.schermo)); $0.closeSubpath() }.stroke(.purple, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
                                    ForEach(Array(giaGirati.enumerated()), id: \.offset) { _, g in Circle().stroke(.purple, lineWidth: 3).frame(width: 14, height: 14).position(v.schermo(g)) }
                                    if let c = capo {
                                        let m = v.schermo(c.medio), d = v.verso(c.verso), fine = CGPoint(x: m.x + d.x * 26, y: m.y + d.y * 26)
                                        Path { $0.move(to: v.schermo(c.a)); $0.addLine(to: v.schermo(c.b)) }.stroke(.purple, lineWidth: 5)
                                        Path { $0.move(to: m); for g in c.giri { $0.addLine(to: v.schermo(g)) }; if c.giri.isEmpty { $0.addLine(to: fine) } }.stroke(.purple, lineWidth: 2)
                                        Path { $0.move(to: fine); $0.addLine(to: CGPoint(x: fine.x - d.x * 9 - d.y * 6, y: fine.y - d.y * 9 + d.x * 6)); $0.move(to: fine); $0.addLine(to: CGPoint(x: fine.x - d.x * 9 + d.y * 6, y: fine.y - d.y * 9 - d.x * 6)) }.stroke(.purple, lineWidth: 2)
                                    }
                                    ForEach(Array(punti.enumerated()), id: \.offset) { _, p in Circle().fill(.red).frame(width: 12, height: 12).position(v.schermo(p)) }
                                }.allowsHitTesting(false)
                            }
                        }
                    }.frame(height: 360)
                    List {
                        Section {
                            Label(istruzione(rampe), systemImage: "hand.tap")
                            if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                            if daRampa != nil || !punti.isEmpty { Button("Togli l'ultimo tocco", systemImage: "arrow.uturn.backward") { errore = nil; if punti.isEmpty { daRampa = nil } else { punti.removeLast() } } }
                            if !rampe.isEmpty, punti.isEmpty { Button("Segna a mano", systemImage: "hand.point.up.left") { errore = nil; daRampa = nil; aMano = true } }
                        } footer: { Text("Posizione indicata da te sulla pianta, non misurata." + (giaGirati.isEmpty ? " Se la scala ha un pianerottolo intermedio e torna indietro, tocca due punti sul pianerottolo: davanti alla rampa di questo piano e davanti all'altra." : "")) }
                    }
                }
                .navigationTitle(scopo.alto ? "Arrivo, \(piano.nome)" : "Partenza, \(piano.nome)").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Salva", action: salva).disabled(capo == nil) }
                }
            }
        }
    }

    private var stato: String { capo.map { "Bordo segnato, giri: \($0.giri.count)" } ?? "Punti segnati: \(punti.count)" }
    private func istruzione(_ rampe: [Rampa]) -> String {
        if capo != nil, let n = altro?.giri.count, n > 0 { return n == 1 ? "Il giro cerchiato è già segnato dall'altro piano: non ripeterlo. Salva." : "I \(n) giri cerchiati sono già segnati dall'altro piano: non ripeterli. Salva." }
        if capo != nil { return "Se la scala gira prima dell'altro piano, tocca dove gira. Altrimenti salva." }
        switch punti.count {
        case 0: return rampe.isEmpty ? "Tocca un estremo \(gradino)." : "Tocca la rampa viola vicino al capo che sta su questo piano. Se non è quella giusta, scegli Segna a mano."
        case 1: return "Tocca l'altro estremo dello stesso gradino."
        default: return "Tocca un punto sulla rampa, dalla parte dei gradini."
        }
    }

    private func tocca(_ p: Punto, _ rampe: [Rampa]) {
        errore = nil
        if punti.isEmpty, daRampa == nil, let r = rampe.first(where: { Geometria.contiene($0.angoli, p) }) { daRampa = r.capo(vicino: p); return }
        if daRampa == nil, punti.count == 1 {
            let l = hypot(p.x - punti[0].x, p.z - punti[0].z)
            guard Scala.larghezze.contains(l) else { errore = "Fra i due estremi ci sono \(Disegno.metri(l)) m: tocca l'altro estremo dello stesso gradino."; return }
        }
        punti.append(p)
        if daRampa == nil, punti.count == 3, capo == nil { punti.removeLast(); errore = "Tocca più lontano dal gradino." }
    }

    private func salva() {
        guard let capo else { return }
        if modello.modifica(proprietaID, { $0.segna(scopo.scala, alto: scopo.alto, capo) }) { chiudi() } else { errore = "Non salvato: riprova." }
    }
}
