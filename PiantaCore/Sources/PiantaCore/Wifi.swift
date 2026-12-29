import Foundation

/// Prova fra telefono e un computer della rete locale, in un punto indicato dall'utente. Non misura la potenza del segnale.
public struct MisuraWifi: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var pianoID: UUID
    /// La stanza che contiene il punto: se viene spostata, il punto la segue.
    public var stanzaID: UUID?
    public var posizione: Punto
    public var creata: Date
    /// Megabit al secondo. Senza ricezione il Wi-Fi non c'era: segnato dall'utente o, con `percorsoID`, rilevato camminando.
    public var ricezione, invio: Double?
    /// Millisecondi, andata e ritorno: mediana e valore superato da una prova su venti.
    public var ritardo, ritardoPeggiore: Double?
    /// Nome del computer usato: misure con computer diversi non si confrontano.
    public var computer: String?
    /// Uguale per i punti di una stessa camminata, con posizione presa dalla fotocamera. Assente per i punti toccati a mano.
    public var percorsoID: UUID?

    public init(id: UUID = UUID(), pianoID: UUID, stanzaID: UUID? = nil, posizione: Punto, creata: Date, ricezione: Double? = nil,
                invio: Double? = nil, ritardo: Double? = nil, ritardoPeggiore: Double? = nil, computer: String? = nil, percorsoID: UUID? = nil) {
        self.id = id; self.pianoID = pianoID; self.stanzaID = stanzaID; self.posizione = posizione; self.creata = creata
        self.ricezione = ricezione; self.invio = invio; self.ritardo = ritardo; self.ritardoPeggiore = ritardoPeggiore; self.computer = computer; self.percorsoID = percorsoID
    }

    public enum Giudizio: String, Sendable, CaseIterable { case buono, medio, debole, assente }
    /// Soglie pratiche scelte per Pianta, non uno standard. Conta il valore peggiore fra quelli misurati: camminando c'è solo la ricezione.
    public var giudizio: Giudizio {
        guard let r = ricezione else { return .assente }
        let i = invio ?? .infinity, t = ritardo ?? 0
        if r >= 50 && i >= 25 && t <= 20 { return .buono }
        return r >= 25 && i >= 10 && t <= 60 ? .medio : .debole
    }

    /// Megabit al secondo dai byte totali visti nel tempo. I primi istanti non contano: la connessione sta accelerando.
    /// `fine` comprende un eventuale blocco dopo l'ultimo dato.
    public static func velocita(_ c: [(t: Double, byte: Int)], fine: Double, avvio: Double = 0.8) -> Double {
        guard let ultimo = c.last else { return 0 }
        let base = c.last { $0.t <= avvio } ?? (t: 0, byte: 0), durata = fine - base.t
        return durata > 0 ? Double(ultimo.byte - base.byte) * 8 / durata / 1_000_000 : 0
    }

    /// Nome o indirizzo di una rete di casa. Le prove non devono mai uscire su Internet.
    public static func indirizzoLocale(_ s: String) -> Bool {
        let s = s.lowercased()
        guard !s.isEmpty, !s.contains(where: { $0.isWhitespace || $0 == "/" }) else { return false }
        if s.contains(":") { return s.hasPrefix("fe80:") || s.hasPrefix("fc") || s.hasPrefix("fd") || s == "::1" }
        let n = s.split(separator: ".", omittingEmptySubsequences: false)
        if n.count == 1 { return Int(s) == nil }
        if s.hasSuffix(".local") || s.hasSuffix(".fritz.box") { return true }
        let v = n.compactMap { UInt8($0) }
        guard n.count == 4, v.count == 4 else { return false }
        return v[0] == 10 || v[0] == 127 || (v[0] == 192 && v[1] == 168) || (v[0] == 172 && (16...31).contains(v[1])) || (v[0] == 169 && v[1] == 254)
    }

    public static func percentile(_ v: [Double], _ q: Double) -> Double? {
        let s = v.sorted()
        return s.isEmpty ? nil : s[min(s.count - 1, Int((Double(s.count) * q).rounded(.down)))]
    }
}

extension Stanza {
    /// Falso finché la posizione rispetto alle altre stanze è solo provvisoria.
    public var posata: Bool { !superfici.contains { $0.provenienza == .ipotizzato } }

    /// Distanza in pianta dalla parete più vicina.
    func distanzaMuri(_ p: Punto) -> Double {
        superfici.filter { $0.tipo != .pavimento }.map { x in
            let (a, b) = Geometria.base(x), dx = b.x - a.x, dz = b.z - a.z, l = dx * dx + dz * dz
            let t = l > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.z - a.z) * dz) / l)) : 0
            return hypot(a.x + t * dx - p.x, a.z + t * dz - p.z)
        }.min() ?? .infinity
    }
}

extension Piano {
    /// Stanza che contiene il punto, in pianta.
    public func stanza(in p: Punto) -> Stanza? {
        stanze.first { $0.superfici.contains { $0.tipo == .pavimento && Geometria.contiene(Geometria.contorno($0), p) } }
    }
    /// Come sopra; sulla soglia, fuori o dove manca il pavimento vale la stanza con il muro più vicino.
    public func stanza(vicina p: Punto) -> Stanza? { stanza(in: p) ?? stanze.min { $0.distanzaMuri(p) < $1.distanzaMuri(p) } }
    /// Stanza a cui attribuire una misura: chi è sul terrazzo o nel corridoio non scansionato non conta per quella accanto.
    public func stanza(misurata p: Punto) -> Stanza? {
        if let s = stanza(in: p) { return s }
        // Sulla soglia si tollera lo spessore del muro; senza pavimento rilevato non si può sapere se il punto è dentro.
        return stanze.filter { s in s.distanzaMuri(p) < (s.superfici.contains { $0.tipo == .pavimento } ? 0.3 : 1.5) }.min { $0.distanzaMuri(p) < $1.distanzaMuri(p) }
    }
}

/// Trasforma una camminata in punti misurati: byte ricevuti fra due posizioni, assegnati al punto di mezzo.
public struct RaccoltaWifi: Sendable {
    /// `muta`: il Wi-Fi c'è ma il computer non risponde. Può essere un segnale troppo debole oppure il computer spento.
    public enum Rete: Sendable { case attiva, muta, assente }
    public struct Tratto: Sendable, Equatable { public let posizione: Punto; public let ricezione: Double? }

    public static let passo = 0.8, durata = 1.0
    private var inizio: (t: Double, byte: Int, p: Punto, rete: Rete)?
    private var ultimo: (t: Double, p: Punto)?
    /// Tratti senza risposta: valgono zero solo se poi il computer torna a rispondere.
    public private(set) var sospesi: [Tratto] = []

    public init() {}

    /// Posizione nil: non è nota, il tratto in corso si scarta. Restituisce i tratti da salvare.
    public mutating func campione(t: Double, byte: Int, p: Punto?, rete: Rete) -> [Tratto] {
        guard let p else { inizio = nil; ultimo = nil; return [] }
        defer { ultimo = (t, p) }
        // Più veloce di una corsa: è una correzione della posizione, non un passo.
        if let u = ultimo, distanza(u.p, p) > 0.3 + 3 * (t - u.t) { inizio = nil }
        guard let i = inizio, i.rete == rete else { inizio = (t, byte, p, rete); return [] }
        guard t - i.t >= Self.durata, distanza(i.p, p) >= Self.passo else { return [] }
        inizio = (t, byte, p, rete)
        let mezzo = Punto((i.p.x + p.x) / 2, p.y, (i.p.z + p.z) / 2)
        switch rete {
        case .muta: sospesi.append(Tratto(posizione: mezzo, ricezione: 0)); return []
        case .assente: return [Tratto(posizione: mezzo, ricezione: nil)]
        case .attiva:
            // Nemmeno un byte: non è ancora chiaro se la causa è il Wi-Fi o il computer.
            if byte == i.byte { sospesi.append(Tratto(posizione: mezzo, ricezione: 0)); return [] }
            defer { sospesi = [] }
            return sospesi + [Tratto(posizione: mezzo, ricezione: Double(byte - i.byte) * 8 / (t - i.t) / 1_000_000)]
        }
    }

    private func distanza(_ a: Punto, _ b: Punto) -> Double { hypot(a.x - b.x, a.z - b.z) }
}

extension Allineamento {
    /// Dalle coordinate della fotocamera a quelle della pianta, note due posizioni in entrambe.
    /// Nil se i punti sono troppo vicini o le due distanze non si somigliano: uno dei tocchi è sbagliato.
    public static func daDuePunti(fotocamera a: Punto, _ b: Punto, pianta A: Punto, _ B: Punto) -> Trasformata? {
        let d = hypot(b.x - a.x, b.z - a.z), D = hypot(B.x - A.x, B.z - A.z)
        // Con punti vicini un dito impreciso diventa una rotazione di molti gradi.
        guard d >= 3, D >= 3, abs(d - D) <= max(0.5, 0.15 * d) else { return nil }
        let giro = Trasformata(rotazioneY: atan2(b.z - a.z, b.x - a.x) - atan2(B.z - A.z, B.x - A.x))
        // L'errore dei tocchi si divide fra i due punti.
        let m = giro.applica(Punto((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2))
        return Trasformata(x: (A.x + B.x) / 2 - m.x, y: (A.y + B.y) / 2 - m.y, z: (A.z + B.z) / 2 - m.z).componi(giro)
    }
}

/// Punto in cui l'utente ha indicato un access point o un ripetitore.
public struct AccessPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var pianoID: UUID
    public var stanzaID: UUID?
    public var posizione: Punto
    public var nome: String
    public init(id: UUID = UUID(), pianoID: UUID, stanzaID: UUID? = nil, posizione: Punto, nome: String) {
        self.id = id; self.pianoID = pianoID; self.stanzaID = stanzaID; self.posizione = posizione; self.nome = nome
    }
}

/// I punti di una stessa camminata.
public struct CamminataWifi: Sendable, Identifiable {
    public let id: UUID
    public let misure: [MisuraWifi]
    public var inizio: Date { misure.map(\.creata).min() ?? .distantPast }
    /// Dalla più recente.
    public static func elenco(_ m: [MisuraWifi]) -> [CamminataWifi] {
        Dictionary(grouping: m.filter { $0.percorsoID != nil }) { $0.percorsoID! }.map { CamminataWifi(id: $0.key, misure: $0.value) }.sorted { $0.inizio > $1.inizio }
    }
}

/// Ricezione in una stanza. Dove il Wi-Fi manca vale zero.
public struct RiepilogoWifi: Sendable, Equatable {
    public let tipico, minimo: Double
    public let punti: Int
    /// Quello di mezzo fra i punti, dal peggiore: tiene conto anche di invio, ritardo e assenza.
    public let giudizio: MisuraWifi.Giudizio
    public static let minimoPunti = 5

    /// La stanza si ricava dalla posizione. I punti fuori da tutte le stanze non compaiono.
    public static func perStanza(_ m: [MisuraWifi], in piano: Piano) -> [UUID: RiepilogoWifi] {
        let ordine: [MisuraWifi.Giudizio] = [.assente, .debole, .medio, .buono]
        var gruppi: [UUID: [MisuraWifi]] = [:]
        for x in m { if let s = piano.stanza(misurata: x.posizione) { gruppi[s.id, default: []].append(x) } }
        return gruppi.mapValues { x in
            let v = x.map { $0.ricezione ?? 0 }.sorted(), n = v.count / 2
            let g = x.map { ordine.firstIndex(of: $0.giudizio)! }.sorted()
            return RiepilogoWifi(tipico: v.count % 2 == 1 ? v[n] : (v[n - 1] + v[n]) / 2, minimo: v[0], punti: v.count, giudizio: ordine[g[(g.count - 1) / 2]])
        }
    }

    public enum Esito: Sendable { case migliore, peggiore, uguale, pochiPunti }
    /// Due camminate non passano mai dagli stessi punti: conta solo una differenza netta.
    public static func esito(prima a: RiepilogoWifi, dopo b: RiepilogoWifi) -> Esito {
        guard a.punti >= minimoPunti, b.punti >= minimoPunti else { return .pochiPunti }
        let d = b.tipico - a.tipico
        guard abs(d) >= max(10, 0.2 * max(a.tipico, b.tipico)) else { return .uguale }
        return d > 0 ? .migliore : .peggiore
    }
}

extension Proprieta {
    /// Ripristinando una versione, misure, access point, bandierine, impianti, scale, nord, spessori e note nuove restano quelli attuali e seguono le stanze dove si trovavano allora.
    public func conRete(di attuale: Proprieta) -> Proprieta {
        var r = self
        let piani = Set(edifici.flatMap(\.piani).map(\.id)), oggi = Dictionary(uniqueKeysWithValues: attuale.stanze.map { ($0.id, $0) }), allora = Dictionary(uniqueKeysWithValues: stanze.map { ($0.id, $0) })
        // Una stanza ricavata da una divisione successiva era parte di quella di partenza.
        func era(_ id: UUID) -> Stanza? { allora[id] ?? oggi[id]?.divisaDa.flatMap { allora[$0] } }
        func porta(_ p: Punto, _ id: UUID?) -> Punto {
            guard let id, let a = oggi[id], let b = era(id) else { return p }
            return (b.collocazione ?? .identita).applica((a.collocazione ?? .identita).inversa.applica(p))
        }
        // Con una stanza eliminata torna anche ciò che conteneva, dov'era in questa versione.
        func tornata(_ id: UUID?) -> Bool { id.map { allora[$0] != nil && oggi[$0] == nil } ?? false }
        let suoWifi = Dictionary((wifi ?? []).filter { tornata($0.stanzaID) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let suoiPunti = Dictionary((accessPoint ?? []).filter { tornata($0.stanzaID) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let suoiImpianti = Dictionary((impianti ?? []).filter { tornata($0.segue) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        /// La stanza, o una parte di quella acquisita, oggi non c'è più.
        func ridotta(_ id: UUID) -> Bool {
            guard let s = allora[id] else { return false }
            let r = s.divisaDa ?? id
            return oggi[id] == nil || (stanze + attuale.stanze).contains { ($0.divisaDa ?? $0.id) == r && $0.divisaDa != nil }
        }
        let w = (attuale.wifi ?? []).filter { piani.contains($0.pianoID) }.map { var m = $0; if let v = suoWifi[m.id] { m.stanzaID = v.stanzaID; m.posizione = v.posizione; return m }; m.posizione = porta(m.posizione, m.stanzaID); return m }
        let a = (attuale.accessPoint ?? []).filter { piani.contains($0.pianoID) }.map { var m = $0; if let v = suoiPunti[m.id] { m.stanzaID = v.stanzaID; m.posizione = v.posizione; return m }; m.posizione = porta(m.posizione, m.stanzaID); return m }
        r.wifi = w.isEmpty ? nil : w; r.accessPoint = a.isEmpty ? nil : a
        let i = (attuale.impianti ?? []).filter { piani.contains($0.pianoID) }.map { var m = $0; if let v = suoiImpianti[m.id] { m.stanzaID = v.stanzaID; m.riferimentoID = v.riferimentoID; m.superficieID = v.superficieID; m.posizione = v.posizione; return m }; m.posizione = porta(m.posizione, m.segue); return m }
        r.impianti = i.isEmpty ? nil : i
        func porta(_ c: Scala.Capo?) -> Scala.Capo? {
            guard var c, let a = oggi[c.stanzaID], let b = era(c.stanzaID) else { return nil }
            c.muovi((b.collocazione ?? .identita).componi((a.collocazione ?? .identita).inversa)); return c
        }
        let s = (attuale.scale ?? []).filter { piani.contains($0.bassoID) && piani.contains($0.altoID) }.map { var s = $0; s.partenza = porta(s.partenza); s.arrivo = porta(s.arrivo)
            // Un capo perso eliminando la sua stanza torna con lei.
            let sua = scale?.first { v in v.id == s.id }
            if s.partenza == nil, let c = sua?.partenza, ridotta(c.stanzaID) { s.partenza = c }
            if s.arrivo == nil, let c = sua?.arrivo, ridotta(c.stanzaID) { s.arrivo = c }
            return s }
        r.scale = s.isEmpty ? nil : s
        var n = (attuale.nord ?? []).compactMap { l -> LetturaNord? in
            guard let a = oggi[l.stanzaID], let b = era(l.stanzaID) else { return nil }
            var l = l; l.verso = (b.collocazione ?? .identita).componi((a.collocazione ?? .identita).inversa).ruota(l.verso); l.stanzaID = b.id; return l
        }
        // Una stanza che torna con questa versione riporta le sue letture, perse con un ripristino precedente.
        n += (nord ?? []).filter { l in oggi[l.stanzaID] == nil && allora[l.stanzaID] != nil && !n.contains { $0.id == l.id } }
        r.nord = n.isEmpty ? nil : n
        r.bandierine = attuale.bandierine?.map { b in
            var b = b
            // Tornando a una versione che ha la stanza, la bandierina ritrova il legame perso con un ripristino precedente.
            if b.posizione == nil, let v = bandierine?.first(where: { $0.id == b.id }), let id = v.stanzaID, allora[id] != nil { b.posizione = v.posizione; b.stanzaID = id; return b }
            if let id = b.stanzaID, era(id) == nil { b.posizione = nil; b.stanzaID = nil } else { b.posizione = b.posizione.map { porta($0, b.stanzaID) }; b.stanzaID = b.stanzaID.flatMap { era($0)?.id } }
            return b
        }
        // I confini sono coordinate: non dipendono dalle stanze. La casa resta dove l'utente l'ha messa, se c'è ancora la stanza a cui era legata.
        r.confini = attuale.confini; r.annoCostruzione = attuale.annoCostruzione; r.tetto = attuale.tetto
        // Come sono fatti gli infissi non dipende dalla versione: vale ciò che si sa oggi.
        let aperture = Dictionary(attuale.stanze.flatMap(\.superfici).map { ($0.id, $0.infisso) }, uniquingKeysWith: { a, _ in a })
        for e in r.edifici.indices { for f in r.edifici[e].piani.indices { for s in r.edifici[e].piani[f].stanze.indices { for k in r.edifici[e].piani[f].stanze[s].superfici.indices {
            if let i = aperture[r.edifici[e].piani[f].stanze[s].superfici[k].id] { r.edifici[e].piani[f].stanze[s].superfici[k].infisso = i }
        } } } }
        // Se quella stanza allora non c'era, fa da guida un'altra dello stesso piano. Una posizione vecchia non torna mai al posto di quella di oggi.
        if var s = attuale.sito {
            let f = attuale.edifici.flatMap(\.piani).first { $0.stanze.contains { $0.id == s.stanzaID } }, guida = era(s.stanzaID) != nil ? s.stanzaID : f?.stanze.first { era($0.id) != nil }?.id
            if let g = guida, let a = oggi[g], let b = era(g) { let t = (b.collocazione ?? .identita).componi((a.collocazione ?? .identita).inversa); s.posizione = t.applica(s.posizione); s.verso = t.ruota(s.verso); s.stanzaID = b.id }
            r.sito = s; if guida == nil, let f { r.riaggancia(piano: f.id) }
        }
        // Le note aggiunte dopo questa versione non si perdono.
        let gia = Set(note.map(\.id)), nuove = attuale.note.filter { !gia.contains($0.id) }.map { n -> Nota in
            var n = n
            guard let id = n.stanzaID, let a = oggi[id], let b = era(id) else { n.stanzaID = nil; n.superficieID = nil; return n }
            n.posizione = n.posizione.map { porta($0, id) }
            n.direzione = n.direzione.map { (b.collocazione ?? .identita).componi((a.collocazione ?? .identita).inversa).ruota($0) }
            return n
        }
        r.note += nuove
        // Nemmeno gli spessori: vale l'indicazione di oggi, e quelle di una stanza eliminata tornano con lei.
        for e in r.edifici.indices { for f in r.edifici[e].piani.indices {
            guard let ora = attuale.edifici.flatMap(\.piani).first(where: { $0.id == r.edifici[e].piani[f].id }) else { continue }
            let suoi = (ora.spessori ?? []).compactMap { $0.riportato(da: ora.stanze, su: r.edifici[e].piani[f].stanze) }, presi = Set(suoi.flatMap(\.facce))
            let t = (r.edifici[e].piani[f].spessori ?? []).filter { presi.isDisjoint(with: $0.facce) } + suoi
            r.edifici[e].piani[f].spessori = t.isEmpty ? nil : t
            r.edifici[e].piani[f].tramezzi = ora.tramezzi
            let strati = (ora.stratigrafie ?? []).compactMap { $0.riportata(da: ora.stanze, su: r.edifici[e].piani[f].stanze) }, prese = Set(strati.flatMap(\.facce))
            let u = (r.edifici[e].piani[f].stratigrafie ?? []).filter { prese.isDisjoint(with: $0.facce) } + strati
            r.edifici[e].piani[f].stratigrafie = u.isEmpty ? nil : u
        } }
        // Dove la divisione delle stanze è cambiata, ogni cosa passa all'ambiente che occupa in questa versione.
        for s in attuale.stanze {
            let radice = s.divisaDa ?? s.id, qui = stanze.filter { $0.id == radice || $0.divisaDa == radice }, ora = attuale.stanze.filter { $0.id == radice || $0.divisaDa == radice }
            if !qui.isEmpty, Set(qui.map(\.id)) != Set(ora.map(\.id)) {
                // I muri di oggi, riportati dov'era la stanza in questa versione.
                var muri = s; if let b = era(s.id) { Allineamento.colloca(&muri, (b.collocazione ?? .identita).componi((s.collocazione ?? .identita).inversa), come: nil) }
                r.riassegna(s.id, a: qui, muriDi: muri)
            }
        }
        let ids = Set(nuove.map(\.id)), valide = Set(r.stanze.map(\.id)), facce = Set(r.stanze.flatMap(\.superfici).map(\.id))
        for n in r.note.indices where ids.contains(r.note[n].id) {
            if let s = r.note[n].stanzaID, !valide.contains(s) { r.note[n].stanzaID = nil }
            if let s = r.note[n].superficieID, !facce.contains(s) { r.note[n].superficieID = nil }
        }
        return r
    }
}
