import Foundation
import Testing
@testable import PiantaCore

private func distanza(_ a: Punto, _ b: Punto) -> Double { hypot(hypot(a.x - b.x, a.y - b.y), a.z - b.z) }
private let ieri = Date(timeIntervalSince1970: 1_700_000_100)
/// Una stanza in coordinate di pianta, vista da una ripresa con l'origine altrove.
private func ripresa(_ s: Stanza, da t: Trasformata) -> Stanza { var r = s; Allineamento.colloca(&r, t.inversa, come: nil); r.collocazione = nil; return r }

/// L'utente si orienta su un muro del soggiorno, cammina, e RoomPlan azzera l'origine quando comincia la stanza nuova.
@Test func R2_unaStanzaSiAgganciaIndicandoDoveSiE() throws {
    var p = Dimostrativa.dueStanze(); let piano = p.edifici[0].piani[0].id, soggiorno = p.stanze[0], vera = p.stanze[1]
    p.edifici[0].piani[0].stanze.removeLast()
    let finta = Trasformata(rotazioneY: 0.7, x: 3, y: 0.4, z: -2)
    let muro = try #require(MuroDavanti.scelte(da: Punto(1, 0, 1.5), in: p.edifici[0].piani[0]).first)
    func inRipresa(_ q: Punto) -> Punto { finta.inversa.applica(q) }
    guard case .orientata(let t) = muro.orienta(sinistra: inRipresa(muro.sinistra), destra: inRipresa(muro.destra), pavimento: inRipresa(Punto(0, 0, 0)).y, fotocamera: inRipresa(Punto(1, 1.4, 1.5))) else { Issue.record("non orientata"); return }
    let a = Ancora(stanza: soggiorno, versoPianta: t, pavimentoVisto: true)
    // La camera è sulla porta quando RoomPlan azzera l'origine.
    let qui = inRipresa(Punto(4.5, 1.4, 1.5)); var r = Raccordo(); r.inizia((0, qui)); #expect(r.fotogramma(t: 0.016, p: Punto(0, 0, 0)) != nil)
    var stanza = ripresa(vera, da: finta.componi(Trasformata(x: qui.x, y: qui.y, z: qui.z))); stanza.id = UUID()
    var n = Nota(creata: ieri, testo: "nota"); n.posizione = Punto(0, 0, 0); n.direzione = Punto(0, 0, 1); p.note.append(n)
    let esito = p.inserisci(stanza, note: [n.id], piano: piano, legame: .indicato(a, r)), e = try #require(esito)
    #expect(!e.provvisoria && !e.oltreIlMuro)
    let posta = p.stanze[1]
    #expect(posta.posata && zip(posta.superfici, vera.superfici).allSatisfy { distanza($0.trasformata.origine, $1.trasformata.origine) < 1e-6 })
    // È indicata dall'utente, non riconosciuta dalla fotocamera.
    #expect(posta.superfici.allSatisfy { $0.provenienza == .dichiarato })
    let nota = try #require(p.note.last); #expect(nota.stanzaID == stanza.id && distanza(nota.posizione!, Punto(4.5, 1.4, 1.5)) < 1e-6 && nota.superficieID != nil)
    let altrove = p.inserisci(stanza, piano: UUID(), legame: .nessuno); #expect(altrove == nil)
}

@Test func R2_seLAltezzaEPresuntaValeIlPavimentoDellaStanza() throws {
    var p = Dimostrativa.dueStanze(); let piano = p.edifici[0].piani[0].id, vera = p.stanze[1]; p.edifici[0].piani[0].stanze.removeLast()
    let a = Ancora(stanza: p.stanze[0], versoPianta: Trasformata(y: 0.35), pavimentoVisto: false)
    var s = vera; s.id = UUID(); _ = p.inserisci(s, piano: piano, legame: .indicato(a, Raccordo()))
    #expect(abs(Allineamento.quota(p.stanze[1])!) < 1e-9)
}

@Test func G1_unaPosizioneIncertaSiDichiara() throws {
    let base = Dimostrativa.dueStanze(), piano = base.edifici[0].piani[0].id
    var s = base.stanze[1]; s.id = UUID(); for i in s.superfici.indices { s.superfici[i].id = UUID() }
    // Salto sfuggito: anche se lo spostamento calcolato è zero la stanza è da controllare.
    var r = Raccordo(); r.inizia((0, Punto(1, 0, 0))); r.termina()
    for l in [Legame.dopo(base.stanze[0], r), .indicato(Ancora(stanza: base.stanze[0], versoPianta: .identita, pavimentoVisto: true), r)] {
        var p = base; let e = p.inserisci(s, piano: piano, legame: l); #expect(e?.provvisoria == true && !p.stanze[2].posata)
    }
    // Orientarsi in una stanza provvisoria non rende certa quella nuova.
    var incerta = base.stanze[0]; incerta.superfici[0].provenienza = .ipotizzato
    var p = base; let e = p.inserisci(s, piano: piano, legame: .indicato(Ancora(stanza: incerta, versoPianta: .identita, pavimentoVisto: true), Raccordo())); #expect(e?.provvisoria == true)
    // Prima stanza di un piano vuoto, senza altri piani: non c'è nulla rispetto a cui essere provvisoria.
    var q = Proprieta(nome: "x", modificata: ieri, edifici: [Edificio(nome: "Casa", piani: [Piano(nome: "T", indice: 0, quota: 0)])])
    let prima = q.inserisci(s, piano: q.edifici[0].piani[0].id, legame: .nessuno); #expect(prima?.provvisoria == false && q.stanze[0].posata)
}

@Test func unGiroInattesoRendeIncertaLaPosizione() {
    var r = Raccordo(); r.inizia((0, Punto(2, 0, 0)), verso: 3.1); _ = r.fotogramma(t: 0.016, p: Punto(0, 0, 0), verso: -3.1); #expect(!r.incerto)
    r.azzera(); r.inizia((0, Punto(2, 0, 0)), verso: 1); _ = r.fotogramma(t: 0.016, p: Punto(0, 0, 0), verso: 0); #expect(r.incerto)
    r.azzera(); r.inizia((0, Punto(2, 0, 0)), verso: 1); _ = r.fotogramma(t: 0.016, p: Punto(0, 0, 0)); #expect(!r.incerto)
}

@Test func R6_ilNordEsceSoloComeAngolo() throws {
    var p = Dimostrativa.dueStanze(); let s = p.stanze[0].id, f = p.edifici[0].piani[0].id
    p.nord = [LetturaNord(stanzaID: s, verso: Punto(0, 0, -1), azimut: 90, errore: 8, creata: ieri, modo: .bussola)]
    let c = Scambio.copiaCondivisibile(p), o = try #require(c.edifici[0].piani[0].orientamento)
    #expect(c.nord == nil && abs(o.gradi - 90) < 1e-9 && o.errore == 8 && o.descrizione == "bussola, errore stimato ± 8°")
    // A est della pianta c'è il nord? Con 90° in senso orario il nord era a sinistra.
    #expect(distanza(o.verso, Punto(-1, 0, 0)) < 1e-9 && distanza(o.gira(o.verso), Punto(0, 0, -1)) < 1e-9)
    // Chi non lo vuole condividere non lo trova nel file.
    #expect(!String(decoding: try Formato.codifica(Scambio.copiaCondivisibile(p, nord: false)), as: UTF8.self).contains("orientamento"))
    let dxf = DXF.scrivi(c.edifici[0].piani[0]); #expect(dxf.contains("NORD\r\n") && dxf.contains("Nord: bussola"))
    #expect(!DXF.scrivi(p.edifici[0].piani[0]).contains("Nord:"))
    // Al rientro il telefono continua a calcolarlo dalle letture.
    let r = try Scambio.unisci(Formato.decodifica(Formato.codifica(c)), in: p); #expect(r.edifici[0].piani[0].orientamento == nil && r.nord == p.nord)
    // Un disaccordo fra le fonti si vede anche nella copia.
    p.nord!.append(LetturaNord(stanzaID: s, verso: Punto(0, 0, -1), azimut: 20, errore: 1, creata: ieri, modo: .aMano))
    #expect(p.nord(su: f).map(Orientamento.init)?.avviso?.contains("70°") == true)
}

private func piena() -> Proprieta {
    var p = Dimostrativa.duePiani(); let f = p.edifici[0].piani[0], s = f.stanze[0], sotto = p.edifici[0].piani[1]
    for e in p.edifici[0].piani[1].stanze[0].superfici.indices { p.edifici[0].piani[1].stanze[0].superfici[e].provenienza = .dichiarato }
    let c = UUID()
    p.wifi = [1.0, 2].map { MisuraWifi(pianoID: f.id, stanzaID: s.id, posizione: Punto($0, 1, 1), creata: ieri, ricezione: 100, percorsoID: c) }
    p.accessPoint = [AccessPoint(pianoID: f.id, stanzaID: s.id, posizione: Punto(3, 1, 1), nome: "Router")]
    p.bandierine = [Bandierina(nome: "Bandierina 1", creata: ieri, latitudine: 45, longitudine: 9, errore: 3, posizione: Punto(1, 1, 2), stanzaID: s.id)]
    p.impianti = [Impianto(tipo: .presa, nota: "tavolo", creato: ieri, pianoID: f.id, stanzaID: s.id, superficieID: s.superfici[0].id, posizione: Punto(1, 0.3, 0))]
    p.nord = [LetturaNord(stanzaID: s.id, verso: Punto(0, 0, -1), azimut: 10, errore: 5, creata: ieri, modo: .bussola)]
    var x = Scala(creata: ieri, bassoID: sotto.id, altoID: f.id); x.arrivo = Scala.Capo(bordo: Punto(1, 0, 2), Punto(2, 0, 2), da: Punto(1.5, 0, 1), stanzaID: s.id); p.scale = [x]
    return p
}
private func svuotata(_ p: Proprieta) -> Proprieta { var v = p; v.wifi = nil; v.accessPoint = nil; v.bandierine = nil; v.impianti = nil; v.nord = nil; v.scale = nil; return v }

@Test func R13_ciòCheSiEliminaSiRecupera() throws {
    let p = piena(), e = try #require(Eliminato(da: p, a: svuotata(p), quando: ieri))
    #expect(e.nome == "Camminata Wi-Fi, punti: 2, Router, Bandierina 1 e altri 3")
    #expect(Eliminato(da: p, a: p, quando: ieri) == nil)
    // Una modifica non è un'eliminazione.
    var rinominata = p; rinominata.bandierine![0].nome = "Cancello"; #expect(Eliminato(da: p, a: rinominata, quando: ieri) == nil)
    var r = svuotata(p); var manca = r.recupera(e); #expect(manca == nil && r == p)
    // Due volte non raddoppia.
    manca = r.recupera(e); #expect(manca == nil && r == p)
    // Ciò che c'è già non si tocca.
    var q = svuotata(p); q.accessPoint = [AccessPoint(pianoID: p.edifici[0].piani[0].id, posizione: Punto(0, 0, 0), nome: "Nuovo")]; _ = q.recupera(e); #expect(q.accessPoint?.map(\.nome) == ["Nuovo", "Router"])
}

@Test func R13_ilRecuperoSegueLeStanze() throws {
    let p = piena(), e = try #require(Eliminato(da: p, a: svuotata(p), quando: ieri)), piano = p.edifici[0].piani[0].id, s = p.stanze[0].id
    let t = Trasformata(rotazioneY: .pi / 2, x: 5, z: 2)
    var atteso = p, r = svuotata(p); Allineamento.applica([s: t], piano: piano, a: &atteso); Allineamento.applica([s: t], piano: piano, a: &r); _ = r.recupera(e)
    #expect(distanza(r.bandierine![0].posizione!, atteso.bandierine![0].posizione!) < 1e-9 && distanza(r.impianti![0].posizione, atteso.impianti![0].posizione) < 1e-9)
    #expect(distanza(r.wifi![1].posizione, atteso.wifi![1].posizione) < 1e-9 && distanza(r.nord![0].verso, atteso.nord![0].verso) < 1e-9 && distanza(r.scale![0].arrivo!.a, atteso.scale![0].arrivo!.a) < 1e-9)
    // Eliminata anche la stanza: Wi-Fi e impianti tornano sul piano, il nord resta da recuperare con la stanza.
    var senza = svuotata(p); _ = senza.elimina(s); let resto = senza.recupera(e)
    #expect(resto?.nord?.count == 1 && resto?.id == e.id && senza.wifi?.count == 2 && senza.impianti?.count == 1 && senza.impianti?[0].stanzaID == nil && senza.impianti?[0].superficieID == nil && senza.bandierine == nil && resto?.bandierine?.count == 1 && senza.scale == nil && resto?.scale?.count == 1)
    try Formato.valida(senza)
    // E quando la stanza torna, torna anche il nord.
    var tornata = p.conRete(di: senza); let ultimo = tornata.recupera(try #require(resto)); #expect(ultimo == nil && tornata.nord?.count == 1 && tornata.bandierine?[0].posizione == p.bandierine![0].posizione && tornata.scale?[0].arrivo != nil)
}

@Test func R13_glEliminatiRestanoSulTelefono() throws {
    let a = Archivio(radice: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)); defer { try? FileManager.default.removeItem(at: a.radice) }
    let p = try a.salva(piena()), e = try #require(Eliminato(da: p, a: svuotata(p), quando: ieri))
    #expect(try a.cestino(p.id).isEmpty); try a.salvaCestino([e], di: p.id); #expect(try a.cestino(p.id) == [e])
    #expect(try a.elenco().illeggibili.isEmpty && a.versioni(p.id).isEmpty)
    #expect(!String(decoding: try Formato.codifica(Scambio.copiaCondivisibile(p)), as: UTF8.self).contains("Bandierina 1"))
    try a.salvaCestino([], di: p.id); #expect(try a.cestino(p.id).isEmpty)
}

@Test func R13_chiPrendeIlPostoDellaStanzaPrendeCiòCheContiene() throws {
    let p = piena(), e = try #require(Eliminato(da: p, a: svuotata(p), quando: ieri)), s = p.stanze[0]
    // Eliminata e ripresa nello stesso posto: vale quanto se gli elementi ci fossero ancora.
    func ripresaDiNuovo(_ x: Proprieta) -> (Proprieta, UUID) {
        var q = x, n = s; n.id = UUID(); for i in n.superfici.indices { n.superfici[i].id = UUID() }
        q.edifici[0].piani[0].stanze.append(n); _ = q.elimina(s.id); return (q, n.id)
    }
    var (r, nuova) = ripresaDiNuovo(svuotata(p)); let resto = r.recupera(e)
    #expect(resto == nil && r.wifi?.allSatisfy { $0.stanzaID == nuova } == true && r.impianti?[0].stanzaID == nuova && r.accessPoint?[0].stanzaID == nuova)
    #expect(r.bandierine?[0].stanzaID == nuova && r.bandierine?[0].posizione == p.bandierine![0].posizione && r.scale?[0].arrivo?.stanzaID == nuova && r.nord?[0].stanzaID == nuova)
    try Formato.valida(r)
}

@Test func R7_senzaStanzaSiSegueIlPiano() throws {
    var p = piena(); let piano = p.edifici[0].piani[0].id
    p.wifi![0].stanzaID = nil; p.wifi![0].posizione = Punto(50, 1, 50)
    let e = try #require(Eliminato(da: p, a: svuotata(p), quando: ieri)), t = Trasformata(rotazioneY: .pi / 2, x: 10)
    var atteso = p, r = svuotata(p); atteso.spostaPiano(piano, t); r.spostaPiano(piano, t); _ = r.recupera(e)
    #expect(distanza(r.wifi![0].posizione, atteso.wifi![0].posizione) < 1e-9 && distanza(r.wifi![1].posizione, atteso.wifi![1].posizione) < 1e-9)
    // Ritoccare una sola stanza non sposta il piano.
    var q = svuotata(p); Allineamento.applica([p.stanze[1].id: Trasformata(x: 3)], piano: piano, a: &q); _ = q.recupera(e); #expect(q.wifi![0].posizione == Punto(50, 1, 50))
}

@Test func R13_unElencoIlleggibileNonBlocca() throws {
    let a = Archivio(radice: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)); defer { try? FileManager.default.removeItem(at: a.radice) }
    let p = try a.salva(piena()), f = a.cartella(p.id).appending(path: "eliminati.json"), e = try #require(Eliminato(da: p, a: svuotata(p), quando: ieri))
    for _ in 0..<2 { try Data("rotto".utf8).write(to: f); #expect(a.cestinoOSgombra(p.id) == ([], true)); #expect(try a.cestino(p.id).isEmpty) }
    try a.salvaCestino([e], di: p.id); let c = a.cestinoOSgombra(p.id); #expect(c.eliminati == [e] && c.illeggibile)
    try a.svuotaCestino(p.id); #expect(a.cestinoOSgombra(p.id) == ([], false))
    let restano = try FileManager.default.contentsOfDirectory(atPath: a.cartella(p.id).path).filter { $0.hasPrefix("eliminati") }; #expect(restano.isEmpty)
}

@Test func R16_dopoUnMuroConSpessoreLeStanzeSuccessiveSonoDaControllare() throws {
    // A resta ferma, B è stata allontanata di 40 cm. Ci si orienta in B, si riprende C e poi D, accanto ad A.
    var p = Dimostrativa.dueStanze(); let piano = p.edifici[0].piani[0].id, r = UUID(), a = p.stanze[0]
    for i in 0..<2 { p.edifici[0].piani[0].stanze[i].riferimento = r }
    p.edifici[0].piani[0].stanze[1].scostamento = Punto(0.4, 0, 0)
    let b = p.stanze[1], giro = Trasformata(rotazioneY: 1, x: 2, z: 3), serie = UUID()
    func nuova(_ dx: Double, _ dz: Double) -> Stanza { var s = b; Allineamento.colloca(&s, Trasformata(x: dx, z: dz), come: nil); s = ripresa(s, da: giro); s.id = UUID(); s.scostamento = nil; s.riferimento = serie; for i in s.superfici.indices { s.superfici[i].id = UUID() }; return s }
    let c = nuova(4, 0), d = nuova(-4.5, 3.2)
    let primo = p.inserisci(c, piano: piano, legame: .indicato(Ancora(stanza: b, versoPianta: giro, pavimentoVisto: true), Raccordo())); #expect(primo?.provvisoria == false)
    let secondo = p.inserisci(d, piano: piano, legame: .dopo(p.stanze[2], Raccordo())); #expect(secondo == EsitoRipresa(provvisoria: true, oltreIlMuro: true))
    #expect(a.scostamento == nil)
}

@Test func R6_ilNordDeiFileDiceSeNonÈCerto() throws {
    var p = Dimostrativa.duePiani(); let a = p.edifici[0].piani[0], b = p.edifici[0].piani[1]
    p.nord = [LetturaNord(stanzaID: a.stanze[0].id, verso: Punto(0, 0, -1), azimut: 30, errore: 5, creata: ieri, modo: .bussola, magnetico: true)]
    #expect(p.orientamento(di: a.id)?.descrizione.contains("nord magnetico") == true)
    // Un piano tutto provvisorio può essere girato di 90°: il nord di un altro piano non vale.
    #expect(p.orientamento(di: b.id) == nil && p.nord(su: b.id) != nil)
    for i in p.edifici[0].piani[1].stanze[0].superfici.indices { p.edifici[0].piani[1].stanze[0].superfici[i].provenienza = .dichiarato }
    #expect(p.orientamento(di: b.id)?.descrizione.contains("solo se i piani sono già sovrapposti") == true)
}

@Test func R13_unPianoEliminatoTornaConCiòCheConteneva() throws {
    let p = piena(), casa = p.edifici[0]
    for f in casa.piani {
        var q = p; let fatto = q.eliminaPiano(f.id); #expect(fatto && q.edifici[0].piani.count == casa.piani.count - 1 && q.note.count == p.note.count); try Formato.valida(q)
        #expect(!(q.wifi ?? []).contains { $0.pianoID == f.id } && !(q.impianti ?? []).contains { $0.pianoID == f.id } && !(q.note.contains { n in f.stanze.contains { $0.id == n.stanzaID } }) && q.scale == nil)
        // Finché il piano non c'è, ciò che conteneva resta fra gli eliminati.
        let e = try #require(Eliminato(da: p, a: q, quando: ieri)); var prova = q; #expect(prova.recupera(e)?.nome == e.nome)
        var r = p.conRete(di: q); let resto = r.recupera(e); #expect(resto == nil)
        #expect(Set((r.wifi ?? []).map(\.id)) == Set((p.wifi ?? []).map(\.id)) && r.impianti?.map(\.id) == p.impianti?.map(\.id) && r.accessPoint?.map(\.id) == p.accessPoint?.map(\.id) && r.scale == p.scale && r.nord == p.nord && r.bandierine == p.bandierine)
    }
    var solo = Dimostrativa.dueStanze(); let no = solo.eliminaPiano(solo.edifici[0].piani[0].id); #expect(!no && solo.stanze.count == 2)
}

@Test func R13_tornaSoloIlPianoEliminato() throws {
    var p = piena(); p.impianti!.append(Impianto(tipo: .puntoLuce, creato: ieri, pianoID: p.edifici[0].piani[1].id, riferimentoID: p.edifici[0].piani[0].stanze[0].id, posizione: Punto(1, 0, 1)))
    let f = p.edifici[0].piani[0], altro = p.edifici[0].piani[1].id
    // Prima le stanze una per una, poi il piano: ciò che aveva perso la stanza la ritrova.
    for unaPerUna in [false, true] {
        var q = p; if unaPerUna { for s in f.stanze { _ = q.elimina(s.id) } }
        #expect(q.segnato(su: f.id)); let prima = q; let via = q.eliminaPiano(f.id); #expect(via && !q.segnato(su: f.id))
        var cestino = [try #require(Eliminato(da: prima, a: q, quando: ieri))]; if let e = Eliminato(da: p, a: prima, quando: ieri) { cestino.append(e) }
        // Intanto la casa è cambiata: nome nuovo e un altro piano allo stesso livello.
        q.edifici[0].piani[0].stanze[0].nome = "Nuovo nome"; let id = q.aggiungiPiano(nome: "Aggiunto", sopra: f.indice > q.edifici[0].piani[0].indice, di: altro), nuovo = try #require(id)
        #expect(p.pianiMancanti(in: q).map(\.id) == [f.id]); let oggi = q
        let fatto = q.riportaPiano(f.id, da: p); #expect(fatto); try Formato.valida(q)
        #expect(q.stanze.contains { $0.nome == "Nuovo nome" } && q.edifici[0].piani.contains { $0.id == nuovo } && Set(q.edifici[0].piani.map(\.indice)).count == 3)
        for e in cestino { let resto = q.recupera(e.completato(da: p, oggi: oggi)); #expect(resto == nil) }
        #expect(q.edifici[0].piani.first { $0.id == f.id }?.stanze == f.stanze && q.note == p.note && q.bandierine == p.bandierine && q.scale == p.scale && q.nord == p.nord && q.wifi == p.wifi && q.accessPoint == p.accessPoint)
        #expect(Dictionary(uniqueKeysWithValues: q.impianti!.map { ($0.id, $0) }) == Dictionary(uniqueKeysWithValues: p.impianti!.map { ($0.id, $0) }))
        let ancora = q.riportaPiano(f.id, da: p); #expect(!ancora)
    }
}
