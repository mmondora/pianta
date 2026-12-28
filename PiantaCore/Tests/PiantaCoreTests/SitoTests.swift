import Foundation
import Testing
@testable import PiantaCore

private let ora = Date(timeIntervalSince1970: 1_700_000_000), lat = 41.9, lon = 12.5
private func angolo(_ e: Double, _ n: Double) -> Confine.Angolo { let g = Reticolo(latitudine: lat, longitudine: lon).gradi(est: e, nord: n); return .init(latitudine: g.latitudine, longitudine: g.longitudine, errore: 1, fonte: .mappa) }

@Test func R30_laCasaStaDoveLaMetteLUtente() throws {
    var p = Dimostrativa.sullaMappa(), f = p.edifici[0].piani[0]
    let bandierine = try #require(p.georeferenza)
    let messa = p.colloca(latitudine: lat, longitudine: lon, gradi: 90, adesso: ora); #expect(messa)
    let g = try #require(p.georeferenza), c = try #require(Allineamento.centro(f.interne)), r = Reticolo(latitudine: lat, longitudine: lon)
    // Il centro sta nel punto indicato. Girando la pianta di 90° in senso orario, ciò che era in alto va a destra, cioè a est.
    #expect(abs(g.metri(c, da: r).x) < 1e-6 && abs(g.metri(c, da: r).z) < 1e-6 && abs(bandierine.gradi) < 1)
    let su = g.metri(Punto(c.x, 0, c.z - 5), da: r); #expect(abs(su.x - 5) < 1e-4 && abs(su.z) < 1e-4)
    // Il nord della casa è lo stesso ovunque, e il disaccordo con le bandierine si dichiara.
    #expect(p.nord(su: f.id)?.gradi == 90 && p.nord(su: f.id)?.contrasto?.fonte == .bandierine)
    // Spostata una stanza, la casa resta dov'è.
    let prima = g.coordinate(c), t = Trasformata(x: 3, z: 2).componi(.rotazione(0.4, attorno: c))
    Allineamento.applica(Dictionary(uniqueKeysWithValues: f.stanze.map { ($0.id, t) }), piano: f.id, a: &p); f = p.edifici[0].piani[0]
    let dopo = try #require(p.georeferenza).coordinate(t.applica(c)); #expect(abs(prima.latitudine - dopo.latitudine) < 1e-9 && abs(prima.longitudine - dopo.longitudine) < 1e-9)
    let punto = Punto(c.x + 4, 0, c.z), q = try #require(p.georeferenza).coordinate(t.applica(punto)), q0 = g.coordinate(punto); #expect(abs(q.latitudine - q0.latitudine) < 1e-8 && abs(q.longitudine - q0.longitudine) < 1e-8)
    // Se poi si cambia il nord a mano, vale il più recente ovunque.
    var girata = p; girata.nord = [LetturaNord(stanzaID: f.stanze[0].id, verso: Punto(0, 0, -1), azimut: 10, errore: 1, creata: ora + 60, modo: .aMano)]
    #expect(girata.nord(su: f.id)?.gradi == 10 && abs((girata.georeferenza?.gradi ?? 0) - 10) < 1e-6)
    try Formato.valida(p)
}

@Test func R30_posizioneEConfiniNonEsconoSenzaRichiesta() throws {
    var p = Dimostrativa.dueStanze(); let messa = p.colloca(latitudine: lat, longitudine: lon, gradi: 20, adesso: ora); #expect(messa)
    var c = Confine(nome: "Orto", tipo: .giardino, creato: ora); for a in [angolo(0, 0), angolo(10, 0), angolo(10, 8), angolo(0, 8)] { c.aggiungi(a) }
    p.confini = [c]
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    let copia = Scambio.copiaCondivisibile(p), testo = String(decoding: try Formato.codifica(copia), as: UTF8.self)
    #expect(copia.sito == nil && copia.confini == nil && !testo.contains("latitudine") && !testo.contains("Orto") && !testo.contains("sito"))
    let rientro = try Scambio.unisci(copia, in: p); #expect(rientro.sito == p.sito && rientro.confini == p.confini)
    // Nei file per la mappa, che si chiedono apposta, ci sono anche i confini.
    let kml = try #require(Cartografia.kml(p)), geo = String(decoding: try #require(try Cartografia.geoJSON(p)), as: UTF8.self)
    #expect(kml.contains("Orto") && kml.contains("Circa 80 m²") && geo.contains("giardino"))
    // Dalla 17 mancano i campi nuovi.
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(copia)) as? [String: Any]); j["versione"] = 17
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.sito == nil && v.confini == nil)
    p.sito!.latitudine = 95; #expect(throws: ErrorePianta.self) { try Formato.valida(p) }
}

@Test func R31_gliAngoliInDisordineNonFannoIncrociareIlConfine() throws {
    var c = Confine(nome: "Proprietà", tipo: .proprieta, creato: ora)
    c.aggiungi(angolo(0, 0)); c.aggiungi(angolo(20, 0)); #expect(c.area == nil && !c.chiuso)
    c.aggiungi(angolo(0, 10)); c.aggiungi(angolo(20, 10))
    #expect(c.chiuso && abs((c.area ?? 0) - 200) < 0.5 && c.angoli.count == 4)
    // Seguendo il bordo, anche un contorno a L resta come è stato camminato.
    var l = Confine(nome: "L", tipo: .giardino, creato: ora); let bordo = [angolo(0, 0), angolo(10, 0), angolo(10, 4), angolo(4, 4), angolo(4, 10), angolo(0, 10)]
    for a in bordo { l.aggiungi(a) }
    #expect(l.angoli == bordo && abs((l.area ?? 0) - 64) < 0.5)
}

@Test func R31_unConfineEliminatoSiRecupera() throws {
    var p = Dimostrativa.dueStanze(), c = Confine(nome: "Orto", tipo: .giardino, creato: ora); for a in [angolo(0, 0), angolo(10, 0), angolo(10, 8)] { c.aggiungi(a) }
    p.confini = [c]; var senza = p; senza.confini = nil
    let e = try #require(Eliminato(da: p, a: senza, quando: ora)); #expect(e.nome == "Orto, angoli: 3")
    let resto = senza.recupera(e); #expect(resto == nil && senza.confini == [c])
    #expect(Dimostrativa.dueStanze().conRete(di: p).confini == [c])
}

@Test func R30_laCasaRestaSullaMappaSeSparisceLaSuaStanza() throws {
    func uguali(_ a: Proprieta, _ b: Proprieta) -> Bool {
        guard let g = a.georeferenza, let h = b.georeferenza else { return false }
        return [Punto(0, 0, 0), Punto(6, 0, -3)].allSatisfy { let q = g.coordinate($0), r = h.coordinate($0); return abs(q.latitudine - r.latitudine) < 1e-9 && abs(q.longitudine - r.longitudine) < 1e-9 }
    }
    var p = Dimostrativa.duePiani(); let messa = p.colloca(latitudine: lat, longitudine: lon, gradi: 30, adesso: ora); #expect(messa)
    let casa = p, id = try #require(p.sito?.stanzaID), piano = try #require(p.pianoDelSito?.id)
    // Eliminata la stanza, poi tutto il piano: la casa non si sposta e non si gira.
    let tolta = p.elimina(id); #expect(tolta && p.sito?.stanzaID != id && uguali(p, casa)); try Formato.valida(p)
    let via = p.eliminaPiano(piano); #expect(via && uguali(p, casa)); try Formato.valida(p)
    let torna = p.riportaPiano(piano, da: casa); #expect(torna && uguali(p, casa))
    // Una versione senza quella stanza, e con una posizione vecchia, non cambia quella di oggi.
    var vecchia = casa; _ = vecchia.elimina(id); vecchia.sito!.latitudine = 40
    let r = vecchia.conRete(di: casa); #expect(uguali(r, casa)); try Formato.valida(r)
    // Vale anche se la stanza è provvisoria e intanto se ne conferma un'altra.
    var q = Dimostrativa.dueStanze(); for i in 0...1 { q.edifici[0].piani[0].stanze[i].segna(.ipotizzato) }
    _ = q.colloca(latitudine: lat, longitudine: lon, gradi: 30, adesso: ora); let prima = q, altra = q.stanze.firstIndex { $0.id != q.sito?.stanzaID }!
    q.edifici[0].piani[0].stanze[altra].segna(.dichiarato); #expect(uguali(q, prima))
}

@Test func R30_ilTettoSbagliatoSiVedeDalleBandierine() throws {
    var p = Dimostrativa.sullaMappa(); let c = try #require(Allineamento.centro(p.stanze)), giusto = try #require(p.georeferenza).coordinate(c)
    _ = p.colloca(latitudine: giusto.latitudine, longitudine: giusto.longitudine, gradi: 0, adesso: ora); #expect(p.bandierineDiscordi.isEmpty && p.georeferenza?.scarti.count == 4)
    _ = p.colloca(latitudine: giusto.latitudine + 0.0045, longitudine: giusto.longitudine, gradi: 0, adesso: ora); #expect(p.bandierineDiscordi.count == 4 && abs(p.bandierineDiscordi[0].metri - 500) < 5)
}

extension Stanza { mutating func segna(_ c: Provenienza) { for i in superfici.indices { superfici[i].provenienza = c } } }
