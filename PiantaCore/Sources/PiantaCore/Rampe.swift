import Foundation

/// Una rampa riconosciuta dalla scansione: i due bordi corti e di quanto sale.
/// La scansione non dice da che parte si sale: lo indica l'utente.
public struct Rampa: Sendable, Equatable, Identifiable {
    /// L'oggetto da cui viene.
    public let id: UUID
    public let stanzaID: UUID
    /// I due capi, ciascuno con i due estremi del bordo.
    public let capi: [[Punto]]
    public let larghezza, lunghezza, altezza: Double
    public let affidabilita: Affidabilita
    public var angoli: [Punto] { capi[0] + capi[1].reversed() }
    static func medio(_ c: [Punto]) -> Punto { Punto((c[0].x + c[1].x) / 2, (c[0].y + c[1].y) / 2, (c[0].z + c[1].z) / 2) }

    init?(_ o: Oggetto, stanzaID: UUID, quota: Double) {
        guard o.categoria == Self.categoria else { return nil }
        // La salita segue il lato lungo.
        let d = o.dimensioni, lungoX = d.x > d.z, l = max(d.x, d.z), w = min(d.x, d.z)
        // Sotto questi valori la forma non è credibile: meglio segnare a mano.
        // Due rampe affiancate viste come una, o un lato che non si distingue dall'altro: meglio segnare a mano.
        guard l >= 0.8, d.y >= 0.3, Scala.larghezze.contains(w), w <= 1.6, l >= 1.4 * w else { return nil }
        capi = [-0.5, 0.5].map { e in [-0.5, 0.5].map { k in var p = o.trasformata.applica(lungoX ? Punto(e * l, 0, k * w) : Punto(k * w, 0, e * l)); p.y = quota; return p } }
        id = o.id; self.stanzaID = stanzaID; larghezza = w; lunghezza = l; altezza = d.y; affidabilita = o.affidabilita
    }
    static let categoria = "scala"

    /// Il capo più vicino al punto toccato, con il verso lungo la rampa.
    public func capo(vicino p: Punto) -> Scala.Capo? {
        let m = capi.map(Self.medio), i = hypot(m[0].x - p.x, m[0].z - p.z) <= hypot(m[1].x - p.x, m[1].z - p.z) ? 0 : 1, l = hypot(m[1].x - m[0].x, m[1].z - m[0].z)
        guard l > 0 else { return nil }
        let da = m[i], a = m[1 - i]
        return Scala.Capo(a: capi[i][0], b: capi[i][1], verso: Punto((a.x - da.x) / l, 0, (a.z - da.z) / l), stanzaID: stanzaID)
    }
}

extension Stanza {
    var altezzaPareti: Double? { superfici.filter { $0.tipo == .muro }.map(\.altezza).max() }
    /// Contiene una scala: le sue pareti possono salire oltre il solaio e il suo pavimento stare su un pianerottolo.
    public var vanoScala: Bool { oggetti.contains { $0.categoria == Rampa.categoria } }
}

extension Piano {
    /// Altezza delle pareti di una stanza comune di questo piano: la mediana. Nil se ci sono solo vani scala.
    func altezzaTipica(senza vani: Set<UUID>) -> Double? {
        let h = stanze.filter { !$0.allAperto && !$0.vanoScala && !vani.contains($0.id) }.compactMap(\.altezzaPareti).sorted(); return h.isEmpty ? nil : h[h.count / 2]
    }
    /// La stanza che dà la quota: un vano scala solo se non c'è altro.
    /// `quota` è quella della prima stanza ripresa, che può essere una scala o un terrazzo: questa è del pavimento principale.
    var quotaPavimento: Double { riferimentoQuota.flatMap(Allineamento.quota) ?? quota }
    var riferimentoQuota: Stanza? { Allineamento.riferimento(stanze.filter { !$0.allAperto && !$0.vanoScala && Allineamento.quota($0) != nil }) ?? Allineamento.riferimento(stanze) }
    /// Il pavimento di una stanza; in un vano scala la scansione può aver preso un pianerottolo, e allora vale il piano.
    func pavimento(di s: Stanza) -> Double? {
        guard let q = Allineamento.quota(s) else { return nil }
        guard s.vanoScala, let r = riferimentoQuota.flatMap(Allineamento.quota), abs(q - r) > 0.3 else { return q }
        return r
    }

    public var rampe: [Rampa] { stanze.flatMap { s in s.oggetti.compactMap { Rampa($0, stanzaID: s.id, quota: Allineamento.quota(s) ?? quota) } } }

    /// Un capo della scala segnato sulla pianta. `sopra`: un punto toccato sulla rampa, dalla parte dei gradini.
    /// Il bordo si mette parallelo ai muri della stanza, se lo è già quasi.
    public func capo(bordo a: Punto, _ b: Punto, sopra: Punto, giri: [Punto] = []) -> Scala.Capo? {
        let m = Punto((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
        guard let s = stanza(vicina: m) else { return nil }
        let (p, q) = Allineamento.parallela(a, b, a: s) ?? (a, b), y = Allineamento.quota(s) ?? quota
        // Troppo vicino al gradino non si capisce da che parte si va.
        let l = hypot(q.x - p.x, q.z - p.z); guard l > 0, abs((sopra.x - p.x) * (q.z - p.z) - (sopra.z - p.z) * (q.x - p.x)) / l >= 0.15 else { return nil }
        // Chi segna sta dalla parte opposta ai gradini.
        let da = Punto(2 * m.x - sopra.x, 0, 2 * m.z - sopra.z)
        return Scala.Capo(bordo: Punto(p.x, y, p.z), Punto(q.x, y, q.z), giri: giri.map { Punto($0.x, y, $0.z) }, da: da, stanzaID: s.id)
    }
}

extension Proprieta {
    /// Scrive un capo della scala; se è nuova la aggiunge. Le misure già scritte restano.
    /// I giri si contano una volta sola, anche se toccati da entrambi i piani, e vanno dal più vicino a questo capo in qualunque ordine siano stati toccati.
    public mutating func segna(_ s: Scala, alto: Bool, _ c: Scala.Capo) {
        var v = scale ?? [], x = v.first { $0.id == s.id } ?? s
        var c = c; let altro = alto ? x.partenza : x.arrivo, suoi = altro?.giri ?? []
        c.giri.removeAll { g in suoi.contains { hypot($0.x - g.x, $0.z - g.z) < 0.5 } }
        let coda = suoi.reversed() + (altro.map { [$0.medio] } ?? []), lungo = { (g: [Punto]) in Scala.lunghezza([c.medio] + g + coda) }
        if c.giri.count > 1, lungo(c.giri.reversed()) < lungo(c.giri) - 1e-6 { c.giri.reverse() }
        if alto { x.arrivo = c } else { x.partenza = c }
        if let i = v.firstIndex(where: { $0.id == s.id }) { v[i] = x } else { v.append(x) }
        scale = v
    }
}
