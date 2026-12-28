import Foundation

/// Il paesaggio vero attorno alla casa, ricostruito da altitudini e immagini satellitari a riquadri. Qui c'è solo il calcolo, senza rete.
public enum Panorama {
    /// Riquadro della griglia mondiale usata dalle mappe in rete.
    public struct Riquadro: Hashable, Sendable { public let z, x, y: Int }

    /// Si chiede sempre una zona di tre riquadri larghi per tre (circa 80 km alle nostre latitudini), a griglia fissa: dalla richiesta si capisce la zona, non la casa.
    public static let zonaLarga = 10, zoomQuote = 11, zoomColori = 12

    static func griglia(_ lat: Double, _ lon: Double, z: Int) -> (x: Double, y: Double) {
        let n = pow(2, Double(z)); return ((lon + 180) / 360 * n, (1 - asinh(tan(lat * .pi / 180)) / .pi) / 2 * n)
    }
    /// I riquadri da scaricare allo zoom indicato. Vuoto vicino alle regioni polari.
    public static func riquadri(lat: Double, lon: Double, zoom: Int) -> [Riquadro] {
        guard abs(lat) < 80, lat.isFinite, lon.isFinite else { return [] }
        let g = griglia(lat, lon, z: zonaLarga), k = 1 << (zoom - zonaLarga), n = 1 << zoom, x0 = (Int(g.x) - 1) * k, y0 = (Int(g.y) - 1) * k
        return (0..<(3 * k)).flatMap { j in (0..<(3 * k)).map { i in Riquadro(z: zoom, x: ((x0 + i) % n + n) % n, y: y0 + j) } }
    }

    /// Un mosaico quadrato di riquadri 256 × 256, in ordine di riga.
    public struct Mosaico: Sendable {
        public let lato: Int
        public let zoom: Int
        /// Quota in metri.
        public var quote: [Float] = []
        /// Rosso, verde e blu, tre per punto.
        public var colori: [UInt8] = []
        public init(zoom: Int) { self.zoom = zoom; lato = 3 * (1 << (zoom - Panorama.zonaLarga)) * 256 }
    }

    /// Quota codificata nei colori dei Terrain Tiles.
    public static func quota(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Float { Float(r) * 256 + Float(g) + Float(b) / 256 - 32768 }

    /// Immagine a 360° (nord al centro, est a destra; in alto lo zenit), larga il doppio dell'altezza. RGBA.
    /// `alto`: quanto sta sopra il terreno il punto da cui si guarda.
    public static func immagine(lat: Double, lon: Double, quote: Mosaico, colori: Mosaico, larga w: Int, alto: Double = 260) -> [UInt8]? {
        let h = w / 2
        guard w >= 16, quote.quote.count == quote.lato * quote.lato, colori.colori.count == colori.lato * colori.lato * 3 else { return nil }
        let g = griglia(lat, lon, z: zonaLarga), origine = (x: Double(Int(g.x) - 1), y: Double(Int(g.y) - 1))
        // Posizione della casa nei mosaici, in frazione del lato.
        let u0 = (g.x - origine.x) / 3, v0 = (g.y - origine.y) / 3, metri = 3 * 40_075_016.7 * cos(lat * .pi / 180) / pow(2, Double(zonaLarga))
        func q(_ u: Double, _ v: Double) -> Double {
            let x = min(max(u * Double(quote.lato) - 0.5, 0), Double(quote.lato - 2)), y = min(max(v * Double(quote.lato) - 0.5, 0), Double(quote.lato - 2)), i = Int(x), j = Int(y), a = x - Double(i), b = y - Double(j), k = j * quote.lato + i
            return quote.quote.withUnsafeBufferPointer { p in (Double(p[k]) * (1 - a) + Double(p[k + 1]) * a) * (1 - b) + (Double(p[k + quote.lato]) * (1 - a) + Double(p[k + quote.lato + 1]) * a) * b }
        }
        func colore(_ u: Double, _ v: Double) -> SIMD3<Double> {
            let x = min(max(u * Double(colori.lato) - 0.5, 0), Double(colori.lato - 2)), y = min(max(v * Double(colori.lato) - 0.5, 0), Double(colori.lato - 2)), i = Int(x), j = Int(y), a = x - Double(i), b = y - Double(j)
            return colori.colori.withUnsafeBufferPointer { p in
                func c(_ i: Int, _ j: Int) -> SIMD3<Double> { let k = (j * colori.lato + i) * 3; return SIMD3(Double(p[k]), Double(p[k + 1]), Double(p[k + 2])) }
                return (c(i, j) * (1 - a) + c(i + 1, j) * a) * (1 - b) + (c(i, j + 1) * (1 - a) + c(i + 1, j + 1) * a) * b
            }
        }
        let occhio = q(u0, v0) + alto, passo = metri / Double(quote.lato), nebbia = SIMD3(196.0, 212, 228), luce = SIMD3(0.45, 0.70, 0.55) / 0.997
        // Passi sempre più lunghi: vicino serve finezza, lontano no. Ci si ferma prima del bordo della zona scaricata.
        let fino = metri * min(u0, 1 - u0, v0, 1 - v0) * 0.98, distanze = (0..<1100).map { 40 * pow(fino / 40, Double($0) / 1099) }
        var img = [UInt8](repeating: 255, count: w * h * 4)
        for c in 0..<w {
            let az = (Double(c) + 0.5) / Double(w) * 2 * .pi - .pi, e = sin(az), n = cos(az)
            var riga = h
            func scrivi(_ r: Int, _ p: SIMD3<Double>) { let k = (r * w + c) * 4; for i in 0..<3 { img[k + i] = UInt8(min(max(p[i], 0), 255)) } }
            for d in distanze {
                guard riga > 0 else { break }
                let u = u0 + e * d / metri, v = v0 - n * d / metri
                // La Terra è curva, l'aria piega un po' la vista.
                let z = q(u, v) - d * d / (2 * 6_371_000 * 1.15), su = atan2(z - occhio, d), r = max(0, Int(((0.5 - su / .pi) * Double(h)).rounded(.up)))
                guard r < riga else { continue }
                let s = passo / metri, gx = (q(u + s, v) - q(u - s, v)) / (2 * passo), gy = (q(u, v + s) - q(u, v - s)) / (2 * passo), l = (gx * gx + gy * gy + 1).squareRoot()
                let ombra = 0.5 + 0.8 * max(0, (-gx * luce.x + gy * -luce.y * -1 * 0.8 + luce.z) / l)
                var p = colore(u, v); let grigio = (p.x + p.y + p.z) / 3
                p = (SIMD3(repeating: grigio) + (p - SIMD3(repeating: grigio)) * 0.8) * SIMD3(1.5, 1.32, 1.2) * ombra + SIMD3(repeating: 6)
                let f = 1 - exp(-d / 26_000), t = p * (1 - f) + nebbia * f
                for k in r..<riga { scrivi(k, t) }
                riga = r
            }
            for k in 0..<riga { let t = pow(Double(k) / Double(h) * 2, 1.5); scrivi(k, SIMD3(96.0, 146, 202) * (1 - min(t, 1)) + SIMD3(222.0, 232, 240) * min(t, 1)) }
        }
        return img
    }
}
