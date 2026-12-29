import Foundation

/// Un muro segnato e le stanze ai suoi due lati. La scansione lo vede spesso come un piano solo: le stanze si toccano e lo spessore si perde.
public struct Separazione: Sendable {
    /// Perpendicolare al muro, dal secondo lato verso il primo.
    public let verso: Punto
    /// Stanze da una parte e dall'altra.
    public let lati: [[UUID]]
    /// Distanza attuale fra le facce, negativa se si accavallano. Nil se il muro si vede da un lato solo.
    public let attuale: Double?
    /// Stanze che occupano tutti e due i lati: finché ci sono il muro non si può aprire.
    public let traverse: [String]
    public static let ammessi = 0.05...0.7

    /// Quanto si muove il lato scelto per arrivare a questo spessore.
    public func mossa(_ spessore: Double, lato: Int) -> Trasformata? {
        guard let attuale, traverse.isEmpty, lati.indices.contains(lato), Self.ammessi.contains(spessore) else { return nil }
        let d = (spessore - attuale) * (lato == 0 ? 1 : -1)
        return Trasformata(x: verso.x * d, z: verso.z * d)
    }
}

extension Piano {
    /// Nil se da una parte del muro non c'è nulla.
    public func separazione(_ m: MuroMaestro) -> Separazione? {
        let tutte = facce, fila = tutte.filter { m.facce.contains($0.id) }
        guard let g = fila.first(where: { $0.id == m.id }) else { return nil }
        let l = hypot(g.b.x - g.a.x, g.b.z - g.a.z)
        guard l > 0.05 else { return nil }
        let u = Punto((g.b.x - g.a.x) / l, 0, (g.b.z - g.a.z) / l), n = Punto(-u.z, 0, u.x)
        func q(_ p: Punto) -> Double { p.x * n.x + p.z * n.z }
        let peso = fila.reduce(0) { $0 + $1.superficie.larghezza }, linea = fila.reduce(0) { $0 + q($1.medio) * $1.superficie.larghezza } / max(peso, 1e-9)
        var lati: [[UUID]] = [[], []], traverse: [String] = []
        for s in stanze {
            let p = s.superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno), tutta = p.reduce(0) { $0 + Geometria.area($1) }
            guard tutta > 0 else {
                let o = s.superfici.map(\.trasformata.origine); guard !o.isEmpty else { continue }
                lati[o.reduce(0) { $0 + q($1) } / Double(o.count) > linea ? 0 : 1].append(s.id); continue
            }
            let sopra = p.reduce(0) { $0 + Geometria.area(Self.oltre($1) { q($0) - linea }) } / tutta
            // Un terrazzo può girare attorno alla casa: segue il lato dove sta quasi tutto.
            // Una stanza ancora da sistemare è disegnata in un posto qualsiasi.
            if !s.allAperto, s.posata, (0.15...0.85).contains(sopra) { traverse.append(s.nome) }
            lati[sopra > 0.5 ? 0 : 1].append(s.id)
        }
        let interne = Set(stanze.filter { !$0.allAperto }.map(\.id))
        guard lati.allSatisfy({ !interne.isDisjoint(with: $0) }) || !traverse.isEmpty else { return nil }
        // Facce affiancate dei due lati: conta la distanza più comune, pesata sul tratto condiviso.
        let di = Dictionary(stanze.flatMap { s in s.superfici.map { ($0.id, s.id) } }, uniquingKeysWith: { a, _ in a }), primo = Set(lati[0])
        func tratto(_ e: Disegno.Elemento) -> (Double, Double) { let t = [e.a, e.b].map { $0.x * u.x + $0.z * u.z }; return (t.min()!, t.max()!) }
        var coppie: [(d: Double, w: Double)] = []
        for a in fila where primo.contains(di[a.id]!) { for b in fila where !primo.contains(di[b.id]!) {
            let x = tratto(a), y = tratto(b), w = min(x.1, y.1) - max(x.0, y.0)
            if w > 0.2 { coppie.append((q(a.medio) - q(b.medio), w)) }
        } }
        coppie.sort { $0.d < $1.d }
        var resto = coppie.reduce(0) { $0 + $1.w } / 2
        let mediana = coppie.first { resto -= $0.w; return resto <= 0 }?.d
        return Separazione(verso: n, lati: lati, attuale: mediana, traverse: traverse)
    }

    /// La parte di un poligono dove `f` è positiva.
    private static func oltre(_ p: [Punto], _ f: (Punto) -> Double) -> [Punto] {
        p.indices.flatMap { i -> [Punto] in
            let a = p[i], b = p[(i + 1) % p.count], x = f(a), y = f(b)
            var r = x >= 0 ? [a] : []
            if (x >= 0) != (y >= 0) { let t = x / (x - y); r.append(Punto(a.x + (b.x - a.x) * t, a.y, a.z + (b.z - a.z) * t)) }
            return r
        }
    }

    /// Lo stesso muro su un altro piano. Serve a mostrare che cosa se ne sa lì: lo spessore può essere diverso (M2).
    public func corrispondente(di m: MuroMaestro, su altro: Piano) -> MuroMaestro? {
        guard let g = facce.first(where: { $0.id == m.id }) else { return nil }
        let sue = altro.facce
        return altro.muriMaestri.filter { k in
            guard k.ruolo.simile(a: m.ruolo), let h = sue.first(where: { $0.id == k.id }) else { return false }
            return abs(g.interno.x * h.interno.x + g.interno.z * h.interno.z) > 0.98 && abs((h.medio.x - g.medio.x) * g.interno.x + (h.medio.z - g.medio.z) * g.interno.z) < 1
        }.max { $0.lunghezza < $1.lunghezza }
    }
}

extension Sovrapposizione {
    /// Distanza media fra i muri segnati di un piano e quelli uguali di un altro, così come sono ora. Nil se non se ne corrisponde nessuno.
    public static func scarto(_ piano: Piano, da altro: Piano) -> Double? {
        func segnate(_ p: Piano) -> [Disegno.Elemento] { p.facceNucleo }
        let fisse = segnate(altro)
        var somma = 0.0, peso = 0.0
        for a in segnate(piano) {
            let l = hypot(a.b.x - a.a.x, a.b.z - a.a.z); guard l > 0.05 else { continue }
            let u = Punto((a.b.x - a.a.x) / l, 0, (a.b.z - a.a.z) / l)
            let vicini = fisse.compactMap { b -> (d: Double, w: Double)? in
                guard let x = a.superficie.ruolo, b.superficie.ruolo?.simile(a: x) == true, a.interno.x * b.interno.x + a.interno.z * b.interno.z > 0.98 else { return nil }
                let t = [b.a, b.b].map { ($0.x - a.a.x) * u.x + ($0.z - a.a.z) * u.z }, w = min(l, t.max()!) - max(0, t.min()!)
                let d = abs((b.medio.x - a.medio.x) * a.interno.x + (b.medio.z - a.medio.z) * a.interno.z)
                return w > 0.3 && d < 0.8 ? (d, w) : nil
            }
            if let v = vicini.min(by: { $0.d < $1.d }) { somma += v.d * v.w; peso += v.w }
        }
        return peso > 0 ? somma / peso : nil
    }
}

extension Proprieta {
    /// Porta un muro allo spessore misurato allontanando insieme le stanze di un lato, con ciò che contengono. Falso se non si può.
    public mutating func separa(_ muro: UUID, spessore: Double, lato: Int, piano id: UUID) -> Bool {
        guard let f = edifici.flatMap(\.piani).first(where: { $0.id == id }), let m = f.muriMaestri.first(where: { $0.facce.contains(muro) }),
              let s = f.separazione(m), let t = s.mossa(spessore, lato: lato) else { return false }
        for e in edifici.indices { for k in edifici[e].piani.indices where edifici[e].piani[k].id == id { for i in edifici[e].piani[k].stanze.indices where s.lati[lato].contains(edifici[e].piani[k].stanze[i].id) {
            let st = edifici[e].piani[k].stanze[i], d = (st.collocazione ?? .identita).inversa.ruota(t.origine), o = st.scostamento ?? Punto(0, 0, 0)
            edifici[e].piani[k].stanze[i].scostamento = Punto(o.x + d.x, o.y + d.y, o.z + d.z)
        } } }
        // Una stanza ancora da sistemare resta tale.
        for posate in [true, false] {
            let sue = f.stanze.filter { s.lati[lato].contains($0.id) && $0.posata == posate }
            if !sue.isEmpty { Allineamento.applica(Dictionary(sue.map { ($0.id, t) }, uniquingKeysWith: { a, _ in a }), piano: id, a: &self, come: posate ? .dichiarato : nil) }
        }
        return true
    }
}

extension Stanza {
    /// Una stanza nuova prende la posizione dalla precedente. Se ce ne sono altre lì vicino, anche di un'altra ripresa, che sono state
    /// allontanate in modo diverso, dando spessore a un muro, non si sa da che parte del muro si trovi: va controllata a mano.
    public func oltreIlMuro(da precedente: Stanza, in altre: [Stanza]) -> Bool {
        func contorni(_ s: Stanza) -> [[Punto]] { s.superfici.filter { $0.tipo == .pavimento }.map { Geometria.contorno($0).map { Punto($0.x, 0, $0.z) } } }
        func distanza(_ p: [Punto], _ q: [Punto]) -> Double {
            if Geometria.contiene(p, Geometria.puntoInterno(q)) || Geometria.contiene(q, Geometria.puntoInterno(p)) { return 0 }
            func verso(_ a: [Punto], _ b: [Punto]) -> Double { a.flatMap { v in b.indices.map { Divisione.distanza(v, b[$0], b[($0 + 1) % b.count]) } }.min() ?? .infinity }
            return min(verso(p, q), verso(q, p))
        }
        // Ogni ripresa ha le sue coordinate: gli spostamenti si confrontano in pianta.
        func mosso(_ s: Stanza) -> Punto { s.scostamento.map((s.collocazione ?? .identita).ruota) ?? Punto(0, 0, 0) }
        let suo = mosso(precedente), mio = contorni(self)
        return altre.contains { s in
            let o = mosso(s)
            guard s.id != id, hypot(o.x - suo.x, o.z - suo.z) > 0.02 else { return false }
            let sue = contorni(s)
            return mio.isEmpty || sue.isEmpty || mio.contains { p in sue.contains { distanza(p, $0) < 1 } }
        }
    }
}

extension Piano {
    /// Il piano con questi ruoli al posto di quelli salvati.
    public func con(_ ruoli: [UUID: RuoloMuro]) -> Piano {
        var f = self
        for s in f.stanze.indices { for k in f.stanze[s].superfici.indices { f.stanze[s].superfici[k].ruolo = ruoli[f.stanze[s].superfici[k].id] } }
        return f
    }
}
