import Foundation

/// Il piano è dove l'ha messo l'utente rispetto a un altro: vale più di bussola, muri e scale, e i due si muovono insieme (R32).
public struct PostoPiano: Codable, Sendable, Equatable {
    public var su: UUID
    public var creato: Date
    public init(su: UUID, creato: Date) { self.su = su; self.creato = creato }
}

/// Due bordi da far coincidere: uno del piano che si muove, uno di quello che resta fermo.
public struct Accosto: Sendable, Equatable {
    /// Raddrizza il piano se serve e lo porta sul bordo fermo.
    public let mossa: Trasformata
    /// Vero se i due bordi sono le facce opposte di uno stesso muro: fra loro c'è il suo spessore.
    public let opposti: Bool
}

extension Piano {
    /// Porta il bordo `muro` di questo piano su un bordo dell'altro. Nil se i due non sono quasi paralleli.
    /// `lungo`: la perpendicolare al bordo già allineato prima. Il piano allora scorre lungo quello, anche se i muri non sono in squadra, e non gira più.
    /// Senza, il primo bordo raddrizza anche il piano di quei pochi gradi che mancano.
    public func accosta(_ muro: UUID, a suo: UUID, di altro: Piano, spessore: Double = 0, lungo: Punto? = nil) -> Accosto? {
        guard let m = facce.first(where: { $0.id == muro }), let n = altro.facce.first(where: { $0.id == suo }) else { return nil }
        let c = m.interno.x * n.interno.x + m.interno.z * n.interno.z, i = n.interno
        guard abs(c) > cos(12 * .pi / 180) else { return nil }
        // Distanza lungo la perpendicolare al bordo fermo. Se guardano da parti opposte, il mio sta dall'altra parte del muro.
        let d = (n.medio.x - m.medio.x) * i.x + (n.medio.z - m.medio.z) * i.z - (c < 0 ? spessore : 0)
        // Quasi parallelo al bordo di prima: è un'altra scelta nella stessa direzione, non una seconda.
        if let l = lungo, abs(l.x * i.x + l.z * i.z) < 0.7 {
            let u = Punto(-l.z, 0, l.x), k = d / (u.x * i.x + u.z * i.z)
            return Accosto(mossa: Trasformata(x: u.x * k, z: u.z * k), opposti: c < 0)
        }
        var gira = Trasformata.identita
        // Un muro corto non dice com'è girato il piano.
        if min(m.superficie.larghezza, n.superficie.larghezza) >= 1 {
            let k = c < 0 ? -1.0 : 1, a = Nord.normale((atan2(-i.z * k, i.x * k) - atan2(-m.interno.z, m.interno.x)) * 180 / .pi)
            if abs(a) > 0.05 { gira = .rotazione(a * .pi / 180, attorno: m.medio) }
        }
        return Accosto(mossa: Trasformata(x: i.x * d, z: i.z * d).componi(gira), opposti: c < 0)
    }

    /// Lo spessore di un muro come lo si conosce su questo piano, misurato o stimato. Nil se non se ne sa nulla.
    public func spessoreNoto(_ faccia: UUID) -> Double? {
        guard let m = muriMaestri.first(where: { $0.facce.contains(faccia) }) else { return nil }
        guard let i = indicato(per: m) else { return m.spessore }
        if let a = i.minimo, let b = i.massimo { return (a + b) / 2 }
        return i.minimo ?? i.massimo ?? m.spessore
    }
}

extension Proprieta {
    /// I piani che si muovono insieme a questo, lui compreso.
    public func legati(a id: UUID) -> Set<UUID> {
        guard let e = edifici.first(where: { $0.piani.contains { $0.id == id } }) else { return [id] }
        let ci = Set(e.piani.map(\.id)), coppie = e.piani.compactMap { f in f.posto.flatMap { ci.contains($0.su) ? (f.id, $0.su) : nil } }
        var r: Set<UUID> = [id]
        while true {
            let n = coppie.filter { r.contains($0.0) != r.contains($0.1) }.flatMap { [$0.0, $0.1] }
            if n.isEmpty { return r }
            r.formUnion(n)
        }
    }

    /// Mette un piano dove dice l'utente, rispetto a `su`. I piani messi su di lui lo seguono.
    @discardableResult
    public mutating func collocaPiano(_ id: UUID, _ t: Trasformata, su: UUID, adesso: Date = Date()) -> Bool {
        guard id != su, let e = edifici.first(where: { $0.piani.contains { $0.id == id } }), e.piani.contains(where: { $0.id == su }) else { return false }
        spostaPiano(id, t)
        // Anche senza muoverlo, dire che è giusto così lo conferma. Se solo una parte è da sistemare, quella resta tale.
        for i in edifici.indices { for f in edifici[i].piani.indices where edifici[i].piani[f].id == id && !edifici[i].piani[f].stanze.contains(where: \.posata) {
            for s in edifici[i].piani[f].stanze.indices {
                for k in edifici[i].piani[f].stanze[s].superfici.indices where edifici[i].piani[f].stanze[s].superfici[k].provenienza == .ipotizzato { edifici[i].piani[f].stanze[s].superfici[k].provenienza = .dichiarato }
                for k in edifici[i].piani[f].stanze[s].oggetti.indices where edifici[i].piani[f].stanze[s].oggetti[k].provenienza == .ipotizzato { edifici[i].piani[f].stanze[s].oggetti[k].provenienza = .dichiarato }
            }
        } }
        segnaPosto(id, su: su, trascinando: t, adesso: adesso)
        return true
    }

    /// Il piano è già stato mosso di `t`: ricorda rispetto a quale l'utente l'ha messo e porta con sé quelli che gli stanno sopra. Con `su` nil torna a decidere l'app.
    public mutating func segnaPosto(_ id: UUID, su: UUID?, trascinando t: Trasformata = .identita, adesso: Date = Date()) {
        guard let e = edifici.firstIndex(where: { $0.piani.contains { $0.id == id } }), id != su else { return }
        // Se finora era l'altro a dipendere da questo, vale l'indicazione nuova: due piani non si reggono a vicenda.
        var x = su, visti: Set<UUID> = []
        while let y = x, visti.insert(y).inserted, let i = edifici[e].piani.firstIndex(where: { $0.id == y }) {
            if edifici[e].piani[i].posto?.su == id { edifici[e].piani[i].posto = nil }
            x = edifici[e].piani[i].posto?.su
        }
        if t != .identita {
            var seguono: Set<UUID> = [id]
            while case let n = edifici[e].piani.filter({ f in !seguono.contains(f.id) && f.posto.map { seguono.contains($0.su) } == true }).map(\.id), !n.isEmpty { seguono.formUnion(n) }
            for f in seguono where f != id { spostaPiano(f, t) }
        }
        guard let i = edifici[e].piani.firstIndex(where: { $0.id == id }) else { return }
        edifici[e].piani[i].posto = su.map { PostoPiano(su: $0, creato: Date(timeIntervalSince1970: adesso.timeIntervalSince1970.rounded())) }
    }

    /// Un piano svuotato o eliminato non dice più dove sta: rifacendolo, le coordinate sono altre.
    mutating func pulisciPosti() {
        for e in edifici.indices {
            let pieni = Set(edifici[e].piani.filter { !$0.stanze.isEmpty }.map(\.id))
            for f in edifici[e].piani.indices { if let p = edifici[e].piani[f].posto, !pieni.contains(p.su) || !pieni.contains(edifici[e].piani[f].id) { edifici[e].piani[f].posto = nil } }
        }
    }

    /// Tornato un piano da una versione, valgono i legami di allora fra piani che da allora non si sono mossi.
    mutating func riportaPosti(da v: Proprieta) {
        let allora = Dictionary(v.edifici.flatMap(\.piani).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), ora = Dictionary(edifici.flatMap(\.piani).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func fermo(_ id: UUID) -> Bool {
            guard let a = allora[id], let b = ora[id] else { return false }
            let sue = Dictionary(a.stanze.map { ($0.id, $0.collocazione ?? .identita) }, uniquingKeysWith: { a, _ in a })
            let comuni = b.stanze.filter { sue[$0.id] != nil }
            return !comuni.isEmpty && comuni.allSatisfy { zip(sue[$0.id]!.m, ($0.collocazione ?? .identita).m).allSatisfy { abs($0 - $1) < 1e-6 } }
        }
        for e in edifici.indices { for f in edifici[e].piani.indices where edifici[e].piani[f].posto == nil {
            let id = edifici[e].piani[f].id
            if let p = allora[id]?.posto, fermo(id), fermo(p.su), !legati(a: id).contains(p.su) { edifici[e].piani[f].posto = p }
        } }
    }
}
