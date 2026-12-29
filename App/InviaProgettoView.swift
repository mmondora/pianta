import PiantaCore
import SwiftUI

/// Crea il file `.pianta` da mandare a un'altra app Pianta (R58, R61).
struct InviaProgettoView: View {
    let proprieta: Proprieta
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var destinazione = Destinazione.altri
    /// Non si ricordano: ciò che è privato si sceglie a ogni invio.
    @State private var parti: Set<ParteCondivisa> = []
    @State private var nota = ""
    @AppStorage("condividi-nord") private var conNord = true
    @State private var prossima: (numero: Int, nuova: Bool)?
    @State private var file: URL?
    @State private var creato: Int?
    @State private var lavoro = false
    @State private var errore: String?

    private func presente(_ p: ParteCondivisa) -> Bool {
        switch p {
        case .posizione: proprieta.sito != nil || proprieta.confini?.isEmpty == false || proprieta.bandierine?.isEmpty == false
        case .impianti: proprieta.impianti?.isEmpty == false
        case .wifi: proprieta.wifi?.isEmpty == false || proprieta.accessPoint?.isEmpty == false
        }
    }
    private static func titolo(_ p: ParteCondivisa) -> String {
        switch p { case .posizione: "Posizione, confini e bandierine"; case .impianti: "Impianti e dispositivi: prese, luci, quadro, riscaldamento, sensori, telecamere, rete"; case .wifi: "Wi-Fi e access point" }
    }

    private var haNord: Bool { proprieta.edifici.flatMap(\.piani).contains { proprieta.orientamento(di: $0.id) != nil } }

    var body: some View {
        let note = proprieta.note.filter(\.condivisibile).count, scelte = ParteCondivisa.allCases.filter(presente)
        NavigationStack {
            List {
                Section {
                    Picker("A chi lo mandi?", selection: $destinazione) { Text("A un'altra persona").tag(Destinazione.altri); Text("A un altro mio dispositivo").tag(Destinazione.mio) }
                        .pickerStyle(.inline).labelsHidden()
                } header: { Text("A chi lo mandi?") } footer: {
                    Text(destinazione == .altri ? "Chi lo riceve guarda il progetto, o ne fa una copia sua. Non può cambiare il tuo." : "Contiene anche note private, audio e posizione: non mandarlo ad altri. Versioni precedenti, eliminati e mappe della fotocamera restano qui: per cambiare telefono usa Copia dei dati, in Impostazioni.")
                }
                if destinazione == .altri {
                    Section {
                        ForEach(scelte, id: \.self) { p in
                            Toggle(Self.titolo(p), isOn: Binding { parti.contains(p) } set: { if $0 { parti.insert(p) } else { parti.remove(p) } }).accessibilityIdentifier("includi-\(p.rawValue)")
                        }
                        // La posizione dice già da che parte è girata la casa.
                        if haNord, !parti.contains(.posizione) { Toggle("Com'è girata rispetto al nord", isOn: $conNord).accessibilityIdentifier("includi-nord") }
                    } header: { if !scelte.isEmpty || haNord { Text("Includi anche") } } footer: {
                        Text((note == 0 ? "Nessuna nota è autorizzata." : note == 1 ? "C'è la nota che hai autorizzato (1 su \(proprieta.note.count))." : "Ci sono le \(note) note che hai autorizzato, su \(proprieta.note.count).") + " L'audio mai. Ciò che non scegli non è nel file." + (parti.contains(.impianti) ? " Con gli impianti vanno anche le loro note." : ""))
                    }
                }
                Section {
                    TextField("Nota per chi lo riceve, se vuoi", text: $nota, axis: .vertical).accessibilityIdentifier("nota-versione")
                } footer: {
                    if let n = prossima { Text(n.nuova ? "Sarà la versione \(n.numero)." : "È ancora la versione \(n.numero): dall'ultimo invio il rilievo non è cambiato.").accessibilityIdentifier("prossima-versione") }
                }
                Section {
                    if let file, let creato {
                        ShareLink(item: file) { Label("Manda la versione \(creato)", systemImage: "square.and.arrow.up") }.accessibilityIdentifier("manda-progetto")
                    } else {
                        Button { crea() } label: { Label(lavoro ? "Preparo il file…" : "Crea il file", systemImage: "shippingbox") }.disabled(lavoro || prossima == nil).accessibilityIdentifier("crea-progetto")
                    }
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                } footer: { Text("Il file non è protetto da password, e chi lo riceve può darlo ad altri.") }
            }
            .navigationTitle("Manda il progetto").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } } }
        }
        .disabled(lavoro)
        .task { do { prossima = try modello.archivio.prossimaVersione(proprieta.id) } catch { errore = error.localizedDescription } }
        // Cambiando una scelta il file già fatto non vale più.
        .onChange(of: destinazione) { butta() }.onChange(of: parti) { butta() }.onChange(of: nota) { butta() }.onChange(of: conNord) { butta() }
        .interactiveDismissDisabled(lavoro)
        .onDisappear { ModelloApp.togliFileProgetto() }
    }

    private func butta() { if file != nil { file = nil; ModelloApp.togliFileProgetto() } }
    private func crea() {
        lavoro = true; errore = nil
        Task {
            do {
                let r = try await modello.creaProgetto(proprieta.id, a: destinazione, parti: parti, nord: conNord, nota: nota)
                file = r.file; creato = r.numero; prossima = (r.numero, false)
            } catch { errore = error.localizedDescription }
            lavoro = false
        }
    }
}
