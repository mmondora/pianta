import CoreGraphics
import Foundation
import ImageIO
import PiantaCore
import UniformTypeIdentifiers

/// Scarica una volta sola altitudini e immagini della zona e ne ricava il paesaggio a 360°. Solo se l'utente l'ha acceso.
enum Paesaggio {
    static let fonti = "Paesaggio: Sentinel-2 cloudless 2017 di EOX, dati Copernicus modificati, CC BY 4.0. Altitudini: Terrain Tiles, Mapzen e altri."
    struct Fallito: LocalizedError { let errorDescription: String? }

    /// Vale finché la casa non si sposta di circa un chilometro.
    static func file(_ cartella: URL, lat: Double, lon: Double) -> URL { cartella.appending(path: "paesaggio_\(Int((lat * 100).rounded()))_\(Int((lon * 100).rounded())).jpg") }

    @concurrent static func prepara(_ cartella: URL, lat: Double, lon: Double, avanza: @Sendable (Double) async -> Void) async throws -> URL {
        let dest = file(cartella, lat: lat, lon: lon)
        if FileManager.default.fileExists(atPath: dest.path) { return dest }
        #if targetEnvironment(simulator)
        // SIMULATO: colline inventate, un monte rosso a nord. Nessuna rete.
        let (quote, colori) = finto(), larga = 1024
        #else
        let (quote, colori) = try await scarica(lat: lat, lon: lon, avanza: avanza), larga = 4096
        #endif
        guard let rgba = Panorama.immagine(lat: lat, lon: lon, quote: quote, colori: colori, larga: larga) else { throw Fallito(errorDescription: "Qui il paesaggio non è disponibile.") }
        try Task.checkCancellation()
        try scrivi(rgba, larga, dest)
        // I paesaggi di posizioni precedenti non servono più.
        for u in (try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)) ?? [] where u.lastPathComponent.hasPrefix("paesaggio_") && u.lastPathComponent != dest.lastPathComponent { try? FileManager.default.removeItem(at: u) }
        return dest
    }

    private static func scrivi(_ rgba: [UInt8], _ w: Int, _ dest: URL) throws {
        let h = w / 2
        // SceneKit mette il centro dell'immagine a ovest: si ruota di un quarto di giro perché il nord vada verso -Z.
        var g = [UInt8](repeating: 255, count: rgba.count); let q = w / 4 * 4
        for r in 0..<h { let a = r * w * 4; g.replaceSubrange(a..<(a + q), with: rgba[(a + w * 4 - q)..<(a + w * 4)]); g.replaceSubrange((a + q)..<(a + w * 4), with: rgba[a..<(a + w * 4 - q)]) }
        guard let f = CGDataProvider(data: Data(g) as CFData), let s = CGColorSpace(name: CGColorSpace.sRGB),
              let i = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: s, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: f, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw Fallito(errorDescription: "Il paesaggio non si è potuto creare.") }
        let d = NSMutableData()
        guard let o = CGImageDestinationCreateWithData(d, UTType.jpeg.identifier as CFString, 1, nil) else { throw Fallito(errorDescription: "Il paesaggio non si è potuto creare.") }
        CGImageDestinationAddImage(o, i, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        guard CGImageDestinationFinalize(o) else { throw Fallito(errorDescription: "Il paesaggio non si è potuto creare.") }
        try (d as Data).write(to: dest, options: .atomic)
    }

    #if targetEnvironment(simulator)
    private static func finto() -> (Panorama.Mosaico, Panorama.Mosaico) {
        var q = Panorama.Mosaico(zoom: Panorama.zoomQuote), c = Panorama.Mosaico(zoom: Panorama.zoomColori)
        q.quote = (0..<q.lato * q.lato).map { k in let x = Double(k % q.lato) / Double(q.lato), y = Double(k / q.lato) / Double(q.lato); return Float(500 + 450 * sin(x * 31) * cos(y * 27)) }
        c.colori = [UInt8](repeating: 0, count: c.lato * c.lato * 3)
        for j in 0..<c.lato { for i in 0..<c.lato { let k = (j * c.lato + i) * 3; if j < c.lato / 3 { c.colori[k] = 170; c.colori[k + 1] = 60; c.colori[k + 2] = 50 } else { c.colori[k] = 70; c.colori[k + 1] = 110; c.colori[k + 2] = 60 } } }
        return (q, c)
    }
    #else
    private static func scarica(lat: Double, lon: Double, avanza: @Sendable (Double) async -> Void) async throws -> (Panorama.Mosaico, Panorama.Mosaico) {
        let quote = Panorama.riquadri(lat: lat, lon: lon, zoom: Panorama.zoomQuote), colori = Panorama.riquadri(lat: lat, lon: lon, zoom: Panorama.zoomColori)
        guard !quote.isEmpty, !colori.isEmpty else { throw Fallito(errorDescription: "Qui il paesaggio non è disponibile.") }
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 30; c.httpMaximumConnectionsPerHost = 6
        // Né nome dell'app né del telefono.
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0", "Accept-Language": "en"]
        let s = URLSession(configuration: c); defer { s.invalidateAndCancel() }
        var q = Panorama.Mosaico(zoom: Panorama.zoomQuote), k = Panorama.Mosaico(zoom: Panorama.zoomColori)
        q.quote = [Float](repeating: 0, count: q.lato * q.lato); k.colori = [UInt8](repeating: 0, count: k.lato * k.lato * 3)
        let lavori = quote.enumerated().map { (i: $0.offset, quota: true, r: $0.element) } + colori.enumerated().map { (i: $0.offset, quota: false, r: $0.element) }
        try await withThrowingTaskGroup(of: (Int, Bool, [UInt8]).self) { g in
            var prossimo = 0, fatti = 0
            func avvia() { guard prossimo < lavori.count else { return }; let l = lavori[prossimo]; prossimo += 1; g.addTask { (l.i, l.quota, try await riquadro(l.r, quota: l.quota, s)) } }
            for _ in 0..<8 { avvia() }
            while let (i, quota, p) = try await g.next() {
                let lato = quota ? q.lato : k.lato, x0 = i % (lato / 256) * 256, y0 = i / (lato / 256) * 256
                for y in 0..<256 { for x in 0..<256 { let a = (y * 256 + x) * 4, b = (y0 + y) * lato + x0 + x
                    if quota { q.quote[b] = max(-500, Panorama.quota(p[a], p[a + 1], p[a + 2])) } else { k.colori[b * 3] = p[a]; k.colori[b * 3 + 1] = p[a + 1]; k.colori[b * 3 + 2] = p[a + 2] }
                } }
                fatti += 1; await avanza(Double(fatti) / Double(lavori.count)); avvia()
            }
        }
        return (q, k)
    }

    private static func riquadro(_ r: Panorama.Riquadro, quota: Bool, _ s: URLSession) async throws -> [UInt8] {
        let u = URL(string: quota ? "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/\(r.z)/\(r.x)/\(r.y).png" : "https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2017_3857/default/g/\(r.z)/\(r.y)/\(r.x).jpg")!
        let (d, risposta): (Data, URLResponse)
        do { (d, risposta) = try await s.data(from: u) } catch is CancellationError { throw CancellationError() } catch { throw Fallito(errorDescription: "Paesaggio non scaricato: serve la rete. Riprova.") }
        guard (risposta as? HTTPURLResponse)?.statusCode == 200, let o = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(o, 0, nil), i.width == 256, i.height == 256 else { throw Fallito(errorDescription: "Il servizio del paesaggio non risponde. Riprova più tardi.") }
        var p = [UInt8](repeating: 0, count: 256 * 256 * 4)
        // Lo spazio colore dell'immagine stessa: le quote sono codificate nei colori e una conversione le cambierebbe.
        let spazio = i.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        let fatto = p.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 1024, space: spazio, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .none; c.draw(i, in: CGRect(x: 0, y: 0, width: 256, height: 256)); return true
        }
        guard fatto else { throw Fallito(errorDescription: "Il paesaggio non si è potuto creare.") }
        return p
    }
    #endif
}
