import Foundation
import Testing
@testable import PiantaCore

/// Ogni prova corrisponde a una regola di SEMANTIC_MODEL.md.
private func casa() throws -> (p: Proprieta, terra: UUID, sopra: UUID) {
    var p = Dimostrativa.muroCentrale(); let f = p.edifici[0].piani[0]
    let d = try #require(Divisione(f.stanze[0], altre: f.stanze)); _ = p.dividi(f.stanze[0].id, in: d.aree, nomi: ["Sala"], senza: [1])
    p.segnaMuri(p.edifici[0].piani[0].ruoliProposti, piano: f.id)
    return (p, f.id, p.edifici[0].piani[1].id)
}
private func portante(_ p: Proprieta, _ i: Int) throws -> Piano.MuroMaestro { try #require(p.edifici[0].piani[i].muriMaestri.first { $0.ruolo == .portante }) }
private func dubbi(_ p: Proprieta, _ f: UUID) -> [String] { p.mancanze(su: f).filter { $0.tipo == .spessore }.compactMap(\.dettaglio) }

@Test func G2_unaStimaSiAnnotaENonSpostaNulla() throws {
    var (p, terra, _) = try casa(); let prima = p.stanze, m = try portante(p, 0)
    let s = SpessoreMuro(origine: .stimato, minimo: 0.5, massimo: nil, indicato: .distantPast)
    let ok = p.indica(s, muro: m.id, piano: terra), sposta = p.indica(s, muro: m.id, piano: terra, spostando: 0)
    #expect(ok && !sposta && p.stanze == prima && p.edifici[0].piani[0].spessori?.count == 1)
    #expect(p.edifici[0].piani[0].descrizioneSpessore(m) == "stimato almeno 50 cm" && dubbi(p, terra) == ["stimato almeno 50 cm, in pianta 0 cm"])
    #expect(SpessoreMuro(origine: .stimato, minimo: 0.5, massimo: 0.65, indicato: .distantPast).descrizione == "stimato da 50 cm a 65 cm")
    // Valori impossibili non entrano.
    for x in [SpessoreMuro(origine: .stimato, minimo: 0.6, massimo: 0.5, indicato: .distantPast), .misurato(3, indicato: .distantPast), .misurato(0.3, rivestimento: .init(stanzaID: UUID(), verso: Punto(0, 0, 1), spessore: 0.4), indicato: .distantPast), SpessoreMuro(origine: .stimato, minimo: nil, massimo: nil, indicato: .distantPast)] {
        let no = p.indica(x, muro: m.id, piano: terra); #expect(!no)
    }
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
}

@Test func M2_loSpessoreÈDiQuelPiano() throws {
    var (p, terra, sopra) = try casa(); let giù = try portante(p, 0), su = try portante(p, 1)
    let a = p.indica(.misurato(0.35, indicato: .distantPast), muro: giù.id, piano: terra, spostando: 0); #expect(a)
    let dopo = try portante(p, 0)
    #expect(p.edifici[0].piani[1].indicato(per: su) == nil && p.edifici[0].piani[0].indicato(per: dopo)?.misura == 0.35)
    // M3: sopra c'è solo la distanza in pianta, che non passa per misura.
    #expect(p.edifici[0].piani[1].descrizioneSpessore(su) == "40 cm in pianta, da misurare" && dubbi(p, sopra) == ["spessore da misurare, in pianta 40 cm"] && dubbi(p, terra).isEmpty)
    // Una nuova indicazione sostituisce la precedente.
    let b = p.indica(.misurato(0.39, indicato: .now), muro: giù.id, piano: terra); #expect(b && p.edifici[0].piani[0].spessori?.count == 1)
}

@Test func M5_iPianiSiConfrontanoSulNucleo() throws {
    var (p, _, sopra) = try casa(); let id = p.edifici[0].piani[0].id
    // SIMULATO: sotto il muro è di 40 cm; sopra ha anche 15 cm di rivestimento da un lato, e la stanza da quella parte è più indietro.
    let sotto = try #require(p.edifici[0].piani[0].separazione(try portante(p, 0))), sud = p.edifici[0].piani[0].stanze.first { $0.nome == "Living" }!.id
    let a = p.separa(try portante(p, 0).id, spessore: 0.4, lato: sotto.lati[0].contains(sud) ? 0 : 1, piano: id); #expect(a)
    let sep = try #require(p.edifici[0].piani[1].separazione(try portante(p, 1))), camera = p.edifici[0].piani[1].stanze[0], nord = sep.lati[0].contains(camera.id) ? 0 : 1
    let b = p.separa(try portante(p, 1).id, spessore: 0.55, lato: nord, piano: sopra); #expect(b)
    func scarto() -> Double { Sovrapposizione.scarto(p.edifici[0].piani[1], da: p.edifici[0].piani[0]) ?? -1 }
    let verso = Punto(0, 0, -1), nudo = scarto(), faccia = camera.superfici.first { $0.ruolo == .portante }!.id, m = try portante(p, 1).id
    let c = try p.indica(.misurato(0.55, rivestimento: p.edifici[0].piani[1].rivestimento(di: try portante(p, 1), verso: verso, spessore: 0.15), indicato: .distantPast), muro: m, piano: sopra); #expect(c)
    let noto = scarto(); #expect(noto < nudo - 0.02)
    // Di spessore ignoto, la faccia rivestita non conta: resta quella dall'altro lato.
    let d = try p.indica(.misurato(0.55, rivestimento: p.edifici[0].piani[1].rivestimento(di: try portante(p, 1), verso: verso, spessore: nil), indicato: .distantPast), muro: m, piano: sopra); #expect(d && scarto() < nudo - 0.01)
    #expect(!p.edifici[0].piani[1].facceNucleo.contains { $0.id == faccia } && p.edifici[0].piani[1].facceNucleo.contains { $0.superficie.ruolo == .portante })
}

@Test func M7_ilDisaccordoSiMostra() throws {
    var (p, terra, _) = try casa(); let m = try portante(p, 0)
    let a = p.indica(.misurato(0.35, indicato: .distantPast), muro: m.id, piano: terra, spostando: 0); #expect(a && dubbi(p, terra).isEmpty)
    let l = try #require(p.edifici[0].piani[0].separazione(try portante(p, 0))), v = l.verso
    Allineamento.applica(Dictionary(uniqueKeysWithValues: l.lati[0].map { ($0, Trasformata(x: v.x * 0.09, z: v.z * 0.09)) }), piano: terra, a: &p)
    #expect(dubbi(p, terra) == ["misurato 35 cm, in pianta 44 cm"])
    // Eliminando tutte le stanze del muro l'indicazione sparisce con lui.
    for s in p.edifici[0].piani[0].stanze { _ = p.elimina(s.id) }
    #expect(p.edifici[0].piani[0].spessori?.isEmpty == true)
}

@Test func formato14SiApreSenzaSpessori() throws {
    let p = try casa().p
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any]); #expect(j["versione"] as? Int == Proprieta.versioneCorrente)
    j["versione"] = 14
    let q = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(q.edifici == p.edifici && q.edifici[0].piani.allSatisfy { $0.spessori == nil })
}

@Test func M4_ilLatoRivestitoRestaGiusto() throws {
    var (p, _, sopra) = try casa(); let m = try portante(p, 1), f = p.edifici[0].piani[1], camera = f.stanze[0].id, studio = f.stanze[1].id
    let r = try #require(f.rivestimento(di: m, verso: Punto(0, 0, -1), spessore: 0.1)), ok = p.indica(.misurato(0.4, rivestimento: r, indicato: .distantPast), muro: m.id, piano: sopra); #expect(ok)
    func verso() -> Punto? { let f = p.edifici[0].piani[1]; return f.spessori?.first?.rivestimento.flatMap(f.versoRivestito) }
    // Girando il piano gira anche il lato.
    p.spostaPiano(sopra, Trasformata(rotazioneY: .pi / 2)); #expect(abs((verso()?.x ?? 0) + 1) < 1e-9)
    p.spostaPiano(sopra, Trasformata(rotazioneY: -.pi / 2))
    // Eliminando la stanza a cui era legato, il lato resta lo stesso.
    let prima = p, via = p.elimina(r.stanzaID); #expect(via && abs((verso()?.z ?? 0) + 1) < 1e-9 && [camera, studio].contains(p.edifici[0].piani[1].spessori![0].rivestimento!.stanzaID))
    #expect(prima.conRete(di: p).edifici[0].piani[1].spessori?.count == 1)
}

@Test func G3_unMuroDivisoNonCondivideLaMisura() throws {
    var (p, terra, _) = try casa(); let m = try portante(p, 0)
    let a = p.indica(.misurato(0.35, indicato: .distantPast), muro: m.id, piano: terra); #expect(a && m.facce.count >= 3)
    // Una faccia cambia ruolo: diventa un altro muro, che non eredita la misura e non la porta via al primo.
    let altra = try #require(m.facce.last { $0 != m.id }); var ruoli: [UUID: RuoloMuro] = [:]
    for s in p.stanze.flatMap(\.superfici) { ruoli[s.id] = s.ruolo }; ruoli[altra] = .perimetrale; p.segnaMuri(ruoli, piano: terra)
    let f = p.edifici[0].piani[0], nuovo = try #require(f.muriMaestri.first { $0.facce.contains(altra) }); #expect(f.indicato(per: nuovo) == nil)
    let b = p.indica(.misurato(0.5, indicato: .now), muro: altra, piano: terra), dopo = try portante(p, 0); #expect(b && p.edifici[0].piani[0].indicato(per: dopo)?.misura == 0.35)
    // M7 vale anche per i perimetrali.
    let q = p.edifici[0].piani[0], x = q.muriMaestri.first { $0.facce.contains(altra) }!
    if q.dubbio(x) != nil { #expect(p.mancanze(su: terra).contains { $0.tipo == .spessore && $0.ruolo == .perimetrale }) }
}

@Test func R13_ilRipristinoTieneNoteESpessoriNuovi() throws {
    var (p, terra, _) = try casa(); let prima = p, m = try portante(p, 0), s = p.edifici[0].piani[0].stanze[0]
    let a = p.indica(.misurato(0.35, indicato: .distantPast), muro: m.id, piano: terra); #expect(a)
    p.note.append(Nota(creata: .distantPast, testo: "dopo", stanzaID: s.id, superficieID: s.superfici[0].id, posizione: Punto(1, 1, 1)))
    Allineamento.applica([s.id: Trasformata(x: 2)], piano: terra, a: &p)
    let r = prima.conRete(di: p)
    #expect(r.stanze == prima.stanze && r.note.count == 1 && r.note[0].stanzaID == s.id && abs(r.note[0].posizione!.x - 1) < 1e-9 && r.edifici[0].piani[0].spessori?.first?.misura == 0.35)
}

@Test func G4_leProposteEquivalentiSiDichiarano() throws {
    // Un rettangolo con il muro in mezzo è uguale a sé stesso girato di mezzo giro.
    let f = try casa().p.edifici[0].piani[1]; #expect(Sovrapposizione.equivalenti([]) == 0)
    var simmetrico = f; simmetrico.stanze[1] = f.stanze[0]; simmetrico.stanze[1].id = UUID()
    for k in simmetrico.stanze[1].superfici.indices { simmetrico.stanze[1].superfici[k].id = UUID() }
    Allineamento.colloca(&simmetrico.stanze[1], Trasformata(rotazioneY: .pi), come: nil)
    let v = simmetrico.stanze[1].superfici.first { $0.ruolo == .portante }!.trasformata.origine; Allineamento.colloca(&simmetrico.stanze[1], Trasformata(x: 4 - v.x, z: 4.4 - v.z), come: nil)
    #expect(Sovrapposizione.equivalenti(Sovrapposizione.proposte(simmetrico, su: simmetrico)) == 2)
}

@Test func G5_fontiDiverseDelNordSiMostrano() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0].id, id = p.stanze[0].id
    func lettura(_ az: Double, _ m: LetturaNord.Modo) -> LetturaNord { LetturaNord(stanzaID: id, verso: Punto(0, 0, -1), azimut: az, errore: 8, creata: .distantPast, modo: m) }
    p.nord = [lettura(30, .bussola), lettura(70, .aMano)]
    #expect(p.nord(su: f)?.fonte == .aMano && abs((p.nord(su: f)?.contrasto?.gradi ?? 0) - 40) < 1e-6 && p.mancanze(su: f).contains { $0.tipo == .nord && $0.dettaglio != nil })
    p.nord = [lettura(30, .bussola), lettura(35, .aMano)]; #expect(p.nord(su: f)?.contrasto == nil && !p.mancanze(su: f).contains { $0.tipo == .nord })
}

@Test func R11_senzaGradiniLaScalaNonÈCompleta() throws {
    var p = try casa().p; let f = p.edifici[0].piani, giù = f[0].stanze[0].id, su = f[1].stanze[0].id
    var s = Scala(creata: .distantPast, bassoID: f[0].id, altoID: f[1].id)
    s.partenza = Scala.Capo(a: Punto(1, 0, 1), b: Punto(2, 0, 1), verso: Punto(0, 0, 1), stanzaID: giù); s.arrivo = Scala.Capo(a: Punto(1, 3, 3), b: Punto(2, 3, 3), verso: Punto(0, 0, -1), stanzaID: su)
    func voce() -> Mancanza? { p.mancanze(su: f[0].id).first { $0.tipo == .scala } }
    p.scale = [s]; #expect(voce()?.dettaglio != nil)
    s.gradini = 17; s.alzata = 0.17; p.scale = [s]; #expect(voce() == nil)
}

@Test func R7_unImpiantoSenzaStanzaSegueIlPiano() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], camera = f.stanze[1].id
    p.impianti = [Impianto(tipo: .presa, creato: .distantPast, pianoID: f.id, stanzaID: camera, riferimentoID: camera, posizione: Punto(5, 0.3, 0))]
    let prima = p, via = p.elimina(camera); #expect(via && p.impianti![0].segue == nil && prima.conRete(di: p).impianti == prima.impianti)
    p.spostaPiano(f.id, Trasformata(x: 3)); #expect(p.impianti![0].posizione.x == 8)
}
