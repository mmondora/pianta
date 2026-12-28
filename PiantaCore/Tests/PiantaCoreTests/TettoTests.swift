import Foundation
import Testing
@testable import PiantaCore

private let casa = [[[-5.0, -4], [5, -4], [5, 4], [-5, 4]]]
/// Un tratto lungo y (o x), con l'altezza ai due estremi.
private func tratto(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Tetto.Tratto { let v = [Punto(a.0, a.2, a.1), Punto(b.0, b.2, b.1)].sorted { $0.y < $1.y }; return .init(basso: v[0], alto: v[1]) }
private func tetto(_ t: [Tetto.Tratto], _ p: [[[Double]]] = casa) -> Tetto? { Tetto(piano: 1, tratti: t, pianta: p, ingombro: p.flatMap { $0 }) }
private let nord = tratto((5, -4, 1.4), (5, 0, 2.6)), sud = tratto((5, 4, 1.4), (5, 0, 2.6))

@Test func R45_ilTettoVieneDaiMuriInclinati() throws {
    let t = try #require(tetto([nord, sud]))
    #expect(t.facce.count == 2 && t.pendenze.allSatisfy { abs($0 - 16.7) < 0.1 } && t.sporgenza == 0.5)
    // Il colmo sta dove le falde si incontrano, la gronda sporge oltre i muri e scende.
    #expect(t.facce[0][2] == [5.5, 0, 2.6] && t.facce[1][2] == [5.5, 4.5, 1.25])
    // Una falda sola copre tutta la casa.
    let una = try #require(tetto([tratto((-5, -4, 1), (-5, 4, 3))])); #expect(una.facce.count == 1 && una.facce[0].map { $0[2] }.max()! > 3)
    // Un muro che non concorda non sposta il tetto.
    #expect(tetto([nord, sud, tratto((0, -2, 0.3), (0, -1, 1.2))]) == t)
}

@Test func R45_ilTettoNonSiInventa() {
    #expect(tetto([]) == nil)
    // Un tratto corto, o su un muro obliquo, non basta; una casa a L non è un rettangolo.
    #expect(tetto([tratto((0, 0, 1), (0, 1, 1.3))]) == nil)
    #expect(tetto([tratto((0, 0, 1), (3, 3, 2.2))]) == nil)
    #expect(tetto([nord, sud], [[[-5, -4], [5, -4], [5, -2], [-5, -2]], [[-5, -2], [-3, -2], [-3, 4], [-5, 4]]]) == nil)
    // Falde che si incontrano fuori dalla casa.
    #expect(tetto([nord, tratto((5, 4, 5), (5, 2, 5.6))]) == nil)
    // Metà sottotetto, anche con un pezzetto dell'altra falda: il resto non si conosce.
    #expect(tetto([nord]) == nil && tetto([nord, tratto((5, 4, 1.4), (5, 2.8, 1.76))]) == nil)
    // Padiglione, falde sfalsate, impluvio.
    #expect(tetto([nord, sud, tratto((-5, 0, 1.4), (-2, 0, 2.3)), tratto((5, 0, 1.4), (2, 0, 2.3))]) == nil)
    #expect(tetto([tratto((5, -4, 1.9), (5, 0, 3.5)), tratto((5, 0, 2.5), (5, 4, 1.3))]) == nil)
    #expect(tetto([tratto((5, -4, 3), (5, 0, 2)), tratto((5, 0, 2), (5, 4, 3))]) == nil)
    // Muri a cima piatta: nessun tratto, e nessun tetto nel diorama.
    #expect(Tetto.tratti(Dimostrativa.dueStanze().stanze[0], suolo: 0) { $0 }.isEmpty)
}

@Test func R45_laCimaInclinataSiLeggeDalMuro() throws {
    var s = Dimostrativa.dueStanze().stanze[0]; let i = try #require(s.superfici.firstIndex { $0.tipo == .muro }), l = s.superfici[i].larghezza / 2
    s.superfici[i].contorno = [Punto(-l, 0.2, 0), Punto(l, 0.2 + l * 0.6, 0), Punto(l, -1.35, 0), Punto(-l, -1.35, 0)]
    let suolo = try #require(s.superfici.first { $0.tipo == .pavimento }).trasformata.origine.y, y = s.superfici[i].trasformata.origine.y
    let t = Tetto.tratti(s, suolo: suolo) { $0 }; #expect(t.count == 1 && abs(t[0].corsa - 2 * l) < 1e-6 && abs(t[0].basso.y - (y + 0.2 - suolo)) < 1e-6)
}

@Test func R47_ilTettoEUnPianoDellaCasa() throws {
    let p = Dimostrativa.conTetto(), alto = p.edifici[0].piani[1], t = try #require(p.tettoInCasa)
    #expect(t.copre == alto.id && t.nomeCoperto == "Attico" && t.falde.map(\.nome) == ["Falda 1", "Falda 2"])
    // Il colmo sta sopra il centro della casa, alla quota misurata; la gronda sporge e scende.
    #expect(abs(t.colmo - 2.6) < 0.02 && abs(t.gronda - 1.25) < 0.02)
    let v = t.falde.flatMap(\.angoli); #expect(v.filter { $0.y > 5.58 }.allSatisfy { abs($0.x - 4) < 0.02 } && abs(v.map(\.x).min()! + 0.5) < 0.02 && abs(v.map(\.z).max()! - 6.5) < 0.02)
    #expect(abs(t.falde[0].area - 4.5 * 7 / cos(t.falde[0].pendenza * .pi / 180)) < 0.1)
    // Senza muri inclinati quel piano non esiste.
    #expect(Dimostrativa.casaGrande().tettoInCasa == nil && Dimostrativa.dueStanze().tettoInCasa == nil)
    // Se la casa si sposta nel rilievo il tetto va con lei, girato e alzato come il piano che copre.
    var q = p; for f in p.edifici[0].piani { q.muoviPiano(f, Trasformata(x: 3, y: 2, z: 1), come: nil) }
    let mosso = q.tettoInCasa, m = try #require(mosso)
    for (a, b) in zip(t.falde.flatMap(\.angoli), m.falde.flatMap(\.angoli)) { #expect(hypot(b.x - a.x - 3, b.z - a.z - 1) < 0.02 && abs(b.y - a.y - 2) < 0.02) }
}

@Test func R47_leFaldePrendonoIlNomeDalNord() throws {
    for (gradi, attesi) in [(0.0, ["Falda est", "Falda ovest"]), (90, ["Falda nord", "Falda sud"]), (45, ["Falda nord-ovest", "Falda sud-est"])] {
        var p = Dimostrativa.conTetto(); let messa = p.colloca(latitudine: 45, longitudine: 9, gradi: gradi, adesso: .distantPast); #expect(messa)
        #expect(try #require(p.tettoInCasa).falde.map(\.nome).sorted() == attesi, "\(gradi)")
    }
}

@Test func R47_unOggettoSulTettoNonStaInUnaStanza() throws {
    let p = Dimostrativa.conTetto(), t = try #require(p.tettoInCasa), sopra = Punto(2, 3 + 2.0, 3)
    #expect(t.contiene(sopra) && !t.contiene(Punto(2, 3.5, 3)) && !t.contiene(Punto(-3, 3, 3)))
    // Anche sullo spigolo della gronda, lontano dai muri.
    #expect(t.contiene(Punto(-0.45, 3 + t.gronda, -0.45)))
    let i = try #require(p.impiantoSulTetto(.altro, in: sopra, piano: t.copre, adesso: .distantPast)); #expect(i.stanzaID == nil && i.superficieID == nil && i.riferimentoID != nil && i.pianoID == t.copre && i.sulTetto == true)
    var q = p; q.impianti = [i]; #expect(try Formato.decodifica(Formato.codifica(q)).impianti == [i])
    // Prima della versione 22 non si sapeva: assente.
    q.impianti![0].sulTetto = nil; var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(q)) as? [String: Any]); j["versione"] = 21
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.impianti?[0].sulTetto == nil)
}

@Test func R47_ilTettoStaSuiMuriAncheConPavimentiDiversi() throws {
    // La quota del piano può essere quella di un terrazzo più basso ripreso per primo.
    var p = Dimostrativa.conTetto(); p.edifici[0].piani[1].quota = 2.8
    let t = p.tettoInCasa, a = try #require(t); #expect(abs(a.falde.flatMap(\.angoli).map(\.y).max()! - 5.6) < 0.02 && abs(a.colmo - 2.6) < 0.02)
}
