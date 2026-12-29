import Foundation

/// Ruolo di un muro nella casa, indicato dall'utente. Non è una verifica strutturale.
/// Un muro perimetrale può anche reggere la casa: sono due cose diverse, e il terzo valore dice tutte e due (M15).
public enum RuoloMuro: String, Codable, Sendable, CaseIterable {
    case perimetrale, portante, entrambi = "perimetrale portante"
    public var esterno: Bool { self != .portante }
    public var regge: Bool { self != .perimetrale }
    /// Lo stesso muro può essere segnato in modo più completo su un piano che su un altro.
    public func simile(a r: RuoloMuro) -> Bool { (esterno && r.esterno) || (regge && r.regge) }
    public var nome: String { switch self { case .perimetrale: "Perimetrale"; case .portante: "Portante"; case .entrambi: "Perimetrale e portante" } }
}

extension Piano {
    /// Due facce più lontane di così sono di muri diversi: deve bastare al muro più spesso ammesso.
    static let stessaFila = Separazione.ammessi.upperBound + 0.05

    /// Facce dei muri interni alle stanze, con il lato da cui si vedono.
    public var facce: [Disegno.Elemento] { Disegno(self).elementi.filter { $0.superficie.tipo == .muro } }

    /// La stessa parete vista dalle stanze ai due lati: facce opposte, parallele, vicine e affiancate.
    public func gemelle(di id: UUID) -> Set<UUID> {
        let f = facce
        guard let m = f.first(where: { $0.id == id }) else { return [] }
        return Set(f.filter { $0.id == id || Self.affiancate(m, $0) != nil }.map(\.id))
    }

    /// Spessore fra le due facce di uno stesso muro, affiancate per almeno mezzo metro o metà della più corta.
    /// La seconda sta dietro alla prima: due pareti che si guardano attraverso un ripostiglio stretto sono muri diversi.
    static func affiancate(_ m: Disegno.Elemento, _ n: Disegno.Elemento, entro: Double = 0.7) -> Double? {
        let l = hypot(m.b.x - m.a.x, m.b.z - m.a.z), k = hypot(n.b.x - n.a.x, n.b.z - n.a.z)
        guard l > 0.05, k > 0.05 else { return nil }
        guard m.interno.x * n.interno.x + m.interno.z * n.interno.z < -0.98 else { return nil }
        let d = -((n.medio.x - m.medio.x) * m.interno.x + (n.medio.z - m.medio.z) * m.interno.z)
        // Un piccolo accavallamento viene dalle misure delle due stanze.
        guard d >= -0.15, d <= entro else { return nil }
        let ux = (m.b.x - m.a.x) / l, uz = (m.b.z - m.a.z) / l, t = [n.a, n.b].map { ($0.x - m.a.x) * ux + ($0.z - m.a.z) * uz }
        let comune = min(t.max()!, l) - max(t.min()!, 0)
        return comune >= min(0.5, min(l, k) / 2) ? max(0, d) : nil
    }

    /// Proposta da correggere: perimetrali i muri con il vuoto fuori, portante la fila interna di muri più lunga che attraversa la casa.
    public var ruoliProposti: [UUID: RuoloMuro] {
        let f = facce, pavimenti = pavimentiInterni
        guard !pavimenti.isEmpty else { return [:] }
        var r: [UUID: RuoloMuro] = [:]
        for m in f where daFuori(m, pavimenti) { r[m.id] = .perimetrale }
        let interni = f.filter { r[$0.id] == nil }
        var migliore: (id: [UUID], lungo: Double) = ([], 0)
        for m in interni where m.superficie.larghezza > 1 {
            let l = hypot(m.b.x - m.a.x, m.b.z - m.a.z), ux = (m.b.x - m.a.x) / l, uz = (m.b.z - m.a.z) / l
            // Stessa fila: paralleli e scostati al massimo di uno spessore.
            let fila = interni.filter { n in
                abs(n.interno.x * m.interno.x + n.interno.z * m.interno.z) > 0.98 && abs((n.medio.x - m.medio.x) * m.interno.x + (n.medio.z - m.medio.z) * m.interno.z) <= Self.stessaFila
            }
            let coperta = Self.unione(fila.map { n in let t = [n.a, n.b].map { ($0.x - m.a.x) * ux + ($0.z - m.a.z) * uz }; return (t.min()!, t.max()!) })
            let tutti = pavimenti.joined().map { $0.x * ux + $0.z * uz }, estensione = tutti.max()! - tutti.min()!
            if coperta >= 0.6 * estensione, coperta > migliore.lungo { migliore = (fila.map(\.id), coperta) }
        }
        for id in migliore.id { r[id] = .portante }
        return r
    }

    static func unione(_ s: [(Double, Double)]) -> Double {
        var fine = -Double.infinity, r = 0.0
        for (a, b) in s.sorted(by: { $0.0 < $1.0 }) { r += max(0, b - max(a, fine)); fine = max(fine, b) }
        return r
    }

    public struct MuroMaestro: Sendable, Identifiable {
        public let id: UUID
        public let ruolo: RuoloMuro
        public let lunghezza: Double
        /// Distanza fra le facce in pianta: non è una misura del muro. Nil se si vede una sola faccia o se le stanze ai due lati sono state accostate senza lasciare il muro.
        public let spessore: Double?
        public let facce: [UUID]
    }

    /// I muri segnati, riuniti per fila. Dal più lungo.
    public var muriMaestri: [MuroMaestro] {
        var restano = facce.filter { $0.superficie.ruolo != nil }.sorted { $0.superficie.larghezza > $1.superficie.larghezza }, r: [MuroMaestro] = []
        while let m = restano.first {
            let l = hypot(m.b.x - m.a.x, m.b.z - m.a.z), ux = (m.b.x - m.a.x) / max(l, 1e-9), uz = (m.b.z - m.a.z) / max(l, 1e-9)
            let fila = restano.filter { n in
                n.id == m.id || (n.superficie.ruolo == m.superficie.ruolo && abs(n.interno.x * m.interno.x + n.interno.z * m.interno.z) > 0.98
                    && abs((n.medio.x - m.medio.x) * m.interno.x + (n.medio.z - m.medio.z) * m.interno.z) <= Self.stessaFila)
            }
            let spessori = fila.indices.flatMap { i in fila[(i + 1)...].compactMap { Self.affiancate(fila[i], $0) } }.sorted()
            let s = spessori.isEmpty ? nil : spessori[spessori.count / 2]
            r.append(MuroMaestro(id: m.id, ruolo: m.superficie.ruolo!, lunghezza: Self.unione(fila.map { n in let t = [n.a, n.b].map { ($0.x - m.a.x) * ux + ($0.z - m.a.z) * uz }; return (t.min()!, t.max()!) }),
                                 spessore: s.flatMap { $0 >= 0.06 ? $0 : nil }, facce: fila.map(\.id)))
            let presi = Set(fila.map(\.id)); restano.removeAll { presi.contains($0.id) }
        }
        return r.sorted { $0.lunghezza > $1.lunghezza }
    }
    /// Basi dei muri segnati, da riportare sugli altri piani.
    public var tracciaMaestri: [[Punto]] { facce.filter { $0.superficie.ruolo != nil }.map { [$0.a, $0.b] } }
}

/// Come sovrapporre un piano a un altro facendo coincidere i muri segnati. Una proposta per ogni quarto di giro: decide l'utente.
public struct Sovrapposizione: Sendable, Equatable {
    public let trasformata: Trasformata
    /// Metri di muri segnati del piano mosso che cadono entro 40 cm da un muro uguale dell'altro piano, sul totale.
    public let coincidenti, totale: Double
    let punteggio: Double
    /// Rotazione in pianta, fra -180 e 180.
    public var gradi: Double { atan2(-trasformata.m[2], trasformata.m[0]) * 180 / .pi }

    /// Quante proposte, dalla prima, i muri non bastano a distinguere (G4).
    public static func equivalenti(_ p: [Sovrapposizione]) -> Int { p.first.map { a in p.prefix { $0.punteggio >= a.punteggio * 0.97 }.count } ?? 0 }

    private struct Faccia { let ruolo: RuoloMuro; let lungoX: Bool; let q, t0, t1, verso: Double }
    private static let soglia = 0.4

    /// Facce in un sistema con gli assi lungo i muri. Quelle oblique non aiutano e si saltano.
    private static func facce(_ p: Piano, _ t: Trasformata) -> [Faccia] {
        p.facceNucleo.compactMap { e in
            guard let r = e.superficie.ruolo else { return nil }
            let a = t.applica(e.a), b = t.applica(e.b), n = t.ruota(e.interno), x = abs(b.x - a.x) > abs(b.z - a.z)
            guard abs(x ? n.z : n.x) > 0.98 else { return nil }
            return x ? Faccia(ruolo: r, lungoX: true, q: (a.z + b.z) / 2, t0: min(a.x, b.x), t1: max(a.x, b.x), verso: n.z)
                     : Faccia(ruolo: r, lungoX: false, q: (a.x + b.x) / 2, t0: min(a.z, b.z), t1: max(a.z, b.z), verso: n.x)
        }
    }
    private static func corrispondono(_ m: Faccia, _ n: Faccia) -> Bool { m.ruolo.simile(a: n.ruolo) && m.lungoX == n.lungoX && m.verso * n.verso > 0 }

    /// Parte dei muri segnati di `a` che cade su un muro uguale di `b`, da 0 a 1, spostando `a` di `d`. I due piani devono già avere i muri lungo gli assi.
    static func concordanza(_ a: Piano, su b: Piano, spostato d: Punto) -> Double {
        let mie = facce(a, Trasformata(x: d.x, z: d.z)), sue = facce(b, .identita)
        var p = 0.0
        for m in mie { var qui = 0.0; for n in sue where corrispondono(m, n) { let l = min(m.t1, n.t1) - max(m.t0, n.t0), e = abs(m.q - n.q); if l > 0, e < soglia { qui += l * (1 - e / soglia) } }; p += min(qui, m.t1 - m.t0) }
        let totale = min(mie.reduce(0) { $0 + $1.t1 - $1.t0 }, sue.reduce(0) { $0 + $1.t1 - $1.t0 })
        return totale > 0 ? min(1, p / totale) : 0
    }

    /// Quante file distinte di muri di `a` cadono su un muro di `b`: `x` quelle che fissano la posizione lungo X, `z` lungo Z.
    static func file(_ a: Piano, su b: Piano, spostato d: Punto) -> (x: Int, z: Int) {
        let sue = facce(b, .identita); var q: [Bool: [Double]] = [:]
        for m in facce(a, Trasformata(x: d.x, z: d.z)) where sue.contains(where: { corrispondono(m, $0) && abs(m.q - $0.q) < 0.12 && min(m.t1, $0.t1) - max(m.t0, $0.t0) >= min(0.8, 0.6 * (m.t1 - m.t0)) }) {
            if !(q[m.lungoX] ?? []).contains(where: { abs($0 - m.q) < 0.6 }) { q[m.lungoX, default: []].append(m.q) }
        }
        return (q[false]?.count ?? 0, q[true]?.count ?? 0)
    }

    public static func proposte(_ mosso: Piano, su fisso: Piano) -> [Sovrapposizione] {
        // Gli angoli dei terrazzi sono segnati a mano: storcerebbero tutto il piano.
        guard let dm = Allineamento.direzione(mosso.stanze.filter { !$0.allAperto }), let df = Allineamento.direzione(fisso.stanze.filter { !$0.allAperto }) else { return [] }
        let assi = Trasformata(rotazioneY: df), ferme = facce(fisso, assi)
        guard !ferme.isEmpty else { return [] }
        return (0..<4).compactMap { k in
            let giro = Trasformata(rotazioneY: dm + Double(k) * .pi / 2), mie = facce(mosso, giro)
            // Gli spostamenti possibili fanno coincidere due muri uguali: si provano i più promettenti per ciascun asse.
            func candidati(_ x: Bool) -> [Double] {
                var voti: [Int: Double] = [:]
                for m in mie where m.lungoX == x { for n in ferme where corrispondono(m, n) { voti[Int(((n.q - m.q) / 0.05).rounded()), default: 0] += min(m.t1 - m.t0, n.t1 - n.t0) } }
                func intorno(_ i: Int) -> Double { (-3...3).reduce(0) { $0 + (voti[i + $1] ?? 0) } }
                return voti.keys.map { ($0, intorno($0)) }.sorted { ($0.1, $0.0) > ($1.1, $1.0) }.prefix(30).map { Double($0.0) * 0.05 }
            }
            let zs = candidati(true), xs = candidati(false)
            // Senza muri uguali in entrambe le direzioni la posizione lungo l'altra sarebbe a caso.
            guard !zs.isEmpty, !xs.isEmpty else { return nil }
            func valuta(_ dx: Double, _ dz: Double) -> (punti: Double, metri: Double, ex: Double, ez: Double) {
                var p = 0.0, m = 0.0, ex = 0.0, ez = 0.0, wx = 0.0, wz = 0.0
                for a in mie {
                    let q = a.q + (a.lungoX ? dz : dx), s = a.lungoX ? dx : dz
                    var qui: [(Double, Double)] = []
                    for b in ferme where corrispondono(a, b) {
                        let d = b.q - q, da = max(a.t0 + s, b.t0), fino = min(a.t1 + s, b.t1)
                        guard abs(d) < soglia, fino > da else { continue }
                        let w = (fino - da) * (1 - abs(d) / soglia) * (a.ruolo == .portante ? 2 : 1)
                        p += w; qui.append((da, fino))
                        if a.lungoX { ez += w * d; wz += w } else { ex += w * d; wx += w }
                    }
                    m += Piano.unione(qui)
                }
                return (p, m, wx > 0 ? ex / wx : 0, wz > 0 ? ez / wz : 0)
            }
            var ottimo = (v: valuta(xs[0], zs[0]), dx: xs[0], dz: zs[0])
            for x in xs { for z in zs { let v = valuta(x, z); if v.punti > ottimo.v.punti { ottimo = (v, x, z) } } }
            for _ in 0..<5 {
                let x = ottimo.dx + ottimo.v.ex, z = ottimo.dz + ottimo.v.ez, v = valuta(x, z)
                guard v.punti > ottimo.v.punti else { break }
                ottimo = (v, x, z)
            }
            guard ottimo.v.metri > 0 else { return nil }
            return Sovrapposizione(trasformata: assi.inversa.componi(Trasformata(x: ottimo.dx, z: ottimo.dz)).componi(giro), coincidenti: ottimo.v.metri, totale: mie.reduce(0) { $0 + $1.t1 - $1.t0 }, punteggio: ottimo.v.punti)
        }.sorted { $0.punteggio > $1.punteggio }
    }
}

extension Proprieta {
    /// Cambia il ruolo dei muri di un piano. Chi non compare in `ruoli` lo perde.
    public mutating func segnaMuri(_ ruoli: [UUID: RuoloMuro], piano: UUID) {
        for e in edifici.indices { for f in edifici[e].piani.indices where edifici[e].piani[f].id == piano {
            for s in edifici[e].piani[f].stanze.indices { for k in edifici[e].piani[f].stanze[s].superfici.indices where edifici[e].piani[f].stanze[s].superfici[k].tipo == .muro {
                edifici[e].piani[f].stanze[s].superfici[k].ruolo = ruoli[edifici[e].piani[f].stanze[s].superfici[k].id]
            } }
        } }
    }

    /// Sposta un piano intero: le stanze restano ferme fra loro, e con loro ciò che contengono.
    public mutating func spostaPiano(_ id: UUID, _ t: Trasformata) {
        guard let f = edifici.flatMap(\.piani).first(where: { $0.id == id }) else { return }
        // Se è tutto provvisorio la conferma riguarda il piano intero; altrimenti una stanza da sistemare resta tale.
        let come: Provenienza? = f.stanze.contains(where: \.posata) ? nil : .dichiarato
        muoviPiano(f, t, come: come)
    }
    /// Tutto ciò che sta sul piano, anche fuori dalle stanze (R7).
    mutating func muoviPiano(_ f: Piano, _ t: Trasformata, come: Provenienza?) {
        let id = f.id
        Allineamento.applica(Dictionary(f.stanze.map { ($0.id, t) }, uniquingKeysWith: { a, _ in a }), piano: id, a: &self, come: come)
        for n in (wifi ?? []).indices where wifi![n].pianoID == id && wifi![n].stanzaID == nil { wifi![n].posizione = t.applica(wifi![n].posizione) }
        for n in (accessPoint ?? []).indices where accessPoint![n].pianoID == id && accessPoint![n].stanzaID == nil { accessPoint![n].posizione = t.applica(accessPoint![n].posizione) }
        for n in (impianti ?? []).indices where impianti![n].pianoID == id && impianti![n].segue == nil { impianti![n].posizione = t.applica(impianti![n].posizione) }
    }
}
