import PiantaCore
import SwiftUI
import UniformTypeIdentifiers

/// Copia completa di una proprietà e ritorno da una copia (R52).
struct CopiaView: View {
    @Environment(ModelloApp.self) private var modello
    @State private var lavoro: String?
    @State private var importazione: Task<Void, Never>?
    @State private var lettura: NSFileCoordinator?
    @State private var bozza: Proprieta?
    @State private var pronta: URL?
    @State private var salva = false
    @State private var scegli = false
    @State private var esito: String?

    var body: some View {
        List {
            Section {
                ForEach(modello.proprieta) { p in
                    Button("Salva una copia di \(p.nome)", systemImage: "externaldrive.badge.plus") { if conBozza(p).isEmpty { prepara(p) } else { bozza = p } }
                }
                if !modello.illeggibili.isEmpty {
                    Label("Rilievi illeggibili: \(modello.illeggibili.count). Non entrano in queste copie: non eliminare l'app.", systemImage: "exclamationmark.triangle")
                }
                if modello.proprieta.isEmpty && modello.illeggibili.isEmpty { Text("Non c'è ancora nessuna proprietà.").foregroundStyle(.secondary) }
            } header: { Text("Salva") } footer: {
                Text("Una cartella con tutto: stanze, versioni, note vocali, Wi-Fi, impianti e posizione della casa. Scegli tu dove metterla. È una copia privata: per mostrare la pianta ad altri usa Condividi.")
            }
            Section {
                Button("Importa una copia", systemImage: "square.and.arrow.down") { scegli = true }
            } header: { Text("Importa") } footer: {
                Text("Scegli la cartella della copia. Una proprietà che è già nell'app non viene toccata.")
            }
        }
        .disabled(lavoro != nil)
        
        .overlay {
            if let l = lavoro {
                VStack(spacing: 16) {
                    ProgressView(l).multilineTextAlignment(.center)
                    if importazione != nil { Button("Annulla") { importazione?.cancel(); lettura?.cancel() }.buttonStyle(.bordered) }
                }.padding(24).background(.regularMaterial, in: .rect(cornerRadius: 16)).padding()
            }
        }
        .confirmationDialog("Area esterna non salvata", isPresented: Binding { bozza != nil } set: { if !$0 { bozza = nil } }, titleVisibility: .visible, presenting: bozza) { p in
            Button("Copia lo stesso") { prepara(p) }
        } message: { p in Text("C'è un'area all'aperto non finita su \(conBozza(p).joined(separator: ", ")). Non entra nella copia: se ti serve, prima salvala.") }
        .interactiveDismissDisabled(lavoro != nil)
        .navigationBarBackButtonHidden(lavoro != nil)
        .navigationTitle("Copia dei dati").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $salva, onDismiss: pulisci) {
            if let u = pronta { SalvaCartella(cartella: u) { fatto in salva = false; if fatto { esito = "Copia salvata." } }.ignoresSafeArea() }
        }
        .fileImporter(isPresented: $scegli, allowedContentTypes: [.folder]) { r in
            switch r {
            case .success(let u): importa(u)
            case .failure(let e): esito = e.localizedDescription
            }
        }
        .alert("Copia dei dati", isPresented: Binding { esito != nil } set: { if !$0 { esito = nil } }) { Button("OK") {} } message: { Text(esito ?? "") }
    }

    private func conBozza(_ p: Proprieta) -> [String] { p.edifici.flatMap(\.piani).filter { RipresaEsterna.haBozza($0.id) }.map(\.nome) }

    private func prepara(_ p: Proprieta) {
        guard modello.salvaBozze(p.id) else { return }
        lavoro = "Preparo la copia…"
        let a = modello.archivio, id = p.id
        Task {
            let r = await Task.detached { Result { try a.creaCopia(id, in: ModelloApp.copiaInUscita) } }.value
            lavoro = nil
            switch r {
            case .success(let u): pronta = u; salva = true
            case .failure(let e): esito = "Copia non riuscita: \(e.localizedDescription)"
            }
        }
    }

    private func pulisci() { pronta = nil; try? FileManager.default.removeItem(at: ModelloApp.copiaInUscita) }

    private func importa(_ u: URL) {
        lavoro = "Importo la copia…\nSe è in iCloud prima va scaricata: può servire qualche minuto."
        let a = modello.archivio
        // `cancel()` si può chiamare da un altro filo: è fatto per questo.
        nonisolated(unsafe) let c = NSFileCoordinator()
        lettura = c
        importazione = Task {
            let lavoroVero = Task.detached { () -> [String] in
                let permesso = u.startAccessingSecurityScopedResource(); defer { if permesso { u.stopAccessingSecurityScopedResource() } }
                var righe: [String] = [], errore: NSError?
                c.coordinate(readingItemAt: u, error: &errore) { v in righe = a.importa(da: v).map(Self.riga) }
                if Task.isCancelled && !righe.contains(where: { $0.contains(" importata.") }) { return ["Importazione annullata. Non ho cambiato niente."] }
                if let errore { righe.append(errore.localizedDescription) }
                return righe
            }
            let righe = await withTaskCancellationHandler { await lavoroVero.value } onCancel: { lavoroVero.cancel() }
            modello.ricarica(); lavoro = nil; importazione = nil; lettura = nil; esito = righe.joined(separator: "\n\n")
        }
    }

    private nonisolated static func riga(_ r: Result<Importazione, any Error>) -> String {
        switch r {
        case .failure(let e): return e.localizedDescription
        case .success(let i):
            var t = "\(i.proprieta.nome) importata. Stanze: \(i.proprieta.stanze.count). Ultima modifica: \(i.proprieta.modificata.formatted(date: .abbreviated, time: .shortened))."
            t += i.verificata ? " Tutti i file sono uguali alla copia." : " La copia non ha l'indice: non posso controllare che ci sia tutto. Conserva l'originale."
            if i.audioMancanti > 0 { t += " Note vocali senza audio: \(i.audioMancanti)." }
            if i.piuVecchie > 0 { t += " Copie più vecchie non importate: \(i.piuVecchie)." }
            return t
        }
    }
}

/// Chiede dove mettere una cartella. La copia, così un annullamento non lascia niente a metà.
private struct SalvaCartella: UIViewControllerRepresentable {
    let cartella: URL
    let fine: (Bool) -> Void
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let v = UIDocumentPickerViewController(forExporting: [cartella], asCopy: true); v.delegate = context.coordinator; return v
    }
    func updateUIViewController(_ v: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Delegato { Delegato(fine) }
    final class Delegato: NSObject, UIDocumentPickerDelegate {
        let fine: (Bool) -> Void
        init(_ f: @escaping (Bool) -> Void) { fine = f }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { fine(!urls.isEmpty) }
        func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { fine(false) }
    }
}
