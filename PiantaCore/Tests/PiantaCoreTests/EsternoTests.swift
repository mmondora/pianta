import Foundation
import Testing
@testable import PiantaCore

private let origine = Reticolo(latitudine: 41.9, longitudine: 12.5)
/// Bandierine esatte per una casa girata di `a` (antiorario visto dall'alto) e spostata.
private func bandierine(_ p: [Punto], giro a: Double, errore: Double = 4) -> [Bandierina] {
    p.enumerated().map { i, q in
        let x = q.x, y = -q.z, g = origine.gradi(est: cos(a) * x - sin(a) * y + 30, nord: sin(a) * x + cos(a) * y - 12)
        return Bandierina(nome: "\(i)", creata: Date(timeIntervalSince1970: 1), latitudine: g.latitudine, longitudine: g.longitudine, errore: errore, posizione: q)
    }
}

@Test func georeferenzaRitrovaPosizioneEOrientamento() throws {
    let quattro = [Punto(0, 0, 0), Punto(25, 0, 0), Punto(25, 0, 20), Punto(0, 0, 20)]
    let g = try #require(Georeferenza(bandierine(quattro, giro: 0.7)))
    let q = g.coordinate(Punto(10, 0, -5)), m = origine.metri(q.latitudine, q.longitudine)
    #expect(abs(m.est - (cos(0.7) * 10 - sin(0.7) * 5 + 30)) < 1e-3 && abs(m.nord - (sin(0.7) * 10 + cos(0.7) * 5 - 12)) < 1e-3)
    #expect(g.scarti.values.allSatisfy { $0 < 1e-3 } && g.erroreAngolo < 0.15)
    // Senza rotazione il nord è verso -Z e l'est verso +X.
    let d = try #require(Georeferenza(bandierine(quattro, giro: 0))), a = d.coordinate(Punto(0, 0, 0)), b = d.coordinate(Punto(1, 0, -1))
    #expect(b.latitudine > a.latitudine && b.longitudine > a.longitudine)
    // Un grado di latitudine a Roma: circa 111,06 km.
    #expect(abs(origine.metri(42.9, 12.5).nord - 111_060) < 150 && abs(origine.metri(41.9, 13.5).est - 83_000) < 300)
}

@Test func bandierineVicineNonOrientano() {
    #expect(Georeferenza(bandierine([Punto(0, 0, 0), Punto(3, 0, 0)], giro: 0)) == nil)
    #expect(Georeferenza(bandierine([Punto(0, 0, 0)], giro: 0)) == nil)
    var b = bandierine([Punto(0, 0, 0), Punto(40, 0, 0)], giro: 0); #expect(Georeferenza(b) != nil)
    b[1].posizione = nil; #expect(Georeferenza(b) == nil)
}

@Test func mediaGPSNonSiVantaDiEssereEsatta() throws {
    var m = MediaGPS()
    for i in 0..<4 { let g = origine.gradi(est: Double(i % 2), nord: 0); m.aggiungi(latitudine: g.latitudine, longitudine: g.longitudine, errore: 4) }
    m.aggiungi(latitudine: 41.9, longitudine: 12.5, errore: 80); m.aggiungi(latitudine: 41.9, longitudine: 12.5, errore: -1)
    #expect(m.quante == 4 && m.risultato == nil)
    let g = origine.gradi(est: 0.5, nord: 0); m.aggiungi(latitudine: g.latitudine, longitudine: g.longitudine, errore: 4)
    let r = try #require(m.risultato), q = origine.metri(r.latitudine, r.longitudine)
    #expect(abs(q.est - 0.5) < 1e-6 && abs(q.nord) < 1e-6 && r.errore == 4)
}

@Test func terrazzoDagliAngoli() throws {
    // Una L girata: 6x4 meno 2x2 = 20 m².
    let l = [Punto(0, 0, 0), Punto(6, 0, 0), Punto(6, 0, 2), Punto(4, 0, 2), Punto(4, 0, 4), Punto(0, 0, 4)]
    for a in [0.0, 0.5, 2.5, -1.2] {
        let t = Trasformata(rotazioneY: a, x: 3, y: -0.2, z: 7), p = l.map(t.applica)
        for angoli in [p, p.reversed()] {
            let s = try Stanza.esterna(nome: "Terrazzo", angoli: angoli, adesso: .now), f = s.superfici[0]
            #expect(s.allAperto && abs(Geometria.areaPavimento(s)! - 20) < 1e-9 && abs(f.larghezza - 6) < 1e-9 && abs(f.altezza - 4) < 1e-9)
            #expect(zip(Geometria.contorno(f), angoli).allSatisfy { hypot($0.x - $1.x, $0.z - $1.z) < 1e-9 && abs($0.y - $1.y) < 1e-9 })
            // Rotazione pura: niente specchi, altrimenti `inversa` sbaglia.
            let q = f.trasformata.inversa.applica(f.trasformata.applica(Punto(1, 2, 3))); #expect(abs(q.x - 1) + abs(q.y - 2) + abs(q.z - 3) < 1e-9)
        }
    }
    #expect(throws: ErrorePianta.self) { try Stanza.esterna(nome: "x", angoli: [l[0], l[1], l[5], l[2]], adesso: .now) }
    #expect(throws: ErrorePianta.self) { try Stanza.esterna(nome: "x", angoli: Array(l[0...1]), adesso: .now) }
    #expect(throws: ErrorePianta.self) { try Stanza.esterna(nome: "x", angoli: [l[0], l[1], l[1]], adesso: .now) }
}

@Test func bandierinePrivateESolidaliAllaStanza() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], st = f.stanze[0]
    var b = bandierine([Punto(1, 0, 1), Punto(20, 0, 1)], giro: 0); b[0].stanzaID = st.id; b[1].posizione = nil
    p.bandierine = b
    let grande = try Stanza.esterna(nome: "Terrazzo", angoli: [Punto(7, -0.2, 0), Punto(17, -0.2, 0), Punto(17, -0.2, 9), Punto(7, -0.2, 9)], adesso: Date(timeIntervalSince1970: 5))
    p.edifici[0].piani[0].stanze.append(grande)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    // Il terrazzo si condivide come le stanze; bandierine e coordinate no.
    let copia = Scambio.copiaCondivisibile(p), testo = String(decoding: try Formato.codifica(copia), as: UTF8.self)
    #expect(copia.bandierine == nil && !testo.contains("latitudine") && !testo.contains("bandierine") && copia.stanze.count == 3)
    #expect(try Scambio.unisci(copia, in: p).bandierine == b)
    // Il terrazzo, anche se più grande, non decide la quota del piano.
    #expect(Allineamento.riferimento(p.stanze)?.id != grande.id && Allineamento.riferimento([grande])?.id == grande.id)
    let vecchia = p
    Allineamento.applica([st.id: Trasformata(x: 2)], piano: f.id, a: &p)
    #expect(p.bandierine?[0].posizione == Punto(3, 0, 1) && p.edifici[0].piani[0].quota == 0)
    #expect(vecchia.conRete(di: p).bandierine?[0].posizione == Punto(1, 0, 1))
    // Se la versione ripristinata non ha quella stanza, resta il GPS ma non la posizione in pianta.
    var senza = vecchia; senza.edifici[0].piani[0].stanze.removeFirst()
    let r = senza.conRete(di: p).bandierine; #expect(r?.count == 2 && r?[0].posizione == nil && r?[0].stanzaID == nil)
    p.bandierine![0].latitudine = 95; #expect(throws: ErrorePianta.self) { try Formato.valida(p) }
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(copia)) as? [String: Any]); j["versione"] = 7
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.bandierine == nil)
}

@Test func ripristinoAvantiEIndietroRitrovaIlLegame() throws {
    var nuova = Dimostrativa.dueStanze(); let vecchia = nuova
    let t = try Stanza.esterna(nome: "Terrazzo", angoli: [Punto(7, 0, 0), Punto(11, 0, 0), Punto(11, 0, 3)], adesso: .now)
    nuova.edifici[0].piani[0].stanze.append(t)
    nuova.bandierine = bandierine([Punto(8, 0, 1)], giro: 0).map { var b = $0; b.stanzaID = t.id; return b }
    let tolta = vecchia.conRete(di: nuova); #expect(tolta.bandierine?[0].posizione == nil)
    let r = nuova.conRete(di: tolta).bandierine; #expect(r?[0].posizione == Punto(8, 0, 1) && r?[0].stanzaID == t.id)
}

@Test func terrazzoProvvisorioNonSituaLaCasa() throws {
    var p = Dimostrativa.dueStanze()
    let giro = Trasformata(rotazioneY: 0.4, x: 30, z: 5)
    var t = try Stanza.esterna(nome: "Terrazzo", angoli: [Punto(0, 0, 0), Punto(5, 0, 0), Punto(5, 0, 3), Punto(0, 0, 3)].map(giro.applica), adesso: .now)
    // Il bordo fa da guida: la rotazione proposta lo rende parallelo ai muri e la calamita lo attira.
    #expect(abs(abs(Allineamento.rotazioneParallela([t], a: p.stanze)) - 0.4) < 1e-9)
    let c = try #require(Allineamento.collocazioneIniziale(t, piano: p.edifici[0].piani[0].id, in: p)); Allineamento.colloca(&t, c, come: .ipotizzato)
    #expect(abs(Allineamento.rotazioneParallela([t], a: p.stanze)) < 1e-9)
    p.edifici[0].piani[0].stanze.append(t)
    p.bandierine = bandierine([Punto(0, 0, 0), Punto(40, 0, 0)], giro: 0).map { var b = $0; b.stanzaID = t.id; return b }
    #expect(p.bandierineUtili.isEmpty && p.georeferenza == nil)
    let l = Allineamento.limiti([t])!; Allineamento.applica([t.id: Trasformata(x: 7.2 - l.x0, z: -l.z0)], piano: p.edifici[0].piani[0].id, a: &p)
    #expect(p.bandierineUtili.count == 2 && p.georeferenza != nil)
    let a = Allineamento.aggancia(p.stanze[2], a: Array(p.stanze[0...1])); #expect(abs((a?.spostamento.x ?? 0) + 0.2) < 1e-9)
}

@Test func dalMuroAllaPosizione() throws {
    let piano = Dimostrativa.dueStanze().edifici[0].piani[0], qui = Punto(1.5, 0, 1)
    let s = MuroDavanti.scelte(da: qui, in: piano)
    // Dentro il soggiorno solo i suoi quattro muri; il più vicino è quello a nord, con l'angolo sinistro a ovest.
    #expect(s.count == 4 && s.allSatisfy { $0.nome == "Soggiorno" })
    #expect(abs(s[0].sinistra.x) < 1e-9 && abs(s[0].destra.x - 4) < 1e-9 && abs(s[0].sinistra.z) < 1e-9)
    // Guardando a sud la sinistra è a est.
    let sud = try #require(s.first { abs($0.sinistra.z - 3) < 1e-9 && abs($0.destra.z - 3) < 1e-9 }); #expect(sud.sinistra.x > sud.destra.x)
    let vera = Trasformata(rotazioneY: 1.1, x: 5, y: 0.3, z: -2), inv = vera.inversa
    for m in s {
        func ar(_ p: Punto, _ y: Double) -> Punto { inv.applica(Punto(p.x, y, p.z)) }
        let f = ar(qui, 1.4), terra = inv.applica(Punto(0, 0, 0)).y
        // Gli angoli si possono mirare ad altezze diverse.
        guard case .orientata(let t) = m.orienta(sinistra: ar(m.sinistra, 0.2), destra: ar(m.destra, 1.9), pavimento: terra, fotocamera: f) else { Issue.record("non orientata"); continue }
        for q in [Punto(7, 0, 2), Punto(-3, 1, 8)] { let r = t.applica(inv.applica(q)); #expect(hypot(hypot(r.x - q.x, r.z - q.z), r.y - q.y) < 1e-9) }
        #expect(m.orienta(sinistra: ar(m.destra, 0), destra: ar(m.sinistra, 0), pavimento: terra, fotocamera: f) == .scambiati)
        guard case .lunghezza = m.orienta(sinistra: ar(m.sinistra, 0), destra: ar(qui, 0), pavimento: terra, fotocamera: f) else { Issue.record("lunghezza non controllata"); continue }
    }
}

@Test func ciSiRiorientaSuiLatiGiaSegnati() throws {
    let p = [Punto(7, 0, 0), Punto(11, 0, 0), Punto(11, 0, 3)], s = try #require(Stanza.inCorso(p, id: UUID()))
    let piano = Piano(nome: "", indice: 0, quota: 0, stanze: [s])
    let m = try #require(MuroDavanti.scelte(da: Punto(9, 0, 1), in: piano).first)
    #expect(hypot(m.sinistra.x - 7, m.sinistra.z) < 1e-9 && hypot(m.destra.x - 11, m.destra.z) < 1e-9 && abs(m.sinistra.y) < 1e-9)
    #expect(Stanza.inCorso([p[0]], id: UUID()) == nil)
}

@Test func daFuoriSiProponeIlLatoSegnato() throws {
    var piano = Dimostrativa.dueStanze().edifici[0].piani[0]; let id = UUID()
    piano.stanze.append(try #require(Stanza.inCorso([Punto(7.2, 0, 0), Punto(11.2, 0, 0), Punto(11.2, 0, 3)], id: id)))
    let s = MuroDavanti.scelte(da: Punto(9.5, 0, 1), in: piano, inCorso: id)
    #expect(s.count == 2 && s.allSatisfy { $0.stanzaID == id })
    // Sul terrazzo senza lati segnati non si propone la facciata; un tocco appena fuori dal muro vale la stanza.
    #expect(MuroDavanti.scelte(da: Punto(9.5, 0, 1), in: Dimostrativa.dueStanze().edifici[0].piani[0]).isEmpty)
    #expect(MuroDavanti.scelte(da: Punto(7.3, 0, 1.5), in: Dimostrativa.dueStanze().edifici[0].piani[0]).allSatisfy { $0.nome == "Camera" })
    #expect(MuroDavanti.scelte(da: Punto(5, 0, 1), in: piano, inCorso: id).allSatisfy { $0.nome == "Camera" })
}

/// Coordinate lette da un file: con la casa non girata devono tornare quelle della georeferenza.
@Test func R19_laPosizioneEsceSoloNeiFilePerLeMappe() throws {
    var p = Dimostrativa.dueStanze(); #expect(p.georeferenza == nil && Cartografia.kml(p) == nil); let niente = try Cartografia.geoJSON(p); #expect(niente == nil)
    let s = p.stanze[0].id; p.nome = "Casa <\u{1}&> \"mia\""
    p.bandierine = bandierine([Punto(0, 0, 0), Punto(25, 0, 0), Punto(25, 0, 20), Punto(0, 0, 20)], giro: 0.7).map { var b = $0; b.stanzaID = s; return b }
    p.accessPoint = [AccessPoint(pianoID: p.edifici[0].piani[0].id, posizione: Punto(0, 0, 0), nome: "SEGRETO")]; p.note[0].testo = "SEGRETO"
    let g = try #require(p.georeferenza), dati = try #require(try Cartografia.geoJSON(p)), kml = try #require(Cartografia.kml(p))
    let f = try #require((JSONSerialization.jsonObject(with: dati) as? [String: Any])?["features"] as? [[String: Any]]); #expect(f.count == p.stanze.count + 4)
    // Ogni stanza torna con la sua area, in senso antiorario, chiusa, longitudine per prima.
    let r = Reticolo(latitudine: 41.9, longitudine: 12.5)
    for (k, st) in p.stanze.enumerated() {
        let c = try #require(((f[k]["geometry"] as? [String: Any])?["coordinates"] as? [[[Double]]])?.first); #expect(c.first == c.last && abs(c[0][0] - 12.5) < 0.01 && abs(c[0][1] - 41.9) < 0.01)
        let m = c.map { r.metri($0[1], $0[0]) }, a = zip(m, m.dropFirst()).reduce(0) { $0 + $1.0.est * $1.1.nord - $1.1.est * $1.0.nord } / 2
        #expect(abs(a - Geometria.areaPavimento(st)!) < 0.02)
    }
    let primo = g.coordinate(Geometria.contorno(p.stanze[0].superfici.first { $0.tipo == .pavimento }!)[0]); #expect(kml.contains(String(format: "%.8f,%.8f", primo.longitudine, primo.latitudine)))
    #expect(kml.contains("<name>Casa &lt;&amp;&gt; &quot;mia&quot;</name>") && kml.contains("non catastale")); #expect(XMLParser(data: Data(kml.utf8)).parse())
    for t in [kml, String(decoding: dati, as: UTF8.self)] { #expect(!t.contains("SEGRETO")) }
    // Gli altri file continuano a non dire dove si trova la casa.
    let html = try Scambio.html(p, modello: "<script id=\"pianta-dati\" type=\"application/json\">{}</script>"); #expect(!html.contains("latitudine") && !html.contains("12.5"))
    #expect(Cartografia.escluse(p).isEmpty); var senza = p; senza.edifici[0].piani[0].stanze[0].superfici.removeAll { $0.tipo == .pavimento }; #expect(Cartografia.escluse(senza) == ["\(p.stanze[0].nome) (senza pavimento)"])
    // Una stanza provvisoria non va su una mappa.
    for i in p.edifici[0].piani[0].stanze[1].superfici.indices { p.edifici[0].piani[0].stanze[1].superfici[i].provenienza = .ipotizzato }
    #expect(Cartografia.aree(p, g).count == p.stanze.count - 1 && Cartografia.escluse(p) == ["\(p.stanze[1].nome) (provvisoria)"])
}
