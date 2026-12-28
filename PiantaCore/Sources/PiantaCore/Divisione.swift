import Foundation

/// Ambienti in cui si può dividere una stanza rilevata tutta insieme: i muri e i passaggi interni tagliano il suo pavimento.
/// È una proposta: l'utente unisce ciò che è diviso di troppo e traccia i tagli che mancano.
public struct Divisione: Sendable {
    private struct Lato: Hashable, Sendable { let a, b: Int; init(_ a: Int, _ b: Int) { self.a = min(a, b); self.b = max(a, b) } }
    private var nodi: [Punto] = []
    private var lati: Set<Lato> = []
    /// Bordo del pavimento: non si toglie mai.
    private var bordo: Set<Lato> = []
    private let pavimento: [Punto]
    /// Muri e passaggi interni, anche quelli che da soli non chiudono un ambiente: un taglio può completarli.
    private var barriere: [(Punto, Punto)] = []
    private var facce: [[Int]] = []
    /// Stanze che occupano già una parte di questa.
    private var occupanti: [(id: UUID, nome: String, contorno: [Punto])] = []
    /// Sotto questa misura un ritaglio è un difetto del rilievo, non un ambiente.
    static let minima = 0.8, vicino = 0.15, passaggio = 0.5

    /// Contorni degli ambienti, dal più grande.
    public var aree: [[Punto]] { facce.map { f in Self.semplice(f.map { nodi[$0] }) } }

    /// Nil per terrazzi e stanze senza un pavimento unico.
    /// `altre`: stanze dello stesso piano. Dove una più piccola occupa già una parte del pavimento, quella parte diventa un ambiente a sé.
    public init?(_ s: Stanza, altre: [Stanza] = []) {
        let p = s.superfici.filter { $0.tipo == .pavimento }
        guard !s.allAperto, p.count == 1 else { return nil }
        pavimento = Self.semplice(Geometria.contorno(p[0]).map { Punto($0.x, 0, $0.z) })
        guard pavimento.count >= 3, !Geometria.siIncrocia(pavimento), Geometria.area(pavimento) > 0 else { return nil }
        let muri = s.superfici.filter { $0.tipo == .muro }.map(Geometria.base)
        // Porte e aperture stanno quasi sempre dentro un muro: contano solo dove il muro manca.
        let passaggi = s.superfici.filter { $0.tipo == .porta || $0.tipo == .apertura }.map(Geometria.base).filter { v in
            let m = Punto((v.0.x + v.1.x) / 2, 0, (v.0.z + v.1.z) / 2)
            return !muri.contains { Self.distanza(m, $0.0, $0.1) < 0.1 }
        }
        let mia = Geometria.area(pavimento)
        // Fra due stanze accavallate il pezzo comune è di quella più piccola.
        occupanti = altre.filter { $0.id != s.id && !$0.allAperto && $0.posata }.flatMap { o in o.superfici.filter { $0.tipo == .pavimento }.map { (o.id, o.nome, Self.semplice(Geometria.contorno($0).map { Punto($0.x, 0, $0.z) })) } }
            .filter { o in o.2.count >= 3 && Geometria.area(o.2) < mia && Self.accavallate(pavimento, o.2) }.map { (id: $0.0, nome: $0.1, contorno: $0.2) }
        let margini = occupanti.flatMap { o in o.contorno.indices.flatMap { dentro(o.contorno[$0], o.contorno[($0 + 1) % o.contorno.count]) } }
        componi((muri + passaggi).map { (Punto($0.0.x, 0, $0.0.z), Punto($0.1.x, 0, $0.1.z)) } + margini)
    }

    /// La stanza che comprende già questo ambiente, se è ripreso due volte.
    public func doppia(_ i: Int) -> (id: UUID, nome: String)? {
        guard facce.indices.contains(i), !occupanti.isEmpty else { return nil }
        let p = aree[i], g = Self.griglia(p)
        return occupanti.first { o in !g.isEmpty && Double(g.count { Geometria.contiene(o.contorno, $0) }) > 0.7 * Double(g.count) }.map { ($0.id, $0.nome) }
    }
    private static func griglia(_ p: [Punto]) -> [Punto] {
        let xs = p.map(\.x), zs = p.map(\.z)
        guard let x0 = xs.min(), let x1 = xs.max(), let z0 = zs.min(), let z1 = zs.max() else { return [] }
        return stride(from: x0 + 0.05, to: x1, by: 0.1).flatMap { x in stride(from: z0 + 0.05, to: z1, by: 0.1).map { Punto(x, 0, $0) } }.filter { Geometria.contiene(p, $0) }
    }
    /// Le stanze accostate si accavallano di qualche centimetro: conta solo una parte comune larga almeno 60 cm.
    private static func accavallate(_ p: [Punto], _ q: [Punto]) -> Bool {
        func limiti(_ v: [Punto]) -> (Double, Double, Double, Double) { (v.map(\.x).min()!, v.map(\.x).max()!, v.map(\.z).min()!, v.map(\.z).max()!) }
        let a = limiti(p), b = limiti(q)
        guard min(a.1, b.1) - max(a.0, b.0) > 0.6, min(a.3, b.3) - max(a.2, b.2) > 0.6 else { return false }
        func dentro(_ v: [Punto], _ x: Punto) -> Bool { Geometria.contiene(v, x) && v.indices.allSatisfy { distanza(x, v[$0], v[($0 + 1) % v.count]) >= 0.3 } }
        return griglia(q).contains { dentro(p, $0) && dentro(q, $0) }
    }
    /// Le parti di un segmento che stanno dentro il pavimento.
    private func dentro(_ a: Punto, _ b: Punto) -> [(Punto, Punto)] {
        let l = hypot(b.x - a.x, b.z - a.z), tagli = pavimento.indices.compactMap { Self.incrocio(a, b, pavimento[$0], pavimento[($0 + 1) % pavimento.count]) }
        let fila = ([a, b] + tagli).sorted { hypot($0.x - a.x, $0.z - a.z) < hypot($1.x - a.x, $1.z - a.z) }
        guard l > 0.05 else { return [] }
        return zip(fila, fila.dropFirst()).filter { p, q in hypot(q.x - p.x, q.z - p.z) > 0.05 && Geometria.contiene(pavimento, Punto((p.x + q.x) / 2, 0, (p.z + q.z) / 2)) }
    }

    /// Taglio dritto fra due punti, prolungato fino ai muri. Falso se non divide nulla.
    public mutating func taglia(_ a: Punto, _ b: Punto) -> Bool {
        guard hypot(b.x - a.x, b.z - a.z) > 0.1 else { return false }
        let prima = self
        let esistenti = tutti
        var p = Punto(a.x, 0, a.z), q = Punto(b.x, 0, b.z)
        p = Self.aggancia(p, da: q, a: esistenti, oltre: .infinity) ?? p; q = Self.aggancia(q, da: p, a: esistenti, oltre: .infinity) ?? q
        for (a, b) in barriere { inserisci(a, b) }
        inserisci(p, q); aggiorna()
        if facce.count > prima.facce.count { return true }
        self = prima; return false
    }

    private var tutti: [(Punto, Punto)] { lati.map { (nodi[$0.a], nodi[$0.b]) } + barriere }
    /// L'angolo o il muro più vicino a un punto toccato, se è a meno di 25 cm.
    public func aggancio(_ p: Punto) -> Punto? {
        func d(_ q: Punto) -> Double { hypot(q.x - p.x, q.z - p.z) }
        let l = tutti
        if let v = l.flatMap({ [$0.0, $0.1] }).min(by: { d($0) < d($1) }), d(v) < 0.25 { return v }
        return l.map { Self.proietta(p, $0.0, $0.1) }.min { d($0) < d($1) }.flatMap { d($0) < 0.25 ? $0 : nil }
    }

    /// Indici degli ambienti che confinano con questo.
    public func confinanti(_ i: Int) -> [Int] {
        guard facce.indices.contains(i) else { return [] }
        let l = Self.giro(facce[i]); return facce.indices.filter { $0 != i && !Self.giro(facce[$0]).isDisjoint(with: l) }
    }
    public mutating func unisci(_ i: Int, _ j: Int) {
        guard facce.indices.contains(i), facce.indices.contains(j), i != j else { return }
        let comuni = Self.giro(facce[i]).intersection(Self.giro(facce[j])), tolti = comuni.map { (nodi[$0.a], nodi[$0.b]) }
        // Un muro scartato dall'utente non deve ricomparire con il taglio successivo.
        barriere.removeAll { a, b in let m = Punto((a.x + b.x) / 2, 0, (a.z + b.z) / 2); return tolti.contains { Self.distanza(m, $0.0, $0.1) < 0.05 } }
        lati.subtract(comuni); aggiorna()
    }

    // MARK: Costruzione

    private mutating func componi(_ trovate: [(Punto, Punto)]) {
        for (i, a) in pavimento.enumerated() { let b = pavimento[(i + 1) % pavimento.count]; inserisci(a, b) }
        bordo = lati
        let margine = pavimento.indices.map { (pavimento[$0], pavimento[($0 + 1) % pavimento.count]) }
        // I muri che corrono lungo il bordo non dividono nulla.
        var interne = trovate.filter { a, b in
            hypot(b.x - a.x, b.z - a.z) > 0.05 && !(0...8).allSatisfy { k in
                let t = Double(k) / 8, m = Punto(a.x + (b.x - a.x) * t, 0, a.z + (b.z - a.z) * t)
                return margine.contains { Self.distanza(m, $0.0, $0.1) < Self.vicino }
            }
        }
        // Gli estremi si agganciano a ciò che hanno vicino; se resta un varco piccolo si prolunga il muro.
        for i in interne.indices {
            let altri = margine + interne.indices.filter { $0 != i }.map { interne[$0] }
            if let p = Self.aggancia(interne[i].0, da: interne[i].1, a: altri, oltre: Self.passaggio) { interne[i].0 = p }
            if let p = Self.aggancia(interne[i].1, da: interne[i].0, a: altri, oltre: Self.passaggio) { interne[i].1 = p }
        }
        barriere = interne
        for (a, b) in interne { inserisci(a, b) }
        aggiorna()
    }

    /// Punto su cui portare un estremo: un angolo vicino, un lato vicino, o il primo lato che si incontra prolungando.
    private static func aggancia(_ p: Punto, da q: Punto, a lati: [(Punto, Punto)], oltre: Double) -> Punto? {
        func d(_ a: Punto) -> Double { hypot(a.x - p.x, a.z - p.z) }
        if let v = lati.flatMap({ [$0.0, $0.1] }).min(by: { d($0) < d($1) }), d(v) < vicino { return v }
        if let v = lati.map({ proietta(p, $0.0, $0.1) }).min(by: { d($0) < d($1) }), d(v) < vicino { return v }
        let l = hypot(p.x - q.x, p.z - q.z)
        guard l > 1e-6 else { return nil }
        let u = Punto((p.x - q.x) / l, 0, (p.z - q.z) / l), lungo = min(oltre, 1000)
        return lati.compactMap { incrocio(p, Punto(p.x + u.x * lungo, 0, p.z + u.z * lungo), $0.0, $0.1) }.min { d($0) < d($1) }
    }

    private mutating func nodo(_ p: Punto) -> Int {
        if let i = nodi.firstIndex(where: { hypot($0.x - p.x, $0.z - p.z) < 0.03 }) { return i }
        nodi.append(p); return nodi.count - 1
    }

    /// Aggiunge un segmento spezzando sé stesso e gli altri dove si toccano.
    private mutating func inserisci(_ a: Punto, _ b: Punto) {
        let i = nodo(a), j = nodo(b)
        guard i != j else { return }
        let p = nodi[i], q = nodi[j]
        var sopra: Set<Int> = [i, j]
        for l in Array(lati) {
            guard let x = Self.incrocio(p, q, nodi[l.a], nodi[l.b]) else { continue }
            let n = nodo(x); sopra.insert(n)
            if n != l.a, n != l.b { spezza(l, n) }
        }
        for n in nodi.indices where Self.distanza(nodi[n], p, q) < 0.03 { sopra.insert(n) }
        // I nuovi estremi possono cadere in mezzo a un lato già presente.
        for n in sopra { for l in Array(lati) where l.a != n && l.b != n && Self.distanza(nodi[n], nodi[l.a], nodi[l.b]) < 0.03 { spezza(l, n) } }
        let fila = sopra.sorted { hypot(nodi[$0].x - p.x, nodi[$0].z - p.z) < hypot(nodi[$1].x - p.x, nodi[$1].z - p.z) }
        for (m, n) in zip(fila, fila.dropFirst()) { lati.insert(Lato(m, n)) }
    }
    private mutating func spezza(_ l: Lato, _ n: Int) {
        lati.remove(l); lati.insert(Lato(l.a, n)); lati.insert(Lato(n, l.b))
        if bordo.remove(l) != nil { bordo.insert(Lato(l.a, n)); bordo.insert(Lato(n, l.b)) }
    }

    /// Toglie i tratti che non chiudono nulla, ricava gli ambienti e assorbe i ritagli.
    private mutating func aggiorna() {
        while true {
            pota(); facce = percorri()
            guard facce.count > 1, let i = facce.indices.min(by: { area($0) < area($1) }), area(i) < Self.minima else { break }
            let mio = Self.giro(facce[i])
            let comune = facce.indices.filter { $0 != i }.map { j in (j, mio.intersection(Self.giro(facce[j]))) }.filter { !$0.1.isEmpty }
            guard let m = comune.max(by: { lungo($0.1) < lungo($1.1) }) else { break }
            lati.subtract(m.1)
        }
        facce.sort { Geometria.area($0.map { nodi[$0] }) > Geometria.area($1.map { nodi[$0] }) }
    }
    private func area(_ i: Int) -> Double { Geometria.area(facce[i].map { nodi[$0] }) }
    private func lungo(_ l: Set<Lato>) -> Double { l.reduce(0) { $0 + hypot(nodi[$1.a].x - nodi[$1.b].x, nodi[$1.a].z - nodi[$1.b].z) } }
    private static func giro(_ f: [Int]) -> Set<Lato> { Set(f.indices.map { Lato(f[$0], f[($0 + 1) % f.count]) }) }

    private mutating func pota() {
        // Ciò che non è collegato al bordo sarebbe un'isola in mezzo a un ambiente.
        var visti = Set(bordo.flatMap { [$0.a, $0.b] }), cresce = true
        while cresce { cresce = false; for l in lati where visti.contains(l.a) != visti.contains(l.b) { visti.insert(l.a); visti.insert(l.b); cresce = true } }
        lati = lati.filter { visti.contains($0.a) }
        while true {
            var grado: [Int: Int] = [:]
            for l in lati { grado[l.a, default: 0] += 1; grado[l.b, default: 0] += 1 }
            let resta = lati.filter { grado[$0.a]! > 1 && grado[$0.b]! > 1 }
            if resta.count == lati.count { return }
            lati = resta
        }
    }

    /// Le facce del disegno: da ogni lato si gira sempre dalla stessa parte.
    private func percorri() -> [[Int]] {
        var vicini: [Int: [Int]] = [:]
        for l in lati { vicini[l.a, default: []].append(l.b); vicini[l.b, default: []].append(l.a) }
        func angolo(_ a: Int, _ b: Int) -> Double { atan2(nodi[b].z - nodi[a].z, nodi[b].x - nodi[a].x) }
        for (n, v) in vicini { vicini[n] = v.sorted { angolo(n, $0) < angolo(n, $1) } }
        struct Passo: Hashable { let a, b: Int }
        var fatti = Set<Passo>(), r: [[Int]] = []
        for l in lati.sorted(by: { ($0.a, $0.b) < ($1.a, $1.b) }) { for via in [Passo(a: l.a, b: l.b), Passo(a: l.b, b: l.a)] where !fatti.contains(via) {
            var f: [Int] = [], p = via
            while fatti.insert(p).inserted {
                f.append(p.a)
                let v = vicini[p.b]!, i = v.firstIndex(of: p.a)!
                p = Passo(a: p.b, b: v[(i + v.count - 1) % v.count])
            }
            // Il giro esterno ha verso opposto; ciò che sta fuori dal pavimento non è un ambiente.
            let q = f.map { nodi[$0] }
            guard Self.verso(q) > 1e-6, Geometria.contiene(pavimento, Geometria.puntoInterno(q)) else { continue }
            r.append(f)
        } }
        return r
    }

    private static func verso(_ p: [Punto]) -> Double { p.indices.reduce(0) { let a = p[$1], b = p[($1 + 1) % p.count]; return $0 + a.x * b.z - b.x * a.z } }
    /// Senza i vertici allineati, che non aggiungono nulla.
    static func semplice(_ p: [Punto]) -> [Punto] {
        var r = p, i = 0
        while r.count > 3, i < r.count {
            let a = r[(i + r.count - 1) % r.count], b = r[(i + 1) % r.count]
            if distanza(r[i], a, b) < 0.002 { r.remove(at: i); i = max(0, i - 1) } else { i += 1 }
        }
        return r
    }
    static func proietta(_ p: Punto, _ a: Punto, _ b: Punto) -> Punto {
        let dx = b.x - a.x, dz = b.z - a.z, l = dx * dx + dz * dz, t = l > 0 ? min(1, max(0, ((p.x - a.x) * dx + (p.z - a.z) * dz) / l)) : 0
        return Punto(a.x + t * dx, 0, a.z + t * dz)
    }
    static func distanza(_ p: Punto, _ a: Punto, _ b: Punto) -> Double { let q = proietta(p, a, b); return hypot(q.x - p.x, q.z - p.z) }
    private static func incrocio(_ a: Punto, _ b: Punto, _ c: Punto, _ d: Punto) -> Punto? {
        let rx = b.x - a.x, rz = b.z - a.z, sx = d.x - c.x, sz = d.z - c.z, den = rx * sz - rz * sx
        guard abs(den) > 1e-9 * hypot(rx, rz) * hypot(sx, sz) else { return nil }
        let t = ((c.x - a.x) * sz - (c.z - a.z) * sx) / den, u = ((c.x - a.x) * rz - (c.z - a.z) * rx) / den
        return (-1e-9...1 + 1e-9).contains(t) && (-1e-9...1 + 1e-9).contains(u) ? Punto(a.x + t * rx, 0, a.z + t * rz) : nil
    }
}

extension Stanza {
    /// La stanza divisa. Il primo ambiente conserva l'identità; un muro fra due ambienti va a entrambi, come fra stanze rilevate separatamente.
    public func divisa(in aree: [[Punto]], nomi: [String]) -> [Stanza] {
        guard aree.count > 1, let suolo = superfici.first(where: { $0.tipo == .pavimento }) else { return [self] }
        func dove(_ p: Punto) -> Int? { aree.firstIndex { Geometria.contiene($0, p) } }
        func lontano(_ p: Punto, _ i: Int) -> Double { aree[i].indices.map { Divisione.distanza(p, aree[i][$0], aree[i][($0 + 1) % aree[i].count]) }.min() ?? .infinity }
        func vicina(_ p: Punto) -> Int { dove(p) ?? aree.indices.min { lontano(p, $0) < lontano(p, $1) }! }

        var r = aree.indices.map { i -> Stanza in
            var s = Stanza(id: i == 0 ? id : UUID(), nome: nomi.indices.contains(i) ? nomi[i] : "\(nome) \(i + 1)", acquisita: acquisita)
            s.collocazione = collocazione; s.riferimento = riferimento; s.divisaDa = divisaDa ?? id; s.scostamento = scostamento
            let y = Geometria.contorno(suolo).reduce(0) { $0 + $1.y } / Double(Geometria.contorno(suolo).count)
            var f = Superficie.pavimento(aree[i].map { Punto($0.x, y, $0.z) }, provenienza: suolo.provenienza)
            if i == 0 { f.id = suolo.id }
            f.affidabilita = suolo.affidabilita; f.scansione = suolo.scansione == nil ? nil : Misure(larghezza: f.larghezza, altezza: f.altezza)
            s.superfici = [f]; return s
        }
        /// Per ogni muro, i pezzi: ambiente, tratto lungo il muro, nuovo identificatore.
        var pezzi: [UUID: [(area: Int, da: Double, a: Double, id: UUID)]] = [:]
        for m in superfici where m.tipo == .muro {
            let (a, b) = Geometria.base(m), l = max(hypot(b.x - a.x, b.z - a.z), 1e-9), u = Punto((b.x - a.x) / l, 0, (b.z - a.z) / l)
            let passi = max(4, Int((l / 0.05).rounded(.up)))
            var tratti: [(area: Int, da: Double, a: Double)] = []
            for lato in [-1.0, 1] {
                // Ambiente visto da questo lato, passo per passo. Dove il muro prosegue oltre l'ambiente non c'è nulla.
                var file: [(area: Int?, da: Int, a: Int)] = []
                for k in 0..<passi {
                    let t = (Double(k) + 0.5) / Double(passi) * l
                    let x = [0.12, 0.3].lazy.compactMap { d in dove(Punto(a.x + u.x * t - u.z * d * lato, 0, a.z + u.z * t + u.x * d * lato)) }.first
                    if let e = file.last, e.area == x { file[file.count - 1].a = k + 1 } else { file.append((x, k, k + 1)) }
                }
                func lungo(_ f: (area: Int?, da: Int, a: Int)) -> Double { Double(f.a - f.da) * l / Double(passi) }
                // Gli angoli danno interruzioni e tratti minimi, che non sono muri di un altro ambiente.
                while file.count > 1, let i = file.indices.filter({ lungo(file[$0]) < (file[$0].area == nil ? 0.35 : 0.2) }).min(by: { lungo(file[$0]) < lungo(file[$1]) }) {
                    let accanto = [i - 1, i + 1].filter(file.indices.contains)
                    file[i].area = accanto.compactMap { file[$0].area }.first
                    for k in file.indices.dropFirst().reversed() where file[k].area == file[k - 1].area { file[k - 1].a = file[k].a; file.remove(at: k) }
                }
                tratti += file.compactMap { f in f.area.map { ($0, Double(f.da) * l / Double(passi), Double(f.a) * l / Double(passi)) } }
            }
            if tratti.isEmpty { tratti = [(vicina(Punto((a.x + b.x) / 2, 0, (a.z + b.z) / 2)), 0, l)] }
            // I due lati dello stesso ambiente sono un muro solo.
            var uniti: [(area: Int, da: Double, a: Double)] = []
            for t in tratti.sorted(by: { ($0.area, $0.da) < ($1.area, $1.da) }) {
                if let e = uniti.last, e.area == t.area, t.da <= e.a + 1e-6 { uniti[uniti.count - 1].a = max(e.a, t.a) } else { uniti.append(t) }
            }
            // Un tratto che nessuno vede resta al pezzo accanto: nessun muro si perde.
            var fine = 0.0
            for i in uniti.indices.sorted(by: { uniti[$0].da < uniti[$1].da }) {
                if uniti[i].da > fine + 1e-6 { if let p = uniti.indices.first(where: { abs(uniti[$0].a - fine) < 1e-6 }) { uniti[p].a = uniti[i].da } else { uniti[i].da = fine } }
                fine = max(fine, uniti[i].a)
            }
            if fine < l - 1e-6, let p = uniti.indices.first(where: { abs(uniti[$0].a - fine) < 1e-6 }) { uniti[p].a = l }
            // L'identità resta al pezzo più lungo; a parità, all'ambiente che conserva la sua.
            let primo = uniti.indices.min { (-(uniti[$0].a - uniti[$0].da), uniti[$0].area) < (-(uniti[$1].a - uniti[$1].da), uniti[$1].area) }
            pezzi[m.id] = uniti.indices.map { i in
                let t = uniti[i], nuovo = i == primo ? m.id : UUID()
                r[t.area].superfici.append(m.tratto(t.da, t.a, id: nuovo)); return (t.area, t.da, t.a, nuovo)
            }
        }
        for x in superfici where x.tipo != .muro && x.tipo != .pavimento {
            let (a, b) = Geometria.base(x), l = max(hypot(b.x - a.x, b.z - a.z), 1e-9), u = Punto((b.x - a.x) / l, 0, (b.z - a.z) / l), c = Punto((a.x + b.x) / 2, 0, (a.z + b.z) / 2)
            let sue = Set([-1.0, 1].compactMap { lato in [0.12, 0.3].lazy.compactMap { d in dove(Punto(c.x - u.z * d * lato, 0, c.z + u.x * d * lato)) }.first })
            for (n, i) in (sue.isEmpty ? [vicina(c)] : sue.sorted()).enumerated() {
                var y = x; if n > 0 { y.id = UUID() }
                // Resta legata al pezzo di muro che la contiene.
                if let g = x.genitoreID, let p = pezzi[g], let m = superfici.first(where: { $0.id == g }) {
                    let o = Geometria.base(m).0, t = hypot(c.x - o.x, c.z - o.z), suoi = p.filter { $0.area == i }
                    y.genitoreID = (suoi.first { ($0.da - 0.05...$0.a + 0.05).contains(t) } ?? suoi.first)?.id
                }
                r[i].superfici.append(y)
            }
        }
        for o in oggetti { r[vicina(o.trasformata.origine)].oggetti.append(o) }
        return r
    }
}

extension Superficie {
    /// Una parte di un muro, da `da` ad `a` metri dal suo inizio.
    func tratto(_ da: Double, _ a: Double, id nuovo: UUID) -> Superficie {
        var s = self; s.id = nuovo
        guard da > 1e-6 || a < larghezza - 1e-6 else { return s }
        let x0 = da - larghezza / 2, x1 = a - larghezza / 2, c = (x0 + x1) / 2
        s.larghezza = a - da; s.trasformata = trasformata.componi(Trasformata(x: c))
        // Non si sa quale parte fosse quella non vista.
        if s.vista?.esito == .parziale || s.vista?.esito == .coperta { s.vista = nil }
        // La misura presa sul muro intero non vale per una parte. L'altezza sì.
        s.scansione = scansione.map { Misure(larghezza: $0.larghezza == nil || aMano?.larghezza != nil ? nil : a - da, altezza: $0.altezza) }
        s.aMano = aMano?.altezza.map { Misure(altezza: $0) }
        if contorno.count >= 3 {
            var p = contorno
            for (limite, segno) in [(x0, 1.0), (x1, -1.0)] {
                p = p.indices.flatMap { i -> [Punto] in
                    let q = p[i], n = p[(i + 1) % p.count], dq = (q.x - limite) * segno, dn = (n.x - limite) * segno
                    var r = dq >= 0 ? [q] : []
                    if (dq >= 0) != (dn >= 0) { let t = dq / (dq - dn); r.append(Punto(limite, q.y + (n.y - q.y) * t, q.z + (n.z - q.z) * t)) }
                    return r
                }
            }
            s.contorno = p.count >= 3 ? p.map { Punto($0.x - c, $0.y, $0.z) } : []
        }
        return s
    }
}

extension Proprieta {
    /// Divide una stanza e riassegna ciò che conteneva in base alla posizione. Falso se non c'è nulla da dividere.
    /// Gli ambienti in `senza` si tolgono perché un'altra stanza li comprende già: i loro muri e mobili spariscono, note, misure e scale passano a quella.
    public mutating func dividi(_ id: UUID, in tutte: [[Punto]], nomi scritti: [String], senza: Set<Int> = []) -> Bool {
        let restano = tutte.indices.filter { !senza.contains($0) }, ordine = restano + tutte.indices.filter(senza.contains)
        guard !restano.isEmpty else { return false }
        // Il primo che resta conserva l'identità.
        let aree = ordine.map { tutte[$0] }, nomi = ordine.map { scritti.indices.contains($0) ? scritti[$0] : "" }
        for e in edifici.indices { for f in edifici[e].piani.indices { guard let i = edifici[e].piani[f].stanze.firstIndex(where: { $0.id == id }) else { continue }
            let prima = edifici[e].piani[f].stanze[i], divise = prima.divisa(in: aree, nomi: nomi)
            guard divise.count > 1 else { return false }
            var rimaste = Array(divise.prefix(restano.count))
            // Un pavimento ritagliato non è più quello di una copia già esportata.
            if !senza.isEmpty { for k in rimaste.indices { for x in rimaste[k].superfici.indices where rimaste[k].superfici[x].tipo == .pavimento { rimaste[k].superfici[x].id = UUID() } } }
            let centri = senza.map { Geometria.puntoInterno(tutte[$0]) }
            let ospiti = edifici[e].piani[f].stanze.filter { s in s.id != id && !s.allAperto && s.superfici.contains { x in x.tipo == .pavimento && centri.contains { Geometria.contiene(Geometria.contorno(x), $0) } } }
            let nuove = rimaste + ospiti, altrui = Set(ospiti.map(\.id))
            edifici[e].piani[f].stanze.replaceSubrange(i...i, with: rimaste)
            for n in note.indices where note[n].stanzaID == id {
                // `posizione` è dov'era il telefono: conta prima il muro indicato, che può essere di un altro ambiente.
                let p = note[n].posizione, sua = prima.superfici.first { $0.id == note[n].superficieID }
                guard let sua else { note[n].stanzaID = (p.flatMap { Self.scegli(nuove, $0) } ?? nuove[0]).id; continue }
                let mira = Self.colpo(note[n], sua), dentro = p.flatMap { Self.scegli(nuove, $0)?.id }
                let candidate = nuove.compactMap { s -> (stanza: UUID, muro: UUID, d: Double)? in
                    guard let k = Self.uguale(sua, in: s, vicino: mira, altrui: altrui.contains(s.id)), let x = s.superfici.first(where: { $0.id == k }) else { return nil }
                    let (a, b) = Geometria.base(x); return (s.id, k, Divisione.distanza(mira, a, b))
                }
                let minima = candidate.map(\.d).min() ?? 0, buone = candidate.filter { $0.d < minima + 0.05 }
                if let c = buone.first(where: { $0.stanza == dentro }) ?? buone.first { note[n].stanzaID = c.stanza; note[n].superficieID = c.muro } else { note[n].stanzaID = dentro ?? nuove[0].id; note[n].superficieID = nil }
            }
            riassegna(id, a: nuove, muriDi: prima, altrui: altrui); return true
        } }
        return false
    }

    /// Dove la nota puntava sul muro; se non si sa, dov'era il telefono o il centro del muro.
    private static func colpo(_ n: Nota, _ m: Superficie) -> Punto {
        let o = m.trasformata.origine, z = m.trasformata.ruota(Punto(0, 0, 1))
        guard let p = n.posizione else { return o }
        guard let d = n.direzione else { return p }
        let den = d.x * z.x + d.y * z.y + d.z * z.z, t = ((o.x - p.x) * z.x + (o.y - p.y) * z.y + (o.z - p.z) * z.z) / (abs(den) > 1e-6 ? den : .infinity)
        return t > 0 ? Punto(p.x + d.x * t, p.y + d.y * t, p.z + d.z * t) : p
    }

    static func scegli(_ s: [Stanza], _ p: Punto) -> Stanza? { Piano(nome: "", indice: 0, quota: 0, stanze: s).stanza(vicina: p) }
    /// Lo stesso muro in un altro ambiente: intero, una sua parte, o quello di cui era parte.
    private static func uguale(_ m: Superficie?, in s: Stanza, vicino p: Punto, altrui: Bool = false) -> UUID? {
        guard let m else { return nil }
        let (c, d) = Geometria.base(m)
        return s.superfici.filter { $0.tipo == m.tipo }.compactMap { x -> (UUID, Double)? in
            let (a, b) = Geometria.base(x)
            // In un'altra stanza la stessa parete è ripresa a parte: basta che sia parallela e passi vicino a quel punto.
            if altrui {
                let l = max(hypot(b.x - a.x, b.z - a.z) * hypot(d.x - c.x, d.z - c.z), 1e-9), storta = abs((b.x - a.x) * (d.z - c.z) - (b.z - a.z) * (d.x - c.x)) / l
                let k = Divisione.distanza(p, a, b); return storta < 0.2 && k < 0.3 ? (x.id, k) : nil
            }
            let parte = max(Divisione.distanza(a, c, d), Divisione.distanza(b, c, d)) < 0.05, intero = max(Divisione.distanza(c, a, b), Divisione.distanza(d, a, b)) < 0.05
            return parte || intero ? (x.id, Divisione.distanza(p, a, b)) : nil
        }.min { $0.1 < $1.1 }?.0
    }

    /// Misure, access point, impianti e scale passano all'ambiente in cui si trovano. Bandierine e letture del nord non dipendono dall'ambiente.
    mutating func riassegna(_ id: UUID, a nuove: [Stanza], muriDi prima: Stanza?, altrui: Set<UUID> = []) {
        for n in (wifi ?? []).indices where wifi![n].stanzaID == id { wifi![n].stanzaID = Self.scegli(nuove, wifi![n].posizione)?.id }
        for n in (accessPoint ?? []).indices where accessPoint![n].stanzaID == id { accessPoint![n].stanzaID = Self.scegli(nuove, accessPoint![n].posizione)?.id }
        for n in (impianti ?? []).indices where impianti![n].stanzaID == id {
            let muro = impianti![n].superficieID
            // Su un muro divisorio non si sa più da che parte è stato toccato: decide il lato in cui cade il punto.
            guard let s = Self.scegli(nuove, impianti![n].posizione) else { continue }
            impianti![n].stanzaID = s.id
            if let muro, !s.superfici.contains(where: { $0.id == muro }) { impianti![n].superficieID = Self.uguale(prima?.superfici.first { $0.id == muro }, in: s, vicino: impianti![n].posizione, altrui: altrui.contains(s.id)) }
        }
        for n in (scale ?? []).indices {
            if let c = scale![n].partenza, c.stanzaID == id { scale![n].partenza!.stanzaID = Self.scegli(nuove, c.davanti)?.id ?? id }
            if let c = scale![n].arrivo, c.stanzaID == id { scale![n].arrivo!.stanzaID = Self.scegli(nuove, c.davanti)?.id ?? id }
        }
    }
}
