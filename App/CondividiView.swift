import PiantaCore
import SwiftUI

/// Tutti i file partono dalla copia condivisibile: note private e audio non vengono mai scritti.
struct CondividiView: View {
    let proprieta: Proprieta
    let piano: Piano?
    @Environment(ModelloApp.self) private var modello
    @State private var html: URL?
    @State private var pdf: URL?
    @State private var dxf: [ModelloApp.FileDXF] = []
    @State private var daAllineare = false
    @State private var modelli: [UUID: URL] = [:]
    @State private var errori: [String] = []
    @State private var pronto = false
    @State private var manda = false
    /// Non si ricorda: la posizione si autorizza ogni volta.
    @State private var conPosizione = false
    @State private var mappa: (kml: URL, kmz: URL, geoJSON: URL)?
    @AppStorage("condividi-nord") private var conNord = true
    private var nord: Orientamento? { piano.flatMap { proprieta.orientamento(di: $0.id) } }
    private var haNord: Bool { proprieta.edifici.flatMap(\.piani).contains { proprieta.orientamento(di: $0.id) != nil } }

    var body: some View {
        List {
            if proprieta.dimostrativa { Label("Dati dimostrativi, non misurati", systemImage: "testtube.2") }
            if haNord {
                Section { Toggle("Nord in alto anche nei file", isOn: $conNord).disabled(!pronto).accessibilityIdentifier("condividi-nord") } footer: {
                    Text(conNord ? "Nei file entra solo com'è girata la casa\(nord.map { " (\($0.descrizione))" } ?? ""), non dove si trova. Nel DXF c'è una freccia." : "Nei file non c'è alcuna indicazione del nord, a meno che tu scelga di includere la posizione.")
                }
            }
            Section {
                if modello.soloLettura(proprieta.id) { Label("Questo progetto l'hai ricevuto: può mandarlo solo chi ne è autore.", systemImage: "eye").foregroundStyle(.secondary) }
                else {
                    Button { manda = true } label: { Label { VStack(alignment: .leading) { Text("Progetto per un'altra app Pianta"); Text("Con la versione, da guardare o da continuare").font(.footnote).foregroundStyle(.secondary) } } icon: { Image(systemName: "shippingbox") } }
                        .accessibilityIdentifier("condividi-progetto").sheet(isPresented: $manda) { InviaProgettoView(proprieta: proprieta) }
                }
            }
            Section {
                file("Copia per il browser", "HTML da vedere e modificare", html)
            } footer: {
                Text("Contiene la geometria e le note che hai autorizzato (\(proprieta.note.filter(\.condivisibile).count) su \(proprieta.note.count)). Audio, altre note, dati del Wi-Fi, impianti e coordinate GPS non sono nel file.")
            }
            if let piano, !piano.stanze.isEmpty {
                Section {
                    file("PDF", "Pianta in scala, misure e note autorizzate", pdf)
                } header: { Text(piano.nome) }
            }
            if !dxf.isEmpty {
                Section { ForEach(dxf) { file("DXF · \($0.nome)", $0.dettaglio, $0.url) } } header: { Text("Per programmi CAD") } footer: { Text(notaDXF) }
            }
            if let piano, !piano.stanze.isEmpty {
                Section {
                    ForEach(piano.stanze.filter { !$0.allAperto }) { s in
                        if let u = modelli[s.id] { file("USDZ · \(s.nome)", s.divisaDa == nil ? "Modello 3D della stanza" : "Scansione intera, com'era prima di dividere o ritagliare la stanza", u) }
                        else if pronto, let d = s.divisaDa, d != s.id { Text("\(s.nome): compresa nella scansione \(piano.stanze.first { $0.id == d }.map { "di \($0.nome)" } ?? "intera")").foregroundStyle(.secondary) }
                        else if pronto { Text("\(s.nome): scansione originale non disponibile").foregroundStyle(.secondary) }
                    }
                } header: { Text("Modelli 3D") } footer: { Text("Vengono dalla scansione originale: non contengono le misure a mano né le modifiche dello Studio.") }
            }
            if let g = proprieta.georeferenza {
                Section {
                    Toggle("Prepara i file con la posizione", isOn: $conPosizione).accessibilityIdentifier("condividi-posizione")
                    if let mappa {
                        file("KML", "Per Google Earth e altre mappe", mappa.kml)
                        file("KMZ", "Lo stesso KML in un archivio", mappa.kmz)
                        file("GeoJSON", "Per programmi GIS", mappa.geoJSON)
                    }
                } header: { Text("Sulla mappa") } footer: {
                    Text("Questi tre file dicono dove si trova la casa: coordinate, contorno e nome delle stanze, bandierine" + (proprieta.confini == nil ? "" : ", angoli e area di proprietà e giardino") + ". Dalli solo a chi può saperlo. Orientamento ± \(Int((g.erroreAngolo * 180 / .pi).rounded(.up)))°." + (Cartografia.escluse(proprieta).isEmpty ? "" : " Restano fuori: " + Cartografia.escluse(proprieta).joined(separator: ", ") + ".") + " Non è un rilievo catastale.")
                }
            }
            if !pronto { ProgressView("Preparo i file…") }
            ForEach(errori, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
        }
        .task { await prepara() }
        .onDisappear { ModelloApp.togliFileMappa() }
        .onChange(of: conPosizione) {
            guard conPosizione else {
                // Spegnere significa toglierli davvero.
                mappa = nil; ModelloApp.togliFileMappa(); return
            }
            do { mappa = try modello.esportaMappa(proprieta.id) } catch { errori.append("File per la mappa non creati: \(error.localizedDescription)"); conPosizione = false }
        }
        // Il file va rifatto: togliere il nord significa non scriverlo.
        .onChange(of: conNord) { pronto = false; errori = []; html = nil; pdf = nil; dxf = []; Task { await prepara() } }
    }

    private var notaDXF: String {
        var n = ["In millimetri."]
        if dxf.count > 1 { n.append("Nel rilievo intero ogni piano è alla sua quota e ha i suoi livelli: nel CAD si accendono uno alla volta.") }
        if daAllineare, dxf.count > 1 { n.append("Lì i piani sono già allineati, nel rilievo non ancora: usa Allinea piani per salvarli così.") }
        n.append(dxf.contains { $0.id == TettoInCasa.id.uuidString } ? "Il tetto viene dai muri inclinati dell'ultimo piano; la sporgenza è indicativa." : "Il tetto non c'è: serve un ultimo piano con i muri inclinati misurati.")
        let k = proprieta.stanze.filter { !$0.posata }.map(\.nome)
        if !k.isEmpty { n.append("Posizione da confermare: \(k.joined(separator: ", ")).") }
        return n.joined(separator: " ")
    }

    @ViewBuilder private func file(_ nome: String, _ dettaglio: String, _ u: URL?) -> some View {
        if let u {
            ShareLink(item: u) {
                Label { VStack(alignment: .leading) { Text(nome); Text(dettaglio).font(.footnote).foregroundStyle(.secondary) } } icon: { Image(systemName: "square.and.arrow.up") }
            }
        }
    }

    private func prepara() async {
        guard !pronto else { return }
        func prova(_ nome: String, _ f: () throws -> URL) -> URL? {
            do { return try f() } catch { errori.append("\(nome) non creato: \(error.localizedDescription)"); return nil }
        }
        html = prova("HTML") { try modello.esporta(proprieta.id, nord: conNord) }
        do { (dxf, daAllineare) = try await modello.esportaDXF(proprieta.id, nord: conNord) } catch { errori.append("DXF non creato: \(error.localizedDescription)") }
        if let piano, !piano.stanze.isEmpty {
            pdf = prova("PDF") { try modello.esportaPDF(proprieta.id, piano: piano.id, nord: conNord) }
            // L'USDZ non dipende dal nord: si prepara una volta sola.
            for s in piano.stanze where modelli[s.id] == nil {
                // L'USDZ nasce dalla scansione: di una stanza divisa c'è solo quello intero.
                let origine = modello.archivio.allegati(proprieta.id).appending(path: "\(s.id).roomplan.json")
                guard FileManager.default.fileExists(atPath: origine.path) else { continue }
                do { modelli[s.id] = try await esportaUSDZ(origine, nome: ModelloApp.nomeFile([proprieta.nome, s.nome])) }
                catch { errori.append("USDZ di \(s.nome) non creato: \(error.localizedDescription)") }
            }
        }
        pronto = true
    }
}
