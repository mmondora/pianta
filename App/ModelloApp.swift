import Foundation
import Observation
import PiantaCore

@MainActor @Observable
final class ModelloApp {
    private(set) var proprieta: [Proprieta] = []
    private(set) var illeggibili: [String] = []
    /// Elementi eliminati e recuperabili, per proprietà.
    private(set) var eliminati: [UUID: [Eliminato]] = [:]
    /// Proprietà con un elenco di eliminati che non si riesce a leggere.
    private(set) var eliminatiIlleggibili: Set<UUID> = []
    /// Versioni mandate e ricevute, per proprietà (R58).
    private(set) var stati: [UUID: StatoCondivisione] = [:]
    /// Un file `.pianta` appena aperto, da mostrare.
    var arrivato: Arrivo?
    /// Il file che si sta guardando e quello arrivato dopo: restano finché l'utente non ha scelto.
    private var mostrato: URL?
    private var inCoda: URL?
    private var aspetta = false
    var errore: String?
    /// Testi in corso di modifica, non ancora salvati.
    var bozze: [UUID: String] = [:]
    let archivio = Archivio(radice: .documentsDirectory.appending(path: "Rilievi"))

    /// Letta dal pacchetto installato: è quella vera, non una costante da aggiornare.
    static let versione: String = {
        let i = Bundle.main.infoDictionary
        return "Versione \(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }()

    nonisolated static var copiaInUscita: URL { .temporaryDirectory.appending(path: "copia-completa") }

    init() {
        // Resti di una copia o di un'importazione interrotte dalla chiusura dell'app.
        try? FileManager.default.removeItem(at: Self.copiaInUscita); archivio.togliImportazioniInterrotte()
        ricarica(); Self.togliFileMappa()
        #if DEBUG && targetEnvironment(simulator)
        // Prove automatiche, solo nel simulatore: ogni prova riparte da dati dimostrativi nuovi.
        let prova = ProcessInfo.processInfo.arguments
        if !prova.contains("-prova-arriva"), prova.contains(where: { $0.hasPrefix("-prova-") }) { try? FileManager.default.removeItem(at: Self.ingresso) }
        if prova.contains("-prova-vuota") { for v in proprieta where v.dimostrativa { try? FileManager.default.removeItem(at: archivio.cartella(v.id)) }; ricarica() }
        if let p = prova.contains("-prova-alto") ? Dimostrativa.muroAlto() : prova.contains("-prova-infissi") ? Dimostrativa.infissi() : prova.contains("-prova-tetto") ? Dimostrativa.conTetto() : prova.contains("-prova-manca") ? Dimostrativa.incompleta() : prova.contains("-prova-muro") ? Dimostrativa.muroCentrale() : prova.contains("-prova-divisa") ? Dimostrativa.daDividere() : prova.contains("-prova-mappa") ? Dimostrativa.sullaMappa() : prova.contains("-prova-grande") ? Dimostrativa.casaGrande() : prova.contains("-prova-due-piani") ? Dimostrativa.duePiani() : prova.contains("-prova-pulita") ? Dimostrativa.dueStanze() : nil {
            for v in proprieta where v.dimostrativa { try? FileManager.default.removeItem(at: archivio.cartella(v.id)) }
            ricarica(); salva(p)
            for k in [Impostazioni.mappeApple, Impostazioni.paesaggio, Impostazioni.mobili, Impostazioni.strumenti, GuidaEsterno.vista(true), GuidaEsterno.vista(false)] { UserDefaults.standard.removeObject(forKey: k) }
        }
        if let n = prova.firstIndex(of: "-prova-arriva"), prova.indices.contains(n + 1) { arrivaFinto(prova[n + 1]) }
        #endif
    }
    #if DEBUG && targetEnvironment(simulator)
    /// Un file `.pianta` da un'altra app FINTA, con dati dimostrativi: "altri" o "mio", e "altri+" o "mio+" per la versione dopo.
    private func arrivaFinto(_ come: String) {
        let altra = Archivio(radice: .cachesDirectory.appending(path: "prova-altra-app")), d: Destinazione = come.hasPrefix("mio") ? .mio : .altri
        do {
            var p: Proprieta
            if come.hasSuffix("+"), let v = try altra.elenco().proprieta.first {
                p = v; p.edifici[0].piani[0].stanze[0].nome = "Stanza nuova"; p.note.append(Nota(creata: Date(), testo: "Nota aggiunta", condivisibile: true)); p = try altra.salva(p)
            } else {
                for v in proprieta where v.dimostrativa { try? FileManager.default.removeItem(at: archivio.cartella(v.id)) }
                try? FileManager.default.removeItem(at: altra.radice); ricarica()
                p = Dimostrativa.infissi(); p.nome = "Casa di prova"; p.note = [Nota(creata: Date(), testo: "Nota per tutti", condivisibile: true)]; p = try altra.salva(p)
            }
            let (k, s) = try altra.preparaInvio(p.id, a: d, nota: come.hasSuffix("+") ? "Ho corretto una stanza" : nil); try altra.salvaStato(s, di: p.id)
            // Nella cartella d'ingresso, come se fosse arrivato da AirDrop: si apre da solo.
            try FileManager.default.createDirectory(at: Self.ingresso, withIntermediateDirectories: true); try k.codifica().write(to: Self.ingresso.appending(path: "prova.pianta"))
        } catch { errore = error.localizedDescription }
    }
    #endif

    func ricarica() {
        do { (proprieta, illeggibili) = try archivio.elenco() } catch { errore = error.localizedDescription }
        stati = Dictionary(uniqueKeysWithValues: proprieta.map { ($0.id, archivio.stato($0.id)) })
        for p in proprieta { let c = archivio.cestinoOSgombra(p.id); eliminati[p.id] = c.eliminati; if c.illeggibile { eliminatiIlleggibili.insert(p.id) } }
    }

    /// Un progetto ricevuto si guarda soltanto (R59). Ogni scrittura passa da qui: le schermate tolgono i comandi, ma non basta.
    func soloLettura(_ id: UUID) -> Bool { stati[id]?.autore == false }

    func trova(_ id: UUID) -> Proprieta? { proprieta.first { $0.id == id } }

    @discardableResult
    func salva(_ p: Proprieta) -> Bool {
        guard !soloLettura(p.id) else { errore = ErroreProgetto.ricevuto.localizedDescription; return false }
        do {
            let nuova = try archivio.salva(p)
            if let i = proprieta.firstIndex(where: { $0.id == p.id }) { proprieta[i] = nuova } else { proprieta.insert(nuova, at: 0) }
            return true
        } catch { errore = "Salvataggio non riuscito: \(error.localizedDescription)"; return false }
    }

    /// Modifica sempre l'ultima versione salvata.
    @discardableResult
    func modifica(_ id: UUID, _ f: (inout Proprieta) -> Void) -> Bool {
        guard var p = trova(id) else { return false }
        f(&p)
        return salva(p)
    }

    static let avvisoElimina = "Spariscono pareti, porte e mobili di questa stanza. Note, misure Wi-Fi e impianti restano; scale, nord e posizione in pianta delle bandierine segnati da qui si perdono, se un'altra stanza non sta nello stesso posto. Per tornare indietro apri Note, impianti e versioni."
    func elimina(_ stanza: UUID, di id: UUID) -> Bool {
        var fatto = false
        return modifica(id) { fatto = $0.elimina(stanza) } && fatto
    }

    /// Restituisce il messaggio d'errore, o nil se riuscita.
    func modificaWifi(_ id: UUID, _ f: (inout [MisuraWifi]) -> Void) -> String? {
        modificaRete(id) { p in var w = p.wifi ?? []; f(&w); p.wifi = w.isEmpty ? nil : w }
    }
    func modificaAccessPoint(_ id: UUID, conserva: Bool = true, _ f: (inout [AccessPoint]) -> Void) -> String? {
        modificaRete(id, conserva) { p in var a = p.accessPoint ?? []; f(&a); p.accessPoint = a.isEmpty ? nil : a }
    }
    func modificaBandierine(_ id: UUID, conserva: Bool = true, _ f: (inout [Bandierina]) -> Void) -> String? {
        modificaRete(id, conserva) { p in var b = p.bandierine ?? []; f(&b); p.bandierine = b.isEmpty ? nil : b }
    }
    func modificaImpianti(_ id: UUID, conserva: Bool = true, _ f: (inout [Impianto]) -> Void) -> String? {
        modificaRete(id, conserva) { p in var i = p.impianti ?? []; f(&i); p.impianti = i.isEmpty ? nil : i }
    }
    /// Dispositivi di Home Assistant di questa casa, se il Mac ne ha portato l'elenco.
    func casaConnessa(_ id: UUID) -> CasaConnessa? {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-prova-connessa") { return Self.connessaFinta(trova(id)?.edificioPrincipale?.piani.max { $0.quota < $1.quota }?.stanze.first?.id) }
        #endif
        return (try? Data(contentsOf: archivio.casaConnessa(id))).flatMap(CasaConnessa.leggi)
    }
    /// Ciò che serve per scegliere un dispositivo mentre si segna in una stanza.
    func connessi(_ id: UUID, stanza: UUID? = nil, tranne: UUID? = nil) -> Connessi {
        var nomi: [UUID: String] = [:]
        for f in trova(id)?.edifici.flatMap(\.piani) ?? [] { for s in f.stanze { nomi[s.id] = "\(s.nome), \(f.nome)" } }
        return Connessi(elenco: casaConnessa(id), stanzaID: stanza, stanza: trova(id)?.stanze.first { $0.id == stanza }?.nome, nomi: nomi, messi: messi(id, tranne: tranne))
    }
    #if DEBUG && targetEnvironment(simulator)
    /// Dispositivi INVENTATI per le prove.
    private static func connessaFinta(_ inAlto: UUID?) -> CasaConnessa {
        var a = CasaConnessa.Dispositivo(id: "a", nome: "Sonda finta", area: "Zona di prova", modello: "Prova", classi: ["temperature", "humidity", "carbon_dioxide"]), b = CasaConnessa.Dispositivo(id: "b", nome: "Luce finta", area: "Cucina", classi: ["switch", "power"]), c = CasaConnessa.Dispositivo(id: "c", nome: "Netatmo finto", classi: ["rete"])
        a.cosa = "Stazione meteo, unità interna"; a.marca = "Prova"; a.piano = "Piano terra"; a.gruppo = "Sonde e meteo"; a.fa = "Misura temperatura, umidità, CO₂"; a.adesso = "20,0° · 50% · 800 ppm"
        b.alias = "Luce di prova"; b.cosa = "Interruttore della luce"; b.gruppo = "Luci e interruttori"; b.fa = "Accende e spegne; misura potenza"; b.adesso = "spento · 0 W"
        var t = CasaConnessa.Dispositivo(id: "t", nome: "Termostato finto", classi: ["climate"]); t.cosa = "Termostato"; t.gruppo = "Clima"; t.fa = "Regola la temperatura"; t.stanze = inAlto.map { [$0] }
        c.cosa = "Computer o apparecchio in rete"; c.gruppo = "Computer e apparecchi in rete"; c.fa = "Dice solo se è collegato alla rete. Le misure sono in: Sonda finta"; c.adesso = "in rete"
        return CasaConnessa(creato: Date(timeIntervalSince1970: 1_700_000_000), dispositivi: [b, c, a, t])
    }
    #endif
    func modificaNord(_ id: UUID, _ f: (inout [LetturaNord]) -> Void) -> String? {
        modificaRete(id) { p in var n = p.nord ?? []; f(&n); p.nord = n.isEmpty ? nil : n }
    }
    func modificaConfini(_ id: UUID, _ f: (inout [Confine]) -> Void) -> String? {
        modificaRete(id) { p in var c = p.confini ?? []; f(&c); p.confini = c.isEmpty ? nil : c }
    }
    func colloca(_ id: UUID, latitudine: Double, longitudine: Double, gradi: Double, scala: Double = 1) -> String? {
        var fatto = false
        return modificaRete(id) { fatto = $0.colloca(latitudine: latitudine, longitudine: longitudine, gradi: gradi, scala: scala, adesso: Date()) } ?? (fatto ? nil : "Per collocare la casa serve almeno una stanza con il pavimento.")
    }
    /// Ciò che sparisce resta fra gli eliminati, da qualunque schermata si parta. `conserva` è falso solo per ciò che è stato segnato nel posto sbagliato.
    private func modificaRete(_ id: UUID, _ conserva: Bool = true, _ f: (inout Proprieta) -> Void) -> String? {
        guard !soloLettura(id) else { return ErroreProgetto.ricevuto.localizedDescription }
        guard let i = proprieta.firstIndex(where: { $0.id == id }) else { return "Proprietà non trovata" }
        var p = proprieta[i]
        f(&p)
        do {
            try conservando(conserva ? Eliminato(da: proprieta[i], a: p, quando: Date()) : nil, di: id) { try archivio.salvaWifi(p) }
            proprieta[i] = p; return nil
        } catch { return "Non salvato: \(error.localizedDescription)" }
    }

    /// Prima si scrive ciò che si sta per perdere, poi il rilievo. Se il rilievo non si salva, l'elenco torna com'era.
    private func conservando(_ e: Eliminato?, di id: UUID, _ salva: () throws -> Void) throws {
        guard let e else { try salva(); return }
        let prima = try archivio.cestino(id), dopo = [e] + prima
        try archivio.salvaCestino(dopo, di: id)
        do { try salva() } catch { try? archivio.salvaCestino(prima, di: id); throw error }
        eliminati[id] = dopo
    }

    /// Modifica con una nuova versione, conservando scale e altri elementi che spariscono. Restituisce il messaggio d'errore, o nil se riuscita.
    private func sostituisci(_ nuova: Proprieta, conservando vecchia: Proprieta) -> String? {
        do {
            try conservando(Eliminato(da: vecchia, a: nuova, quando: Date()), di: nuova.id) { if !salva(nuova) { throw ErrorePianta.nonValido("salvataggio non riuscito") } }
            return nil
        } catch { return "Non salvato: \(error.localizedDescription)" }
    }
    func eliminaScala(_ scala: UUID, di id: UUID) -> String? {
        guard let p = trova(id) else { return "Proprietà non trovata" }
        var n = p; n.scale?.removeAll { $0.id == scala }; if n.scale?.isEmpty == true { n.scale = nil }
        return sostituisci(n, conservando: p)
    }
    /// Il piano torna dalle versioni precedenti; ciò che vi era segnato resta anche fra gli eliminati.
    func eliminaPiano(_ piano: UUID, di id: UUID) -> String? {
        guard let p = trova(id) else { return "Proprietà non trovata" }
        var n = p; guard n.eliminaPiano(piano) else { return "È l'unico piano: non si può eliminare." }
        return sostituisci(n, conservando: p)
    }
    /// Torna a una versione precedente. Ciò che là non ha più un piano resta recuperabile.
    func ripristina(_ v: Proprieta) {
        guard let p = trova(v.id) else { salva(v); return }
        if let e = sostituisci(v.conRete(di: p), conservando: p) { errore = e } else { completaEliminati(da: v, prima: p) }
    }
    /// Riporta un solo piano, lasciando il resto com'è. Restituisce il messaggio d'errore, o nil se riuscita.
    func riportaPiano(_ piano: UUID, da v: Proprieta) -> String? {
        guard let p = trova(v.id) else { return "Proprietà non trovata" }
        var n = p; guard n.riportaPiano(piano, da: v) else { return "Il piano non si può riportare da questa versione." }
        if let e = sostituisci(n, conservando: p) { return e }
        completaEliminati(da: v, prima: p); return nil
    }
    private func completaEliminati(da v: Proprieta, prima p: Proprieta) {
        do {
            let c = try archivio.cestino(p.id), n = c.map { $0.completato(da: v, oggi: p) }
            if n != c { try archivio.salvaCestino(n, di: p.id); eliminati[p.id] = n }
        } catch { errore = "Ripristinato, ma l'elenco degli eliminati non si aggiorna: \(error.localizedDescription)" }
    }
    /// Restituisce ciò che va detto all'utente, o nil se è tornato tutto.
    func recupera(_ e: Eliminato, di id: UUID) -> String? {
        guard !soloLettura(id) else { return ErroreProgetto.ricevuto.localizedDescription }
        guard let i = proprieta.firstIndex(where: { $0.id == id }) else { return "Proprietà non trovata" }
        var p = proprieta[i]; let scale = p.scale, resto = p.recupera(e)
        if resto?.nome == e.nome { return "Non c'è più il piano o la stanza a cui era legato: ripristina prima una versione che li contiene." }
        do {
            // Solo le scale entrano nelle copie condivise: per il resto la revisione non cambia.
            if p.scale != scale { guard salva(p) else { return errore ?? "Non salvato" } } else { try archivio.salvaWifi(p); proprieta[i] = p }
        } catch { return "Non recuperato: \(error.localizedDescription)" }
        do {
            let v = try archivio.cestino(id).compactMap { $0.id == e.id ? resto : $0 }
            try archivio.salvaCestino(v, di: id); eliminati[id] = v
        } catch { return "Recuperato, ma l'elenco degli eliminati non si aggiorna: \(error.localizedDescription)" }
        return resto.map { "Recuperato in parte. Manca ancora il piano o la stanza di: \($0.nome)." }
    }
    func svuotaEliminati(_ id: UUID) -> String? {
        do { try archivio.svuotaCestino(id); eliminati[id] = []; eliminatiIlleggibili.remove(id); return nil } catch { return "Non svuotato: \(error.localizedDescription)" }
    }

    @discardableResult
    func salvaBozze(_ id: UUID) -> Bool {
        guard let p = trova(id) else { return false }
        // Una nota in scrittura è della copia propria, che ha le stesse note.
        if soloLettura(id) { return true }
        let mie = p.note.compactMap { n in bozze[n.id].map { (n.id, $0) } }
        let cambiate = mie.filter { b in p.note.contains { $0.id == b.0 && $0.testo != b.1 } }
        if !cambiate.isEmpty {
            guard modifica(id, { p in for (n, t) in cambiate { if let i = p.note.firstIndex(where: { $0.id == n }) { p.note[i].testo = t } } }) else { return false }
        }
        for b in mie { bozze[b.0] = nil }
        return true
    }

    func crea(nome: String) {
        salva(Proprieta(nome: nome, modificata: Date(), edifici: [
            Edificio(nome: "Casa", piani: [Piano(nome: "Piano terra", indice: 0, quota: 0)]),
        ]))
    }

    /// File HTML autonomo con le sole note autorizzate.
    func esporta(_ id: UUID, nord: Bool) throws -> URL {
        // Si condivide ciò che si vede: prima si salvano i testi in modifica.
        guard salvaBozze(id), let p = trova(id) else { throw ErrorePianta.datiAssenti }
        guard let u = Bundle.main.url(forResource: "Studio", withExtension: "html") else { throw ErrorePianta.datiAssenti }
        let html = try Scambio.html(p, modello: String(contentsOf: u, encoding: .utf8), nord: nord)
        return try scrivi(Data(html.utf8), [p.nome], "html")
    }

    func esportaPDF(_ id: UUID, piano: UUID, nord: Bool) throws -> URL {
        let (p, f) = try daEsportare(id, piano, nord)
        return try scrivi(PDFPianta.crea(p, piano: f), [p.nome, f.nome], "pdf")
    }

    struct FileDXF: Identifiable, Sendable { let id: String, nome: String, dettaglio: String, url: URL }
    /// Tutto il rilievo, il tetto se è misurato e ogni piano (R53). `daAllineare`: nel file intero i piani sono allineati, nel rilievo no.
    func esportaDXF(_ id: UUID, nord: Bool) async throws -> (file: [FileDXF], daAllineare: Bool) {
        guard salvaBozze(id), let p = trova(id) else { throw ErrorePianta.datiAssenti }
        // Con una casa grande allineare i piani richiede tempo: la schermata non deve aspettare.
        guard let d = await Task.detached(operation: { DXF.fogli(p, nord: nord) }).value else { return ([], false) }
        var fogli = d.piani.map { (id: $0.id.uuidString, nome: $0.nome, dettaglio: "Pianta del piano", testo: $0.testo) }
        if let t = d.tetto { fogli.insert((TettoInCasa.id.uuidString, TettoInCasa.nome, "Falde alla loro altezza", t), at: 0) }
        // Con un piano solo e senza tetto il rilievo intero sarebbe lo stesso disegno.
        if fogli.count > 1 { fogli.insert(("tutto", "Tutto il rilievo", (d.piani.count == 1 ? "1 piano" : "\(d.piani.count) piani") + (d.tetto == nil ? ", senza tetto" : " e tetto"), d.intero), at: 0) }
        // Due piani possono chiamarsi uguale, e un nome lungo viene accorciato: ogni file ha comunque il suo.
        var presi: Set<String> = []
        return try (fogli.map { f in
            var nome = [p.nome, f.nome], n = 2
            while !presi.insert(Self.nomeFile(nome).lowercased()).inserted { nome = ["\(n)", p.nome, f.nome]; n += 1 }
            return FileDXF(id: f.id, nome: f.nome, dettaglio: f.dettaglio, url: try scrivi(Data(f.testo.utf8), nome, "dxf"))
        }, d.daAllineare)
    }

    /// File che dicono dove si trova la casa: solo su richiesta esplicita.
    func esportaMappa(_ id: UUID) throws -> (kml: URL, kmz: URL, geoJSON: URL) {
        guard let p = trova(id), let k = Cartografia.kml(p), let z = Cartografia.kmz(p), let g = try Cartografia.geoJSON(p) else { throw ErrorePianta.datiAssenti }
        return try (scrivi(Data(k.utf8), [p.nome, "mappa"], "kml"), scrivi(z, [p.nome, "mappa"], "kmz"), scrivi(g, [p.nome, "mappa"], "geojson"))
    }

    /// I file con le coordinate non restano nella memoria temporanea oltre la condivisione, nemmeno se l'app si chiude a metà.
    static func togliFileMappa() {
        let d = FileManager.default
        for u in (try? d.contentsOfDirectory(at: d.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] where ["kml", "kmz", "geojson", "pianta"].contains(u.pathExtension) { try? d.removeItem(at: u) }
    }

    // MARK: progetto condiviso

    /// Il file `.pianta`. La versione si registra solo quando il file c'è (R58).
    func creaProgetto(_ id: UUID, a d: Destinazione, parti: Set<ParteCondivisa>, nord: Bool, nota: String) async throws -> (file: URL, numero: Int) {
        guard salvaBozze(id), let p = trova(id) else { throw ErrorePianta.datiAssenti }
        Self.togliFileProgetto()
        let a = archivio, nome = p.nome
        let (u, s) = try await Task.detached {
            let (k, s) = try a.preparaInvio(id, a: d, parti: parti, nord: nord, nota: nota)
            let u = FileManager.default.temporaryDirectory.appending(path: Self.nomeFile([nome, "versione", "\(k.testa.numero)"]) + ".pianta")
            try k.codifica().write(to: u, options: .atomic)
            return (u, s)
        }.value
        do { try a.salvaStato(s, di: id) } catch { try? FileManager.default.removeItem(at: u); throw error }
        stati[id] = s
        return (u, s.attuale?.numero ?? 0)
    }

    /// Legge e confronta, senza cambiare niente (R60).
    func leggiProgetto(_ url: URL) async -> Arrivo {
        let letto = await Task.detached { () -> Result<Pacchetto, any Error> in
            let permesso = url.startAccessingSecurityScopedResource()
            defer { if permesso { url.stopAccessingSecurityScopedResource() } }
            return Result {
                guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 256 << 20 else { throw ErroreProgetto.troppoGrande }
                return try Pacchetto.leggi(Data(contentsOf: url))
            }
        }.value
        switch letto {
        case .failure(let e): return Arrivo(errore: e.localizedDescription)
        case .success(let k):
            // Un testo in scrittura fa parte di ciò che c'è qui.
            guard trova(k.proprieta.id) == nil || salvaBozze(k.proprieta.id) else { return Arrivo(errore: errore ?? "Non riesco a salvare i testi in scrittura.") }
            guard !illeggibili.contains(k.proprieta.id.uuidString) else { return Arrivo(errore: "Qui c'è già questo progetto, ma il suo rilievo non si legge. Non ho cambiato niente.") }
            let l = trova(k.proprieta.id), s = stati[k.proprieta.id] ?? StatoCondivisione()
            // Chi riceve può avere avuto prima una parte che stavolta non è stata mandata: si dice, e non si conta come tolta.
            let mancano = s.autore ? [] : Set(s.attuale?.parti ?? []).subtracting(k.testa.parti)
            let r = await Task.detached { (k.confronta(con: l, stato: s), l.map { Pacchetto.differenze(da: $0, a: k.proprieta, senza: mancano) } ?? []) }.value
            // Stesso contenuto per un'altra strada: si collegano le storie, il rilievo non cambia.
            if r.0 == .giaUguale { do { try await ricevi(k) } catch { return Arrivo(errore: error.localizedDescription) } }
            let conta = switch r.0 { case .piuNuova, .partiDiverse, .conflitto, .diventaAutore, .cambiataQui, .piuVecchia: true; default: false }
            return Arrivo(pacchetto: k, situazione: r.0, differenze: conta ? r.1 : [], locale: l, mancano: ParteCondivisa.allCases.filter(mancano.contains))
        }
    }
    func ricevi(_ k: Pacchetto, comunque: Bool = false) async throws { let a = archivio; _ = try await Task.detached { try a.ricevi(k, comunque: comunque) }.value; ricarica() }

    /// Un file aperto da AirDrop, File o Messaggi. Con una schermata aperta, magari una ripresa in corso, il progetto non deve cambiare sotto: si aspetta.
    func apri(_ url: URL, libera: @escaping () -> Bool) {
        if let v = inCoda, v != url { togliDaIngresso(v) }
        inCoda = url
        // Se se ne sta guardando un altro, quello si chiude e tocca a questo.
        if arrivato != nil { arrivato = nil } else { mostra(libera) }
    }
    private func mostra(_ libera: @escaping () -> Bool) {
        guard !aspetta else { return }
        aspetta = true
        Task {
            while !libera() { try? await Task.sleep(for: .milliseconds(700)) }
            aspetta = false
            guard let u = inCoda else { return }
            inCoda = nil; mostrato = u; arrivato = await leggiProgetto(u)
        }
    }
    /// La schermata del file si è chiusa: la scelta è fatta.
    func chiudiArrivo() { if let u = mostrato { togliDaIngresso(u) }; mostrato = nil; if inCoda != nil { mostra { true } } }
    /// Ciò che arriva da AirDrop o da Messaggi resta nella cartella d'ingresso finché non lo si toglie. I file scelti dall'utente non si toccano.
    private func togliDaIngresso(_ u: URL) { if u.resolvingSymlinksInPath().deletingLastPathComponent().path(percentEncoded: false).trimmingCharacters(in: ["/"]) == Self.ingresso.resolvingSymlinksInPath().path(percentEncoded: false).trimmingCharacters(in: ["/"]) { try? FileManager.default.removeItem(at: u) } }
    private static var ingresso: URL { .documentsDirectory.appending(path: "Inbox") }
    /// Un file arrivato e mai mostrato, perché l'app si è chiusa prima.
    func riprendiArrivo(libera: @escaping () -> Bool) {
        guard mostrato == nil, inCoda == nil, arrivato == nil, let u = (try? FileManager.default.contentsOfDirectory(at: Self.ingresso, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "pianta" }) else { return }
        apri(u, libera: libera)
    }
    func tieniLaMia(_ k: Pacchetto) throws { try archivio.tieniLaMia(k); ricarica() }
    /// Il progetto com'era prima di riceverne un altro, tutto intero.
    func tornaAPrima(_ revisione: UUID, di id: UUID) { do { try archivio.tornaAPrima(revisione, di: id); ricarica() } catch { errore = "Non riuscito: \(error.localizedDescription)" } }
    func copiaMia(_ id: UUID, nome: String) -> Proprieta? {
        do { let p = try archivio.copiaMia(id, nome: nome); ricarica(); return p } catch { errore = "Copia non riuscita: \(error.localizedDescription)"; return nil }
    }

    static func togliFileProgetto() {
        let d = FileManager.default
        for u in (try? d.contentsOfDirectory(at: d.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "pianta" { try? d.removeItem(at: u) }
    }

    private func daEsportare(_ id: UUID, _ piano: UUID, _ nord: Bool) throws -> (Proprieta, Piano) {
        guard salvaBozze(id), let p = trova(id).map({ Scambio.copiaCondivisibile($0, nord: nord) }), let f = p.edifici.flatMap(\.piani).first(where: { $0.id == piano })
        else { throw ErrorePianta.datiAssenti }
        return (p, f)
    }

    private func scrivi(_ dati: Data, _ nome: [String], _ tipo: String) throws -> URL {
        let dest = FileManager.default.temporaryDirectory.appending(path: Self.nomeFile(nome) + "." + tipo)
        try dati.write(to: dest, options: .atomic)
        return dest
    }

    nonisolated static func nomeFile(_ parti: [String]) -> String {
        let n = parti.flatMap { $0.components(separatedBy: CharacterSet.alphanumerics.inverted) }.filter { !$0.isEmpty }.joined(separator: "-")
        return n.isEmpty ? "rilievo" : String(n.prefix(80))
    }

    func leggi(_ url: URL) throws -> Proprieta {
        let accesso = url.startAccessingSecurityScopedResource()
        defer { if accesso { url.stopAccessingSecurityScopedResource() } }
        let dati = try Data(contentsOf: url)
        return url.pathExtension.lowercased() == "json" ? try Formato.decodifica(dati) : try Scambio.leggi(html: String(decoding: dati, as: UTF8.self))
    }
}
