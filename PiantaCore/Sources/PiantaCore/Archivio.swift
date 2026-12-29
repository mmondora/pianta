import Foundation

public enum ErrorePianta: LocalizedError, Equatable {
    case versioneFutura(Int), datiAssenti, proprietaDiversa, conflitto, nonValido(String)
    public var errorDescription: String? {
        switch self {
        case .versioneFutura(let v): "Il rilievo usa il formato \(v), più recente di questa app."
        case .datiAssenti: "Il file non contiene un rilievo di Pianta."
        case .proprietaDiversa: "Il file appartiene a un'altra proprietà."
        case .conflitto: "Il rilievo è cambiato sul telefono dopo l'esportazione."
        case .nonValido(let m): "Rilievo non valido: \(m)"
        }
    }
}

public enum Formato {
    public static func codifica(_ p: Proprieta) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        // Secondi dal 1970: mantiene l'uguaglianza esatta dopo la riapertura.
        e.dateEncodingStrategy = .secondsSince1970
        return try e.encode(p)
    }

    public static func decodifica(_ d: Data) throws -> Proprieta {
        struct Intestazione: Decodable { let versione: Int }
        guard let i = try? JSONDecoder().decode(Intestazione.self, from: d) else { throw ErrorePianta.datiAssenti }
        guard i.versione <= Proprieta.versioneCorrente else { throw ErrorePianta.versioneFutura(i.versione) }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        var p = try dec.decode(Proprieta.self, from: d)
        if p.versione < 2 { migraA2(&p) }
        // Dalla 4 alla 5: solo `wifi`, assente nei rilievi precedenti. Dalla 5 alla 6: solo `percorsoID`, assente nelle misure precedenti. Dalla 6 alla 7: solo `accessPoint`. Dalla 7 alla 8: solo `bandierine` e `esterna`. Dalla 8 alla 9: solo `impianti`. Dalla 9 alla 10: solo `scale`. Dalla 10 alla 11: solo `ruolo` dei muri. Dalla 11 alla 12: solo `nord`. Dalla 12 alla 13: solo `divisaDa` delle stanze. Dalla 13 alla 14: solo `scostamento` delle stanze. Dalla 14 alla 15: solo `spessori` dei piani. Dalla 15 alla 16: solo `orientamento` dei piani, nelle copie condivise. Dalla 16 alla 17: solo `vista` delle superfici. Dalla 17 alla 18: solo `sito` e `confini`. Dalla 18 alla 19: solo `Piano.posto`. Dalla 19 alla 20: solo `Sito.scala`, `Impianto.casa` e tre tipi di impianto. Dalla 20 alla 21: solo `Impianto.indicato` e `Impianto.altezzaTipica`. Dalla 21 alla 22: solo `Impianto.sulTetto`. Dalla 22 alla 23: solo `Impianto.energia` e undici tipi di impianto. Dalla 23 alla 24: solo `Piano.stratigrafie`, `Piano.tramezzi` e `Proprieta.annoCostruzione`. Dalla 24 alla 25: solo `Superficie.infisso`, `Proprieta.tetto`, un ruolo dei muri e sei materiali.
        if p.versione == 3 { migraDa3(&p, d) }
        p.versione = Proprieta.versioneCorrente
        try valida(p)
        return p
    }

    /// La versione 3 conservava solo uno spostamento, senza rotazione.
    private static func migraDa3(_ p: inout Proprieta, _ d: Data) {
        struct Vecchia: Decodable {
            struct E: Decodable { let piani: [F] }; struct F: Decodable { let stanze: [S] }
            struct S: Decodable { let id: UUID; let spostamento: Punto? }
            let edifici: [E]
        }
        guard let v = try? JSONDecoder().decode(Vecchia.self, from: d) else { return }
        let s = Dictionary(v.edifici.flatMap(\.piani).flatMap(\.stanze).map { ($0.id, $0.spostamento) }, uniquingKeysWith: { a, _ in a })
        for e in p.edifici.indices { for f in p.edifici[e].piani.indices { for i in p.edifici[e].piani[f].stanze.indices {
            if let q = s[p.edifici[e].piani[f].stanze[i].id] ?? nil { p.edifici[e].piani[f].stanze[i].collocazione = Trasformata(x: q.x, y: q.y, z: q.z) }
        } } }
    }

    /// Versione 1: una sola misura. Se la superficie era stata corretta, la scansione originale non è nota.
    private static func migraA2(_ p: inout Proprieta) {
        for e in p.edifici.indices { for f in p.edifici[e].piani.indices { for s in p.edifici[e].piani[f].stanze.indices {
            for k in p.edifici[e].piani[f].stanze[s].superfici.indices {
                let x = p.edifici[e].piani[f].stanze[s].superfici[k]
                p.edifici[e].piani[f].stanze[s].superfici[k].scansione = x.provenienza == .osservato ? Misure(larghezza: x.larghezza, altezza: x.altezza) : nil
            }
        } } }
    }

    public static func valida(_ p: Proprieta) throws {
        var visti = Set<UUID>()
        let livelli = p.edifici.flatMap(\.piani)
        var strati: [UUID] = livelli.flatMap { $0.stratigrafie ?? [] }.flatMap { [$0.id] + $0.strati.map(\.id) }
        strati += livelli.flatMap { $0.tramezzi?.strati ?? [] }.map(\.id)
        strati += (p.tetto?.strati ?? []).map(\.id)
        for id in p.edifici.map(\.id) + p.edifici.flatMap(\.piani).map(\.id) + p.stanze.map(\.id)
            + p.stanze.flatMap(\.superfici).map(\.id) + p.stanze.flatMap(\.oggetti).map(\.id) + p.note.map(\.id) + (p.wifi ?? []).map(\.id) + (p.accessPoint ?? []).map(\.id) + (p.bandierine ?? []).map(\.id) + (p.impianti ?? []).map(\.id) + (p.scale ?? []).map(\.id) + (p.nord ?? []).map(\.id) + (p.confini ?? []).map(\.id) + p.edifici.flatMap(\.piani).flatMap({ $0.spessori ?? [] }).map(\.id) + strati {
            guard visti.insert(id).inserted else { throw ErrorePianta.nonValido("identificatore duplicato") }
        }
        for s in p.stanze.flatMap(\.superfici) where !(s.larghezza > 0 && s.altezza > 0 && s.larghezza < 1000 && s.altezza < 1000) {
            throw ErrorePianta.nonValido("dimensioni impossibili")
        }
        for s in p.stanze.flatMap(\.superfici) {
            if let l = s.aMano?.larghezza, l != s.larghezza { throw ErrorePianta.nonValido("misura a mano incoerente") }
            if let a = s.aMano?.altezza, a != s.altezza { throw ErrorePianta.nonValido("misura a mano incoerente") }
        }
        for f in p.edifici.flatMap(\.piani) where !(-100...1000).contains(f.indice) { throw ErrorePianta.nonValido("numero di piano") }
        for m in p.wifi ?? [] {
            guard [m.ricezione, m.invio, m.ritardo, m.ritardoPeggiore].compactMap({ $0 }).allSatisfy({ $0.isFinite && $0 >= 0 }) else { throw ErrorePianta.nonValido("misura Wi-Fi") }
        }
        for b in p.bandierine ?? [] where !((-90...90).contains(b.latitudine) && (-180...180).contains(b.longitudine) && b.errore > 0 && b.errore.isFinite) { throw ErrorePianta.nonValido("coordinate della bandierina") }
        func sullaTerra(_ lat: Double, _ lon: Double) -> Bool { (-90...90).contains(lat) && (-180...180).contains(lon) }
        if let s = p.sito, !(sullaTerra(s.latitudine, s.longitudine) && p.stanze.contains { $0.id == s.stanzaID } && abs(hypot(s.verso.x, s.verso.z) - 1) < 0.01) { throw ErrorePianta.nonValido("posizione della casa") }
        if let k = p.sito?.scala, !Sito.scale.contains(k) { throw ErrorePianta.nonValido("grandezza del disegno") }
        for a in (p.confini ?? []).flatMap(\.angoli) where !(sullaTerra(a.latitudine, a.longitudine) && a.errore > 0 && a.errore.isFinite) { throw ErrorePianta.nonValido("angolo di un confine") }
        for l in p.nord ?? [] where !((0...360).contains(l.azimut) && l.errore > 0 && l.errore <= 180 && abs(hypot(l.verso.x, l.verso.z) - 1) < 0.01) { throw ErrorePianta.nonValido("lettura del nord") }
        guard p.edifici.flatMap(\.piani).flatMap({ $0.spessori ?? [] }).allSatisfy(\.valido) else { throw ErrorePianta.nonValido("spessore di un muro") }
        guard p.edifici.flatMap(\.piani).flatMap({ $0.stratigrafie ?? [] }).allSatisfy(\.valida) else { throw ErrorePianta.nonValido("strati di un muro") }
        guard p.edifici.flatMap(\.piani).compactMap(\.tramezzi).allSatisfy(\.valido) else { throw ErrorePianta.nonValido("tramezzi") }
        guard p.tetto?.valido ?? true else { throw ErrorePianta.nonValido("strati del tetto") }
        guard p.stanze.flatMap(\.superfici).allSatisfy({ s in s.infisso.map { $0.valido && [.porta, .finestra, .apertura].contains(s.tipo) } ?? true }) else { throw ErrorePianta.nonValido("infisso") }
        if let a = p.annoCostruzione, !Proprieta.anniPossibili.contains(a) { throw ErrorePianta.nonValido("anno di costruzione") }
        for o in p.edifici.flatMap(\.piani).compactMap(\.orientamento) where !((-360...360).contains(o.gradi) && (0...180).contains(o.errore ?? 0)) { throw ErrorePianta.nonValido("orientamento") }
        for e in p.edifici { for f in e.piani { if let q = f.posto, q.su == f.id || !e.piani.contains(where: { $0.id == q.su }) { throw ErrorePianta.nonValido("piano di riferimento") } } }
        let piani = Set(p.edifici.flatMap(\.piani).map(\.id))
        for s in p.scale ?? [] {
            guard s.bassoID != s.altoID, piani.contains(s.bassoID), piani.contains(s.altoID) else { throw ErrorePianta.nonValido("piani della scala") }
            guard s.gradini.map(Scala.gradiniPossibili.contains) ?? true, s.alzata.map(Scala.alzatePossibili.contains) ?? true,
                  [s.partenza, s.arrivo].compactMap({ $0 }).allSatisfy({ Scala.larghezze.contains($0.larghezza) }) else { throw ErrorePianta.nonValido("misure della scala") }
        }
        for n in p.note { if let a = n.audio, a.contains("/") || a.contains("..") { throw ErrorePianta.nonValido("percorso audio") } }
    }
}

/// Una cartella per proprietà: rilievo.json, Allegati/, Versioni/. Le scritture sono atomiche.
public struct Archivio: Sendable {
    public let radice: URL
    public init(radice: URL) { self.radice = radice }

    public func cartella(_ id: UUID) -> URL { radice.appending(path: id.uuidString) }
    public func allegati(_ id: UUID) -> URL { cartella(id).appending(path: "Allegati") }
    private func file(_ id: UUID) -> URL { cartella(id).appending(path: "rilievo.json") }

    /// L'elenco dei dispositivi di Home Assistant per questa casa, portato qui dal Mac.
    public func casaConnessa(_ id: UUID) -> URL { cartella(id).appending(path: "casa-connessa.json") }

    public func mappa(_ nome: String, di id: UUID) -> URL { allegati(id).appending(path: "mappa-\(nome).bin") }
    /// Mappa AR valida per una stanza: è nelle sue coordinate di ripresa. Dopo un ripristino l'ultima stanza può essere un'altra.
    public func mappa(di s: Stanza, proprieta id: UUID) -> URL? {
        let sua = mappa(s.id.uuidString, di: id)
        if FileManager.default.fileExists(atPath: sua.path) { return sua }
        if let u = s.divisaDa.map({ mappa($0.uuidString, di: id) }), FileManager.default.fileExists(atPath: u.path) { return u }
        // Fino alla 0.7 c'era una mappa per serie: si riconosce dall'ora, perché veniva scritta subito dopo la stanza.
        let vecchia = mappa(s.riferimento?.uuidString ?? "ar", di: id)
        guard let d = try? vecchia.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, abs(d.timeIntervalSince(s.acquisita)) < 60 else { return nil }
        return vecchia
    }

    /// Salva solo misure Wi-Fi, access point, bandierine, impianti, nord, posizione e confini. Non entrano nelle copie condivise, quindi la revisione resta e il rientro dal browser non va in conflitto.
    public func salvaWifi(_ p: Proprieta) throws {
        var nuova = try apri(p.id)
        nuova.wifi = p.wifi; nuova.accessPoint = p.accessPoint; nuova.bandierine = p.bandierine; nuova.impianti = p.impianti; nuova.nord = p.nord; nuova.sito = p.sito; nuova.confini = p.confini
        try Formato.valida(nuova)
        try Formato.codifica(nuova).write(to: file(p.id), options: .atomic)
    }

    /// Salva con una nuova revisione; la versione precedente resta in Versioni/.
    @discardableResult
    public func salva(_ p: Proprieta, adesso: Date = Date()) throws -> Proprieta {
        var nuova = p
        nuova.revisione = UUID()
        nuova.modificata = Date(timeIntervalSince1970: adesso.timeIntervalSince1970.rounded())
        try Formato.valida(nuova)
        let fm = FileManager.default, versioni = cartella(p.id).appending(path: "Versioni")
        try fm.createDirectory(at: versioni, withIntermediateDirectories: true)
        try fm.createDirectory(at: allegati(p.id), withIntermediateDirectories: true)
        if fm.fileExists(atPath: file(p.id).path) {
            let vecchia = try apri(p.id)
            let copia = versioni.appending(path: "\(Int(vecchia.modificata.timeIntervalSince1970))-\(vecchia.revisione).json")
            if !fm.fileExists(atPath: copia.path) { try fm.copyItem(at: file(p.id), to: copia) }
        }
        try Formato.codifica(nuova).write(to: file(p.id), options: .atomic)
        return nuova
    }

    public func apri(_ id: UUID) throws -> Proprieta { try Formato.decodifica(Data(contentsOf: file(id))) }

    private func fileCestino(_ id: UUID) -> URL { cartella(id).appending(path: "eliminati.json") }
    private struct Cestino: Codable { var versione = 1; var eliminati: [Eliminato] }
    /// Ciò che è stato eliminato e si può recuperare, dal più recente. Resta sul telefono.
    public func cestino(_ id: UUID) throws -> [Eliminato] {
        guard FileManager.default.fileExists(atPath: fileCestino(id).path) else { return [] }
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        let c = try d.decode(Cestino.self, from: Data(contentsOf: fileCestino(id)))
        guard c.versione == 1 else { throw ErrorePianta.versioneFutura(c.versione) }
        return c.eliminati
    }
    private func daParte(_ id: UUID) -> URL { cartella(id).appending(path: "eliminati-illeggibili.json") }
    /// Come `cestino`, ma un file illeggibile si mette da parte: non deve impedire di eliminare altro. `illeggibile` resta vero finché non si svuota.
    public func cestinoOSgombra(_ id: UUID) -> (eliminati: [Eliminato], illeggibile: Bool) {
        let fm = FileManager.default
        do { return (try cestino(id), fm.fileExists(atPath: daParte(id).path)) } catch {
            if fm.fileExists(atPath: daParte(id).path) { _ = try? fm.replaceItemAt(daParte(id), withItemAt: fileCestino(id)) } else { try? fm.moveItem(at: fileCestino(id), to: daParte(id)) }
            return ([], true)
        }
    }
    /// Cancella dal telefono gli eliminati, anche quelli illeggibili.
    public func svuotaCestino(_ id: UUID) throws {
        for u in [fileCestino(id), daParte(id)] where FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }
    }
    public func salvaCestino(_ v: [Eliminato], di id: UUID) throws {
        if v.isEmpty { if FileManager.default.fileExists(atPath: fileCestino(id).path) { try FileManager.default.removeItem(at: fileCestino(id)) }; return }
        let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = .sortedKeys
        try e.encode(Cestino(eliminati: v)).write(to: fileCestino(id), options: .atomic)
    }

    /// Versioni precedenti leggibili, dalla più recente.
    public func versioni(_ id: UUID) -> [Proprieta] {
        let d = cartella(id).appending(path: "Versioni")
        let nomi = (try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? []
        return nomi.compactMap { try? Formato.decodifica(Data(contentsOf: d.appending(path: $0))) }
            .filter { $0.id == id }.sorted { $0.modificata > $1.modificata }
    }

    /// Le proprietà illeggibili vengono segnalate, non nascoste.
    public func elenco() throws -> (proprieta: [Proprieta], illeggibili: [String]) {
        guard FileManager.default.fileExists(atPath: radice.path) else { return ([], []) }
        var ok: [Proprieta] = [], ko: [String] = []
        for nome in try FileManager.default.contentsOfDirectory(atPath: radice.path) {
            guard let id = UUID(uuidString: nome) else { continue }
            do { ok.append(try apri(id)) } catch { ko.append(nome) }
        }
        return (ok.sorted { $0.modificata > $1.modificata }, ko)
    }
}
