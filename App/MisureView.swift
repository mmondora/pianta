import PiantaCore
import SwiftUI

/// Misure prese con metro o laser accanto a quelle della scansione.
struct MisureView: View {
    let proprietaID: UUID
    let piano: Piano
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var testi: [Campo: String] = [:]
    @State private var fallito: String?

    struct Campo: Hashable { let id: UUID; let altezza: Bool }

    private var elementi: [Disegno.Elemento] { Disegno(piano).elementi }
    private var campi: [Campo] { elementi.flatMap { [Campo(id: $0.id, altezza: false), Campo(id: $0.id, altezza: true)] } }
    private var cambiato: Bool { campi.contains { valore($0) != iniziale($0) } }
    private var errati: Bool { campi.contains { errore($0) != nil } }

    private func errore(_ c: Campo) -> String? {
        let t = valore(c)
        guard t != iniziale(c) else { return nil }
        if !t.isEmpty { return Disegno.leggiMetri(t) == nil ? "Scrivi metri, al massimo 50" : nil }
        let s = piano.stanze.flatMap(\.superfici).first { $0.id == c.id }
        return (c.altezza ? s?.scansione?.altezza : s?.scansione?.larghezza) == nil ? "Senza scansione: scrivi una misura" : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PiantaCanvas(piano: piano, nord: modello.trova(proprietaID)?.nord(su: piano.id)?.gradi).frame(height: 340).accessibilityLabel("Pianta con le sigle")
                } footer: { Text("Scrivi in metri, per esempio 3,75. Lascia vuoto per usare la scansione. La scansione resta conservata.") }
                if let c = Disegno.confronto(piano.stanze.flatMap(\.superfici)) {
                    Section("Precisione, sulle misure salvate") {
                        LabeledContent("Confronti", value: "\(c.misure)")
                        LabeledContent("Differenza media", value: cm(c.medio))
                        LabeledContent("Differenza massima", value: cm(c.massimo))
                    }
                }
                ForEach(piano.stanze) { st in
                    let suoi = Set(st.superfici.map(\.id))
                    Section(st.nome) {
                        ForEach(elementi.filter { suoi.contains($0.id) }) { e in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(e.sigla) · \(e.superficie.tipo.rawValue.capitalized)").font(.headline)
                                if e.superficie.ridimensionabile { riga(e, altezza: false); riga(e, altezza: true) }
                                else { Text("Contorno irregolare: larghezza \(Disegno.metri(e.superficie.larghezza)) m, altezza \(Disegno.metri(e.superficie.altezza)) m, non modificabili.").foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Misure con il metro").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva", action: salva).disabled(errati || !cambiato) }
            }
            .interactiveDismissDisabled(cambiato)
            .alert("Misure non salvate", isPresented: Binding { fallito != nil } set: { if !$0 { fallito = nil } }) { Button("OK") {} } message: { Text(fallito ?? "") }
        }
    }

    private func riga(_ e: Disegno.Elemento, altezza: Bool) -> some View {
        let campo = Campo(id: e.id, altezza: altezza), s = e.superficie
        let scan = altezza ? s.scansione?.altezza : s.scansione?.larghezza, nome = altezza ? "Altezza" : "Larghezza"
        let testo = valore(campo), v = Disegno.leggiMetri(testo)
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(nome)
                Spacer()
                TextField("\(Disegno.metri(scan ?? (altezza ? s.altezza : s.larghezza)))", text: Binding { testo } set: { testi[campo] = $0 })
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 110, minHeight: 44)
                    .accessibilityLabel("\(nome) \(e.sigla) in metri").accessibilityIdentifier("\(e.sigla)-\(altezza ? "altezza" : "larghezza")")
                Text("m").foregroundStyle(.secondary)
            }
            Group {
                if let e = errore(campo) { Label(e, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                else if let v, let scan {
                    if abs(v - scan) > 0.2 * scan { Label("Scansione \(Disegno.metri(scan)) m: molto diversa, ricontrolla", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    else { Text("Scansione \(Disegno.metri(scan)) m, differenza \(cm(scan - v))").foregroundStyle(.secondary) }
                } else { Text(scan == nil ? "Non misurato dalla scansione" : "Dalla scansione").foregroundStyle(.secondary) }
            }.font(.footnote)
        }
    }

    private func cm(_ v: Double) -> String { String(format: "%.1f", v * 100).replacingOccurrences(of: ".", with: ",") + " cm" }

    private func iniziale(_ c: Campo) -> String {
        guard let s = piano.stanze.flatMap(\.superfici).first(where: { $0.id == c.id }) else { return "" }
        return (c.altezza ? s.aMano?.altezza : s.aMano?.larghezza).map(Disegno.metriEsatti) ?? ""
    }
    private func valore(_ c: Campo) -> String { testi[c] ?? iniziale(c) }

    private func salva() {
        var errore: String?
        let ok = modello.modifica(proprietaID) { p in
            for e in p.edifici.indices { for f in p.edifici[e].piani.indices { for st in p.edifici[e].piani[f].stanze.indices {
                for k in p.edifici[e].piani[f].stanze[st].superfici.indices {
                    let id = p.edifici[e].piani[f].stanze[st].superfici[k].id
                    let l = Campo(id: id, altezza: false), a = Campo(id: id, altezza: true)
                    guard valore(l) != iniziale(l) || valore(a) != iniziale(a) else { continue }
                    var m = p.edifici[e].piani[f].stanze[st].superfici[k].aMano ?? Misure()
                    if valore(l) != iniziale(l) { m.larghezza = Disegno.leggiMetri(valore(l)) }
                    if valore(a) != iniziale(a) { m.altezza = Disegno.leggiMetri(valore(a)) }
                    do { try p.edifici[e].piani[f].stanze[st].superfici[k].misura(m) } catch { errore = error.localizedDescription }
                }
            } } }
        }
        // L'avviso generale starebbe sotto questo foglio: si mostra qui, e i valori scritti restano.
        if ok && errore == nil { chiudi() } else { fallito = errore ?? modello.errore; modello.errore = nil }
    }
}
