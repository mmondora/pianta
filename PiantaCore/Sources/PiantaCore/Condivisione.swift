import CryptoKit
import Foundation

/// A chi va un progetto condiviso (R61).
public enum Destinazione: String, Codable, Sendable { case mio, altri }

/// Ciò che si può aggiungere, scegliendolo ogni volta, quando il progetto va a un'altra persona.
public enum ParteCondivisa: String, Codable, Sendable, CaseIterable {
    case posizione, impianti, wifi
    public var nome: String { switch self { case .posizione: "posizione, confini e bandierine"; case .impianti: "impianti e dispositivi"; case .wifi: "Wi-Fi e access point" } }
}

public enum ErroreProgetto: LocalizedError, Equatable {
    case incompleto, versioneFutura, troppoGrande, ricevuto
    public var errorDescription: String? {
        switch self {
        case .incompleto: "Il file è incompleto o non è un progetto di Pianta. Non ho cambiato niente."
        case .versioneFutura: "Il file viene da una versione più recente di Pianta. Aggiorna l'app e riprova."
        case .troppoGrande: "Il progetto è troppo grande per un file solo. Usa Copia dei dati, in Impostazioni."
        case .ricevuto: "Questo progetto l'hai ricevuto: si guarda soltanto. Per modificarlo fai una copia tua."
        }
    }
}

extension Proprieta {
    /// Il progetto per un'altra persona: ciò che non è incluso viene eliminato, non nascosto (R61).
    /// `nord` falso: nel file non c'è nemmeno com'è girata la pianta, se non lo dice già la posizione scelta.
    public func perAltri(_ parti: Set<ParteCondivisa>, nord: Bool = true) -> Proprieta {
        var c = Scambio.copiaCondivisibile(self, nord: nord || parti.contains(.posizione))
        if parti.contains(.posizione) { c.sito = sito; c.confini = confini; c.bandierine = bandierine }
        // L'abbinamento dice com'è fatta la rete di casa: a chi riceve non serve.
        if parti.contains(.impianti) { c.impianti = impianti?.map { var i = $0; i.casa = nil; return i } }
        if parti.contains(.wifi) {
            c.accessPoint = accessPoint
            // Resta solo quali misure si possono confrontare, non il nome o l'indirizzo dei computer.
            var nomi: [String: String] = [:]
            c.wifi = wifi?.map { m in
                var m = m
                if let k = m.computer { if nomi[k] == nil { nomi[k] = "Computer \(nomi.count + 1)" }; m.computer = nomi[k] }
                return m
            }
        }
        return c
    }

    /// Il contenuto, senza ciò che cambia a ogni salvataggio o aggiornando l'app. Impianti, Wi-Fi e posizione si salvano senza cambiare `revisione`: per questo serve un'impronta (R58).
    public var impronta: String {
        var p = self
        p.revisione = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)); p.modificata = Date(timeIntervalSince1970: 0); p.versione = 0
        return ((try? Formato.codifica(p)) ?? Data()).sha256
    }
}

extension Data { var sha256: String { SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined() } }

/// Un progetto in un file `.pianta`.
public struct Pacchetto: Sendable, Equatable {
    public struct Testa: Codable, Sendable, Equatable {
        public struct Voce: Codable, Sendable, Equatable { public var nome: String; public var byte: Int; public var sha256: String }
        public static let versioneCorrente = 1
        public var versione = Testa.versioneCorrente
        public var progetto: UUID
        /// Per le persone. Due dispositivi possono creare lo stesso numero: fa fede `identificativo`.
        public var numero: Int
        public var identificativo: UUID
        /// Le versioni da cui questa discende.
        public var catena: [UUID]
        public var creata: Date
        public var nota: String?
        public var destinazione: Destinazione
        public var parti: [ParteCondivisa]
        public var file: [Voce] = []
    }
    public var testa: Testa
    public var proprieta: Proprieta
    /// Audio delle note e scansioni originali, per nome. Solo per un dispositivo dell'autore.
    public var allegati: [String: Data] = [:]
    public var casaConnessa: Data?

    static let nomeTesta = "progetto.json", nomeRilievo = "rilievo.json", nomeCasa = "casa-connessa.json", cartellaAllegati = "Allegati/"

    /// Solo ciò che serve a continuare il lavoro: niente mappe della fotocamera, diario o paesaggio.
    static func ammesso(_ nome: String) -> Bool {
        guard !nome.isEmpty, !nome.hasPrefix("."), !nome.contains(where: { "/\\:".contains($0) || $0.isNewline || $0 == "\0" }) else { return false }
        return nome.hasSuffix(".roomplan.json") || nome.hasSuffix(".m4a")
    }

    /// Numeri che un rilievo vero non può avere bloccherebbero l'app ogni volta che lo si apre.
    private static func plausibile(_ v: Any, _ chiave: String = "") -> Bool {
        switch v {
        case let n as NSNumber: return n.doubleValue.magnitude <= (["x", "y", "z", "quota"].contains(chiave) ? 2000 : 1e10)
        case let o as [String: Any]: return o.allSatisfy { plausibile($0.value, $0.key) }
        case let a as [Any]:
            // Una posizione: assi lunghi uno, spostamento in metri.
            if a.count == 16, case let m = a.compactMap({ ($0 as? NSNumber)?.doubleValue }), m.count == 16 {
                return (0..<3).allSatisfy { c in abs((m[4 * c] * m[4 * c] + m[4 * c + 1] * m[4 * c + 1] + m[4 * c + 2] * m[4 * c + 2]).squareRoot() - 1) < 0.01 && m[12 + c].magnitude <= 2000 }
            }
            return a.allSatisfy { plausibile($0) }
        default: return true
        }
    }

    public func codifica() throws -> Data {
        var voci: [(nome: String, dati: Data)] = [(Self.nomeRilievo, try Formato.codifica(proprieta))]
        if let c = casaConnessa { voci.append((Self.nomeCasa, c)) }
        voci += allegati.sorted { $0.key < $1.key }.map { (Self.cartellaAllegati + $0.key, $0.value) }
        guard voci.reduce(0, { $0 + $1.dati.count }) < Zip.massimoByte - (8 << 20), voci.count < Zip.massimoFile else { throw ErroreProgetto.troppoGrande }
        var t = testa; t.file = voci.map { .init(nome: $0.nome, byte: $0.dati.count, sha256: $0.dati.sha256) }
        let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return Zip.scrivi([(Self.nomeTesta, try e.encode(t))] + voci)
    }

    /// Un file ricevuto non è fidato: deve contenere solo ciò che ci si aspetta, e tutto.
    public static func leggi(_ d: Data) throws -> Pacchetto {
        struct Prima: Decodable { let versione: Int }
        guard d.count <= Zip.massimoByte else { throw ErroreProgetto.troppoGrande }
        guard var f = try? Zip.leggi(d), let g = f.removeValue(forKey: nomeTesta) else { throw ErroreProgetto.incompleto }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        guard let v = try? dec.decode(Prima.self, from: g) else { throw ErroreProgetto.incompleto }
        guard v.versione <= Testa.versioneCorrente else { throw ErroreProgetto.versioneFutura }
        guard let t = try? dec.decode(Testa.self, from: g), (1...1_000_000).contains(t.numero), t.catena.count <= 10_000, !t.catena.contains(t.identificativo), (t.nota?.count ?? 0) <= 500, Set(t.parti).count == t.parti.count,
              t.file.count == f.count, Set(t.file.map(\.nome)).count == f.count, t.file.allSatisfy({ f[$0.nome]?.count == $0.byte && f[$0.nome]?.sha256 == $0.sha256 }),
              let r = f.removeValue(forKey: nomeRilievo) else { throw ErroreProgetto.incompleto }
        let casa = f.removeValue(forKey: nomeCasa)
        var allegati: [String: Data] = [:]
        for (nome, dati) in f {
            guard nome.hasPrefix(cartellaAllegati), case let n = String(nome.dropFirst(cartellaAllegati.count)), ammesso(n) else { throw ErroreProgetto.incompleto }
            allegati[n] = dati
        }
        // Per un'altra persona non si mandano mai: se ci sono, il file non viene da Pianta.
        guard t.destinazione == .mio || (allegati.isEmpty && casa == nil) else { throw ErroreProgetto.incompleto }
        let p: Proprieta
        do { p = try Formato.decodifica(r) } catch ErrorePianta.versioneFutura { throw ErroreProgetto.versioneFutura } catch { throw ErroreProgetto.incompleto }
        guard p.id == t.progetto, t.creata.timeIntervalSince1970.magnitude < 1e10, (try? JSONSerialization.jsonObject(with: r)).map({ plausibile($0) }) == true else { throw ErroreProgetto.incompleto }
        return Pacchetto(testa: t, proprieta: p, allegati: allegati, casaConnessa: casa)
    }
}

/// Ciò che questo dispositivo sa delle versioni di un progetto. Sta in `condivisione.json`, accanto al rilievo; senza, si è autori e non si è mai mandato niente.
public struct StatoCondivisione: Codable, Sendable, Equatable {
    /// L'ultima versione mandata o ricevuta qui.
    public struct Versione: Codable, Sendable, Equatable {
        public var numero: Int
        public var identificativo: UUID
        /// Assente dopo «Tieni la mia»: il prossimo invio è comunque una versione nuova.
        public var impronta: String?
        public var parti: [ParteCondivisa] = []
        public var data: Date
        public var nota: String?
        public var ricevuta: Date?
    }
    /// Il progetto com'era prima di riceverne un altro: il rilievo è fra le versioni precedenti, con questa `revisione`.
    public struct Precedente: Codable, Sendable, Equatable {
        public var revisione: UUID
        /// La versione arrivata al suo posto. Assente se si è tornati indietro.
        public var ricevendo: Int?
        public var quando: Date
        public var autore: Bool
        public var attuale: Versione?
        public var catena: [UUID]
    }
    public struct Origine: Codable, Sendable, Equatable { public var progetto: UUID; public var nome: String; public var numero: Int?; public var data: Date? }
    public var versione = 1
    public var autore = true
    public var attuale: Versione?
    /// Il numero più alto visto, anche in versioni che non si sono tenute.
    public var massimo = 0
    /// Le versioni già superate da quella attuale.
    public var catena: [UUID] = []
    public var origine: Origine?
    public var prima: [Precedente] = []
    /// Il file c'è ma non si legge: chi è l'autore lo dice l'utente, scegliendo al prossimo file. Non si salva.
    public var illeggibile = false
    private enum CodingKeys: String, CodingKey { case versione, autore, attuale, massimo, catena, origine, prima }
    public init() {}

    fileprivate mutating func conosce(_ v: [UUID]) {
        var visti = Set(catena); if let a = attuale { visti.insert(a.identificativo) }
        catena += v.filter { visti.insert($0).inserted }
    }
}

/// Che cosa significa il file arrivato, per chi ha già questo progetto o non l'ha mai visto (R60).
public enum Situazione: Sendable, Equatable {
    case nuovo
    /// `mia` è assente se qui non c'è ancora un numero.
    case piuNuova(mia: Int)
    case uguale
    /// È la versione che si ha, ma qui il contenuto è diverso: cambiato dopo, o rimasto a metà.
    case cambiataQui(mia: Int)
    case partiDiverse(aggiunge: [ParteCondivisa], toglie: [ParteCondivisa])
    /// Stesso contenuto, arrivato per un'altra strada: le due storie si collegano senza chiedere.
    case giaUguale
    case piuVecchia(mia: Int)
    case conflitto(mia: Int?)
    /// Una copia ridotta del proprio progetto: non lo sostituisce mai.
    case ridotta
    /// Il progetto era ricevuto, il file è dell'autore.
    case diventaAutore(mia: Int?)
}

extension Pacchetto {
    public func confronta(con locale: Proprieta?, stato s: StatoCondivisione) -> Situazione {
        guard let locale else { return .nuovo }
        if s.autore && testa.destinazione == .altri && !s.illeggibile { return .ridotta }
        let mia = s.attuale, f = testa.identificativo
        if s.catena.contains(f) { return .piuVecchia(mia: mia?.numero ?? s.massimo) }
        if !s.autore && testa.destinazione == .mio { return .diventaAutore(mia: mia?.numero) }
        if let mia, mia.identificativo == f {
            let a = Set(mia.parti), b = Set(testa.parti)
            if !s.autore, a != b { return .partiDiverse(aggiunge: ParteCondivisa.allCases.filter { b.contains($0) && !a.contains($0) }, toglie: ParteCondivisa.allCases.filter { a.contains($0) && !b.contains($0) }) }
            return locale.impronta == proprieta.impronta ? .uguale : .cambiataQui(mia: mia.numero)
        }
        let adesso = locale.impronta
        if adesso == proprieta.impronta { return .giaUguale }
        // Chi riceve non modifica: per lui conta solo se il file continua la stessa storia.
        if let mia, testa.catena.contains(mia.identificativo), !s.autore || mia.impronta == adesso { return .piuNuova(mia: mia.numero) }
        return .conflitto(mia: mia?.numero)
    }

    /// Che cosa cambia rispetto a ciò che c'è qui, in numeri.
    /// `senza`: parti che il file non contiene. Non sono state tolte dal progetto, quindi non si contano.
    public static func differenze(da a: Proprieta, a b: Proprieta, senza: Set<ParteCondivisa> = []) -> [String] {
        var r: [String] = []
        func conta<T: Identifiable & Equatable>(_ x: [T], _ y: [T], uguali: (T, T) -> Bool = { $0 == $1 }) -> (piu: Int, meno: Int, cambiati: Int) where T.ID == UUID {
            let m = Dictionary(x.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), n = Set(y.map(\.id))
            return (y.count { m[$0.id] == nil }, x.count { !n.contains($0.id) }, y.count { e in m[e.id].map { !uguali($0, e) } ?? false })
        }
        func riga(_ nome: String, _ c: (piu: Int, meno: Int, cambiati: Int)) {
            let t = [c.piu > 0 ? "\(c.piu) in più" : nil, c.meno > 0 ? "\(c.meno) in meno" : nil, c.cambiati > 0 ? "\(c.cambiati) da aggiornare" : nil].compactMap { $0 }
            if !t.isEmpty { r.append(nome + ": " + t.joined(separator: ", ")) }
        }
        if a.nome != b.nome { r.append("Nome: \(b.nome)") }
        let pa = a.edifici.flatMap(\.piani), pb = b.edifici.flatMap(\.piani)
        riga("Piani", conta(pa, pb) { $0.nome == $1.nome && $0.indice == $1.indice && $0.quota == $1.quota })
        riga("Stanze", conta(a.stanze, b.stanze) { $0.nome == $1.nome && $0.collocazione == $1.collocazione && $0.oggetti == $1.oggetti && $0.superfici.map(\.id) == $1.superfici.map(\.id) })
        let comuni = Set(a.stanze.map(\.id)).intersection(b.stanze.map(\.id))
        func superfici(_ p: Proprieta) -> [Superficie] { p.stanze.filter { comuni.contains($0.id) }.flatMap(\.superfici) }
        let sa = superfici(a), sb = superfici(b)
        riga("Misure", (0, 0, conta(sa, sb) { $0.larghezza == $1.larghezza && $0.altezza == $1.altezza && $0.aMano == $1.aMano }.cambiati))
        riga("Porte e finestre descritte", (0, 0, conta(sa, sb) { $0.infisso == $1.infisso }.cambiati))
        let ma = Dictionary(pa.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), ruoli = conta(sa, sb) { $0.ruolo == $1.ruolo }.cambiati
        let muri = pb.count { f in ma[f.id].map { $0.spessori != f.spessori || $0.stratigrafie != f.stratigrafie || $0.tramezzi != f.tramezzi } ?? false }
        if muri > 0 || ruoli > 0 { r.append("Muri: spessori, strati o ruoli cambiati") }
        if a.tetto != b.tetto { r.append("Tetto: strati cambiati") }
        riga("Scale", conta(a.scale ?? [], b.scale ?? []))
        if !senza.contains(.impianti) { riga("Impianti", conta(a.impianti ?? [], b.impianti ?? [])) }
        riga("Note", conta(a.note, b.note))
        if !senza.contains(.wifi) { riga("Misure Wi-Fi", conta(a.wifi ?? [], b.wifi ?? [])); riga("Access point", conta(a.accessPoint ?? [], b.accessPoint ?? [])) }
        if !senza.contains(.posizione) {
            riga("Bandierine", conta(a.bandierine ?? [], b.bandierine ?? [])); riga("Confini", conta(a.confini ?? [], b.confini ?? []))
            if a.sito != b.sito { r.append(b.sito == nil ? "Posizione sulla mappa: non c'è" : "Posizione sulla mappa: cambiata") }
        }
        // Qualcosa è cambiato, ma non fra le voci contate: non si dice che è tutto uguale.
        if r.isEmpty && senza.isEmpty && a.impronta != b.impronta { r.append("Piccole correzioni") }
        return r
    }
}

extension Archivio {
    private func fileStato(_ id: UUID) -> URL { cartella(id).appending(path: "condivisione.json") }
    private static var codificatore: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys, .prettyPrinted]; return e }

    /// Un file illeggibile non blocca il progetto: si riparte senza storia, e al prossimo file decide l'utente.
    public func stato(_ id: UUID) -> StatoCondivisione {
        guard FileManager.default.fileExists(atPath: fileStato(id).path) else { return StatoCondivisione() }
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        guard let s = try? d.decode(StatoCondivisione.self, from: Data(contentsOf: fileStato(id))), s.versione == 1 else { var s = StatoCondivisione(); s.illeggibile = true; return s }
        return s
    }
    public func salvaStato(_ s: StatoCondivisione, di id: UUID) throws { try Self.codificatore.encode(s).write(to: fileStato(id), options: .atomic) }

    /// Il numero che avrà il prossimo invio.
    public func prossimaVersione(_ id: UUID) throws -> (numero: Int, nuova: Bool) {
        let s = stato(id), i = try apri(id).impronta
        if let a = s.attuale, a.impronta == i { return (a.numero, false) }
        return (max(s.massimo, s.attuale?.numero ?? 0) + 1, true)
    }

    /// Prepara il file senza scrivere niente: lo stato si salva solo quando il file c'è (`salvaStato`).
    public func preparaInvio(_ id: UUID, a destinazione: Destinazione, parti: Set<ParteCondivisa> = [], nord: Bool = true, nota: String? = nil, adesso: Date = Date()) throws -> (pacchetto: Pacchetto, stato: StatoCondivisione) {
        let p = try apri(id), quando = Date(timeIntervalSince1970: adesso.timeIntervalSince1970.rounded()), pulita = nota?.trimmingCharacters(in: .whitespacesAndNewlines)
        var s = stato(id)
        guard s.autore else { throw ErroreProgetto.ricevuto }
        let impronta = p.impronta
        if s.attuale?.impronta != impronta {
            if let a = s.attuale { s.attuale = nil; s.conosce([a.identificativo]); s.massimo = max(s.massimo, a.numero) }
            s.massimo += 1
            s.attuale = .init(numero: s.massimo, identificativo: UUID(), impronta: impronta, data: quando)
        }
        s.attuale!.nota = pulita?.isEmpty == false ? String(pulita!.prefix(500)) : nil
        let v = s.attuale!, inclusi = destinazione == .mio ? ParteCondivisa.allCases : ParteCondivisa.allCases.filter(parti.contains)
        var k = Pacchetto(testa: .init(progetto: id, numero: v.numero, identificativo: v.identificativo, catena: s.catena, creata: v.data, nota: v.nota, destinazione: destinazione, parti: inclusi),
                          proprieta: destinazione == .mio ? p : p.perAltri(parti, nord: nord))
        if destinazione == .mio {
            let nomi = (try? FileManager.default.contentsOfDirectory(atPath: allegati(id).path)) ?? [], audio = Set(p.note.compactMap(\.audio))
            // L'audio di note eliminate non parte: nel progetto non c'è più niente che lo indichi.
            for n in nomi where Pacchetto.ammesso(n) && (n.hasSuffix(".roomplan.json") || audio.contains(n)) { k.allegati[n] = try Data(contentsOf: allegati(id).appending(path: n), options: .mappedIfSafe) }
            k.casaConnessa = try? Data(contentsOf: casaConnessa(id))
        }
        return (k, s)
    }

    /// Mette da parte il progetto com'è adesso, con una revisione nuova, così una copia di prima non lo copre.
    private func mettiDaParte(_ p: Proprieta, _ s: inout StatoCondivisione, ricevendo: Int?, quando: Date) throws {
        var v = p; v.revisione = UUID()
        let d = cartella(p.id).appending(path: "Versioni")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try Formato.codifica(v).write(to: d.appending(path: "\(Int(v.modificata.timeIntervalSince1970))-\(v.revisione).json"), options: .atomic)
        s.prima.append(.init(revisione: v.revisione, ricevendo: ricevendo, quando: quando, autore: s.autore, attuale: s.attuale, catena: s.catena))
        // Prima del rilievo nuovo: se l'app si chiude a metà, si sa già dov'è finito quello vecchio.
        try salvaStato(s, di: p.id)
    }

    /// Aggiunge o aggiorna, dopo la conferma. Ciò che esiste solo qui resta: mappe della fotocamera, audio, eliminati, versioni (R60).
    /// Restituisce la situazione trovata: se il file non va usato, non scrive niente. `comunque`: l'utente vuole proprio questa, anche se è più vecchia.
    @discardableResult
    public func ricevi(_ k: Pacchetto, comunque: Bool = false, adesso: Date = Date()) throws -> Situazione {
        let fm = FileManager.default, id = k.proprieta.id, t = k.testa, quando = Date(timeIntervalSince1970: adesso.timeIntervalSince1970.rounded())
        let nuovo = !fm.fileExists(atPath: cartella(id).path), locale = nuovo ? nil : try apri(id)
        var s = nuovo ? StatoCondivisione() : stato(id)
        let caso = k.confronta(con: locale, stato: s)
        switch caso {
        case .ridotta, .uguale: return caso
        case .piuVecchia: guard comunque, s.autore == (t.destinazione == .mio) else { return caso }
        default: break
        }
        if let locale, caso != .giaUguale { try mettiDaParte(locale, &s, ricevendo: t.numero, quando: quando) }
        if case .piuVecchia = caso {
            // Per l'autore è una modifica: il prossimo invio supera tutte e due. Chi riceve torna a quella versione.
            if s.autore { s.attuale?.impronta = nil } else { s.attuale = nil; s.catena = t.catena }
            if !s.autore { s.attuale = .init(numero: t.numero, identificativo: t.identificativo, impronta: k.proprieta.impronta, parti: t.parti, data: t.creata, nota: t.nota, ricevuta: quando) }
            try scrivi(k, s); return caso
        }
        if let a = s.attuale { s.attuale = nil; s.conosce([a.identificativo]); s.massimo = max(s.massimo, a.numero) }
        s.catena.removeAll { $0 == t.identificativo }
        s.attuale = .init(numero: t.numero, identificativo: t.identificativo, impronta: k.proprieta.impronta, parti: t.parti, data: t.creata, nota: t.nota, ricevuta: quando)
        s.conosce(t.catena); s.massimo = max(s.massimo, t.numero); s.autore = t.destinazione == .mio

        if nuovo {
            try fm.createDirectory(at: radice, withIntermediateDirectories: true)
            // Stesso prefisso delle importazioni: se l'app si chiude a metà, all'avvio i resti spariscono.
            let q = Archivio(radice: radice.appending(path: ".ripristino-" + UUID().uuidString)); defer { try? fm.removeItem(at: q.radice) }
            try q.scrivi(k, s); guard try q.apri(id) == k.proprieta else { throw ErroreProgetto.incompleto }
            try fm.moveItem(at: q.cartella(id), to: cartella(id))
        } else if caso == .giaUguale { try salvaStato(s, di: id) } else { try scrivi(k, s) }
        return caso
    }
    /// Per ultimo lo stato: se l'app si chiude prima, il file risulta ancora da ricevere.
    private func scrivi(_ k: Pacchetto, _ s: StatoCondivisione) throws {
        let fm = FileManager.default, id = k.proprieta.id
        try fm.createDirectory(at: allegati(id), withIntermediateDirectories: true)
        for (n, d) in k.allegati { let u = allegati(id).appending(path: n); if !fm.fileExists(atPath: u.path) { try d.write(to: u, options: .atomic) } }
        if let c = k.casaConnessa, let nuova = CasaConnessa.leggi(c), (try? Data(contentsOf: casaConnessa(id))).flatMap(CasaConnessa.leggi).map({ $0.creato < nuova.creato }) ?? true { try c.write(to: casaConnessa(id), options: .atomic) }
        try Formato.codifica(k.proprieta).write(to: cartella(id).appending(path: "rilievo.json"), options: .atomic)
        try salvaStato(s, di: id)
    }

    /// Dopo un conflitto si tiene ciò che c'è qui: il prossimo invio supera anche la versione scartata.
    public func tieniLaMia(_ k: Pacchetto) throws {
        let id = k.proprieta.id; var s = stato(id)
        guard case .conflitto = k.confronta(con: try apri(id), stato: s), s.autore else { return }
        s.conosce([k.testa.identificativo] + k.testa.catena); s.massimo = max(s.massimo, k.testa.numero); s.attuale?.impronta = nil
        try salvaStato(s, di: id)
    }

    /// Torna del tutto a com'era prima di ricevere una versione, compresi impianti, Wi-Fi e posizione.
    @discardableResult
    public func tornaAPrima(_ revisione: UUID, di id: UUID, adesso: Date = Date()) throws -> Proprieta {
        let quando = Date(timeIntervalSince1970: adesso.timeIntervalSince1970.rounded()); var s = stato(id)
        guard let e = s.prima.first(where: { $0.revisione == revisione }), var v = versioni(id).first(where: { $0.revisione == revisione }) else { throw ErrorePianta.datiAssenti }
        try mettiDaParte(apri(id), &s, ricevendo: nil, quando: quando)
        // Per l'autore è una modifica come le altre. Chi riceve torna alla versione di allora, e quella nuova gli si può riproporre. Con il progetto torna anche il ruolo che si aveva.
        if !e.autore || !s.autore { s.autore = e.autore; s.attuale = e.attuale; s.catena = e.catena }
        v.revisione = UUID(); v.modificata = quando
        try Formato.codifica(v).write(to: cartella(id).appending(path: "rilievo.json"), options: .atomic)
        try salvaStato(s, di: id)
        return v
    }

    /// Un progetto nuovo, di cui si è autori, che ricorda da quale versione viene (R59).
    @discardableResult
    public func copiaMia(_ id: UUID, nome: String, adesso: Date = Date()) throws -> Proprieta {
        var p = try apri(id); let da = stato(id)
        var s = StatoCondivisione(); s.origine = .init(progetto: id, nome: p.nome, numero: da.attuale?.numero, data: da.attuale?.data)
        p.id = UUID(); _ = p.rinomina(nome); p.nordProprio(adesso)
        let r = try salva(p, adesso: adesso); try salvaStato(s, di: r.id)
        return r
    }
}

extension Proprieta {
    /// Il nord arrivato come solo angolo diventa un'indicazione legata a una stanza: così gira con il piano, se lo si gira.
    fileprivate mutating func nordProprio(_ adesso: Date) {
        let angoli = edifici.flatMap(\.piani).map { ($0, $0.orientamento) }
        for e in edifici.indices { for f in edifici[e].piani.indices { edifici[e].piani[f].orientamento = nil } }
        for (f, o) in angoli {
            guard let o, o.suo, nord(su: f.id)?.suo != true, let s = f.stanze.first(where: \.posata) ?? f.stanze.first else { continue }
            nord = (nord ?? []) + [LetturaNord(stanzaID: s.id, verso: Punto(0, 0, -1), azimut: Nord.normale(o.gradi) + (Nord.normale(o.gradi) < 0 ? 360 : 0), errore: min(180, max(0.1, o.errore ?? 5)), creata: Date(timeIntervalSince1970: adesso.timeIntervalSince1970.rounded()), modo: o.errore == nil ? .aMano : .bussola)]
        }
    }
}
