import Foundation

/// Il tetto ricavato dai muri dell'ultimo piano che hanno la cima inclinata: pendenza, colmo e quota di gronda sono misurati (R45).
/// La sporgenza oltre i muri non si vede da dentro: è un valore abituale, e chi disegna lo dichiara.
public struct Tetto: Codable, Sendable, Equatable {
    /// Indice del piano che copre.
    public let piano: Int
    /// Falde: angoli [x, y, altezza dal pavimento di quel piano], in metri nel disegno.
    public let facce: [[[Double]]]
    public let sporgenza: Double
    /// Pendenza di ogni falda, in gradi.
    public let pendenze: [Double]

    static let sporge = 0.5

    /// Un tratto inclinato della cima di un muro, da sotto a sopra.
    struct Tratto { let basso, alto: Punto; var corsa: Double { hypot(alto.x - basso.x, alto.z - basso.z) } }

    /// I tratti fra 5 e 60 gradi, lunghi almeno mezzo metro. `suolo`: quota del pavimento.
    static func tratti(_ s: Stanza, suolo: Double, _ t: (Punto) -> Punto) -> [Tratto] {
        s.superfici.filter { $0.tipo == .muro && $0.contorno.count > 3 }.flatMap { m -> [Tratto] in
            let c = m.contorno, medio = (c.map(\.y).min()! + c.map(\.y).max()!) / 2
            return c.indices.compactMap { i in
                let a = c[i], b = c[(i + 1) % c.count], dx = abs(b.x - a.x), dy = abs(b.y - a.y)
                // La base di un muro può essere inclinata anche lei, lungo una scala: qui conta la cima.
                guard dx >= 0.5, dy / dx > tan(5 * .pi / 180), dy / dx < tan(60 * .pi / 180), (a.y + b.y) / 2 > medio - dy else { return nil }
                func q(_ p: Punto) -> Punto { let g = m.trasformata.applica(p), d = t(g); return Punto(d.x, g.y - suolo, d.z) }
                let v = [q(a), q(b)].sorted { $0.y < $1.y }; return Tratto(basso: v[0], alto: v[1])
            }
        }
    }

    /// `pianta`: le stanze del più grande dei due piani più alti; `ingombro`: gli angoli di entrambi. Niente tetto se le misure non bastano o non concordano, o se la casa non è circa un rettangolo.
    init?(piano: Int, tratti: [Tratto], pianta: [[[Double]]], ingombro p: [[Double]]) {
        guard p.count > 2 else { return nil }
        let lati = [0, 1].map { k in (p.map { $0[k] }.min()!, p.map { $0[k] }.max()!) }
        // Un tratto vale se sale lungo un asse: su un muro obliquo la pendenza sembra minore di quella vera.
        func lungo(_ k: Int, _ verso: Double) -> [(s: Double, z: Double, m: Double, peso: Double)] {
            tratti.compactMap { t in
                let d = [t.alto.x - t.basso.x, t.alto.z - t.basso.z], c = d[k] * verso / t.corsa; guard c > cos(10 * .pi / 180) else { return nil }
                return (((k == 0 ? t.alto.x + t.basso.x : t.alto.z + t.basso.z)) / 2, (t.alto.y + t.basso.y) / 2, (t.alto.y - t.basso.y) / d[k], t.corsa)
            }
        }
        /// La falda che sale in un verso: z = m·s + q, dai tratti che concordano entro 35 cm.
        func falda(_ k: Int, _ verso: Double) -> (m: Double, q: Double, peso: Double, usati: [(s: Double, z: Double)])? {
            var v = lungo(k, verso); guard !v.isEmpty else { return nil }
            func media(_ f: ((s: Double, z: Double, m: Double, peso: Double)) -> Double) -> Double { v.reduce(0) { $0 + f($1) * $1.peso } / v.reduce(0) { $0 + $1.peso } }
            let lungo = v.max { $0.peso < $1.peso }!, tutto = v.reduce(0) { $0 + $1.peso }
            v = v.filter { abs($0.z - (lungo.z + lungo.m * ($0.s - lungo.s))) < 0.35 && abs(atan($0.m) - atan(lungo.m)) < 6 * .pi / 180 }
            let peso = v.reduce(0) { $0 + $1.peso }; guard peso >= 1.5, peso > tutto / 2 else { return nil }
            let m = media { $0.m }; return (m, media { $0.z - m * $0.s }, peso, v.flatMap { t in [-0.5, 0.5].map { (t.s + $0 * t.peso, t.z + $0 * t.peso * t.m) } })
        }
        let scelte = [0, 1].map { k in (k, falda(k, 1), falda(k, -1)) }
        guard let (k, su, giu) = scelte.max(by: { ($0.1?.peso ?? 0) + ($0.2?.peso ?? 0) < ($1.1?.peso ?? 0) + ($1.2?.peso ?? 0) }), su != nil || giu != nil else { return nil }
        // Falde misurate anche sull'altro asse: è un tetto a padiglione, e due falde non lo descrivono.
        guard scelte[1 - k].1 == nil, scelte[1 - k].2 == nil else { return nil }
        // La casa è un rettangolo solo se le stanze lo riempiono quasi tutto.
        let area = pianta.reduce(0.0) { $0 + abs(Tetto.area($1)) }, piena = (lati[0].1 - lati[0].0) * (lati[1].1 - lati[1].0); guard area > piena * 0.65 else { return nil }
        let e = Tetto.sporge, (s0, s1) = (lati[k].0 - e, lati[k].1 + e), (w0, w1) = (lati[1 - k].0 - e, lati[1 - k].1 + e)
        func faccia(_ f: (m: Double, q: Double, peso: Double, usati: [(s: Double, z: Double)]), _ a: Double, _ b: Double) -> [[Double]] {
            [(a, w0), (b, w0), (b, w1), (a, w1)].map { s, w in (k == 0 ? [s, w] : [w, s]) + [f.m * s + f.q] }.map { $0.map { ($0 * 100).rounded() / 100 } }
        }
        if let su, let giu {
            let colmo = (giu.q - su.q) / (su.m - giu.m); guard colmo > lati[k].0 + 0.5, colmo < lati[k].1 - 0.5 else { return nil }
            // Ogni muro usato deve toccare il tetto disegnato: falde sfalsate e impluvi non hanno questa forma.
            guard (su.usati + giu.usati).allSatisfy({ abs(min(su.m * $0.s + su.q, giu.m * $0.s + giu.q) - $0.z) < 0.35 }) else { return nil }
            facce = [faccia(su, s0, colmo), faccia(giu, colmo, s1)]; pendenze = [su.m, -giu.m].map { (atan($0) * 1800 / .pi).rounded() / 10 }
        } else {
            // Una falda sola va misurata da un lato all'altro: altrimenti l'altra metà della casa non si conosce.
            let f = (su ?? giu)!, corsa = f.usati.map(\.s); guard corsa.max()! - corsa.min()! > (lati[k].1 - lati[k].0) * 0.75, lungo(k, su == nil ? 1 : -1).isEmpty else { return nil }
            facce = [faccia(f, s0, s1)]; pendenze = [(abs(atan(f.m)) * 1800 / .pi).rounded() / 10]
        }
        // Sotto la gronda deve restare almeno un muretto: altrimenti si sta leggendo altro, per esempio una scala.
        guard facce.joined().allSatisfy({ $0[2] > 0 }) else { return nil }
        self.piano = piano; sporgenza = e
    }
    private static func area(_ p: [[Double]]) -> Double { p.indices.reduce(0) { let a = p[$1], b = p[($1 + 1) % p.count]; return $0 + (a[0] * b[1] - b[0] * a[1]) / 2 } }
}
