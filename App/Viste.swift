import PiantaCore
import RoomPlan
import SwiftUI
import UniformTypeIdentifiers

func metriQuadri(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) + " m²" }

/// Chiede il nuovo nome di una proprietà, dall'elenco e dalla sua pagina.
private struct Rinomina: ViewModifier {
    @Binding var chi: Proprieta?
    @Environment(ModelloApp.self) private var modello
    @State private var nome = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: chi?.id) { nome = chi?.nome ?? "" }
            .alert("Rinomina proprietà", isPresented: Binding { chi != nil } set: { if !$0 { chi = nil } }, presenting: chi) { p in
                TextField(p.nome, text: $nome).accessibilityIdentifier("nome-proprieta")
                Button("Salva") {
                    // Si riparte dall'ultima versione salvata; senza un nome nuovo non si salva niente.
                    if var ora = modello.trova(p.id), ora.rinomina(nome) { modello.modifica(p.id) { $0.rinomina(nome) } }
                }
                Button("Annulla", role: .cancel) {}
            } message: { _ in Text("Cambia solo il nome: rilievo, note e versioni restano gli stessi.") }
    }
}

struct ElencoView: View {
    @Environment(ModelloApp.self) private var modello
    @State private var nuova = false
    @State private var impostazioni = false
    @State private var scegli = false
    @State private var nome = ""
    @State private var daRinominare: Proprieta?

    var body: some View {
        @Bindable var modello = modello
        NavigationStack {
            List {
                ForEach(modello.proprieta) { p in
                    NavigationLink(value: p.id) {
                        VStack(alignment: .leading) {
                            Text(p.nome).font(.headline)
                            Text(modello.stati[p.id].flatMap { s in s.autore ? nil : s.attuale.map { "Ricevuto, versione \($0.numero)" } } ?? (p.dimostrativa ? "Dati dimostrativi" : "Stanze: \(p.stanze.count)")).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions { if !modello.soloLettura(p.id) { Button("Rinomina", systemImage: "pencil") { daRinominare = p }.tint(.blue) } }
                    .contextMenu { if !modello.soloLettura(p.id) { Button("Rinomina", systemImage: "pencil") { daRinominare = p } } }
                }
                if !modello.illeggibili.isEmpty {
                    Label("Rilievi illeggibili: \(modello.illeggibili.count). I file sono stati conservati.", systemImage: "exclamationmark.triangle")
                }
            }
            .overlay {
                if modello.proprieta.isEmpty && modello.illeggibili.isEmpty {
                    ContentUnavailableView {
                        Label("Nessuna proprietà", systemImage: "house")
                    } description: { Text("Crea una proprietà e acquisisci la prima stanza.") } actions: {
                        Button("Nuova proprietà") { nuova = true }.buttonStyle(.borderedProminent)
                        Button("Apri un progetto ricevuto") { scegli = true }
                        Button("Apri dati dimostrativi") { modello.salva(Dimostrativa.dueStanze()) }
                    }
                }
            }
            .navigationTitle("Pianta")
            .safeAreaInset(edge: .bottom) { Text(ModelloApp.versione).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 8).accessibilityIdentifier("versione") }
            .navigationDestination(for: UUID.self) { ProprietaView(id: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Impostazioni", systemImage: "gearshape") { impostazioni = true } }
                ToolbarItem(placement: .primaryAction) { Button("Nuova proprietà", systemImage: "plus") { nuova = true } }
            }
            .sheet(isPresented: $impostazioni) { ImpostazioniView().presentationDetents([.medium, .large]) }
            .fileImporter(isPresented: $scegli, allowedContentTypes: [.progettoPianta]) { r in Task { switch r { case .success(let u): modello.arrivato = await modello.leggiProgetto(u); case .failure(let e): modello.errore = e.localizedDescription } } }
            .sheet(item: $modello.arrivato, onDismiss: modello.chiudiArrivo) { RiceviProgettoView(arrivo: $0) }
            .modifier(Rinomina(chi: $daRinominare))
            .alert("Nuova proprietà", isPresented: $nuova) {
                TextField("Nome, per esempio Casa al mare", text: $nome)
                Button("Crea") { let n = nome.trimmingCharacters(in: .whitespaces); if !n.isEmpty { modello.crea(nome: n) }; nome = "" }
                Button("Annulla", role: .cancel) { nome = "" }
            }
        }
        .alert("Attenzione", isPresented: Binding { modello.errore != nil } set: { if !$0 { modello.errore = nil } }) {
            Button("OK") {}
        } message: { Text(modello.errore ?? "") }
    }
}

struct ProprietaView: View {
    let id: UUID
    @Environment(ModelloApp.self) private var modello
    @State private var acquisizione: Acquisizione?
    @State private var importa = false
    @State private var condividi = false
    @State private var misure = false
    @State private var allinea = false
    @State private var wifi = false
    @State private var segnaImpianti = false
    @State private var mappa = false
    @State private var vista3D = false
    @State private var allineaPiani = false
    @State private var archivio = false
    @State private var scale = false
    @State private var nomi = false
    @State private var muri = false
    @State private var infissi = false
    @State private var nord = false
    @State private var dividi = false
    @State private var manca = false
    @State private var daEliminare: Stanza?
    @State private var pianoDaEliminare: Piano?
    @State private var esterno: RipresaEsterna?
    @State private var modificaPiano: ModificaPiano?
    @State private var daRinominare: Proprieta?
    @State private var inConflitto: Proprieta?
    @State private var pianoID: UUID?
    /// Si ricava dai muri a ogni salvataggio, fuori dallo schermo (R35, R47).
    @State private var tetto: TettoInCasa?
    @Environment(\.scenePhase) private var scena
    @AppStorage(Impostazioni.mobili) private var mobili = true
    /// Nel simulatore la ripresa è finta e si prova sui dati dimostrativi.
    #if targetEnvironment(simulator)
    static let simulatore = true
    #else
    static let simulatore = false
    #endif

    var body: some View {
        if let p = modello.trova(id) { conAvviso(contenuto(p)).task(id: ChiaveTetto(p)) { let t = await Task.detached { p.tettoInCasa }.value; if !Task.isCancelled { tetto = t; if t == nil, pianoID == TettoInCasa.id { pianoID = nil } } } } else { ContentUnavailableView("Proprietà non trovata", systemImage: "house") }
    }

    /// Separata dalla pagina, che altrimenti è troppo lunga da compilare.
    private func conAvviso(_ v: some View) -> some View {
        v.alert(daEliminare.map { "Eliminare \($0.nome)?" } ?? "", isPresented: Binding { daEliminare != nil } set: { if !$0 { daEliminare = nil } }, presenting: daEliminare) { s in
            Button("Elimina", role: .destructive) { _ = modello.elimina(s.id, di: id) }
            Button("Annulla", role: .cancel) {}
        } message: { _ in Text(ModelloApp.avvisoElimina) }
        .alert(pianoDaEliminare.map { "Eliminare \($0.nome)?" } ?? "", isPresented: Binding { pianoDaEliminare != nil } set: { if !$0 { pianoDaEliminare = nil } }, presenting: pianoDaEliminare) { f in
            Button("Elimina", role: .destructive) { if let e = modello.eliminaPiano(f.id, di: id) { modello.errore = e } else { pianoID = nil } }
            Button("Annulla", role: .cancel) {}
        } message: { f in Text((f.stanze.isEmpty ? (modello.trova(id)?.segnato(su: f.id) == true ? "Il piano non ha stanze, ma spariscono misure Wi-Fi, access point, impianti e scale segnati qui." : "Il piano è vuoto.") : f.stanze.count == 1 ? "Sparisce la sua stanza, con misure Wi-Fi, impianti e scale segnati qui." : "Spariscono le sue \(f.stanze.count) stanze, con misure Wi-Fi, impianti e scale segnati qui.") + " Le note restano. Per tornare indietro apri Note, impianti e versioni, tocca una versione precedente e scegli di riportare solo questo piano, poi recupera il resto da Eliminati.") }
    }
    private static func riquadro(_ nome: String, _ icona: String) -> some View {
        HStack(spacing: 10) { Image(systemName: icona).font(.title3).foregroundStyle(.tint).frame(width: 28); Text(nome).font(.subheadline.weight(.medium)).foregroundStyle(Color.primary).multilineTextAlignment(.leading); Spacer(minLength: 0) }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 60).background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18)).contentShape(.rect(cornerRadius: 18))
    }
    /// La pagina resta corta (R33): una funzione nuova entra in uno di questi gruppi, non nella pagina.
    @ViewBuilder private func gruppi(_ p: Proprieta, _ piano: Piano, _ piani: [Piano]) -> some View {
        let ferma = modello.soloLettura(p.id), riprende = !ferma && (!p.dimostrativa || Self.simulatore)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
            if !ferma, !piano.stanze.isEmpty { Menu { correggi(p, piano, piani) } label: { Self.riquadro("Correggi la pianta", "pencil.and.ruler") }.accessibilityIdentifier("gruppo-correggi") }
            if !ferma, riprende || !piano.stanze.isEmpty { Menu { aggiungi(piano, riprende) } label: { Self.riquadro("Aggiungi al rilievo", "plus.viewfinder") }.accessibilityIdentifier("gruppo-aggiungi") }
            Menu {
                if p.edifici.flatMap(\.piani).contains(where: { !$0.interne.isEmpty }) { Button("Vista 3D", systemImage: "house.and.flag") { vista3D = true } }
                if !ferma, p.edifici.contains(where: { $0.piani.count { !$0.interne.isEmpty } > 1 }) { Button("Allinea piani", systemImage: "square.stack.3d.up") { if modello.salvaBozze(id) { allineaPiani = true } } }
                Button("Mappa", systemImage: "map") { mappa = true }
                if p.stanze.contains(where: { $0.oggetti.contains { $0.categoria != "scala" } }) { Toggle("Mobili sulla pianta", systemImage: "sofa", isOn: $mobili) }
            } label: { Self.riquadro("Casa intera", "house") }.accessibilityIdentifier("gruppo-casa")
            Button { archivio = true } label: { Self.riquadro("Note, impianti e versioni", "tray.full") }.accessibilityIdentifier("gruppo-archivio")
        }
        // Nell'ordine in cui sono scritti, anche se si aprono verso l'alto.
        .menuOrder(.fixed).buttonStyle(.borderless)
        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }
    @ViewBuilder private func correggi(_ p: Proprieta, _ piano: Piano, _ piani: [Piano]) -> some View {
        let daDividere = DividiView.daDividere(piano)
        if piano.stanze.count > 1 || piani.contains(where: { $0.id != piano.id && !$0.stanze.isEmpty }) { Button("Allinea stanze", systemImage: "square.on.square.squareshape.controlhandles") { if modello.salvaBozze(id) { allinea = true } } }
        Button { if modello.salvaBozze(id) { dividi = true } } label: {
            Text("Dividi una stanza"); if !daDividere.isEmpty { Text(daDividere.map { $0.stanza.nome + ": " + DividiView.riassunto($0) }.joined(separator: "; ")) }; Image(systemName: "square.split.2x1")
        }
        Button("Nomi delle stanze", systemImage: "character.cursor.ibeam") { if modello.salvaBozze(id) { nomi = true } }
        Button("Misure con il metro", systemImage: "ruler") { if modello.salvaBozze(id) { misure = true } }
        Button("Muri perimetrali e portanti", systemImage: "square.dashed.inset.filled") { if modello.salvaBozze(id) { muri = true } }
        if !piano.vani.isEmpty { Button("Porte e finestre", systemImage: "window.casement") { if modello.salvaBozze(id) { infissi = true } } }
        Button(titoloNord(p.nord(su: piano.id)), systemImage: "location.north.line") { if modello.salvaBozze(id) { nord = true } }
    }
    @ViewBuilder private func aggiungi(_ piano: Piano, _ riprende: Bool) -> some View {
        if riprende { Button("Terrazzo o veranda aperta", systemImage: "sun.max") { if modello.salvaBozze(id) { esterno = RipresaEsterna(modello: modello, proprietaID: id, pianoID: piano.id) } } }
        if !piano.stanze.isEmpty {
            if riprende { Button("Scale", systemImage: "stairs") { if modello.salvaBozze(id) { scale = true } } }
            Button("Prese, luci e riscaldamento", systemImage: "poweroutlet.type.l") { if modello.salvaBozze(id) { segnaImpianti = true } }
            Button("Misura il Wi-Fi", systemImage: "wifi") { if modello.salvaBozze(id) { wifi = true } }
        }
        if riprende { Button("Bandierine GPS", systemImage: "flag") { if modello.salvaBozze(id) { esterno = RipresaEsterna(modello: modello, proprietaID: id, pianoID: piano.id, scopo: .bandierine) } } }
    }
    private func rigaStanza(_ s: Stanza) -> some View {
        LabeledContent(s.nome, value: Geometria.areaPavimento(s).map(metriQuadri) ?? "area non rilevata")
            .swipeActions(allowsFullSwipe: false) { if !modello.soloLettura(id) { Button("Elimina", systemImage: "trash", role: .destructive) { if modello.salvaBozze(id) { daEliminare = s } }.tint(.red) } }
    }
    private func rigaManca(_ n: Int) -> some View {
        Button { if modello.salvaBozze(id) { manca = true } } label: {
            Label { VStack(alignment: .leading) { Text("Cosa manca"); Text(n == 0 ? "Non risulta mancare nulla" : n == 1 ? "1 cosa da controllare" : "\(n) cose da controllare").font(.footnote).foregroundStyle(.secondary) } } icon: { Image(systemName: "checklist") }
        }.accessibilityIdentifier("manca")
    }
    private func titoloNord(_ n: Nord?) -> String {
        guard let n else { return "Metti il nord in alto" }
        return n.suo ? "Nord in alto" + (n.errore.map { ", ± \(Int($0.rounded(.up)))°" } ?? "") : "Nord in alto, preso da un altro piano"
    }

    @ViewBuilder private func contenuto(_ p: Proprieta) -> some View {
        // Dall'alto verso il basso, come in una casa.
        let piani = p.edifici.flatMap { $0.piani.sorted { $0.indice > $1.indice } }
        // Sul tetto non c'è un piano da correggere o da riprendere: si guarda.
        let inAlto = pianoID == TettoInCasa.id ? tetto : nil
        let piano = inAlto != nil ? nil : piani.first { $0.id == pianoID } ?? p.edifici.first?.piani.first
        let mancanze = piano.map { p.mancanze(su: $0.id) } ?? []
        List {
            if p.dimostrativa { Label("Dati dimostrativi, non misurati", systemImage: "testtube.2") }
            if let s = modello.stati[id], !s.autore { ProgettoRicevuto(proprieta: p, stato: s) }
            Section {
                if piani.count > 1 || tetto != nil {
                    Picker("Piano", selection: Binding { inAlto == nil ? piano?.id : TettoInCasa.id } set: { pianoID = $0 }) { if tetto != nil { Text(TettoInCasa.nome).tag(Optional(TettoInCasa.id)) }; ForEach(piani) { Text($0.nome).tag(Optional($0.id)) } }
                }
                if let piano, !piano.stanze.isEmpty {
                    PiantaCanvas(piano: piano, impianti: impianti(p, piano), mobili: mobili, scale: p.segniScale(su: piano.id), nomi: true, nord: p.nord(su: piano.id)?.gradi).frame(height: 220).accessibilityLabel("Pianta di \(piano.nome)" + (p.nord(su: piano.id) == nil ? "" : ", nord in alto"))
                    if !modello.soloLettura(id) { rigaManca(mancanze.count) }
                }
            }
            if let inAlto { TettoView(proprietaID: id, strati: p.tetto, tetto: inAlto, sotto: piani.first { $0.id == inAlto.copre }, nord: p.nord(su: inAlto.copre)?.gradi) { vista3D = true } }
            if let piano {
                Section { gruppi(p, piano, piani) }
                if !piano.stanze.isEmpty { Section("Stanze") { ForEach(piano.stanze) { rigaStanza($0) } } }
            }
        }
        .listSectionSpacing(.compact).contentMargins(.top, 8, for: .scrollContent)
        .navigationTitle(p.nome).navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $archivio) { if let piano { ArchivioView(proprietaID: id, piano: piano) { pianoID = $0 } } }
        .toolbar {
            Button("Condividi", systemImage: "square.and.arrow.up") {
                // Si condivide ciò che si vede.
                if modello.salvaBozze(id) { condividi = true }
            }
            if !modello.soloLettura(id) { Menu("Altro", systemImage: "ellipsis") {
                Button("Rinomina proprietà", systemImage: "house") { if modello.salvaBozze(id) { daRinominare = modello.trova(id) } }
                if let piano {
                    Button("Rinomina \(piano.nome)", systemImage: "pencil") { modificaPiano = ModificaPiano(piano: piano, nuovo: false) }
                    Button("Aggiungi un piano", systemImage: "square.3.layers.3d") { modificaPiano = ModificaPiano(piano: piano, nuovo: true) }
                }
                Button("Importa", systemImage: "square.and.arrow.down") { importa = true }
                if let piano, piani.count > 1 { Button("Elimina \(piano.nome)", systemImage: "trash", role: .destructive) { if modello.salvaBozze(id) { pianoDaEliminare = piano } } }
            } }
        }
        .safeAreaInset(edge: .bottom) {
            if let piano, !modello.soloLettura(id), !p.dimostrativa || Self.simulatore {
                Button {
                    if RoomCaptureSession.isSupported || Self.simulatore { acquisizione = Acquisizione(modello: modello, proprietaID: id, pianoID: piano.id) }
                    else { modello.errore = "Questo dispositivo non ha il LiDAR necessario." }
                } label: { Label("Acquisisci stanze", systemImage: "viewfinder").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).controlSize(.extraLarge).padding()
            }
        }
        .onDisappear { modello.salvaBozze(id) }
        .onChange(of: scena) { if scena != .active { modello.salvaBozze(id) } }
        .fullScreenCover(item: $acquisizione) { AcquisizioneView(acquisizione: $0) }
        .sheet(isPresented: $condividi) { CondividiView(proprieta: p, piano: piano).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $misure) { if let piano { MisureView(proprietaID: id, piano: piano) } }
        .fullScreenCover(isPresented: $segnaImpianti) { if let piano { SegnaImpiantiView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(isPresented: $wifi) { if let piano { WifiView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(item: $esterno) { EsternoView(ripresa: $0) }
        .fullScreenCover(isPresented: $vista3D) { VistaCasaView(proprietaID: id) }
        .fullScreenCover(isPresented: $allineaPiani) { AllineaPianiView(proprietaID: id) }
        .fullScreenCover(isPresented: $mappa) { MappaView(proprietaID: id, piano: piano) }
        .sheet(isPresented: $nomi) { if let piano { NomiView(proprietaID: id, piano: piano) } }
        .fullScreenCover(isPresented: $muri) { if let piano { MuriView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(isPresented: $infissi) { if let piano { InfissiView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(isPresented: $dividi) { if let piano { DividiView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(isPresented: $manca) { if let piano { MancanzeView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(isPresented: $nord) { if let piano { NordView(proprietaID: id, pianoID: piano.id) } }
        .fullScreenCover(isPresented: $scale) { if let piano { ScaleView(proprietaID: id, pianoID: piano.id) } }
        .modifier(Rinomina(chi: $daRinominare))
        .sheet(item: $modificaPiano) { m in PianoView(proprietaID: id, modifica: m) { pianoID = $0 } }
        .fullScreenCover(isPresented: $allinea) { if let piano { AllineaView(proprietaID: id, piano: piano, altri: piani.filter { $0.id != piano.id && !$0.stanze.isEmpty }.sorted { abs($0.indice - piano.indice) < abs($1.indice - piano.indice) }) } }
        .fileImporter(isPresented: $importa, allowedContentTypes: [.html, .json]) { r in
            do {
                let e = try modello.leggi(r.get())
                if modello.salvaBozze(id), let p = modello.trova(id) { unisci(e, in: p) }
            } catch { modello.errore = error.localizedDescription }
        }
        .alert("Il rilievo è cambiato dopo l'esportazione", isPresented: Binding { inConflitto != nil } set: { if !$0 { inConflitto = nil } }, presenting: inConflitto) { e in
            Button("Usa la copia importata", role: .destructive) { unisci(e, in: p, forza: true) }
            Button("Tieni quella del telefono", role: .cancel) {}
        } message: { _ in Text("Nomi, misure e testi presenti nella copia sostituiranno quelli del telefono. Stanze e note aggiunte dopo restano. Potrai tornare indietro da Note, impianti e versioni.") }
    }

    private func impianti(_ p: Proprieta, _ f: Piano) -> [Impianto] { (p.impianti ?? []).filter { $0.pianoID == f.id } }

    private func unisci(_ e: Proprieta, in p: Proprieta, forza: Bool = false) {
        do { modello.salva(try Scambio.unisci(e, in: p, forza: forza)) }
        catch ErrorePianta.conflitto { inConflitto = e }
        catch { modello.errore = error.localizedDescription }
    }
}

/// Le falde prendono il nome dal nord, che si salva senza cambiare la revisione.
private struct ChiaveTetto: Equatable {
    let revisione: UUID, nord: [LetturaNord]?, sito: Sito?, bandierine: [Bandierina]?
    init(_ p: Proprieta) { revisione = p.revisione; nord = p.nord; sito = p.sito; bandierine = p.bandierine }
}

extension Acquisizione: Identifiable {}

/// Ciò che si consulta ogni tanto, fuori dalla pagina della casa.
private struct ArchivioView: View {
    let proprietaID: UUID
    let piano: Piano
    let mostra: (UUID) -> Void
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @Environment(\.scenePhase) private var scena
    @State private var daRipristinare: Proprieta?
    /// Messa da parte ricevendo un progetto: torna tutta intera.
    @State private var daRiprendere: Proprieta?
    @State private var wifi = false
    /// Si leggono una volta, fuori dallo schermo: sono un file per ogni salvataggio, e crescono con l'uso (R35).
    @State private var versioni: [Proprieta]?

    var body: some View {
        if let p = modello.trova(proprietaID) { contenuto(p).task(id: "\(p.revisione) \(modello.stati[proprietaID]?.prima.count ?? 0)") { let a = modello.archivio, id = proprietaID, v = await Task.detached { a.versioni(id) }.value; if !Task.isCancelled { versioni = v } } }
    }
    private func contenuto(_ p: Proprieta) -> some View {
        let impianti = (p.impianti ?? []).filter { $0.pianoID == piano.id }, stato = modello.stati[proprietaID] ?? .init()
        let arrivi = Dictionary(stato.prima.map { ($0.revisione, $0) }, uniquingKeysWith: { a, _ in a }), rete = (p.wifi ?? []).filter { $0.pianoID == piano.id }, punti = (p.accessPoint ?? []).filter { $0.pianoID == piano.id }
        return List {
            if !impianti.isEmpty { ElencoImpianti(proprietaID: proprietaID, piano: piano, impianti: impianti) }
            else if stato.autore { Section("Impianti") { Text("Nessuno su \(piano.nome). Si segnano da Aggiungi al rilievo, Prese, luci e riscaldamento.").foregroundStyle(.secondary) } }
            // Misurare non si può: ciò che è stato mandato si guarda qui.
            if !stato.autore, !rete.isEmpty || !punti.isEmpty {
                Section("Wi-Fi") {
                    ForEach(punti) { Label($0.nome, systemImage: "wifi.router") }
                    if !CamminataWifi.elenco(rete).isEmpty { Button("Wi-Fi per stanza", systemImage: "list.bullet.rectangle") { wifi = true } }
                }
            }
            if let o = stato.origine { Section("Origine") { Text("Copia di \(o.nome)" + (o.numero.map { ", versione \($0)" } ?? "") + (o.data.map { " del \(giorno($0))" } ?? "")) } }
            if !p.note.isEmpty { Section("Note") { ForEach(p.note) { NotaRiga(nota: $0, proprieta: p) } } }
            EliminatiView(proprietaID: proprietaID)
            if versioni?.isEmpty != true {
                Section {
                    DisclosureGroup("Versioni precedenti") {
                        if versioni == nil { ProgressView() }
                        ForEach(versioni ?? [], id: \.revisione) { v in
                            let arrivo = arrivi[v.revisione]
                            if stato.autore || arrivo != nil {
                                Button { if modello.salvaBozze(proprietaID) { if arrivo == nil { daRipristinare = v } else { daRiprendere = v } } } label: {
                                    VStack(alignment: .leading) {
                                        Text("\(v.modificata.formatted(date: .abbreviated, time: .standard)) · stanze: \(v.stanze.count), note: \(v.note.count)")
                                        if let a = arrivo { Text(a.ricevendo.map { "Prima di ricevere la \($0)" } ?? "Prima di tornare indietro").font(.footnote).foregroundStyle(.secondary) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Note, impianti e versioni").navigationBarTitleDisplayMode(.inline)
        .onDisappear { modello.salvaBozze(proprietaID) }
        .onChange(of: scena) { if scena != .active { modello.salvaBozze(proprietaID) } }
        .sheet(isPresented: $wifi) { RiepilogoWifiView(piano: piano, camminate: CamminataWifi.elenco(rete), scelta: nil) }
        .alert("Tornare a com'era?", isPresented: Binding { daRiprendere != nil } set: { if !$0 { daRiprendere = nil } }, presenting: daRiprendere) { v in
            Button("Torna a com'era") { modello.tornaAPrima(v.revisione, di: proprietaID) }
            Button("Annulla", role: .cancel) {}
        } message: { _ in Text("Torna tutto il progetto com'era, compresi impianti, Wi-Fi e posizione. Quello di adesso resta fra le versioni precedenti.") }
        .alert("Ripristinare questa versione?", isPresented: Binding { daRipristinare != nil } set: { if !$0 { daRipristinare = nil } }, presenting: daRipristinare) { v in
            ForEach(v.pianiMancanti(in: p)) { f in Button("Riporta solo \(f.nome)") { if let e = modello.riportaPiano(f.id, da: v) { modello.errore = e } else { mostra(f.id); chiudi() } } }
            Button("Ripristina") { modello.ripristina(v) }
            Button("Annulla", role: .cancel) {}
        } message: { _ in Text("Ripristinando torna tutta la casa com'era allora: stanze, nomi e misure cambiati dopo restano solo nella versione attuale, che rimane tra quelle precedenti. Misure Wi-Fi, access point, bandierine, impianti, scale, spessori dei muri e note aggiunte dopo non cambiano.") }
    }
}

private struct NotaRiga: View {
    let nota: Nota
    let proprieta: Proprieta
    @Environment(ModelloApp.self) private var modello
    private var testo: Binding<String> { Binding { modello.bozze[nota.id] ?? nota.testo } set: { modello.bozze[nota.id] = $0 } }

    var body: some View {
        if modello.soloLettura(proprieta.id) { VStack(alignment: .leading) { Text(nota.testo); Text(collegamento).font(.footnote).foregroundStyle(.secondary) } } else { modificabile }
    }
    private var modificabile: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Testo", text: testo, axis: .vertical).accessibilityIdentifier("nota-testo").onSubmit(salva)
            if testo.wrappedValue != nota.testo { Button("Salva testo", action: salva) }
            if let t = nota.trascrizioneOriginale, t != nota.testo { Text("Trascrizione originale: \(t)").font(.footnote).foregroundStyle(.secondary) }
            Text(collegamento).font(.footnote).foregroundStyle(.secondary)
            if nota.collegamento == .ipotizzato && nota.superficieID != nil { Button("Conferma collegamento") { cambia { $0.collegamento = .confermato } } }
            if nota.audio != nil && nota.trascrizioneOriginale == nil && !proprieta.dimostrativa {
                Button("Trascrivi") { Task { if let e = await modello.trascrivi(nota.id, di: proprieta.id) { modello.errore = e } } }
            }
            Toggle("Includi nella copia condivisa", isOn: Binding { nota.condivisibile } set: { v in salva(); cambia { $0.condivisibile = v } })
        }
        .buttonStyle(.borderless)
    }

    private var collegamento: String {
        let stanza = proprieta.stanze.first { $0.id == nota.stanzaID }
        guard let stanza else { return "Non collegata a una stanza" }
        let s = stanza.superfici.first { $0.id == nota.superficieID }
        return [stanza.nome, s?.tipo.rawValue, nota.collegamento.rawValue].compactMap { $0 }.joined(separator: " · ")
    }

    private func salva() { modello.salvaBozze(proprieta.id) }
    private func cambia(_ f: (inout Nota) -> Void) {
        modello.modifica(proprieta.id) { p in if let i = p.note.firstIndex(where: { $0.id == nota.id }) { f(&p.note[i]) } }
    }
}

/// Dalla pianta allo schermo e ritorno.
struct Inquadratura {
    private let k, dx, dz, x0, z0, c, s: Double
    /// `nord`: gradi di cui girare la pianta in senso orario perché il nord stia in alto; nil se non è noto.
    init?(_ piano: Piano, _ size: CGSize, altri: [Punto] = [], nord: Double?) {
        let a = (nord ?? 0) * .pi / 180, c = cos(a), s = sin(a)
        let p = piano.stanze.flatMap(\.superfici).flatMap(Geometria.contorno)
        guard !p.isEmpty, size.width > 24, size.height > 24 else { return nil }
        let x = (p + altri).map { $0.x * c - $0.z * s }, z = (p + altri).map { $0.x * s + $0.z * c }
        let l = (x0: x.min()!, x1: x.max()!, z0: z.min()!, z1: z.max()!)
        x0 = l.x0; z0 = l.z0; self.c = c; self.s = s
        k = min((size.width - 24) / max(l.x1 - l.x0, 0.1), (size.height - 24) / max(l.z1 - l.z0, 0.1))
        dx = (size.width - (l.x1 - l.x0) * k) / 2; dz = (size.height - (l.z1 - l.z0) * k) / 2
    }
    func schermo(_ p: Punto) -> CGPoint { CGPoint(x: (p.x * c - p.z * s - x0) * k + dx, y: (p.x * s + p.z * c - z0) * k + dz) }
    /// Una direzione della pianta sullo schermo.
    func verso(_ d: Punto) -> CGPoint { CGPoint(x: d.x * c - d.z * s, y: d.x * s + d.z * c) }
    func punto(_ p: CGPoint, quota: Double) -> Punto { let x = (p.x - dx) / k + x0, z = (p.y - dz) / k + z0; return Punto(x * c + z * s, quota, z * c - x * s) }
}

struct PiantaCanvas: View {
    let piano: Piano
    /// Colore del pavimento, per stanza.
    var tinte: [UUID: Color] = [:]
    var sigle = true
    /// Solo le sigle di porte, finestre e varchi, che altrimenti finiscono sotto quelle dei muri.
    var soloAperture = false
    var impianti: [Impianto] = []
    /// Mobili ed elettrodomestici visti dalla scansione, come ingombri.
    var mobili = false
    var scale: [Scala.Segno] = []
    /// Punti che devono restare dentro il riquadro anche se fuori dalle stanze.
    var altri: [Punto] = []
    var nomi = false
    /// Muri perimetrali e portanti a colori, per censirli.
    var ruoli = false
    /// Muri di un altro piano, in grigio sotto a questo.
    var traccia: [[Punto]] = []
    /// Giro che porta il nord in alto. Senza valore iniziale: ogni pianta deve dire se lo conosce.
    let nord: Double?
    var body: some View {
        Canvas { g, size in
            let tutte = piano.stanze.flatMap(\.superfici)
            guard let v = Inquadratura(piano, size, altri: scale.flatMap(\.punti) + altri + traccia.flatMap { $0 }, nord: nord) else { return }
            func q(_ p: Punto) -> CGPoint { v.schermo(p) }
            let aperte = Set(piano.stanze.filter(\.allAperto).flatMap(\.superfici).map(\.id))
            let tinta = Dictionary(uniqueKeysWithValues: piano.stanze.flatMap { s in s.superfici.compactMap { x in tinte[s.id].map { (x.id, $0) } } })
            for tipo in [TipoSuperficie.pavimento, .muro, .apertura, .porta, .finestra] {
                // Sopra i pavimenti e sotto i muri di questo piano, che devono restare leggibili.
                if tipo == .muro { for l in traccia { var t = Path(); t.addLines(l.map(q)); g.stroke(t, with: .color(.gray.opacity(0.6)), style: StrokeStyle(lineWidth: 10, dash: [8, 4])) } }
                for s in tutte where s.tipo == tipo {
                    var t = Path()
                    if tipo == .pavimento { t.addLines(Geometria.contorno(s).map(q)); t.closeSubpath(); g.fill(t, with: .color(tinta[s.id]?.opacity(0.3) ?? .secondary.opacity(0.12)))
                        // Dove due ambienti confinano senza muro il limite si vede lo stesso.
                        if !aperte.contains(s.id) { g.stroke(t, with: .color(.secondary.opacity(0.5)), lineWidth: 1) }
                        // All'aperto non ci sono muri: si vede il bordo.
                        if aperte.contains(s.id) { g.stroke(t, with: .color(.green), style: StrokeStyle(lineWidth: 2, dash: [6, 4])) }
                        continue
                    }
                    let b = Geometria.base(s); t.move(to: q(b.0)); t.addLine(to: q(b.1))
                    let colore: Color = switch tipo { case .muro: ruoli ? s.ruolo?.colore ?? .secondary : .primary; case .porta: .orange; case .finestra: .blue; default: .gray }
                    g.stroke(t, with: .color(colore), lineWidth: tipo != .muro ? 5 : ruoli ? s.ruolo?.spessore ?? 2 : s.ruolo == nil ? 3 : 5)
                }
            }
            for o in mobili ? piano.stanze.flatMap(\.oggetti).filter({ $0.categoria != "scala" }) : [] {
                let x = o.dimensioni.x / 2, z = o.dimensioni.z / 2
                var t = Path(); t.addLines([Punto(-x, 0, -z), Punto(x, 0, -z), Punto(x, 0, z), Punto(-x, 0, z)].map { q(o.trasformata.applica($0)) }); t.closeSubpath()
                g.fill(t, with: .color(Color(Arredo.colore(o.categoria)).opacity(0.45))); g.stroke(t, with: .color(Color(Arredo.colore(o.categoria))), lineWidth: 1)
            }
            for s in scale {
                var t = Path(), f = Path()
                for l in s.linee { t.addLines(l.map(q)) }
                f.addLines(s.freccia.map(q)); f.addLines(s.punta.map(q))
                g.stroke(t, with: .color(.purple), style: StrokeStyle(lineWidth: 1, dash: s.completa ? [] : [3, 2])); g.stroke(f, with: .color(.purple), lineWidth: 1.5)
            }
            for i in impianti {
                let c = q(i.posizione), r = CGRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14)
                g.fill(Path(ellipseIn: r), with: .color(i.tipo.colore)); g.stroke(Path(ellipseIn: r), with: .color(.white), lineWidth: 1)
                g.draw(Text(Image(systemName: i.tipo.icona)).font(.system(size: 8, weight: .bold)).foregroundStyle(i.tipo == .puntoLuce ? .black : .white), at: c)
            }
            // Una sigla che ne coprirebbe un'altra non si disegna: resta negli elenchi e nel PDF.
            var occupati: [CGRect] = []
            if nord != nil {
                let r = CGRect(x: size.width - 26, y: 2, width: 22, height: 34)
                occupati.append(r); g.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(.systemBackground).opacity(0.8)))
                g.draw(Text("N").font(.caption2.bold()), at: CGPoint(x: r.midX, y: r.maxY - 8)); g.draw(Text(Image(systemName: "arrow.up")).font(.caption.bold()).foregroundStyle(.red), at: CGPoint(x: r.midX, y: r.minY + 10))
            }
            // Prima la stanza evidenziata, poi le più grandi.
            func peso(_ s: Stanza) -> Double { tinte[s.id] != nil ? .infinity : Geometria.areaPavimento(s) ?? 0 }
            for st in nomi ? piano.stanze.sorted(by: { peso($0) > peso($1) }) : [] {
                guard let p = st.superfici.first(where: { $0.tipo == .pavimento }).map(Geometria.contorno) else { continue }
                let c = q(Geometria.puntoInterno(p)), xs = p.map { q($0).x }, largo = (xs.max() ?? 0) - (xs.min() ?? 0)
                var t = g.resolve(Text(st.nome).font(.caption.bold())), z = t.measure(in: CGSize(width: 110, height: 60))
                if z.width > largo { t = g.resolve(Text(st.nome).font(.system(size: 9, weight: .semibold))); z = t.measure(in: CGSize(width: 80, height: 60)) }
                let posti = [0, -12, 12, -22, 22].map { CGRect(x: c.x - z.width / 2, y: c.y - z.height / 2 + $0, width: z.width, height: z.height) }
                guard let r = posti.first(where: { r in !occupati.contains { $0.intersects(r) } }) else { continue }
                occupati.append(r); g.draw(t, in: r)
            }
            for e in sigle ? Disegno(piano).elementi.filter({ !soloAperture || $0.superficie.tipo != .muro }) : [] {
                // Il testo è orizzontale: accanto a un muro verticale serve più spazio.
                let n = v.verso(e.interno), m = q(e.medio), d = (e.superficie.tipo == .muro ? 10.0 : 22.0) * (1 + 0.6 * abs(n.x))
                let t = g.resolve(Text(e.sigla).font(.caption2)), z = t.measure(in: size)
                let r = CGRect(x: m.x + n.x * d - z.width / 2, y: m.y + n.y * d - z.height / 2, width: z.width, height: z.height)
                guard !occupati.contains(where: { $0.intersects(r) }) else { continue }
                occupati.append(r); g.draw(t, in: r)
            }
        }
    }
}
