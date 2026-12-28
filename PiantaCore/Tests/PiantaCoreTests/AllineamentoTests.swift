import Foundation
import Testing
@testable import PiantaCore

/// La camera ha la stessa porta del soggiorno ed è stata ripresa con una posizione sbagliata.
private func scomposta(_ d: Punto, porte: Int = 1) -> Proprieta {
    var p = Dimostrativa.dueStanze()
    let porta = p.stanze[0].superfici.first { $0.tipo == .porta }!
    var copia = Superficie(tipo: .apertura, larghezza: 0.85, altezza: 2.05, trasformata: .init(rotazioneY: -.pi / 2, x: 4, y: 1.025, z: 1.5))
    p.edifici[0].piani[0].stanze[1].superfici.append(copia)
    if porte == 2 {
        copia.id = UUID(); copia.trasformata = .init(rotazioneY: .pi / 2, x: 7, y: 1.025, z: 1.5)
        p.edifici[0].piani[0].stanze[1].superfici.append(copia)
        var altra = porta; altra.id = UUID(); altra.trasformata = .init(rotazioneY: .pi / 2, x: 0, y: 1.05, z: 1.5)
        p.edifici[0].piani[0].stanze[0].superfici.append(altra)
    }
    Allineamento.sposta(&p.edifici[0].piani[0].stanze[1], d)
    p.edifici[0].piani[0].stanze[1].collocazione = nil
    p.note.append(Nota(creata: p.modificata, testo: "camera", stanzaID: p.stanze[1].id, posizione: Punto(5 + d.x, 1 + d.y, 1 + d.z)))
    return p
}
private func vicino(_ a: Punto, _ b: Punto) -> Bool { abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) < 1e-6 }

@Test func laPortaInComuneSuggerisceIlPosto() throws {
    var p = scomposta(Punto(-3, 0.4, 2)); let id = p.stanze[1].id
    let q = try #require(Allineamento.proposte(per: p.stanze[1], contro: [p.stanze[0]]).first)
    Allineamento.applica([id: Trasformata(x: q.spostamento.x, y: q.spostamento.y, z: q.spostamento.z)], piano: p.edifici[0].piani[0].id, a: &p)
    #expect(vicino(p.stanze[1].superfici[0].trasformata.origine, Punto(5.5, 1.35, 0)))
    #expect(vicino(try #require(p.stanze[1].collocazione).origine, Punto(3, -0.4, -2)))
    #expect(vicino(try #require(p.note[1].posizione), Punto(5, 1, 1)))
    #expect(p.stanze[1].superfici[0].scansione?.larghezza == 3 && p.stanze[0].collocazione == nil)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
}

@Test func piuPorteDannoPiuSuggerimenti() {
    let s = scomposta(Punto(-3, 0, 2), porte: 2).stanze
    #expect(Allineamento.proposte(per: s[1], contro: [s[0]]).count == 4)
    let d = Dimostrativa.dueStanze().stanze
    #expect(Allineamento.proposte(per: d[1], contro: [d[0]]).isEmpty)
}

@Test func lAggancioAllineaIMuriInDueDirezioni() throws {
    // Una stanza ripresa di nuovo, fuori posto di pochi centimetri: due muri non paralleli fissano la posizione.
    let fissa = Dimostrativa.dueStanze().stanze[0]; var mossa = fissa
    Allineamento.sposta(&mossa, Punto(0.2, 0, -0.15))
    let g = try #require(Allineamento.aggancia(mossa, a: [fissa]))
    #expect(vicino(g.spostamento, Punto(-0.2, 0, 0.15)) && g.guide.count == 2)
    Allineamento.sposta(&mossa, Punto(0.8, 0, 1))
    #expect(Allineamento.aggancia(mossa, a: [fissa]) == nil)
    #expect(Allineamento.aggancia(mossa, a: []) == nil)
}

@Test func laCalamitaFermaEstremitaEPorte() throws {
    // Muri in fila, non affiancati: la camera torna con l'angolo su quello del soggiorno.
    let d = Dimostrativa.dueStanze().stanze; var camera = d[1]
    Allineamento.sposta(&camera, Punto(0.2, 0, 0.1))
    let g = try #require(Allineamento.aggancia(camera, a: [d[0]]))
    #expect(vicino(g.spostamento, Punto(-0.2, 0, -0.1)) && g.punto != nil)
    // Un solo muro affiancato, con una porta: vince il centro della porta sulle estremità.
    let muro = { (l: Double, z: Double) in Superficie(tipo: .muro, larghezza: l, altezza: 2.7, trasformata: .init(x: z, y: 1.35, z: 0)) }
    let porta = { (x: Double) in Superficie(tipo: .porta, larghezza: 0.8, altezza: 2.1, trasformata: .init(x: x, y: 1.05, z: 0)) }
    let a = Stanza(nome: "a", acquisita: .now, superfici: [muro(4, 2), porta(1)])
    var b = Stanza(nome: "b", acquisita: .now, superfici: [muro(3.9, 2), porta(1)])
    Allineamento.sposta(&b, Punto(0.12, 0, 0.2))
    #expect(vicino(try #require(Allineamento.aggancia(b, a: [a])).spostamento, Punto(-0.12, 0, -0.2)))
}

@Test func fraDueEstremitaVinceLaPiuVicina() throws {
    var d = Dimostrativa.dueStanze().stanze
    try d[0].superfici[0].misura(Misure(larghezza: 4.08))  // M1 finisce a 4,04; M2 a 4,00
    for (partenza, arrivo) in [(0.2, 0.04), (0.03, 0.04), (0.01, 0.0), (-0.2, 0.0)] {
        for ordine in [d[0].superfici, d[0].superfici.reversed()] {
            var camera = d[1], fissa = d[0]; fissa.superfici = ordine
            Allineamento.sposta(&camera, Punto(partenza, 0, 0))
            let g = try #require(Allineamento.aggancia(camera, a: [fissa]))
            #expect(abs(partenza + g.spostamento.x - arrivo) < 1e-6)
        }
    }
}

@Test func laRotazioneMuoveStanzaENote() throws {
    var p = Dimostrativa.dueStanze(); let id = p.stanze[0].id
    p.note[0].posizione = Punto(2, 1, 1.5); p.note[0].direzione = Punto(0, 0, -1)
    let area = Geometria.areaPavimento(p.stanze[0]), t = Trasformata.rotazione(.pi / 2, attorno: Punto(2, 0, 1.5))
    Allineamento.applica([id: t], piano: p.edifici[0].piani[0].id, a: &p)
    #expect(vicino(p.note[0].posizione!, Punto(2, 1, 1.5)) && vicino(p.note[0].direzione!, Punto(-1, 0, 0)))
    // La finestra a nord finisce a ovest, dove guarda la nota.
    #expect(vicino(p.stanze[0].superfici.first { $0.tipo == .finestra }!.trasformata.origine, Punto(0.5, 1.6, 1.5)))
    #expect(abs(Geometria.areaPavimento(p.stanze[0])! - area!) < 1e-9 && abs(t.angoloY - .pi / 2) < 1e-9)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
}

@Test func unaRipresaNuovaParteParallelaEAccanto() throws {
    let base = Dimostrativa.dueStanze(), piano = base.edifici[0].piani[0]
    var storta = Dimostrativa.dueStanze().stanze[0]
    Allineamento.colloca(&storta, Trasformata(x: 30, y: 2, z: -8).componi(Trasformata(rotazioneY: 0.4))); storta.collocazione = nil
    // Stesso piano: accanto, stesso pavimento, muri paralleli, nessuna sovrapposizione.
    let t = try #require(Allineamento.collocazioneIniziale(storta, piano: piano.id, in: base))
    var s = storta; Allineamento.colloca(&s, t, come: .ipotizzato)
    #expect(abs(Allineamento.rotazioneParallela([s], a: piano.stanze)) < 1e-9 && abs(Allineamento.quota(s)!) < 1e-9)
    #expect(piano.stanze.allSatisfy { Allineamento.sovrapposizione(s, Punto(0, 0, 0), $0) == 0 } && s.superfici[0].provenienza == .ipotizzato)
    // Piano nuovo, sotto: stesso centro, soffitto a contatto con il pavimento di sopra.
    var due = base; let sotto = due.aggiungiPiano(nome: "Sotto", sopra: false, di: piano.id)!
    var u = storta; Allineamento.colloca(&u, try #require(Allineamento.collocazioneIniziale(storta, piano: sotto, in: due)))
    #expect(vicino(Allineamento.centro([u])!, Allineamento.centro(piano.stanze)!) && abs(Allineamento.quota(u)! + 2.7) < 1e-9)
    // La prima stanza della proprietà resta dov'è.
    let vuota = Proprieta(nome: "v", modificata: .now, edifici: [Edificio(nome: "e", piani: [Piano(nome: "p", indice: 0, quota: 0)])])
    #expect(Allineamento.collocazioneIniziale(storta, piano: vuota.edifici[0].piani[0].id, in: vuota) == nil)
}

@Test func formato3Migrato() throws {
    let p = Dimostrativa.dueStanze()
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any])
    var e = j["edifici"] as! [[String: Any]], f = e[0]["piani"] as! [[String: Any]], s = f[0]["stanze"] as! [[String: Any]]
    s[1]["spostamento"] = ["x": 1.5, "y": -0.25, "z": 2]
    f[0]["stanze"] = s; e[0]["piani"] = f; j["edifici"] = e; j["versione"] = 3
    let r = try Formato.decodifica(JSONSerialization.data(withJSONObject: j))
    #expect(r.versione == Proprieta.versioneCorrente && r.stanze[0].collocazione == nil && r.stanze[1].collocazione == Trasformata(x: 1.5, y: -0.25, z: 2))
    #expect(r.stanze[1].superfici == p.stanze[1].superfici)
}
