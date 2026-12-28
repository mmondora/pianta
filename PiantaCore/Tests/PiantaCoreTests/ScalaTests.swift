import Foundation
import Testing
@testable import PiantaCore

private func casa() throws -> (Proprieta, Scala) {
    var p = Dimostrativa.duePiani(); let alto = p.edifici[0].piani[0], basso = p.edifici[0].piani[1]
    var s = Scala(creata: Date(timeIntervalSince1970: 1), bassoID: basso.id, altoID: alto.id)
    s.partenza = try #require(Scala.Capo(bordo: Punto(1, -2.7, 0.5), Punto(1, -2.7, 1.5), da: Punto(0, -1.3, 1), stanzaID: basso.stanze[0].id))
    s.arrivo = try #require(Scala.Capo(bordo: Punto(5, 0, 1.5), Punto(5, 0, 0.5), da: Punto(6, 1.4, 1), stanzaID: alto.stanze[0].id))
    p.scale = [s]; return (p, s)
}
private func circa(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

@Test func versoDellaScala() throws {
    let (_, s) = try casa()
    // Dal basso la scala va verso est, dall'alto verso ovest: sempre lontano da chi guarda.
    #expect(circa(s.partenza!.verso.x, 1) && circa(s.arrivo!.verso.x, -1))
    #expect(Scala.Capo(bordo: Punto(0, 0, 0), Punto(0.1, 0, 0), da: Punto(0, 0, 1), stanzaID: UUID()) == nil)
}

@Test func segnoDellaScala() throws {
    var (p, s) = try casa(); s.gradini = 15; p.scale = [s]
    let giu = try #require(p.segniScale(su: s.bassoID).first), su = try #require(p.segniScale(su: s.altoID).first)
    #expect(giu.scritta == "sale: Piano terra, 15 gradini" && su.scritta == "scende: Interrato, 15 gradini" && giu.completa)
    // 14 pedate: 15 bordi più i due lati. La freccia sale su entrambi i piani.
    #expect(giu.linee.count == 17 && giu.freccia == su.freccia && circa(giu.freccia.last!.x, 5))
    #expect(giu.punti.allSatisfy { $0.x > 0.99 && $0.x < 5.01 && $0.z > 0.49 && $0.z < 1.51 })
    #expect(s.pedataInsolita == nil)
    s.gradini = 5; #expect(circa(s.pedataInsolita ?? 0, 1))
    // Con un solo capo si vede solo l'attacco, su quel piano.
    s.arrivo = nil; p.scale = [s]
    #expect(p.segniScale(su: s.altoID).isEmpty && p.segniScale(su: s.bassoID).first?.completa == false)
}

@Test func scalaCheGira() throws {
    var (_, s) = try casa()
    s.partenza!.giri = [Punto(3, -1.3, 1)]; s.arrivo!.giri = [Punto(3, -0.5, 4)]
    let g = try #require(s.segno(su: s.bassoID, altro: "x"))
    #expect(g.freccia.map(\.x) == [1, 3, 3, 5] && g.freccia.map(\.z) == [1, 1, 4, 1])
}

@Test func R26_unaRampaVistaDiventaUnCapo() throws {
    var p = Dimostrativa.dueStanze(); let id = p.stanze[0].id
    func o(_ x: Double, _ y: Double, _ z: Double, _ g: Double = 0) -> Oggetto { Oggetto(categoria: "scala", dimensioni: Punto(x, y, z), trasformata: .init(rotazioneY: g, x: 2, y: 0.7, z: 1.5)) }
    p.edifici[0].piani[0].stanze[0].oggetti = [o(1, 1.4, 2.4)]
    let r = try #require(p.edifici[0].piani[0].rampe.first), giu = try #require(r.capo(vicino: Punto(2, 0, 2.6))), su = try #require(r.capo(vicino: Punto(2, 0, 0.4)))
    // Il capo è quello dalla parte del tocco e guarda verso l'altro.
    #expect(circa(r.larghezza, 1) && circa(r.lunghezza, 2.4) && circa(giu.medio.z, 2.7) && circa(giu.verso.z, -1) && circa(su.medio.z, 0.3) && circa(su.verso.z, 1) && giu.stanzaID == id && circa(giu.a.y, 0))
    // Lo stesso con i lati scambiati e l'oggetto girato.
    p.edifici[0].piani[0].stanze[0].oggetti = [o(2.4, 1.4, 1, .pi / 2)]
    let g = try #require(p.edifici[0].piani[0].rampe.first?.capo(vicino: Punto(2, 0, 2.6))); #expect(circa(g.medio.z, 2.7) && circa(g.larghezza, 1) && circa(g.verso.z, -1))
    // Una forma impossibile non si propone.
    p.edifici[0].piani[0].stanze[0].oggetti = [o(1.2, 3.5, 0.3), o(1, 0.2, 1.1), o(2.2, 1.4, 3.2), o(1.3, 0.85, 1)]; #expect(p.edifici[0].piani[0].rampe.isEmpty)
}

@Test func R26_ilCapoSiSegnaSullaPianta() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0]
    // Quasi parallelo ai muri: si raddrizza. Il verso è dove si è toccata la rampa, da qualunque estremo si cominci.
    for (a, b) in [(Punto(1, 0, 2), Punto(2, 0, 2.05)), (Punto(2, 0, 2.05), Punto(1, 0, 2))] {
        let c = try #require(f.capo(bordo: a, b, sopra: Punto(1.5, 0, 1), giri: [Punto(1.5, 9, 0.5), Punto(2.6, 9, 0.5)]))
        #expect(circa(c.a.z, c.b.z) && circa(c.verso.z, -1) && c.giri.map(\.y) == [0, 0] && c.stanzaID == f.stanze[0].id)
    }
    #expect(f.capo(bordo: Punto(1, 0, 2), Punto(1.1, 0, 2), sopra: Punto(1, 0, 1)) == nil)
    for z in [2, 2.02, 1.98] { #expect(f.capo(bordo: Punto(1, 0, 2), Punto(2, 0, 2), sopra: Punto(1.5, 0, z)) == nil) }
    // Segnare un capo non tocca l'altro né le misure.
    var s = Scala(creata: .distantPast, bassoID: f.id, altoID: UUID()); s.gradini = 16; s.alzata = 0.17
    let c = f.capo(bordo: Punto(1, 0, 2), Punto(2, 0, 2), sopra: Punto(1.5, 0, 1))!
    p.segna(s, alto: false, c); p.segna(Scala(id: s.id, creata: .distantPast, bassoID: s.bassoID, altoID: s.altoID), alto: true, c)
    #expect(p.scale?.count == 1 && p.scale?[0].partenza == c && p.scale?[0].arrivo == c && p.scale?[0].gradini == 16)
}

@Test func R26_iGiriSiContanoUnaVoltaSola() throws {
    // Due rampe opposte larghe 1 m con un pianerottolo intermedio, in qualunque ordine si tocchino i giri.
    let a = Punto(0, 0, 2.46), b = Punto(1.1, 0, 2.46), st = UUID()
    func capo(_ x: Double, _ g: [Punto]) -> Scala.Capo { Scala.Capo(a: Punto(x - 0.5, 0, 0), b: Punto(x + 0.5, 0, 0), verso: Punto(0, 0, 1), giri: g, stanzaID: st) }
    for (giu, su) in [([a, b], []), ([b, a], []), ([], [b, a]), ([], [a, b]), ([a, b], [a, b]), ([a], [b]), ([a, b], [Punto(1.2, 0, 2.3), Punto(0.1, 0, 2.6)])] as [([Punto], [Punto])] {
        for prima in [false, true] {
            var p = Dimostrativa.dueStanze(); var s = Scala(creata: .distantPast, bassoID: UUID(), altoID: UUID()); s.gradini = 16; s.alzata = 0.17
            for alto in [prima, !prima] { p.segna(s, alto: alto, alto ? capo(1.1, su) : capo(0, giu)) }
            let r = try #require(p.scale?.first), l = try #require(r.percorso)
            #expect(l.count == 4 && abs(Scala.lunghezza(l) - 6.02) < 0.35 && l[1].x < 0.5 && l[2].x > 0.6 && r.pedataInsolita == nil)
        }
    }
    // Il pianerottolo largo non fa sembrare profondi i gradini; pochi gradini su una scala lunga sì.
    var s = Scala(creata: .distantPast, bassoID: UUID(), altoID: UUID()); s.gradini = 14; s.partenza = capo(0, [a, b]); s.arrivo = capo(1.1, []); #expect(s.pedataInsolita == nil)
    s.gradini = 6; #expect(s.pedataInsolita != nil)
}

@Test func dislivelloMisurato() throws {
    var (p, s) = try casa(); s.gradini = 17; s.alzata = 0.175; p.scale = [s]
    p.edifici[0].piani[0].stanze[1].superfici[0].provenienza = .ipotizzato
    #expect(circa(s.dislivello!, 2.975) && circa(p.correzione(s)!, 0.275))
    let prima = p; p.applicaDislivello(s)
    let alto = p.edifici[0].piani[0], basso = p.edifici[0].piani[1]
    #expect(circa(alto.quota, 0.275) && basso == prima.edifici[0].piani[1] && circa(p.correzione(s)!, 0))
    #expect(alto.stanze[0].superfici.map(\.provenienza) == prima.edifici[0].piani[0].stanze[0].superfici.map(\.provenienza))
    #expect(alto.stanze[1].superfici[0].provenienza == .ipotizzato)
    #expect(circa(p.scale![0].arrivo!.a.y, 0.275) && p.scale![0].partenza == s.partenza && circa(p.scale![0].arrivo!.a.x, 5))
}

@Test func scaleSalvateCondiviseEMigrate() throws {
    let (p, s) = try casa()
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    let copia = Scambio.copiaCondivisibile(p), unita = try Scambio.unisci(copia, in: p)
    #expect(copia.scale == [s] && unita.scale == [s])
    var mossa = p; Allineamento.applica([s.partenza!.stanzaID: Trasformata(x: 2)], piano: s.bassoID, a: &mossa)
    #expect(circa(mossa.scale![0].partenza!.a.x, 3) && mossa.scale![0].arrivo == s.arrivo)
    var rotta = p; rotta.scale![0].gradini = 0; #expect(throws: (any Error).self) { try Formato.valida(rotta) }
    rotta = p; rotta.scale![0].altoID = UUID(); #expect(throws: (any Error).self) { try Formato.valida(rotta) }
    var senza = p; senza.scale = nil
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(senza)) as? [String: Any]); j["versione"] = 9
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.scale == nil)
    let dxf = DXF.scrivi(p.edifici[0].piani[1], scale: p.segniScale(su: s.bassoID))
    #expect(dxf.contains("8\r\nSCALE\r\n") && dxf.contains("sale: Piano terra"))
}

@Test func scaleDopoUnRipristino() throws {
    var (p, s) = try casa(); s.gradini = 17; p.scale = [s]
    var vecchia = p; vecchia.scale = nil
    Allineamento.applica([s.partenza!.stanzaID: Trasformata(rotazioneY: 0.5, x: 2)], piano: s.bassoID, a: &p)
    let r = try #require(vecchia.conRete(di: p).scale?.first)
    #expect(r.gradini == 17 && circa(r.partenza!.a.x, 1) && circa(r.partenza!.a.z, 0.5) && circa(r.partenza!.verso.x, 1) && r.arrivo == s.arrivo)
    vecchia.edifici[0].piani[1].stanze = []
    let senza = try #require(vecchia.conRete(di: p).scale?.first); #expect(senza.partenza == nil && senza.arrivo == s.arrivo)
}

@Test func dislivelloDaUnTerrazzoConGradino() throws {
    var (p, s) = try casa(); s.gradini = 17; s.alzata = 0.175
    // La stanza di partenza è 15 cm sotto la quota del piano, che è rimasta indietro.
    p.edifici[0].piani[1].quota = -2.55; p.scale = [s]
    #expect(circa(p.correzione(s)!, 0.275)); p.applicaDislivello(s); #expect(circa(p.correzione(s)!, 0))
}
