import PiantaCore
import SwiftUI

struct ModificaPiano: Identifiable {
    let piano: Piano
    /// Vero per aggiungerne uno accanto a `piano`, falso per rinominarlo.
    let nuovo: Bool
    var id: String { "\(piano.id)-\(nuovo)" }
}

struct PianoView: View {
    let proprietaID: UUID
    let modifica: ModificaPiano
    let mostra: (UUID) -> Void
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var nome: String
    @State private var sopra = true
    @State private var fallito = false
    private static let comuni = ["Interrato", "Seminterrato", "Piano terra", "Piano rialzato", "Soppalco", "Primo piano", "Secondo piano", "Mansarda", "Attico"]

    init(proprietaID: UUID, modifica: ModificaPiano, mostra: @escaping (UUID) -> Void) {
        self.proprietaID = proprietaID; self.modifica = modifica; self.mostra = mostra
        _nome = State(initialValue: modifica.nuovo ? "" : modifica.piano.nome)
    }

    private var pulito: String { nome.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                if modifica.nuovo {
                    Section("Rispetto a \(modifica.piano.nome)") {
                        Picker("Posizione", selection: $sopra) { Text("Sopra").tag(true); Text("Sotto").tag(false) }.pickerStyle(.segmented)
                    }
                }
                Section("Nome") {
                    TextField("Nome del piano", text: $nome)
                    Menu("Nomi comuni") { ForEach(Self.comuni, id: \.self) { n in Button(n) { nome = n } } }
                }
            }
            .navigationTitle(modifica.nuovo ? "Nuovo piano" : "Rinomina piano").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(modifica.nuovo ? "Aggiungi" : "Salva", action: salva).disabled(pulito.isEmpty || (!modifica.nuovo && pulito == modifica.piano.nome))
                }
            }
            .alert("Modifica non salvata", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "") }
        }.presentationDetents([.medium, .large])
    }

    private func salva() {
        var mostrato: UUID? = modifica.piano.id
        let ok = modello.modifica(proprietaID) { p in
            if modifica.nuovo { mostrato = p.aggiungiPiano(nome: pulito, sopra: sopra, di: modifica.piano.id); return }
            for e in p.edifici.indices { for f in p.edifici[e].piani.indices where p.edifici[e].piani[f].id == modifica.piano.id { p.edifici[e].piani[f].nome = pulito } }
        }
        if ok, let mostrato { mostra(mostrato); chiudi() } else { fallito = true }
    }
}
