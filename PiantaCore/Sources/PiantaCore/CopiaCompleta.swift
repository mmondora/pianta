import CryptoKit
import Foundation

/// Indice di una copia completa (R52): che cosa deve esserci, per accorgersi se manca o è rovinato qualcosa. Sta in `copia.json`, accanto ai file della proprietà.
public struct CopiaCompleta: Codable, Equatable, Sendable {
    public struct Voce: Codable, Equatable, Sendable { public var percorso: String; public var byte: Int; public var data: Date; public var sha256: String }
    public static let versioneCorrente = 1, nome = "copia.json"
    public var versione = CopiaCompleta.versioneCorrente
    public var proprieta: UUID
    public var creata: Date
    public var file: [Voce]
}

/// Che cosa è arrivato, e che cosa non si è potuto controllare.
public struct Importazione: Sendable {
    public var proprieta: Proprieta
    /// Falso se la copia non aveva l'indice: allora non si può sapere se manca qualcosa.
    public var verificata: Bool
    public var audioMancanti: Int
    /// Copie più vecchie della stessa proprietà, nella cartella scelta e non importate.
    public var piuVecchie = 0
}

public enum ErroreCopia: LocalizedError, Equatable {
    case nessuna, giaPresente(String, copiaPiuRecente: Bool), incompleta(Int), diversa, versioneFutura, cambiata
    public var errorDescription: String? {
        switch self {
        case .nessuna: "In questa cartella non c'è una copia di Pianta."
        case .giaPresente(let n, false): "\(n) è già in questa app. Non ho cambiato niente."
        case .giaPresente(let n, true): "\(n) è già in questa app, ma la copia è più recente. Non ho cambiato niente: la versione più nuova è solo nella copia, conservala."
        case .incompleta(let n): "La copia è incompleta: file mancanti o rovinati \(n). Non ho importato niente."
        case .diversa: "L'indice della copia appartiene a un'altra proprietà. Non ho importato niente."
        case .versioneFutura: "La copia è stata fatta con una versione più recente di Pianta. Aggiorna l'app e riprova."
        case .cambiata: "I dati sono cambiati mentre li copiavo. Riprova fra poco."
        }
    }
}

extension Archivio {
    private static let provvisoria = ".ripristino-"

    private static func impronta(_ u: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: u); defer { try? h.close() }
        var s = SHA256()
        while let d = try autoreleasepool(invoking: { try h.read(upToCount: 4 << 20) }), !d.isEmpty { try Task.checkCancellation(); s.update(data: d) }
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// I file veri di una cartella, con il percorso relativo. Niente collegamenti: potrebbero portare fuori dalla cartella.
    private static func voci(_ c: URL) throws -> [CopiaCompleta.Voce] {
        let fm = FileManager.default
        return try fm.subpathsOfDirectory(atPath: c.path).sorted().compactMap { p in
            guard p != CopiaCompleta.nome, !p.split(separator: "/").contains(where: { $0.hasPrefix(".") }) else { return nil }
            let u = c.appending(path: p), a = try fm.attributesOfItem(atPath: u.path)
            guard a[.type] as? FileAttributeType == .typeRegular else { return nil }
            return .init(percorso: p, byte: (a[.size] as? NSNumber)?.intValue ?? 0, data: a[.modificationDate] as? Date ?? .distantPast, sha256: try impronta(u))
        }
    }

    /// Quanti file di `attesi` mancano o sono diversi in `trovati`.
    private static func diversi(_ attesi: [CopiaCompleta.Voce], _ trovati: [CopiaCompleta.Voce]) -> Int {
        let t = Dictionary(trovati.map { ($0.percorso, $0) }, uniquingKeysWith: { a, _ in a })
        return attesi.filter { t[$0.percorso]?.byte != $0.byte || t[$0.percorso]?.sha256 != $0.sha256 }.count
    }

    private static func copia(_ v: [CopiaCompleta.Voce], da: URL, a: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: a, withIntermediateDirectories: true)
        for x in v {
            try Task.checkCancellation()
            let q = a.appending(path: x.percorso)
            try fm.createDirectory(at: q.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: da.appending(path: x.percorso), to: q)
            // La data conta: le mappe AR più vecchie si riconoscono da quella.
            try fm.setAttributes([.modificationDate: x.data], ofItemAtPath: q.path)
        }
    }

    /// Copia tutto ciò che il telefono conserva di una proprietà: rilievo, versioni, allegati, eliminati. Non è una copia da condividere.
    /// `durante` serve alle prove: qualcosa che accade mentre si copia.
    public func creaCopia(_ id: UUID, in dove: URL, adesso: Date = Date(), durante: () throws -> Void = {}) throws -> URL {
        let fm = FileManager.default, f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        // Ora e inizio dell'identificativo: due case con lo stesso nome, o due copie dello stesso giorno, non si sostituiscono.
        let nome = String(try apri(id).nome.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : " " }.prefix(60)).trimmingCharacters(in: .whitespaces)
        let c = dove.appending(path: "Pianta \(nome.isEmpty ? "copia" : nome) \(f.string(from: adesso)) \(id.uuidString.prefix(8))")
        for _ in 0..<3 {
            if fm.fileExists(atPath: c.path) { try fm.removeItem(at: c) }
            do {
                let v = try Self.voci(cartella(id)); try durante(); try Self.copia(v, da: cartella(id), a: c)
                // Se intanto qualcosa è cambiato si ricomincia: la copia deve essere di un solo momento.
                let adessoQui = try Self.voci(cartella(id))
                guard adessoQui.count == v.count, Self.diversi(v, adessoQui) == 0, Self.diversi(v, try Self.voci(c)) == 0 else { continue }
                _ = try Formato.decodifica(Data(contentsOf: c.appending(path: "rilievo.json")))
                let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys, .prettyPrinted]
                try e.encode(CopiaCompleta(proprieta: id, creata: adesso, file: v)).write(to: c.appending(path: CopiaCompleta.nome), options: .atomic)
                return c
            } catch { try? fm.removeItem(at: c); throw error }
        }
        try? fm.removeItem(at: c); throw ErroreCopia.cambiata
    }

    /// Le copie dentro la cartella scelta: lei stessa, o fino a tre livelli sotto (vale anche la cartella Documenti dell'app copiata dal Mac).
    static func copie(in scelta: URL, livelli: Int = 3) -> [URL] {
        let fm = FileManager.default
        if fm.fileExists(atPath: scelta.appending(path: "rilievo.json").path) || fm.fileExists(atPath: scelta.appending(path: CopiaCompleta.nome).path) { return [scelta] }
        guard livelli > 0 else { return [] }
        let dentro = (try? fm.contentsOfDirectory(at: scelta, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)) ?? []
        return dentro.filter { let r = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]); return r?.isDirectory == true && r?.isSymbolicLink != true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }.flatMap { copie(in: $0, livelli: livelli - 1) }
    }

    /// Importa ciò che c'è nella cartella scelta. Di ogni proprietà solo la copia più recente: se quella non va, lo dice e non ripiega su una più vecchia.
    public func importa(da scelta: URL) -> [Result<Importazione, any Error>] {
        struct Testa: Decodable { let id: UUID; let modificata: Date }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        let viste = Self.copie(in: scelta).map { u -> (u: URL, chiave: String, quando: Date, creata: Date) in
            let i = try? dec.decode(CopiaCompleta.self, from: Data(contentsOf: u.appending(path: CopiaCompleta.nome)))
            let t = try? dec.decode(Testa.self, from: Data(contentsOf: u.appending(path: "rilievo.json")))
            return (u, (i?.proprieta ?? t?.id)?.uuidString ?? u.path, t?.modificata ?? i?.creata ?? .distantPast, i?.creata ?? .distantPast)
        }
        guard !viste.isEmpty else { return [.failure(ErroreCopia.nessuna)] }
        return Dictionary(grouping: viste, by: \.chiave).values.map { $0.sorted { ($0.quando, $0.creata) > ($1.quando, $1.creata) } }
            .sorted { $0[0].u.path < $1[0].u.path }.map { g in Result { var r = try ripristina(g[0].u); r.piuVecchie = g.count - 1; return r } }
    }

    /// Resti di un'importazione interrotta. Da chiamare all'avvio, mai mentre se ne fa una.
    public func togliImportazioniInterrotte() {
        let fm = FileManager.default
        for n in (try? fm.contentsOfDirectory(atPath: radice.path)) ?? [] where n.hasPrefix(Self.provvisoria) { try? fm.removeItem(at: radice.appending(path: n)) }
    }

    /// Riporta nell'app una copia completa. Non sostituisce mai una proprietà che c'è già, e finché tutto non è arrivato e riletto non compare niente.
    @discardableResult
    public func ripristina(_ copia: URL) throws -> Importazione {
        let fm = FileManager.default
        var v = try Self.voci(copia), indice: CopiaCompleta?
        let f = copia.appending(path: CopiaCompleta.nome)
        if fm.fileExists(atPath: f.path) {
            struct Testa: Decodable { let versione: Int }
            let d = try Data(contentsOf: f), dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
            guard let t = try? dec.decode(Testa.self, from: d) else { throw ErroreCopia.incompleta(1) }
            guard t.versione <= CopiaCompleta.versioneCorrente else { throw ErroreCopia.versioneFutura }
            guard let i = try? dec.decode(CopiaCompleta.self, from: d) else { throw ErroreCopia.incompleta(1) }
            let mancano = Self.diversi(i.file, v)
            guard mancano == 0 else { throw ErroreCopia.incompleta(mancano) }
            // Le date originali: passando da AirDrop o da File possono cambiare.
            let date = Dictionary(i.file.map { ($0.percorso, $0.data) }, uniquingKeysWith: { a, _ in a })
            for k in v.indices { if let x = date[v[k].percorso] { v[k].data = x } }
            indice = i
        }
        guard v.contains(where: { $0.percorso == "rilievo.json" }) else { throw indice == nil ? ErroreCopia.nessuna : ErroreCopia.incompleta(1) }
        let p = try Formato.decodifica(Data(contentsOf: copia.appending(path: "rilievo.json")))
        if let i = indice, i.proprieta != p.id { throw ErroreCopia.diversa }
        guard !fm.fileExists(atPath: cartella(p.id).path) else {
            throw ErroreCopia.giaPresente(p.nome, copiaPiuRecente: ((try? apri(p.id))?.modificata).map { p.modificata > $0 } ?? true)
        }
        try fm.createDirectory(at: radice, withIntermediateDirectories: true)
        let t = radice.appending(path: Self.provvisoria + UUID().uuidString); defer { try? fm.removeItem(at: t) }
        try Self.copia(v, da: copia, a: t)
        let persi = Self.diversi(v, try Self.voci(t))
        guard persi == 0 else { throw ErroreCopia.incompleta(persi) }
        let riletta = try Formato.decodifica(Data(contentsOf: t.appending(path: "rilievo.json")))
        try Task.checkCancellation()
        try fm.moveItem(at: t, to: cartella(p.id))
        let audio = riletta.note.compactMap(\.audio).filter { !fm.fileExists(atPath: allegati(p.id).appending(path: $0).path) }.count
        return Importazione(proprieta: riletta, verificata: indice != nil, audioMancanti: audio)
    }
}
