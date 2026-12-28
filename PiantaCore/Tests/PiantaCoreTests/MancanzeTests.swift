import Foundation
import Testing
@testable import PiantaCore

@Test func leParetiMancantiSiTrovanoESiCompletano() throws {
    var p = Dimostrativa.incompleta(); let f = p.edifici[0].piani[0], camera = f.stanze[1]
    #expect(f.paretiMancanti(f.stanze[0]).isEmpty)
    let m = p.mancanze(su: f.id); #expect(m.map(\.tipo) == [.parete, .nord] && m[0].stanzaID == camera.id && abs(m[0].lunghezza - 3) < 0.11)
    for c in Completamento.allCases {
        var q = p; let ok = q.completa(camera.id, tratto: m[0].tratti[0], come: c); #expect(ok && q.mancanze(su: f.id).map(\.tipo) == [.nord])
        let nuove = q.stanze[1].superfici.dropFirst(camera.superfici.count); #expect(nuove.map(\.tipo) == (c == .muro ? [.muro] : [.muro, c == .vetrata ? .finestra : .apertura]))
        #expect(nuove.allSatisfy { $0.provenienza == .dichiarato && $0.scansione == nil && $0.altezza == 2.7 && abs(Geometria.base($0).0.y) < 1e-9 } && q.stanze[1].posata)
        _ = try Formato.decodifica(Formato.codifica(q))
    }
    // Una stanza accostata copre il bordo; una ancora da sistemare è solo da sistemare.
    Allineamento.colloca(&p.edifici[0].piani[0].stanze[1], Trasformata(x: 3), come: .ipotizzato)
    #expect(p.mancanze(su: f.id).filter { $0.stanzaID == camera.id }.map(\.tipo) == [.provvisoria])
}

@Test func leMancanzeDelPiano() throws {
    let p = Dimostrativa.muroCentrale(), terra = p.edifici[0].piani[0]
    var q = p; q.segnaMuri(terra.ruoliProposti, piano: terra.id)
    let t = q.mancanze(su: terra.id).map(\.tipo); #expect(t.contains(.doppia) && t.contains(.spessore) && t.contains(.scala) && t.contains(.nord) && !t.contains(.parete))
    // Sopra non ci sono porte.
    #expect(p.mancanze(su: p.edifici[0].piani[1].id).filter { $0.tipo == .accesso }.count == 2)
    // Un limite tracciato a mano fra due ambienti non è una parete mancante.
    var c = Dimostrativa.daDividere(); var d = try #require(Divisione(c.stanze[0])); let ok = d.taglia(Punto(0, 0, 1.5), Punto(5, 0, 1.5)), fatto = c.dividi(c.stanze[0].id, in: d.aree, nomi: []); #expect(ok && fatto)
    #expect(!c.mancanze(su: c.edifici[0].piani[0].id).contains { $0.tipo == .parete })
}

@Test func leStanzeProvvisorieNonDiconoNullaDelleAltre() throws {
    var p = Dimostrativa.incompleta(); let f = p.edifici[0].piani[0]
    // Una stanza piccola, ancora da sistemare, finita sopra al soggiorno.
    var s = f.stanze[1]; s.id = UUID(); for k in s.superfici.indices { s.superfici[k].id = UUID() }
    Allineamento.colloca(&s, Trasformata(x: -3.5), come: .ipotizzato); p.edifici[0].piani[0].stanze.append(s)
    let m = p.mancanze(su: f.id); #expect(!m.contains { $0.tipo == .doppia || $0.tipo == .ripetuta } && m.contains { $0.tipo == .parete } && m.contains { $0.tipo == .provvisoria })
    // Ferma nello stesso posto è una ripresa doppia vera.
    var q = Dimostrativa.incompleta(), g = q.edifici[0].piani[0].stanze[1]; g.id = UUID(); g.nome = "Copia"; for k in g.superfici.indices { g.superfici[k].id = UUID() }
    let k = g.superfici.firstIndex { $0.tipo == .pavimento }!; g.superfici[k] = Superficie.pavimento([Punto(4.05, 0, 0.05), Punto(6.95, 0, 0.05), Punto(6.95, 0, 2.95), Punto(4.05, 0, 2.95)], provenienza: .osservato)
    q.edifici[0].piani[0].stanze.append(g); let r = q.mancanze(su: q.edifici[0].piani[0].id).first { $0.tipo == .ripetuta }; #expect(r?.stanza == "Camera" && r?.altra == "Copia")
}

@Test func leParetiIncerteRestanoFinchéNonSiConfermano() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0].id, id = p.stanze[0].id
    p.edifici[0].piani[0].stanze[0].superfici[0].affidabilita = .bassa
    Allineamento.applica([id: Trasformata(x: 0.01)], piano: f, a: &p); #expect(p.mancanze(su: f).contains { $0.tipo == .incerte })
    p.confermaIncerte(id); Allineamento.applica([id: Trasformata(x: -0.01)], piano: f, a: &p); #expect(!p.mancanze(su: f).contains { $0.tipo == .incerte })
    // La porta vicino all'angolo, in una parete di traverso, non è di questa stanza.
    var q = Dimostrativa.dueStanze(); let k = q.stanze[0].superfici.firstIndex { $0.tipo == .porta }!
    q.edifici[0].piani[0].stanze[0].superfici[k].trasformata = Trasformata(x: 3.55, y: 1.05, z: 3)
    #expect(q.mancanze(su: q.edifici[0].piani[0].id).contains { $0.tipo == .accesso && $0.stanza == "Camera" })
}

@Test func eliminareUnaStanzaNonPerdeCiòCheContiene() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], a = f.stanze[0], b = f.stanze[1]
    var doppia = a; doppia.id = UUID(); doppia.nome = "Copia"; for k in doppia.superfici.indices { doppia.superfici[k].id = UUID() }; for k in doppia.oggetti.indices { doppia.oggetti[k].id = UUID() }
    p.edifici[0].piani[0].stanze.append(doppia)
    p.wifi = [MisuraWifi(pianoID: f.id, stanzaID: a.id, posizione: Punto(1, 1, 1), creata: .distantPast, ricezione: 1, invio: nil, ritardo: nil), MisuraWifi(pianoID: f.id, stanzaID: b.id, posizione: Punto(5, 1, 1), creata: .distantPast, ricezione: 1, invio: nil, ritardo: nil)]
    p.nord = [LetturaNord(stanzaID: a.id, verso: Punto(0, 0, -1), azimut: 10, errore: 5, creata: .distantPast, modo: .bussola), LetturaNord(stanzaID: b.id, verso: Punto(0, 0, -1), azimut: 10, errore: 5, creata: .distantPast, modo: .bussola)]
    p.note[0].posizione = Punto(1, 1, 1)
    let prima = p, copia = Scambio.copiaCondivisibile(p), uno = p.elimina(a.id), due = p.elimina(b.id), tre = p.elimina(b.id); #expect(uno && due && !tre)
    #expect(p.stanze.map(\.nome) == ["Copia"] && p.wifi!.map(\.stanzaID) == [doppia.id, nil] && p.nord!.map(\.stanzaID) == [doppia.id] && p.note[0].stanzaID == doppia.id)
    _ = try Formato.decodifica(Formato.codifica(p))
    let r = prima.conRete(di: p); #expect(r.stanze.count == 3 && r.wifi!.count == 2); _ = try Formato.decodifica(Formato.codifica(r))
    // Una nota scritta nel browser sulla stanza eliminata non blocca l'importazione.
    var e = copia; e.note = [Nota(creata: .distantPast, testo: "nuova", stanzaID: b.id, superficieID: b.superfici[0].id, condivisibile: true)]
    let u = try Scambio.unisci(e, in: p, forza: true); #expect(u.note.contains { $0.testo == "nuova" && $0.stanzaID == nil } && u.stanze.count == 1)
}

@Test func ripristinandoUnaStanzaEliminataTornaCiòCheConteneva() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], camera = f.stanze[1]
    p.impianti = [Impianto(tipo: .acqua, creato: .distantPast, pianoID: f.id, stanzaID: camera.id, superficieID: camera.superfici[0].id, posizione: Punto(5, 0.3, 0))]
    p.wifi = [MisuraWifi(pianoID: f.id, stanzaID: camera.id, posizione: Punto(5, 1, 1), creata: .distantPast, ricezione: 1, invio: nil, ritardo: nil)]
    let prima = p, via = p.elimina(camera.id); #expect(via && p.impianti![0].stanzaID == nil && p.impianti!.count == 1)
    let r = prima.conRete(di: p); #expect(r.impianti == prima.impianti && r.wifi == prima.wifi)
    // E un nuovo giro in avanti e indietro non perde nulla.
    #expect(prima.conRete(di: p.conRete(di: r)).impianti!.count == 1)
}

@Test func nordSenzaPavimentoEParteDivisaEliminata() throws {
    var p = Dimostrativa.dueStanze(); let camera = p.stanze[1]; var vecchia = camera; vecchia.id = UUID()
    for k in vecchia.superfici.indices { vecchia.superfici[k].id = UUID() }; vecchia.superfici.removeAll { $0.tipo == .pavimento }
    p.edifici[0].piani[0].stanze.append(vecchia)
    p.nord = [LetturaNord(stanzaID: vecchia.id, verso: Punto(0, 0, -1), azimut: 10, errore: 5, creata: .distantPast, modo: .bussola)]
    let via = p.elimina(vecchia.id); #expect(via && p.nord?.first?.stanzaID == camera.id)
    // Divisa, esportata, poi una parte eliminata: le modifiche alle altre arrivano, la nota sulla parte eliminata resta senza stanza.
    var q = Dimostrativa.daDividere(); let s = q.stanze[0], d = try #require(Divisione(s)), ok = q.dividi(s.id, in: d.aree, nomi: ["A", "B", "C"]), b = q.stanze[1]; #expect(ok)
    var copia = Scambio.copiaCondivisibile(q); copia.edifici[0].piani[0].stanze[0].nome = "Cucina"
    copia.note = [Nota(creata: .distantPast, testo: "nuova", stanzaID: b.id, superficieID: b.superfici.first { $0.tipo == .finestra }!.id, condivisibile: true)]
    let fatta = q.elimina(b.id), u = try Scambio.unisci(copia, in: q, forza: true); #expect(fatta && u.stanze.map(\.nome) == ["Cucina", "C"] && u.note.first?.stanzaID == nil && u.note.count == 1)
}

/// Un sottotetto di 8 x 6 m senza la parete bassa a ovest: accanto i timpani scendono a 1,4 m, gli altri muri arrivano a 2,6.
@Test func R48_unMuroCompletatoContinuaQuelliAccanto() throws {
    var p = Dimostrativa.conTetto(); let f = p.edifici[0].piani[1], s = f.stanze[0]
    p.edifici[0].piani[1].stanze[0].superfici.removeAll { $0.tipo == .muro && abs($0.trasformata.origine.x) < 0.01 }
    let m = try #require(p.mancanze(su: f.id).first { $0.tipo == .parete })
    for c in Completamento.allCases {
        var q = p; let ok = q.completa(s.id, tratto: m.tratti[0], come: c); #expect(ok)
        let nuovi = q.edifici[0].piani[1].stanze[0].superfici.filter { $0.provenienza == .dichiarato }
        #expect(nuovi.count == (c == .muro ? 1 : 2) && nuovi.allSatisfy { abs($0.altezza - 1.4) < 0.01 && abs($0.base - 3) < 0.01 }, "\(c)")
        #expect(!q.mancanze(su: f.id).contains { $0.tipo == .muroAlto } && q.tettoInCasa != nil)
    }
}

@Test func R48_unMuroTroppoAltoSiSegnalaESiCorregge() throws {
    var p = Dimostrativa.conTetto(); let f = p.edifici[0].piani[1], s = f.stanze[0], i = try #require(s.superfici.firstIndex { $0.tipo == .muro && abs($0.trasformata.origine.x) < 0.01 })
    // Come lo salvavano le versioni fino alla 0.36.
    var v = s.superfici[i]; v.trasformata = v.trasformata.componi(Trasformata(y: 0.6)); v.altezza = 2.6; v.provenienza = .dichiarato; v.scansione = nil
    p.edifici[0].piani[1].stanze[0].superfici[i] = v
    var vetro = v; vetro.id = UUID(); vetro.tipo = .finestra; vetro.genitoreID = v.id; p.edifici[0].piani[1].stanze[0].superfici.append(vetro)
    let m = try #require(p.mancanze(su: f.id).first { $0.tipo == .muroAlto }); #expect(m.superficieID == v.id && m.dettaglio == "1,40 m")
    let ok = p.abbassa(muro: v.id, in: s.id), ancora = p.abbassa(muro: v.id, in: s.id); #expect(ok && !ancora)
    let r = p.edifici[0].piani[1].stanze[0].superfici
    #expect(r.filter { $0.id == v.id || $0.id == vetro.id }.allSatisfy { abs($0.altezza - 1.4) < 0.01 && abs($0.base - 3) < 0.01 } && !p.mancanze(su: f.id).contains { $0.tipo == .muroAlto })
    #expect(throws: Never.self) { try Formato.valida(p) }
    // Un vetro alto misurato con il metro dice che il muro è davvero così.
    var z = Dimostrativa.conTetto(); z.edifici[0].piani[1].stanze[0].superfici[i] = v; vetro.aMano = Misure(larghezza: nil, altezza: 2.6); z.edifici[0].piani[1].stanze[0].superfici.append(vetro)
    #expect(!z.mancanze(su: z.edifici[0].piani[1].id).contains { $0.tipo == .muroAlto })
    // Un'altezza misurata, dalla scansione o con il metro, non si tocca.
    for k in 0...1 { var q = Dimostrativa.conTetto(), w = v; if k == 0 { w.scansione = Misure(larghezza: nil, altezza: 2.6) } else { w.aMano = Misure(larghezza: nil, altezza: 2.6) }
        q.edifici[0].piani[1].stanze[0].superfici[i] = w; let id = q.edifici[0].piani[1].id; #expect(!q.mancanze(su: id).contains { $0.tipo == .muroAlto }) }
}

@Test func R48_seIViciniNonBastanoValeLAltezzaSolita() throws {
    var p = Dimostrativa.conTetto(); let s = p.edifici[0].piani[1].stanze[0].id, tetto = p.tettoInCasa
    func ultimo() -> Superficie { p.edifici[0].piani[1].stanze[0].superfici.last! }
    // Da un muro basso a uno alto: la cima non si sa, e il muro resta un rettangolo che si può misurare con il metro.
    var ok = p.completa(s, tratto: [Punto(0, 3, 3), Punto(4, 3, 0)], come: .muro); #expect(ok && abs(ultimo().altezza - 2.6) < 0.01 && ultimo().ridimensionabile)
    // Un muretto da un lato solo non dice nulla dell'altro.
    ok = p.completa(s, tratto: [Punto(0, 3, 3), Punto(2, 3, 3)], come: .muro); #expect(ok && abs(ultimo().altezza - 2.6) < 0.01)
    // E un muro stimato non cambia il tetto né si segnala.
    #expect(p.tettoInCasa == tetto && !p.mancanze(su: p.edifici[0].piani[1].id).contains { $0.tipo == .muroAlto })
}
