import Foundation
import Testing
@testable import PiantaCore

private let occhio = Punto(2, 1.5, 1.5)
/// Raggi in un cono di 50 x 64 gradi attorno a una direzione orizzontale (gradi) e a un'inclinazione.
private func raggi(_ lato: Double, _ alto: Double = 0) -> [Punto] {
    stride(from: -25.0, through: 25, by: 3).flatMap { a in stride(from: -32.0, through: 32, by: 3).map { b in
        let x = (lato + a) * .pi / 180, y = (alto + b) * .pi / 180; return Punto(cos(y) * cos(x), sin(y), cos(y) * sin(x))
    } }
}
private func giro(_ c: inout Copertura, _ s: Stanza, _ lati: [Double], alti: [Double] = [-50, -20, 20, 50]) { for l in lati { for a in alti { c.inquadrati(da: occhio, verso: raggi(l, a), superfici: s.superfici, oggetti: s.oggetti) } } }
private var vuota: Stanza { var s = Dimostrativa.dueStanze().stanze[0]; s.oggetti = []; return s }

@Test func R12_siSaCheCosaNonÈStatoVisto() throws {
    let s = vuota; var c = Copertura()
    #expect(c.vuota && c.mancanti(superfici: s.superfici, oggetti: []).esiti.values.allSatisfy { $0 == .mai })
    // Un giro completo, guardando in alto e in basso, vede tutto.
    giro(&c, s, Array(stride(from: 0, to: 360, by: 30))); let m = c.mancanti(superfici: s.superfici, oggetti: [])
    #expect(m.zone.isEmpty && m.vuoti.isEmpty && m.esiti.values.allSatisfy { $0 == .intera })
    // Solo verso est e in basso: resta la parte alta di quella parete, e le altre.
    var d = Copertura(); giro(&d, s, [-30, 0, 30], alti: [-20]); let est = try #require(s.superfici.first { $0.tipo == .muro && $0.trasformata.origine.x == 4 }), r = d.esamina(est, superfici: s.superfici, oggetti: [])
    #expect(r.esito == .parziale && r.zone.contains { $0.parte == .alta })
    let ovest = try #require(s.superfici.first { $0.tipo == .muro && $0.trasformata.origine.x == 0 }); #expect(d.esamina(ovest, superfici: s.superfici, oggetti: []).esito == .mai)
}

@Test func G1_ilSensoreValePiùDellInquadratura() {
    let s = vuota; var c = Copertura(); giro(&c, s, Array(stride(from: 0, to: 360, by: 30))); #expect(c.metodo == .inquadratura)
    // Appena il sensore dà dati valgono solo quelli.
    c.misurati([Punto(4, 1, 1.5)]); #expect(c.metodo == .profondita && !c.mancanti(superfici: s.superfici, oggetti: []).zone.isEmpty)
    giro(&c, s, Array(stride(from: 0, to: 360, by: 30))); #expect(!c.mancanti(superfici: s.superfici, oggetti: []).zone.isEmpty)
    var t = s; c.annota(&t); #expect(t.superfici.filter { $0.tipo == .muro || $0.tipo == .pavimento }.allSatisfy { $0.vista?.metodo == .profondita } && t.superfici.filter { $0.tipo == .finestra }.allSatisfy { $0.vista == nil })
    var u = s; Copertura().annota(&u); #expect(u == s)
    c.misurati([Punto(.nan, 0, 0), Punto(.infinity, 0, 0), Punto(1e30, 0, 0)])
}

@Test func dietroUnMobileNonSiChiedeDiGuardare() throws {
    var s = vuota; s.oggetti = [Oggetto(categoria: "mobile contenitore", dimensioni: Punto(0.6, 2.7, 3), trasformata: .init(x: 0.3, y: 1.35, z: 1.5))]
    var c = Copertura(); giro(&c, s, Array(stride(from: 0, to: 360, by: 30))); let ovest = try #require(s.superfici.first { $0.tipo == .muro && $0.trasformata.origine.x == 0 })
    let r = c.esamina(ovest, superfici: s.superfici, oggetti: s.oggetti); #expect(r.zone.isEmpty && r.esito == .coperta)
    // Senza il mobile lo stesso muro risulterebbe da vedere.
    #expect(c.esamina(ovest, superfici: s.superfici, oggetti: []).esito == .mai)
}

@Test func unaPareteNonRiconosciutaÈDaCercare() throws {
    var s = vuota; s.superfici.removeAll { $0.tipo == .muro && $0.trasformata.origine.z == 3 }
    var c = Copertura(); giro(&c, s, Array(stride(from: 0, to: 360, by: 30))); let m = c.mancanti(superfici: s.superfici, oggetti: [])
    #expect(m.vuoti.count == 1); let z = try #require(m.zone.first { $0.tipo == .vuoto }); #expect(abs(z.centro.z - 3) < 0.01 && abs(z.centro.x - 2) < 0.1)
}

@Test func laGuidaDiceDoveGirarsi() {
    func zona(_ x: Double, _ y: Double, _ z: Double) -> Zona { Zona(tipo: .parete, superficieID: nil, centro: Punto(x, y, z), area: 1, parte: nil) }
    let o = Punto(0, 1.5, 0), nord = Punto(0, 0, -1)
    func azione(_ z: Zona) -> Guida.Azione? { var g = Guida(); return g.aggiorna(t: 0, camera: o, verso: nord, zone: [z])?.azione }
    #expect(azione(zona(3, 1.5, 0)) == .destra && azione(zona(-3, 1.5, 0)) == .sinistra && azione(zona(0.1, 1.5, 3)) == .voltati)
    #expect(azione(zona(0, 3.5, -2)) == .alza && azione(zona(0, 0, -2)) == .abbassa && azione(zona(0, 1.5, -6)) == .avvicinati && azione(zona(0, 1.5, -2)) == .fermo)
    // Tiene il bersaglio anche se un altro diventa più comodo; poi rinuncia a ciò che non si riesce a vedere.
    var g = Guida(); let a = zona(3, 1.5, 0), b = zona(-3, 1.5, 0.5)
    #expect(g.aggiorna(t: 0, camera: o, verso: nord, zone: [a, b])?.zona == a && g.aggiorna(t: 1, camera: o, verso: Punto(-1, 0, 0), zone: [a, b])?.zona == a)
    #expect(g.aggiorna(t: 2, camera: o, verso: Punto(1, 0, 0), zone: [a, b])?.azione == .fermo && g.aggiorna(t: 9, camera: o, verso: Punto(1, 0, 0), zone: [a, b])?.zona == b)
    #expect(g.aggiorna(t: 10, camera: o, verso: nord, zone: [a]) == nil && g.aggiorna(t: 11, camera: o, verso: nord, zone: []) == nil)
}

@Test func R12_leParetiVisteInParteRestanoDaControllare() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0].id, id = p.stanze[0].id
    #expect(!p.mancanze(su: f).contains { $0.tipo == .nonViste })
    p.edifici[0].piani[0].stanze[0].superfici[0].vista = Vista(esito: .parziale, metodo: .inquadratura); p.edifici[0].piani[0].stanze[0].superfici[1].vista = Vista(esito: .coperta, metodo: .profondita)
    #expect(p.mancanze(su: f).first { $0.tipo == .nonViste }?.tratti.count == 1)
    #expect(try Formato.decodifica(Formato.codifica(p)).stanze[0].superfici[0].vista == p.stanze[0].superfici[0].vista)
    p.confermaIncerte(id, nonViste: true); #expect(!p.mancanze(su: f).contains { $0.tipo == .nonViste })
    // Un rilievo del formato 16 non dice nulla di ciò che è stato visto.
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(Dimostrativa.dueStanze())) as? [String: Any]); j["versione"] = 16
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.stanze.flatMap(\.superfici).allSatisfy { $0.vista == nil })
}

@Test func seguendoLaGuidaSiFinisce() {
    // Anche da fermi al centro, con una stanza girata rispetto agli assi.
    for angolo in [0.0, 0.4, 1.1] {
        var s = Dimostrativa.studio(); Allineamento.colloca(&s, .rotazione(angolo, attorno: Punto(1, 0, 1)), come: nil)
        let c0 = Allineamento.centro([s])!, o = Punto(c0.x, 1.5, c0.z); var c = Copertura(), g = Guida(), a = 0.0, b = 0.0, finito: Int?
        for i in 0..<120 {
            c.inquadrati(da: o, verso: raggi(a * 180 / .pi, b * 180 / .pi), superfici: s.superfici, oggetti: [])
            let z = c.mancanti(superfici: s.superfici, oggetti: []).zone; if z.isEmpty { finito = i; break }
            guard let k = g.aggiorna(t: Double(i) * 0.33, camera: o, verso: Punto(cos(b) * cos(a), sin(b), cos(b) * sin(a)), zone: z)?.zona else { print("rinuncia", angolo, i, z); break }
            a = atan2(k.centro.z - o.z, k.centro.x - o.x); b = atan2(k.centro.y - o.y, hypot(k.centro.x - o.x, k.centro.z - o.z))
        }
        #expect(finito != nil)
    }
}

@Test func soloUnMobileAccostatoNascondeIlMuro() throws {
    let base = vuota, ovest = try #require(base.superfici.first { $0.tipo == .muro && $0.trasformata.origine.x == 0 }); var c = Copertura()
    c.misurati(stride(from: 0.05, through: 2.95, by: 0.1).flatMap { z in stride(from: 0.9, through: 2.7, by: 0.1).map { Punto(0, $0, z) } })
    func esito(_ x: Double, alto: Double = 0.75, s: Superficie) -> (zone: [Zona], esito: Vista.Esito) { c.esamina(s, superfici: base.superfici, oggetti: [Oggetto(categoria: "tavolo", dimensioni: Punto(0.8, alto, 3), trasformata: .init(x: x, y: alto / 2, z: 1.5))]) }
    #expect(esito(0.45, s: ovest).esito == .coperta)
    // Con un passaggio di 85 cm la parte bassa si può vedere, quindi va chiesta.
    let lontano = esito(1.25, s: ovest); #expect(lontano.esito == .parziale && lontano.zone.first?.parte == .bassa)
    // Un mobile dall'altra parte del muro non nasconde nulla.
    let est = try #require(base.superfici.first { $0.tipo == .muro && $0.trasformata.origine.x == 4 }); #expect(esito(4.5, alto: 2.7, s: est).esito == .mai)
}

@Test func esitoEZoneNonSiContraddicono() {
    let s = vuota, o = [Oggetto(categoria: "armadio", dimensioni: Punto(0.5, 2.7, 2.6), trasformata: .init(x: 0.25, y: 1.35, z: 1.5))]
    for m in Copertura().mancanti(superfici: s.superfici, oggetti: o).esiti { #expect((m.value == .mai || m.value == .parziale) == Copertura().mancanti(superfici: s.superfici, oggetti: o).zone.contains { $0.superficieID == m.key }) }
}

@Test func laGuidaRiproponeSeCiSiSposta() {
    let z = Zona(tipo: .parete, superficieID: nil, centro: Punto(0, 1.5, -2), area: 1, parte: nil), nord = Punto(0, 0, -1), o = Punto(0, 1.5, 0); var g = Guida()
    #expect(g.aggiorna(t: 0, camera: o, verso: nord, zone: [z]) != nil && g.aggiorna(t: 7, camera: o, verso: nord, zone: [z]) == nil && g.aggiorna(t: 8, camera: Punto(0.3, 1.5, 0), verso: nord, zone: [z]) == nil)
    #expect(g.aggiorna(t: 9, camera: Punto(1.5, 1.5, 0), verso: nord, zone: [z]) != nil)
    var h = Guida(); _ = h.aggiorna(t: 0, camera: o, verso: nord, zone: [z]); _ = h.aggiorna(t: 7, camera: o, verso: nord, zone: [z]); h.riprova(); #expect(h.aggiorna(t: 8, camera: o, verso: nord, zone: [z]) != nil)
}

@Test func senzaPavimentoIlLatoApertoSiVedeLoStesso() throws {
    var s = vuota; s.superfici.removeAll { $0.tipo == .pavimento || $0.tipo == .muro && $0.trasformata.origine.z == 3 }
    let v = Copertura().mancanti(superfici: s.superfici, oggetti: []).vuoti; #expect(v.count == 1 && abs(v[0][0].z - 3) < 0.01 && abs(v[0][1].z - 3) < 0.01)
    var t = vuota; t.superfici.removeAll { $0.tipo == .pavimento }; #expect(Copertura().mancanti(superfici: t.superfici, oggetti: []).vuoti.isEmpty)
}

@Test func R18_unaParteDiMuroNonEreditaCiòCheNonSiSa() {
    var m = vuota.superfici[0]; m.vista = Vista(esito: .parziale, metodo: .profondita)
    #expect(m.tratto(0, 1, id: UUID()).vista == nil && m.tratto(0, m.larghezza, id: UUID()).vista == m.vista)
    m.vista?.esito = .intera; #expect(m.tratto(0, 1, id: UUID()).vista == m.vista)
}

@Test func unaStanzaProvvisoriaDiceComunqueCheCosaNonÈStatoVisto() {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0].id
    for i in p.stanze[0].superfici.indices { p.edifici[0].piani[0].stanze[0].superfici[i].provenienza = .ipotizzato }
    p.edifici[0].piani[0].stanze[0].superfici[0].vista = Vista(esito: .mai, metodo: .inquadratura)
    let t = p.mancanze(su: f).filter { $0.stanzaID == p.stanze[0].id }.map(\.tipo); #expect(t == [.provvisoria, .nonViste])
}

@Test func ilCalcoloReggeUnaStanzaGrande() {
    var s: [Superficie] = [.pavimento([Punto(0, 0, 0), Punto(8, 0, 0), Punto(8, 0, 8), Punto(0, 0, 8)], provenienza: .osservato)], o: [Oggetto] = []
    for i in 0..<4 { let k = Double(i) * 2 + 1; for (x, z, a) in [(k, 0.0, 0.0), (k, 8, 0), (0, k, .pi / 2), (8, k, .pi / 2)] { s.append(Superficie(tipo: .muro, larghezza: 2, altezza: 2.7, trasformata: .init(rotazioneY: a, x: x, y: 1.35, z: z))); if i > 0 { s.append(Superficie(tipo: .finestra, larghezza: 1, altezza: 1.2, trasformata: .init(rotazioneY: a, x: x, y: 1.5, z: z))) } } }
    for i in 0..<30 { o.append(Oggetto(categoria: "tavolo", dimensioni: Punto(0.8, 0.8, 0.8), trasformata: .init(rotazioneY: Double(i), x: Double(i % 6) * 1.4 + 0.5, y: 0.4, z: Double(i / 6) * 1.6 + 0.5))) }
    let c = Copertura(), t = ContinuousClock().measure { _ = c.mancanti(superfici: s, oggetti: o) }; print("mancanti", t); #expect(t < .milliseconds(400))
}
