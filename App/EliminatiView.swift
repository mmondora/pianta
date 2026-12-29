import PiantaCore
import SwiftUI

/// Bandierine, misure Wi-Fi, impianti, letture del nord e scale eliminati: si recuperano da qui.
struct EliminatiView: View {
    let proprietaID: UUID
    @Environment(ModelloApp.self) private var modello
    @State private var svuota = false
    @State private var messaggio: String?

    var body: some View {
        let v = modello.eliminati[proprietaID] ?? [], illeggibili = modello.eliminatiIlleggibili.contains(proprietaID)
        if !modello.soloLettura(proprietaID), !v.isEmpty || illeggibili || messaggio != nil {
            Section {
                DisclosureGroup("Eliminati (\(v.count))") {
                    ForEach(v) { e in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(e.nome)
                                Text(e.quando.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            // Prima i testi in corso: il recupero salva il rilievo.
                            Button("Recupera") { if modello.salvaBozze(proprietaID) { messaggio = modello.recupera(e, di: proprietaID) } }.accessibilityLabel("Recupera \(e.nome)")
                        }
                    }
                    if illeggibili { Label("Alcuni elementi eliminati in passato non si leggono più: il loro file è stato messo da parte.", systemImage: "exclamationmark.triangle").font(.footnote) }
                    if !v.isEmpty || illeggibili { Button("Svuota gli eliminati", systemImage: "trash", role: .destructive) { svuota = true } }
                }.buttonStyle(.borderless).accessibilityIdentifier("eliminati")
                if let messaggio { Text(messaggio).font(.footnote).accessibilityIdentifier("eliminati-messaggio") }
            }
            .confirmationDialog("Svuotare gli eliminati?", isPresented: $svuota, titleVisibility: .visible) {
                Button("Svuota", role: .destructive) { messaggio = modello.svuotaEliminati(proprietaID) }
                Button("Annulla", role: .cancel) {}
            } message: { Text("Non si potranno più recuperare da qui.") }
        }
    }
}
