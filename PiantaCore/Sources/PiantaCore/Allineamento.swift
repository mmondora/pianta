import Foundation

/// Rimette a posto le stanze quando tra una ripresa e l'altra ARKit ha perso la posizione. Decide l'utente: qui ci sono
/// l'aggancio ai muri e i suggerimenti dalle porte. Senza una rilocalizzazione la ripresa può risultare anche ruotata attorno alla verticale.
public enum Allineamento {
    public struct Proposta: Sendable, Equatable, Identifiable {
        public var id: String { "\(porta)-\(altraPorta)" }
        public let porta, altraPorta, altraStanza: UUID
        public let spostamento: Punto
        /// Area in pianta condivisa con le altre stanze dopo lo spostamento, m².
        public let sovrapposizione: Double
        public var distanza: Double { (spostamento.x * spostamento.x + spostamento.y * spostamento.y + spostamento.z * spostamento.z).squareRoot() }
    }

    /// Applica le collocazioni confermate dall'utente a un piano; le note si muovono con la loro stanza.
    public static func applica(_ mosse: [UUID: Trasformata], piano: UUID, a p: inout Proprieta, come: Provenienza? = .dichiarato) {
        for e in p.edifici.indices { for f in p.edifici[e].piani.indices where p.edifici[e].piani[f].id == piano {
            for i in p.edifici[e].piani[f].stanze.indices {
                let id = p.edifici[e].piani[f].stanze[i].id
                guard let t = mosse[id] else { continue }
                colloca(&p.edifici[e].piani[f].stanze[i], t, come: come)
                for n in (p.scale ?? []).indices {
                    if p.scale?[n].partenza?.stanzaID == id { p.scale![n].partenza!.muovi(t) }
                    if p.scale?[n].arrivo?.stanzaID == id { p.scale![n].arrivo!.muovi(t) }
                }
                for n in (p.nord ?? []).indices where p.nord?[n].stanzaID == id { p.nord![n].verso = t.ruota(p.nord![n].verso) }
                for n in p.note.indices where p.note[n].stanzaID == id { muovi(&p.note[n], t) }
                for n in (p.wifi ?? []).indices where p.wifi?[n].stanzaID == id { p.wifi![n].posizione = t.applica(p.wifi![n].posizione) }
                for n in (p.accessPoint ?? []).indices where p.accessPoint?[n].stanzaID == id { p.accessPoint![n].posizione = t.applica(p.accessPoint![n].posizione) }
                for n in (p.bandierine ?? []).indices where p.bandierine?[n].stanzaID == id { p.bandierine![n].posizione = p.bandierine![n].posizione.map(t.applica) }
                if p.sito?.stanzaID == id { p.sito!.posizione = t.applica(p.sito!.posizione); p.sito!.verso = t.ruota(p.sito!.verso) }
                for n in (p.impianti ?? []).indices where p.impianti?[n].segue == id { p.impianti![n].posizione = t.applica(p.impianti![n].posizione) }
            }
            if let q = riferimento(p.edifici[e].piani[f].stanze).flatMap(quota) { p.edifici[e].piani[f].quota = q }
        } }
    }

    public static func muovi(_ n: inout Nota, _ t: Trasformata) {
        n.posizione = n.posizione.map(t.applica); n.direzione = n.direzione.map(t.ruota)
    }

    /// Dove mettere la prima stanza di una ripresa nuova, che non ha nulla in comune con le altre: muri paralleli a quelli esistenti,
    /// accanto alle stanze dello stesso piano oppure sopra o sotto il piano più vicino. È solo un punto di partenza da correggere a mano.
    public static func collocazioneIniziale(_ st: Stanza, piano: UUID, in p: Proprieta) -> Trasformata? {
        guard let piani = p.edifici.first(where: { $0.piani.contains { $0.id == piano } })?.piani, let mio = piani.first(where: { $0.id == piano }) else { return nil }
        let vicino = piani.filter { $0.id != piano && !$0.stanze.isEmpty }.min { abs($0.indice - mio.indice) < abs($1.indice - mio.indice) }
        let altre = mio.stanze.isEmpty ? vicino?.stanze ?? [] : mio.stanze
        guard !altre.isEmpty, let c = centro([st]), let suo = centro(altre) else { return nil }
        let giro = Trasformata.rotazione(rotazioneParallela([st], a: altre), attorno: c)
        var girata = st; colloca(&girata, giro)
        guard let r = limiti([girata]), let l = limiti(altre) else { return nil }
        let alto = { (s: [Stanza]) in s.flatMap(\.superfici).filter { $0.tipo == .muro }.map(\.altezza).max() ?? 0 }
        let pavimento = quota(girata) ?? 0, base = riferimento(altre).flatMap(quota) ?? 0
        var d = Punto(suo.x - c.x, base - pavimento, suo.z - c.z)
        if !mio.stanze.isEmpty { d.x = l.x1 + 1 - r.x0 }
        // Lo spessore del solaio non è misurato: i piani si toccano.
        else if let vicino { d.y += mio.indice > vicino.indice ? alto(altre) : -alto([girata]) }
        return Trasformata(x: d.x, y: d.y, z: d.z).componi(giro)
    }

    /// Angolo più piccolo che rende i muri paralleli o perpendicolari a quelli delle altre stanze.
    public static func rotazioneParallela(_ s: [Stanza], a altre: [Stanza]) -> Double {
        guard let a = direzione(s), let b = direzione(altre) else { return 0 }
        var d = (b - a).truncatingRemainder(dividingBy: .pi / 2)
        if d > .pi / 4 { d -= .pi / 2 } else if d <= -.pi / 4 { d += .pi / 2 }
        return -d
    }

    /// Direzione prevalente dei muri, a meno di 90°: media sull'angolo quadruplo, pesata con la lunghezza.
    static func direzione(_ s: [Stanza]) -> Double? {
        var x = 0.0, y = 0.0
        for (_, a, b) in s.flatMap(\.lati) {
            let t = 4 * atan2(b.z - a.z, b.x - a.x), l = hypot(b.x - a.x, b.z - a.z)
            x += l * cos(t); y += l * sin(t)
        }
        return hypot(x, y) > 1e-6 ? atan2(y, x) / 4 : nil
    }

    /// Lo stesso segmento messo parallelo ai muri della stanza, se lo è già quasi (12°). Gira attorno al punto di mezzo o a quello indicato.
    public static func parallela(_ p: Punto, _ q: Punto, a s: Stanza, attorno fermo: Punto? = nil) -> (Punto, Punto)? {
        guard let d = direzione([s]) else { return nil }
        let t = atan2(q.z - p.z, q.x - p.x), giusta = d + ((t - d) / (.pi / 2)).rounded() * .pi / 2, l = hypot(q.x - p.x, q.z - p.z) / 2
        guard abs(t - giusta) < 12 * .pi / 180 else { return nil }
        if let f = fermo { let verso = f == p ? 2 * l : -2 * l, altro = Punto(f.x + verso * cos(giusta), 0, f.z + verso * sin(giusta)); return f == p ? (p, altro) : (altro, q) }
        let m = Punto((p.x + q.x) / 2, 0, (p.z + q.z) / 2)
        return (Punto(m.x - l * cos(giusta), 0, m.z - l * sin(giusta)), Punto(m.x + l * cos(giusta), 0, m.z + l * sin(giusta)))
    }

    public static func limiti(_ s: [Stanza]) -> (x0: Double, x1: Double, z0: Double, z1: Double)? {
        let p = s.flatMap(\.superfici).flatMap(Geometria.contorno)
        guard let x0 = p.map(\.x).min(), let x1 = p.map(\.x).max(), let z0 = p.map(\.z).min(), let z1 = p.map(\.z).max() else { return nil }
        return (x0, x1, z0, z1)
    }
    public static func centro(_ s: [Stanza]) -> Punto? { limiti(s).map { Punto(($0.x0 + $0.x1) / 2, 0, ($0.z0 + $0.z1) / 2) } }

    /// La stanza più grande: dà la quota del piano. I terrazzi hanno spesso un gradino: contano solo se non c'è altro.
    public static func riferimento(_ tutte: [Stanza]) -> Stanza? {
        let dentro = tutte.filter { !$0.allAperto }, s = dentro.isEmpty ? tutte : dentro
        return s.max { (Geometria.areaPavimento($0) ?? 0) < (Geometria.areaPavimento($1) ?? 0) }
    }

    public struct Aggancio: Sendable {
        public let spostamento: Punto
        /// Muri che attirano, da evidenziare.
        public let guide: [Guida]
        /// Angolo, estremità o centro di una porta su cui la stanza si è fermata.
        public let punto: Punto?
    }
    public struct Guida: Sendable, Equatable { public let id: UUID; public let a, b: Punto }

    /// La calamita: porta la stanza sulla linea dei muri vicini e paralleli, al massimo in due direzioni.
    /// Con una sola direzione cerca anche estremità e porte lungo quel muro. Nil se non c'è nulla entro la soglia.
    public static func aggancia(_ st: Stanza, a altre: [Stanza], soglia: Double = 0.35) -> Aggancio? {
        struct Lato { let s: Superficie; let a, b: Punto; var l: Double { hypot(b.x - a.x, b.z - a.z) } }
        struct Trovato { let mio, suo: Lato; let d, x, z, peso: Double }
        let lati = { (s: Stanza, t: Set<TipoSuperficie>) in
            s.superfici.filter { t.contains($0.tipo) }.map { s in let (a, b) = Geometria.base(s); return Lato(s: s, a: a, b: b) }.filter { $0.l > 0.2 }
        }
        let bordi = { (s: Stanza) in s.lati.map { Lato(s: $0.s, a: $0.a, b: $0.b) }.filter { $0.l > 0.2 } }
        var trovati: [Trovato] = []
        for m in bordi(st) { for n in altre.flatMap(bordi) {
            let ux = (n.b.x - n.a.x) / n.l, uz = (n.b.z - n.a.z) / n.l
            guard abs((m.b.x - m.a.x) * ux + (m.b.z - m.a.z) * uz) / m.l > cos(5 * Double.pi / 180) else { continue }
            let d = ((n.a.x + n.b.x - m.a.x - m.b.x) * -uz + (n.a.z + n.b.z - m.a.z - m.b.z) * ux) / 2
            let t = [m.a, m.b].map { ($0.x - n.a.x) * ux + ($0.z - n.a.z) * uz }
            let comune = min(t.max()!, n.l) - max(t.min()!, 0)
            guard abs(d) <= soglia, comune >= -soglia else { continue }
            // I muri affiancati contano più di quelli soltanto in fila e dei piccoli risalti.
            trovati.append(Trovato(mio: m, suo: n, d: d, x: -uz, z: ux, peso: abs(d) + (comune >= 0.5 ? 0 : soglia)))
        } }
        trovati.sort { $0.peso < $1.peso }
        guard let p = trovati.first else { return nil }
        let guida = { (t: Trovato) in Guida(id: t.suo.s.id, a: t.suo.a, b: t.suo.b) }
        if let q = trovati.first(where: { abs($0.x * p.x + $0.z * p.z) < 0.5 && $0.peso <= soglia }) {
            let det = p.x * q.z - p.z * q.x
            return Aggancio(spostamento: Punto((p.d * q.z - q.d * p.z) / det, 0, (q.d * p.x - p.d * q.x) / det), guide: [guida(p), guida(q)], punto: nil)
        }
        // Lungo il muro: prima centro porta su centro porta, poi estremità su estremità.
        let ux = p.z, uz = -p.x, varchi: Set<TipoSuperficie> = [.porta, .apertura]
        let lungo = { (q: Punto) in q.x * ux + q.z * uz }, fuori = { (q: Punto) in q.x * p.x + q.z * p.z }
        let linea = fuori(p.suo.a), centro = { (l: Lato) in Punto((l.a.x + l.b.x) / 2, 0, (l.a.z + l.b.z) / 2) }
        let miePorte = lati(st, varchi).map(centro).filter { abs(fuori($0) + p.d - linea) < 0.1 }
        let suePorte = altre.flatMap { lati($0, varchi) }.map(centro).filter { abs(fuori($0) - linea) < 0.1 }
        var migliore: (d: Double, q: Punto)?
        func prova(_ mie: [Punto], _ sue: [Punto]) {
            for m in mie { for n in sue {
                let d = lungo(n) - lungo(m)
                if abs(d) <= soglia, abs(d) < abs(migliore?.d ?? .infinity) { migliore = (d, n) }
            } }
        }
        prova(miePorte, suePorte)
        // Più muri possono chiedere lo stesso spostamento: fra tutte le loro estremità vince la più vicina.
        if migliore == nil {
            for t in trovati where abs(t.d * t.x - p.d * p.x) + abs(t.d * t.z - p.d * p.z) < 0.01 { prova([t.mio.a, t.mio.b], [t.suo.a, t.suo.b]) }
        }
        let k = migliore?.d ?? 0
        return Aggancio(spostamento: Punto(p.d * p.x + k * ux, 0, p.d * p.z + k * uz), guide: [guida(p)], punto: migliore?.q)
    }

    /// Porte parallele, di misura simile, con i pavimenti allo stesso livello. Dalla meno sovrapposta.
    public static func proposte(per st: Stanza, contro altre: [Stanza]) -> [Proposta] {
        let varchi = { (s: Stanza) in s.superfici.filter { $0.tipo == .porta || $0.tipo == .apertura } }
        var r: [Proposta] = []
        for a in varchi(st) { for altra in altre { for b in varchi(altra) {
            guard abs(a.larghezza - b.larghezza) <= 0.45, abs(a.altezza - b.altezza) <= 0.25 else { continue }
            let u = a.trasformata.m, v = b.trasformata.m
            guard abs(u[0] * v[0] + u[2] * v[2]) >= cos(10 * Double.pi / 180) else { continue }
            let da = a.trasformata.applica(Punto(0, -a.altezza / 2, 0)), db = b.trasformata.applica(Punto(0, -b.altezza / 2, 0))
            let d = Punto(db.x - da.x, db.y - da.y, db.z - da.z)
            if let p = quota(st), let q = quota(altra), abs(p + d.y - q) > 0.15 { continue }
            let area = altre.reduce(0) { $0 + sovrapposizione(st, d, $1) }
            r.append(Proposta(porta: a.id, altraPorta: b.id, altraStanza: altra.id, spostamento: d, sovrapposizione: area))
        } } }
        return r.sorted { ($0.sovrapposizione, $0.distanza) < ($1.sovrapposizione, $1.distanza) }
    }

    public static func sposta(_ s: inout Stanza, _ d: Punto) { colloca(&s, Trasformata(x: d.x, y: d.y, z: d.z)) }

    public static func colloca(_ s: inout Stanza, _ t: Trasformata, come: Provenienza? = .dichiarato) {
        guard t != .identita else { return }
        for i in s.superfici.indices { s.superfici[i].trasformata = t.componi(s.superfici[i].trasformata); if let come, come == .ipotizzato || s.superfici[i].provenienza != .confermato { s.superfici[i].provenienza = come } }
        for i in s.oggetti.indices { s.oggetti[i].trasformata = t.componi(s.oggetti[i].trasformata); if let come { s.oggetti[i].provenienza = come } }
        s.collocazione = t.componi(s.collocazione ?? .identita)
    }

    public static func quota(_ s: Stanza) -> Double? { s.superfici.first { $0.tipo == .pavimento }?.trasformata.origine.y }

    /// Area comune dei pavimenti in pianta, su una griglia di 10 cm.
    public static func sovrapposizione(_ a: Stanza, _ d: Punto, _ b: Stanza) -> Double {
        let pa = a.superfici.filter { $0.tipo == .pavimento }.map { Geometria.contorno($0).map { Punto($0.x + d.x, 0, $0.z + d.z) } }
        let pb = b.superfici.filter { $0.tipo == .pavimento }.map(Geometria.contorno)
        let xa = pa.joined().map(\.x), xb = pb.joined().map(\.x), za = pa.joined().map(\.z), zb = pb.joined().map(\.z)
        guard let x0 = xa.min(), let x1 = xa.max(), let u0 = xb.min(), let u1 = xb.max(),
              let z0 = za.min(), let z1 = za.max(), let w0 = zb.min(), let w1 = zb.max() else { return 0 }
        var n = 0
        for x in stride(from: max(x0, u0) + 0.05, to: min(x1, u1), by: 0.1) { for z in stride(from: max(z0, w0) + 0.05, to: min(z1, w1), by: 0.1) {
            let q = Punto(x, 0, z)
            if pa.contains(where: { Geometria.contiene($0, q) }), pb.contains(where: { Geometria.contiene($0, q) }) { n += 1 }
        } }
        return Double(n) * 0.01
    }
}
