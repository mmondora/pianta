import Foundation
import Testing
@testable import PiantaCore

private func piano() -> Piano { Dimostrativa.dueStanze().edifici[0].piani[0] }

@Test func laMisuraAManoConservaLaScansione() throws {
    var s = piano().stanze[0].superfici[0]
    let prima = s
    try s.misura(Misure(larghezza: 4.1, altezza: 2.8))
    #expect(s.larghezza == 4.1 && s.scansione == Misure(larghezza: 4, altezza: 2.7) && s.provenienza == .osservato)
    #expect(abs(Geometria.base(s).0.y) < 1e-9 && abs(s.trasformata.origine.y - 1.4) < 1e-9)
    let c = try #require(Disegno.confronto([s]))
    #expect(c.misure == 2 && abs(c.medio - 0.1) < 1e-9)
    try s.misura(Misure())
    #expect(s.larghezza == 4 && s.aMano == nil && abs(s.trasformata.origine.y - prima.trasformata.origine.y) < 1e-9)
    #expect(Disegno.confronto([s]) == nil)
    #expect(throws: ErrorePianta.self) { try s.misura(Misure(larghezza: -1)) }
}

@Test func contornoRettangolareSegueEIrregolareRifiuta() throws {
    var s = piano().stanze[0].superfici[0]
    s.contorno = [Punto(-2, -1.35, 0), Punto(2, -1.35, 0), Punto(2, 1.35, 0), Punto(-2, 1.35, 0)]
    try s.misura(Misure(larghezza: 5))
    #expect(s.contorno[1].x == 2.5)
    s.contorno[2].y = 0.4
    let prima = s
    #expect(throws: ErrorePianta.self) { try s.misura(Misure(larghezza: 6)) }
    #expect(s == prima)
}

@Test func formato1Migrato() throws {
    var p = Dimostrativa.dueStanze()
    p.edifici[0].piani[0].stanze[0].superfici[1].provenienza = .dichiarato
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any])
    // Ricostruisce un file della versione 1: i campi nuovi non esistevano.
    func spoglia(_ x: Any) -> Any {
        if let a = x as? [Any] { return a.map(spoglia) }
        guard var d = x as? [String: Any] else { return x }
        d["scansione"] = nil; d["aMano"] = nil
        return d.mapValues(spoglia)
    }
    j = spoglia(j) as! [String: Any]; j["versione"] = 1
    let dati = try JSONSerialization.data(withJSONObject: j)
    #expect(!String(decoding: dati, as: UTF8.self).contains("scansione"))
    let r = try Formato.decodifica(dati), s = r.stanze[0].superfici
    #expect(r.versione == Proprieta.versioneCorrente && r.revisione == p.revisione)
    #expect(s[0].scansione == Misure(larghezza: 4, altezza: 2.7) && s[1].scansione == nil)
    #expect(try Formato.decodifica(Formato.codifica(r)) == r)

    // Una copia di formato 1 corretta nel vecchio Studio rientra come misura a mano, con la scansione intatta.
    var fuori = r; fuori.edifici[0].piani[0].stanze[0].superfici[0].larghezza = 4.2
    let u = try Scambio.unisci(fuori, in: r).stanze[0].superfici[0]
    #expect(u.aMano == Misure(larghezza: 4.2) && u.scansione?.larghezza == 4)
}

@Test func ilRientroNonCambiaLaScansione() throws {
    let p = Dimostrativa.dueStanze(); var fuori = p
    fuori.edifici[0].piani[0].stanze[0].superfici[0].scansione = Misure(larghezza: 9, altezza: 9)
    #expect(try Scambio.unisci(fuori, in: p).stanze == p.stanze)
    fuori.edifici[0].piani[0].stanze[0].superfici[0].aMano = Misure(larghezza: 9)
    #expect(throws: ErrorePianta.self) { try Scambio.unisci(fuori, in: p) }
}

@Test func lettureInMetri() {
    #expect(Disegno.leggiMetri("3,75") == 3.75 && Disegno.leggiMetri(" 3.75 ") == 3.75)
    for t in ["", "375", "0", "-1", "3,7,5", "1e1", "nan", "3m"] { #expect(Disegno.leggiMetri(t) == nil, "\(t)") }
    #expect(Disegno.metri(4) == "4,00")
}

@Test func quoteDentroLaStanzaESigle() {
    let e = Disegno(piano()).elementi
    #expect(e.map(\.sigla) == ["M1", "M2", "M3", "M4", "F1", "P1", "M5", "M6", "M7"])
    #expect(e[0].interno.z > 0.99 && e[1].interno.z < -0.99 && e[2].interno.x > 0.99 && e[3].interno.x < -0.99)
    #expect(e.allSatisfy { $0.angolo > -.pi / 2 && $0.angolo <= .pi / 2 + 1e-9 })
}

@Test func dxfCoerenteConLeMisure() throws {
    var p = piano()
    try p.stanze[0].superfici[0].misura(Misure(larghezza: 4.2))
    p.stanze[0].nome = "Città\n0\nEOF"
    let t = DXF.scrivi(p)
    if let f = ProcessInfo.processInfo.environment["PIANTA_DXF"] { try t.write(toFile: f, atomically: true, encoding: .ascii) }
    let r = t.components(separatedBy: "\r\n")
    #expect(r.count % 2 == 1 && t.allSatisfy(\.isASCII))
    let coppie = stride(from: 0, to: r.count - 1, by: 2).map { (Int(r[$0]), r[$0 + 1]) }
    #expect(coppie.allSatisfy { $0.0 != nil } && coppie.filter { $0.1 == "EOF" }.count == 1)
    #expect(t.contains("M1 4,20*") && t.contains("Citt\\U+00E0 0 EOF"))
    // La linea disegnata è lunga quanto la quota: da -100 a 4100 mm.
    #expect(t.contains("LINE\r\n8\r\nMURI\r\n10\r\n-100.000\r\n") && t.contains("11\r\n4100.000\r\n"))
}

@Test func origineIgnotaSegnalataEMaiPersa() throws {
    var p = piano()
    p.stanze[0].superfici[0].scansione = nil
    #expect(Disegno(p).elementi[0].quota == "4,00?")
    try p.stanze[0].superfici[0].misura(Misure(larghezza: 3.756))
    #expect(Disegno(p).elementi[0].quota == "3,756*" && Disegno(p).elementi[0].quotaAltezza == "2,70?")
    let prima = p
    #expect(throws: ErrorePianta.self) { try p.stanze[0].superfici[0].misura(Misure()) }
    #expect(p == prima)
}

@Test func nomeDentroLaStanzaAElle() {
    let l = [(0.0, 0.0), (4, 0), (4, 1), (1, 1), (1, 3), (0, 3)].map { Punto($0.0, 0, $0.1) }
    #expect(!Geometria.contiene(l, Punto(10.0 / 6, 0, 8.0 / 6)))
    #expect(Geometria.contiene(l, Geometria.puntoInterno(l)))
}
