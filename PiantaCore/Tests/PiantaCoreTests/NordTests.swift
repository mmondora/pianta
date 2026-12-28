import Foundation
import Testing
@testable import PiantaCore

private func lettura(_ s: UUID, _ x: Double, _ z: Double, _ azimut: Double, errore: Double = 5, modo: LetturaNord.Modo = .bussola, t: Double = 0) -> LetturaNord {
    LetturaNord(stanzaID: s, verso: Punto(x, 0, z), azimut: azimut, errore: errore, creata: Date(timeIntervalSince1970: t), modo: modo)
}
private func vicini(_ a: Double, _ b: Double) -> Bool { abs(Nord.normale(a - b)) < 1e-6 }

@Test func versoELetturaDannoIlGiro() {
    let s = UUID()
    // Chi guarda verso l'alto della pianta e legge est ha il nord a sinistra: la pianta gira di 90° in senso orario.
    #expect(vicini(lettura(s, 0, -1, 90).gradi, 90))
    #expect(vicini(lettura(s, 1, 0, 90).gradi, 0) && vicini(lettura(s, 0, 1, 180).gradi, 0) && vicini(lettura(s, -1, 0, 0).gradi, 90))
    // 350° e 10° fanno 0°, non 180°.
    let m = Nord.media([lettura(s, 0, -1, 350), lettura(s, 0, -1, 10)])!
    #expect(vicini(m.gradi, 0) && abs(m.discordanza - 10) < 1e-6)
    #expect(Nord.media([]) == nil && Nord.media([lettura(s, 0, -1, 0), lettura(s, 0, -1, 180)]) == nil)
}

@Test func ilNordSegueIlPianoCheGira() throws {
    var p = Dimostrativa.duePiani(); let a = p.edifici[0].piani[0], b = p.edifici[0].piani[1]
    #expect(p.nord(su: a.id) == nil)
    p.nord = [lettura(a.stanze[0].id, 0, -1, 30)]
    #expect(vicini(p.nord(su: a.id)!.gradi, 30) && p.nord(su: a.id)!.suo && p.nord(su: b.id)?.suo == false)
    // Girando il piano in pianta di 90° in senso orario (-90° attorno a Y) il nord in pianta gira con lui.
    p.spostaPiano(a.id, Trasformata(x: 3, z: 2).componi(Trasformata(rotazioneY: -.pi / 2)))
    #expect(vicini(p.nord(su: a.id)!.gradi, -60))
    // Spostare l'altro piano non cambia nulla.
    p.spostaPiano(b.id, Trasformata(rotazioneY: 1)); #expect(vicini(p.nord(su: a.id)!.gradi, -60))
    // Una lettura su b vale per b, anche se i piani non sono ancora sovrapposti.
    p.nord!.append(lettura(b.stanze[0].id, 0, -1, 200)); #expect(vicini(p.nord(su: b.id)!.gradi, 200) && vicini(p.nord(su: a.id)!.gradi, -60))
}

@Test func fraLeFontiVinceLaPiuPrecisa() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], s = f.stanze[0].id
    #expect(f.stanze[0].posata)
    // Bandierine su una casa girata di 40°: est = x cos - z sin, sud = x sin + z cos.
    let r = Reticolo(latitudine: 45, longitudine: 9), t = 40 * Double.pi / 180
    p.bandierine = [(0.0, 0.0), (60, 0), (0, 60)].map { x, z in
        let g = r.gradi(est: x * cos(t) - z * sin(t), nord: -(x * sin(t) + z * cos(t)))
        return Bandierina(nome: "b", creata: .distantPast, latitudine: g.latitudine, longitudine: g.longitudine, errore: 3, posizione: Punto(x, 0, z), stanzaID: s)
    }
    let g = try #require(p.nord(su: f.id)); #expect(g.fonte == .bandierine && abs(g.gradi - 40) < 0.01)
    p.nord = [lettura(s, 0, -1, 55, errore: 15)]; #expect(p.nord(su: f.id)?.fonte == .bandierine)
    p.nord = [lettura(s, 0, -1, 41, errore: 1)]; #expect(p.nord(su: f.id)?.fonte == .bussola)
    p.nord!.append(lettura(s, 0, -1, 70, modo: .aMano, t: 5)); let m = p.nord(su: f.id)!; #expect(m.fonte == .aMano && m.errore == nil && vicini(m.gradi, 70))
}

@Test func nordPrivatoSalvatoEMigrato() throws {
    var p = Dimostrativa.duePiani(); let f = p.edifici[0].piani[0]; p.nord = [lettura(f.stanze[0].id, 0, -1, 30)]
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    #expect(Scambio.copiaCondivisibile(p).nord == nil)
    #expect(try Scambio.unisci(Scambio.copiaCondivisibile(p), in: p).nord == p.nord)
    // Tornando a prima dello spostamento il nord torna con la stanza; se la stanza non c'era, la lettura cade.
    let prima = p; p.spostaPiano(f.id, Trasformata(rotazioneY: 1))
    #expect(vicini(prima.conRete(di: p).nord(su: f.id)!.gradi, 30))
    var vuota = prima; vuota.edifici[0].piani[0].stanze = []; let senza = vuota.conRete(di: p); #expect(senza.nord == nil && prima.conRete(di: senza).nord == prima.nord)
    p.nord![0].azimut = .nan; #expect(throws: ErrorePianta.self) { try Formato.valida(p) }
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(Dimostrativa.dueStanze())) as? [String: Any]); j["versione"] = 11
    #expect(try Formato.decodifica(JSONSerialization.data(withJSONObject: j)).versione == Proprieta.versioneCorrente)
}

@Test func stanzaProvvisoriaNonGiraIlPiano() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], a = f.stanze[0].id, b = f.stanze[1].id
    for k in p.edifici[0].piani[0].stanze[1].superfici.indices { p.edifici[0].piani[0].stanze[1].superfici[k].provenienza = .ipotizzato }
    p.nord = [lettura(b, 0, -1, 90)]; #expect(p.nord(su: f.id) == nil)
    p.nord!.append(lettura(a, 0, -1, 10)); #expect(vicini(p.nord(su: f.id)!.gradi, 10))
    // Se è provvisorio tutto il piano, la lettura vale: la stanza è l'unico riferimento.
    for k in p.edifici[0].piani[0].stanze[0].superfici.indices { p.edifici[0].piani[0].stanze[0].superfici[k].provenienza = .ipotizzato }
    p.nord = [lettura(b, 0, -1, 90)]; #expect(vicini(p.nord(su: f.id)!.gradi, 90))
}

@Test func bandierineDiPianiDiversiNonSiMescolano() throws {
    var p = Dimostrativa.duePiani(); let a = p.edifici[0].piani[0], b = p.edifici[0].piani[1]
    for i in 0...1 { for s in p.edifici[0].piani[i].stanze.indices { for k in p.edifici[0].piani[i].stanze[s].superfici.indices { p.edifici[0].piani[i].stanze[s].superfici[k].provenienza = .dichiarato } } }
    let r = Reticolo(latitudine: 45, longitudine: 9)
    func b1(_ x: Double, _ z: Double, est: Double, nord: Double, _ s: UUID) -> Bandierina { let g = r.gradi(est: est, nord: nord); return Bandierina(nome: "b", creata: .distantPast, latitudine: g.latitudine, longitudine: g.longitudine, errore: 3, posizione: Punto(x, 0, z), stanzaID: s) }
    // Il primo piano è dritto; il secondo è disegnato girato di 90°.
    p.bandierine = [b1(0, 0, est: 0, nord: 0, a.stanze[0].id), b1(60, 0, est: 60, nord: 0, a.stanze[0].id), b1(0, 60, est: 0, nord: -60, a.stanze[0].id),
                    b1(0, 0, est: 0, nord: 0, b.stanze[0].id), b1(60, 0, est: 0, nord: -60, b.stanze[0].id)]
    #expect(abs(p.nord(su: a.id)!.gradi) < 0.01 && abs(p.nord(su: b.id)!.gradi - 90) < 0.01)
    // Tutte insieme non tornano: l'errore dichiarato deve crescere.
    #expect(p.georeferenza!.erroreAngolo > 2 * Georeferenza(Array(p.bandierine!.prefix(3)))!.erroreAngolo)
}
