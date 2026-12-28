import Foundation

public enum Geometria {
    /// Area in pianta (piano XZ) con la formula di Gauss.
    public static func area(_ p: [Punto]) -> Double {
        guard p.count >= 3 else { return 0 }
        var s = 0.0
        for i in p.indices { let a = p[i], b = p[(i + 1) % p.count]; s += a.x * b.z - b.x * a.z }
        return abs(s) / 2
    }

    /// Punto dove scrivere il nome: il centro, o un punto interno se il centro cade fuori (stanze a L).
    public static func puntoInterno(_ p: [Punto]) -> Punto {
        let n = Double(max(p.count, 1)), c = Punto(p.reduce(0) { $0 + $1.x } / n, 0, p.reduce(0) { $0 + $1.z } / n)
        if p.count < 3 || contiene(p, c) { return c }
        let quote = Set(p.map(\.z)).sorted()
        var migliore = c, largo = 0.0
        for (z0, z1) in zip(quote, quote.dropFirst()) {
            let z = (z0 + z1) / 2
            let xs = p.indices.compactMap { i -> Double? in
                let a = p[i], b = p[(i + 1) % p.count]
                return (a.z > z) != (b.z > z) ? a.x + (b.x - a.x) * (z - a.z) / (b.z - a.z) : nil
            }.sorted()
            for i in stride(from: 0, to: xs.count - 1, by: 2) where xs[i + 1] - xs[i] > largo {
                largo = xs[i + 1] - xs[i]; migliore = Punto((xs[i] + xs[i + 1]) / 2, 0, z)
            }
        }
        return migliore
    }

    /// Vero se il punto, in pianta, è dentro il poligono.
    public static func contiene(_ p: [Punto], _ q: Punto) -> Bool {
        var dentro = false
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            if (a.z > q.z) != (b.z > q.z), q.x < (b.x - a.x) * (q.z - a.z) / (b.z - a.z) + a.x { dentro.toggle() }
        }
        return dentro
    }

    /// Estremi della base di una superficie verticale, in coordinate della proprietà.
    public static func base(_ s: Superficie) -> (Punto, Punto) {
        let w = s.larghezza / 2, h = -s.altezza / 2
        return (s.trasformata.applica(Punto(-w, h, 0)), s.trasformata.applica(Punto(w, h, 0)))
    }

    /// Contorno di una superficie in coordinate della proprietà.
    public static func contorno(_ s: Superficie) -> [Punto] {
        let w = s.larghezza / 2, h = s.altezza / 2
        let locale = s.contorno.count >= 3 ? s.contorno
            : [Punto(-w, -h, 0), Punto(w, -h, 0), Punto(w, h, 0), Punto(-w, h, 0)]
        return locale.map(s.trasformata.applica)
    }

    /// Area calpestabile lorda del pavimento rilevato; nil se il pavimento non è stato acquisito.
    public static func areaPavimento(_ stanza: Stanza) -> Double? {
        let p = stanza.superfici.filter { $0.tipo == .pavimento }
        return p.isEmpty ? nil : p.reduce(0) { $0 + area(contorno($1)) }
    }

    /// Superficie delle pareti al netto di porte, finestre e aperture (ipotesi: aperture rettangolari).
    public static func areaParetiNetta(_ stanza: Stanza) -> Double {
        let somma = { (t: Set<TipoSuperficie>) in
            stanza.superfici.filter { t.contains($0.tipo) }.reduce(0) { $0 + $1.larghezza * $1.altezza }
        }
        return max(0, somma([.muro]) - somma([.porta, .finestra, .apertura]))
    }

    /// Superficie verticale colpita dal raggio, la più vicina. Le aperture vincono sul muro che le contiene.
    public static func superficieColpita(da o: Punto, verso d: Punto, in superfici: [Superficie]) -> UUID? {
        var migliore: (id: UUID, t: Double, muro: Bool)?
        for s in superfici where s.tipo != .pavimento {
            let m = s.trasformata.m, c = s.trasformata.origine
            func punto(_ i: Int, _ x: Double, _ y: Double, _ z: Double) -> Double { m[i] * x + m[i + 1] * y + m[i + 2] * z }
            let den = punto(8, d.x, d.y, d.z)
            guard abs(den) > 1e-6 else { continue }
            let t = punto(8, c.x - o.x, c.y - o.y, c.z - o.z) / den
            guard t > 0 else { continue }
            let q = (o.x + d.x * t - c.x, o.y + d.y * t - c.y, o.z + d.z * t - c.z)
            guard abs(punto(0, q.0, q.1, q.2)) <= s.larghezza / 2, abs(punto(4, q.0, q.1, q.2)) <= s.altezza / 2 else { continue }
            let muro = s.tipo == .muro
            if let b = migliore {
                let complanari = abs(t - b.t) < 0.25
                if complanari ? !(b.muro && !muro) && !(b.muro == muro && t < b.t) : t >= b.t { continue }
            }
            migliore = (s.id, t, muro)
        }
        return migliore?.id
    }
}
