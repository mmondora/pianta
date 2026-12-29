import SwiftUI

enum Impostazioni {
    static let mappeApple = "mappeApple", paesaggio = "paesaggio", mobili = "mobili", strumenti = "strumenti"
    static let spiegaPaesaggio = "Il telefono scarica una volta sola le altitudini e le immagini da satellite di una zona larga circa 80 km, da Amazon (Terrain Tiles) e da EOX (Sentinel-2). Quei servizi vedono la zona, non la casa. Il paesaggio si calcola e resta sul telefono."
}

struct ImpostazioniView: View {
    @AppStorage(Impostazioni.mappeApple) private var mappeApple = false
    @AppStorage(Impostazioni.paesaggio) private var paesaggio = false
    @Environment(\.dismiss) private var chiudi
    @Environment(ModelloApp.self) private var modello
    @State private var scegli = false
    @State private var arrivo: Arrivo?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Mappe di Apple", isOn: $mappeApple)
                } header: { Text("Privacy") } footer: {
                    Text("Accese: per disegnare la mappa il telefono chiede ad Apple la zona intorno alla casa, quindi Apple sa quale zona stai guardando. Servono per collocare la casa e per vederla in 3D sul terreno. Pianta non invia ad Apple la pianta, i confini o le note.\n\nSpente: Pianta non apre mappe di Apple. Vedi comunque casa e bandierine su uno schema orientato a nord.\n\nIn entrambi i casi le coordinate non entrano nelle copie condivise.")
                }
                Section { Toggle("Paesaggio nella vista 3D", isOn: $paesaggio) } footer: { Text(Impostazioni.spiegaPaesaggio) }
                Section {
                    Button { scegli = true } label: { Label("Apri un progetto ricevuto", systemImage: "tray.and.arrow.down") }
                } footer: { Text("Un file .pianta mandato da un'altra app Pianta. Prima di cambiare qualcosa ti mostra che cosa contiene.") }
                Section { NavigationLink { CopiaView() } label: { Label("Copia dei dati", systemImage: "externaldrive") } } footer: {
                    Text("Salva tutto fuori dall'app, o riporta qui una copia. Eliminando l'app si eliminano anche i rilievi.")
                }
            }
            .navigationTitle("Impostazioni").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } } }
            .fileImporter(isPresented: $scegli, allowedContentTypes: [.progettoPianta]) { r in Task { switch r { case .success(let u): arrivo = await modello.leggiProgetto(u); case .failure(let e): arrivo = Arrivo(errore: e.localizedDescription) } } }
            .sheet(item: $arrivo) { RiceviProgettoView(arrivo: $0) }
        }
    }
}
