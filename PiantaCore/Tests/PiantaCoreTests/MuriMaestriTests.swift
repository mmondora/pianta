import Foundation
import Testing
@testable import PiantaCore

/// Casa SIMULATA 12 x 10 m con un muro centrale di 40 cm a z = 4: sopra e sotto due stanze.
private func casa(divisori: (Double, Double), nome: String) -> Piano {
    func muro(_ x0: Double, _ z0: Double, _ x1: Double, _ z1: Double) -> Superficie {
        Superficie(tipo: .muro, larghezza: hypot(x1 - x0, z1 - z0), altezza: 2.7, trasformata: Trasformata(rotazioneY: -atan2(z1 - z0, x1 - x0), x: (x0 + x1) / 2, y: 1.35, z: (z0 + z1) / 2))
    }
    func stanza(_ n: String, _ x0: Double, _ z0: Double, _ x1: Double, _ z1: Double) -> Stanza {
        Stanza(nome: n, acquisita: .distantPast, superfici: [muro(x0, z0, x1, z0), muro(x0, z1, x1, z1), muro(x0, z0, x0, z1), muro(x1, z0, x1, z1),
            Superficie(tipo: .pavimento, larghezza: x1 - x0, altezza: z1 - z0, trasformata: Trasformata([1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, (x0 + x1) / 2, 0, (z0 + z1) / 2, 1])!)])
    }
    return Piano(nome: nome, indice: 0, quota: 0, stanze: [
        stanza("A", 0, 0, divisori.0, 3.8), stanza("B", divisori.0 + 0.1, 0, 12, 3.8), stanza("C", 0, 4.2, divisori.1, 10), stanza("D", divisori.1 + 0.1, 4.2, 12, 10),
    ])
}
private func conRuoli(_ f: Piano) -> Piano {
    var p = Proprieta(nome: "x", modificata: .distantPast, edifici: [Edificio(nome: "e", piani: [f])]); p.segnaMuri(f.ruoliProposti, piano: f.id); return p.edifici[0].piani[0]
}

@Test func propostaDeiMuri() throws {
    let f = conRuoli(casa(divisori: (5, 7), nome: "giù")), m = f.muriMaestri
    // Quattro lati fuori, uno centrale; i divisori restano muri normali.
    #expect(m.filter { $0.ruolo == .perimetrale }.count == 4)
    let centrale = m.filter { $0.ruolo == .portante }
    #expect(centrale.count == 1 && abs(centrale[0].lunghezza - 12) < 1e-9 && abs((centrale[0].spessore ?? 0) - 0.4) < 1e-9 && centrale[0].facce.count == 4)
    #expect(f.facce.filter { $0.superficie.ruolo == nil }.count == 4)
    // Toccando una faccia si segna anche l'altra.
    let a = f.facce.first { $0.stanza == "A" && abs($0.medio.z - 3.8) < 1e-9 }!
    #expect(f.gemelle(di: a.id).count == 2)
}

@Test func pianoGiratoTornaSulMuroCentrale() throws {
    let giu = conRuoli(casa(divisori: (5, 7), nome: "giù")); var su = conRuoli(casa(divisori: (3, 8), nome: "su"))
    let storto = Trasformata(x: 3, z: -7).componi(Trasformata(rotazioneY: 1.7))
    for i in su.stanze.indices { Allineamento.colloca(&su.stanze[i], storto) }
    let p = Sovrapposizione.proposte(su, su: giu), t = try #require(p.first)
    for q in [Punto(0, 0, 0), Punto(12, 0, 4), Punto(5, 0, 10)] { let r = t.trasformata.applica(storto.applica(q)); #expect(abs(r.x - q.x) < 0.02 && abs(r.z - q.z) < 0.02) }
    #expect(t.coincidenti > 0.95 * t.totale && abs(t.trasformata.origine.y) < 1e-9)
    // Il giro di 180° mette il muro centrale fuori posto: deve valere meno.
    #expect(p.count >= 2 && p[1].punteggio < 0.8 * t.punteggio)
    #expect(Sovrapposizione.proposte(su, su: casa(divisori: (5, 7), nome: "senza ruoli")).isEmpty)
}

@Test func spostareUnPianoPortaTuttoConSe() throws {
    var p = Dimostrativa.duePiani(); let f = p.edifici[0].piani[0], altro = p.edifici[0].piani[1]
    p.wifi = [MisuraWifi(pianoID: f.id, posizione: Punto(9, 0, 9), creata: .distantPast), MisuraWifi(pianoID: f.id, stanzaID: f.stanze[0].id, posizione: Punto(1, 0, 1), creata: .distantPast)]
    p.spostaPiano(f.id, Trasformata(x: 2))
    #expect(p.wifi!.map(\.posizione.x) == [11, 3] && p.edifici[0].piani[1] == altro && p.edifici[0].piani[0].stanze[0].superfici[0].provenienza == .osservato)
    p.spostaPiano(altro.id, Trasformata(x: 1)); #expect(p.edifici[0].piani[1].stanze.allSatisfy { $0.posata })
}

@Test func ruoliSalvatiEMigrati() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0]; p.segnaMuri(f.ruoliProposti, piano: f.id)
    #expect(p.edifici[0].piani[0].muriMaestri.filter { $0.ruolo == .perimetrale }.count == 4)
    let copia = Scambio.copiaCondivisibile(p), tornata = try Scambio.unisci(copia, in: p)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p && tornata.stanze == p.stanze)
    #expect(DXF.scrivi(p.edifici[0].piani[0]).contains("8\r\nMURI_PERIMETRALI\r\n"))
    p.segnaMuri([:], piano: f.id); #expect(p.edifici[0].piani[0].muriMaestri.isEmpty)
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any]); j["versione"] = 10
    #expect(try Formato.decodifica(JSONSerialization.data(withJSONObject: j)).versione == Proprieta.versioneCorrente)
}

private func rettangolo(_ n: String, _ x0: Double, _ z0: Double, _ x1: Double, _ z1: Double) -> Stanza {
    func muro(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double) -> Superficie {
        Superficie(tipo: .muro, larghezza: hypot(bx - ax, bz - az), altezza: 2.7, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: 1.35, z: (az + bz) / 2))
    }
    return Stanza(nome: n, acquisita: .distantPast, superfici: [muro(x0, z0, x1, z0), muro(x0, z1, x1, z1), muro(x0, z0, x0, z1), muro(x1, z0, x1, z1),
        Superficie(tipo: .pavimento, larghezza: x1 - x0, altezza: z1 - z0, trasformata: Trasformata([1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, (x0 + x1) / 2, 0, (z0 + z1) / 2, 1])!)])
}

@Test func ripostiglioStrettoNonDiventaUnMuro() throws {
    let f = Piano(nome: "x", indice: 0, quota: 0, stanze: [rettangolo("Ripostiglio", 0, 0, 3, 0.45)])
    let a = f.stanze[0].superfici[0].id, b = f.stanze[0].superfici[1].id
    #expect(f.gemelle(di: a) == [a])
    var p = Proprieta(nome: "x", modificata: .distantPast, edifici: [Edificio(nome: "e", piani: [f])]); p.segnaMuri([a: .portante, b: .portante], piano: f.id)
    #expect(p.edifici[0].piani[0].muriMaestri.allSatisfy { $0.spessore == nil })
}

@Test func terrazzoStortoNonStorceIlPiano() throws {
    let giu = conRuoli(casa(divisori: (5, 7), nome: "giù")); var su = conRuoli(casa(divisori: (3, 8), nome: "su"))
    var t = rettangolo("Terrazzo", 13, 0, 25, 9); t.superfici.removeAll { $0.tipo == .muro }; t.esterna = true
    Allineamento.colloca(&t, Trasformata(rotazioneY: 0.12)); su.stanze.append(t)
    #expect(su.stanze.last!.allAperto)
    let s = try #require(Sovrapposizione.proposte(su, su: giu).first); #expect(abs(s.gradi) < 0.01)
}

@Test func copiaVecchiaNonStaccaUnPianoSpostato() throws {
    var p = Dimostrativa.duePiani(); let f = p.edifici[0].piani[0]
    var copia = Scambio.copiaCondivisibile(p); copia.edifici[0].piani[0].stanze[0].nome = "Dal browser"
    p.spostaPiano(f.id, Trasformata(x: 2, z: 1).componi(Trasformata(rotazioneY: .pi / 2))); p.revisione = UUID()
    let r = try Scambio.unisci(copia, in: p, forza: true), a = r.edifici[0].piani[0].stanze[0], b = p.edifici[0].piani[0].stanze[0]
    #expect(a.nome == "Dal browser" && a.collocazione == b.collocazione)
    for (x, y) in zip(a.superfici, b.superfici) { for (u, v) in zip(x.trasformata.m, y.trasformata.m) { #expect(abs(u - v) < 1e-9) }; #expect(x.provenienza == y.provenienza) }
}
