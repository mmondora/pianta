import Foundation
import Testing
@testable import PiantaCore

@Test func R29_laRichiestaDiceLaZonaNonLaCasa() {
    // Due case a chilometri di distanza chiedono gli stessi riquadri.
    let a = Panorama.riquadri(lat: 41.8902, lon: 12.4922, zoom: 12), b = Panorama.riquadri(lat: 41.93, lon: 12.57, zoom: 12)
    #expect(a == b && a.count == 144 && Set(a).count == 144 && Panorama.riquadri(lat: 41.8902, lon: 12.4922, zoom: 11).count == 36)
    #expect(Panorama.riquadri(lat: 89, lon: 0, zoom: 11).isEmpty && Panorama.riquadri(lat: .nan, lon: 0, zoom: 11).isEmpty)
    #expect(Panorama.riquadri(lat: 10, lon: 179.99, zoom: 10).allSatisfy { $0.x >= 0 && $0.x < 1024 })
}

@Test func R29_ilPaesaggioRispettaIPuntiCardinali() throws {
    // SIMULATO: pianura con un monte rosso a nord e uno blu a est della casa.
    let lat = 41.8902, lon = 12.4922, g = Panorama.griglia(lat, lon, z: 10)
    var q = Panorama.Mosaico(zoom: 11), c = Panorama.Mosaico(zoom: 12)
    let u = (g.x - Double(Int(g.x) - 1)) / 3, v = (g.y - Double(Int(g.y) - 1)) / 3
    func monte(_ i: Int, _ j: Int, _ lato: Int) -> Int { let x = (Double(i) + 0.5) / Double(lato) - u, y = (Double(j) + 0.5) / Double(lato) - v; return hypot(x, y + 0.1) < 0.03 ? 1 : hypot(x - 0.1, y) < 0.03 ? 2 : 0 }
    q.quote = (0..<q.lato * q.lato).map { monte($0 % q.lato, $0 / q.lato, q.lato) == 0 ? 0 : 3000 }
    c.colori = (0..<c.lato * c.lato).flatMap { k -> [UInt8] in switch monte(k % c.lato, k / c.lato, c.lato) { case 1: [200, 0, 0]; case 2: [0, 0, 200]; default: [0, 120, 0] } }
    let w = 128, i = try #require(Panorama.immagine(lat: lat, lon: lon, quote: q, colori: c, larga: w))
    func punto(_ az: Double, _ su: Double) -> (Int, Int, Int) { let x = Int((az / 360 + 0.5) * Double(w)), y = Int((0.5 - su / 180) * Double(w / 2)), k = (y * w + x) * 4; return (Int(i[k]), Int(i[k + 1]), Int(i[k + 2])) }
    #expect(i.count == w * w / 2 * 4)
    let n = punto(2, 8), e = punto(90, 8), s = punto(-170, 8), giu = punto(-90, -30)
    #expect(n.0 > n.2 + 30 && e.2 > e.0 + 30, "nord rosso, est blu")
    #expect(s.2 > 150 && giu.1 > giu.0 && giu.1 > giu.2, "a sud cielo, in basso prato")
    #expect(Panorama.immagine(lat: lat, lon: lon, quote: Panorama.Mosaico(zoom: 11), colori: c, larga: w) == nil && Panorama.quota(128, 0, 0) == 0)
}
