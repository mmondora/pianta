import Foundation
import Testing
@testable import PiantaCore

private struct Banco {
    let base = FileManager.default.temporaryDirectory.appending(path: "condivisione-" + UUID().uuidString)
    func app(_ n: String) -> Archivio { Archivio(radice: base.appending(path: n)) }
    func via() { try? FileManager.default.removeItem(at: base) }
}
private let ora = Date(timeIntervalSince1970: 1_800_000_000)

/// Un progetto INVENTATO con qualcosa in ogni campo privato, riconoscibile nel testo.
private func pieno(_ a: Archivio) throws -> Proprieta {
    var p = Dimostrativa.sullaMappa(); let piano = p.edifici[0].piani[0].id, s = p.stanze[0]
    p.nome = "Casa inventata"; p.annoCostruzione = 1911
    p.note = [Nota(creata: ora, testo: "NOTA-PUBBLICA", trascrizioneOriginale: "TRASCRIZIONE-SEGRETA", audio: "voce1.m4a", stanzaID: s.id, condivisibile: true), Nota(creata: ora, testo: "NOTA-PRIVATA", audio: "voce2.m4a")]
    var i = Impianto(tipo: .presa, nota: "NOTA-IMPIANTO", creato: ora, pianoID: piano, stanzaID: s.id, posizione: Punto(0.5, 0.3, 0.5)); i.casa = .init(id: "sensor.segreto", nome: "DISPOSITIVO-SEGRETO"); p.impianti = [i]
    p.wifi = [MisuraWifi(pianoID: piano, stanzaID: s.id, posizione: Punto(0.5, 0, 0.5), creata: ora, ricezione: 120, invio: 80, ritardo: 5, computer: "COMPUTER-SEGRETO")]
    p.accessPoint = [AccessPoint(pianoID: piano, stanzaID: s.id, posizione: Punto(0.5, 2, 0.5), nome: "ACCESSPOINT-INVENTATO")]
    p.nord = [LetturaNord(stanzaID: s.id, verso: Punto(0, 0, -1), azimut: 12, errore: 9, creata: ora, modo: .aMano)]
    p.sito = Sito(latitudine: 10.123456, longitudine: 20.654321, posizione: Punto(0, 0, 0), stanzaID: s.id, gradi: 12, creato: ora)
    p.confini = [Confine(nome: "CONFINE-INVENTATO", tipo: .proprieta, creato: ora)]
    p = try a.salva(p, adesso: ora)
    for (n, t) in [("voce1.m4a", "AUDIO-UNO"), ("voce2.m4a", "AUDIO-DUE"), ("orfano.m4a", "AUDIO-ELIMINATO"), ("\(s.id).roomplan.json", "SCANSIONE-ORIGINALE"), ("mappa-ar.bin", "MAPPA-AR"), ("diario-posizione.txt", "DIARIO"), ("paesaggio_1_2.jpg", "PAESAGGIO")] { try Data(t.utf8).write(to: a.allegati(p.id).appending(path: n)) }
    try Data(#"{"versione":1,"creato":1700000000,"dispositivi":[]}"#.utf8).write(to: a.casaConnessa(p.id))
    try Data("CESTINO".utf8).write(to: a.cartella(p.id).appending(path: "eliminati-illeggibili.json"))
    return p
}
private func contiene(_ d: Data, _ t: String) -> Bool { d.range(of: Data(t.utf8)) != nil }
/// Come fa l'app: file, poi stato.
@discardableResult private func manda(_ a: Archivio, _ id: UUID, _ d: Destinazione, _ parti: Set<ParteCondivisa> = [], _ nota: String? = nil) throws -> Pacchetto {
    let (k, s) = try a.preparaInvio(id, a: d, parti: parti, nota: nota, adesso: ora), f = try k.codifica()
    try a.salvaStato(s, di: id); return try Pacchetto.leggi(f)
}
private func tutto(_ c: URL) throws -> [String: Data] {
    var r: [String: Data] = [:]
    for p in try FileManager.default.subpathsOfDirectory(atPath: c.path) { if let d = try? Data(contentsOf: c.appending(path: p)) { r[p] = d } }
    return r
}

@Test func R61_cioCheNonSiIncludeNonENelFile() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), p = try pieno(a)
    let mai = ["NOTA-PRIVATA", "TRASCRIZIONE-SEGRETA", "voce1", "voce2", "AUDIO-", "SCANSIONE-ORIGINALE", "MAPPA-AR", "DIARIO", "PAESAGGIO", "CESTINO", "1911", "DISPOSITIVO-SEGRETO", "sensor.segreto", "COMPUTER-SEGRETO", "casa-connessa", "azimut"]
    let scelte: [(ParteCondivisa, [String])] = [(.posizione, ["10.123456", "20.654321", "CONFINE-INVENTATO", "latitudine"]), (.impianti, ["NOTA-IMPIANTO"]), (.wifi, ["ACCESSPOINT-INVENTATO", "ricezione"])]
    for n in 0..<8 {
        let parti = Set(ParteCondivisa.allCases.enumerated().filter { n >> $0.offset & 1 == 1 }.map(\.element))
        let f = try a.preparaInvio(p.id, a: .altri, parti: parti).pacchetto.codifica()
        #expect(contiene(f, "NOTA-PUBBLICA"))
        for t in mai { #expect(!contiene(f, t), "\(t) con \(parti)") }
        for (q, testi) in scelte { for t in testi { #expect(contiene(f, t) == parti.contains(q), "\(t) con \(parti)") } }
    }
    // Il nord resta visibile, solo come angolo.
    let k = try manda(a, p.id, .altri), f = k.proprieta.edifici[0].piani[0]
    #expect(k.proprieta.nord == nil && f.orientamento != nil && k.proprieta.nord(su: f.id)?.gradi == p.nord(su: f.id)?.gradi)
}

@Test func R61_perUnMioDispositivoCEcioCheServe() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"), p = try pieno(a), k = try manda(a, p.id, .mio, [], "  finestre  "), f = try k.codifica()
    #expect(k.proprieta == p && k.testa.nota == "finestre")
    #expect(Set(k.allegati.keys) == ["voce1.m4a", "voce2.m4a", "\(p.stanze[0].id).roomplan.json"] && k.casaConnessa != nil)
    for t in ["MAPPA-AR", "DIARIO", "PAESAGGIO", "CESTINO", "AUDIO-ELIMINATO"] { #expect(!contiene(f, t)) }
    #expect(k.confronta(con: nil, stato: .init()) == .nuovo)
    #expect(try c.ricevi(k) == .nuovo); #expect(try c.apri(p.id) == p); #expect(c.stato(p.id).autore)
    #expect(try Data(contentsOf: c.allegati(p.id).appending(path: "voce2.m4a")) == Data("AUDIO-DUE".utf8))
    #expect(try c.elenco().illeggibili.isEmpty); #expect(try FileManager.default.contentsOfDirectory(atPath: c.radice.path) == [p.id.uuidString])
    // Chi lo riceve come autore manda la stessa versione.
    #expect(try manda(c, p.id, .mio).testa.identificativo == k.testa.identificativo)
}

@Test func R58_ilNumeroCresceSoloSeQualcosaECambiato() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"); var p = try pieno(a)
    #expect(a.stato(p.id) == .init()); #expect(try a.prossimaVersione(p.id) == (1, true))
    let v1 = try manda(a, p.id, .altri); #expect(v1.testa.numero == 1 && v1.testa.catena.isEmpty)
    // Altre parti, altra nota, un salvataggio senza modifiche: è sempre la 1.
    _ = try a.salva(p, adesso: ora + 60)
    let ancora = try manda(a, p.id, .altri, [.impianti], "con gli impianti"); #expect(ancora.testa.numero == 1 && ancora.testa.identificativo == v1.testa.identificativo && ancora.testa.nota == "con gli impianti")
    #expect(try a.prossimaVersione(p.id) == (1, false))
    // Gli impianti si salvano senza cambiare la revisione: contano lo stesso.
    p = try a.apri(p.id); let r = p.revisione; p.impianti![0].nota = "spostata"; try a.salvaWifi(p)
    #expect(try a.apri(p.id).revisione == r)
    let v2 = try manda(a, p.id, .altri); #expect(v2.testa.numero == 2 && v2.testa.catena == [v1.testa.identificativo])
}

@Test func R58_aggiornareLAppNonEUnaModifica() {
    var p = Dimostrativa.dueStanze(); let i = p.impronta
    p.versione = 24; p.revisione = UUID(); p.modificata = ora; #expect(p.impronta == i)
    p.nome += "!"; #expect(p.impronta != i)
}

@Test func R59_chiRiceveGuardaOFaUnaCopiaSua() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"), p = try pieno(a), k = try manda(a, p.id, .altri, [.impianti])
    try c.ricevi(k, adesso: ora)
    #expect(!c.stato(p.id).autore && c.stato(p.id).attuale?.numero == 1 && c.stato(p.id).attuale?.ricevuta == ora)
    #expect(throws: ErroreProgetto.ricevuto) { try c.preparaInvio(p.id, a: .altri) }
    let mia = try c.copiaMia(p.id, nome: "Prova mia", adesso: ora), s = c.stato(mia.id)
    #expect(mia.id != p.id && mia.nome == "Prova mia" && mia.stanze == k.proprieta.stanze && s.autore && s.attuale == nil)
    #expect(s.origine == .init(progetto: p.id, nome: p.nome, numero: 1, data: k.testa.creata))
    // È un altro progetto: gli aggiornamenti dell'originale non la toccano, e i suoi numeri ripartono.
    var q = p; q.nome = "Casa cambiata"; _ = try a.salva(q); try c.ricevi(manda(a, p.id, .altri, [.impianti]))
    #expect(try c.apri(p.id).nome == "Casa cambiata" && c.apri(mia.id) == mia); #expect(try manda(c, mia.id, .altri).testa.numero == 1)
    // Copia dei dati conserva il ruolo.
    let d = b.app("d"); try d.ripristina(c.creaCopia(p.id, in: b.base.appending(path: "copia"))); #expect(!d.stato(p.id).autore)
}

@Test func R60_ogniFileSiConfrontaConCioCheCEQui() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    let v1 = try manda(a, p.id, .altri); try c.ricevi(v1)
    func situazione(_ x: Archivio, _ k: Pacchetto) throws -> Situazione { k.confronta(con: try x.apri(p.id), stato: x.stato(p.id)) }
    #expect(try situazione(c, v1) == .uguale)
    #expect(try situazione(c, manda(a, p.id, .altri, [.impianti, .wifi])) == .partiDiverse(aggiunge: [.impianti, .wifi], toglie: []))
    try c.ricevi(manda(a, p.id, .altri, [.impianti, .wifi])); #expect(try situazione(c, manda(a, p.id, .altri, [.posizione, .wifi])) == .partiDiverse(aggiunge: [.posizione], toglie: [.impianti]))
    p.nome = "Due"; p = try a.salva(p); let v2 = try manda(a, p.id, .altri); #expect(try situazione(c, v2) == .piuNuova(mia: 1))
    try c.ricevi(v2); #expect(try situazione(c, v1) == .piuVecchia(mia: 2))
    // Una copia ridotta non sostituisce mai il progetto dell'autore, nemmeno se la si apre lo stesso.
    let prima = try tutto(a.cartella(p.id))
    #expect(try situazione(a, v1) == .ridotta && situazione(a, v2) == .ridotta); #expect(try a.ricevi(v2) == .ridotta); #expect(try tutto(a.cartella(p.id)) == prima)
    // Il file dell'autore rende autori, e si dice.
    p.nome = "Tre"; p = try a.salva(p); let v3 = try manda(a, p.id, .mio); #expect(try situazione(c, v3) == .diventaAutore(mia: 2))
    try c.ricevi(v3); #expect(c.stato(p.id).autore); #expect(try c.apri(p.id) == p)
}

@Test func R58_dueVersioniConLoStessoNumeroSonoDiverse() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    try c.ricevi(manda(a, p.id, .mio))
    var q = try c.apri(p.id); q.nome = "Sul Mac"; q = try c.salva(q); p.nome = "Sul telefono"; p = try a.salva(p)
    let daA = try manda(a, p.id, .mio), daC = try manda(c, p.id, .mio); #expect(daA.testa.numero == 2 && daC.testa.numero == 2)
    #expect(daC.confronta(con: try a.apri(p.id), stato: a.stato(p.id)) == .conflitto(mia: 2))
    // Tengo la mia: niente cambia qui, e il prossimo invio è un seguito anche per chi ha l'altra.
    try a.tieniLaMia(daC); #expect(try a.apri(p.id).nome == "Sul telefono"); #expect(daC.confronta(con: try a.apri(p.id), stato: a.stato(p.id)) == .piuVecchia(mia: 2))
    let v3 = try manda(a, p.id, .mio); #expect(v3.testa.numero == 3 && v3.testa.catena.contains(daC.testa.identificativo) && v3.testa.catena.contains(daA.testa.identificativo))
    #expect(v3.confronta(con: try c.apri(p.id), stato: c.stato(p.id)) == .piuNuova(mia: 2))
    try c.ricevi(v3); #expect(try c.apri(p.id).nome == "Sul telefono")
    // L'altra strada: uso quella arrivata, e la mia si recupera.
    q = try c.apri(p.id); q.nome = "Ancora sul Mac"; q = try c.salva(q); p = try a.apri(p.id); p.nome = "Ancora sul telefono"; _ = try a.salva(p)
    let v4 = try manda(a, p.id, .mio); #expect(try c.ricevi(v4) == .conflitto(mia: 3)); #expect(try c.apri(p.id).nome == "Ancora sul telefono")
    let e = try #require(c.stato(p.id).prima.last); #expect(e.ricevendo == 4); #expect(try c.tornaAPrima(e.revisione, di: p.id).nome == "Ancora sul Mac")
    let v5 = try manda(c, p.id, .mio); #expect(v5.testa.numero == 5); #expect(v5.confronta(con: try a.apri(p.id), stato: a.stato(p.id)) == .piuNuova(mia: 4))
}

@Test func R60_storieDiverseConLoStessoContenutoSiCollegano() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"), p = try pieno(a)
    // Portato con Copia dei dati, prima di mandare qualunque file.
    try c.ripristina(a.creaCopia(p.id, in: b.base.appending(path: "copia")))
    let k = try manda(a, p.id, .mio); #expect(try c.ricevi(k) == .giaUguale)
    #expect(c.stato(p.id).attuale?.numero == 1 && c.stato(p.id).prima.isEmpty && c.versioni(p.id).isEmpty)
    // Se invece il contenuto è diverso decide l'utente.
    let d = b.app("d"); try d.ripristina(a.creaCopia(p.id, in: b.base.appending(path: "altra"))); try FileManager.default.removeItem(at: d.cartella(p.id).appending(path: "condivisione.json"))
    var q = try d.apri(p.id); q.nome = "Diversa"; _ = try d.salva(q); #expect(k.confronta(con: try d.apri(p.id), stato: d.stato(p.id)) == .conflitto(mia: nil))
}

@Test func R60_ricevereNonPerdeNiente() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    try c.ricevi(manda(a, p.id, .mio))
    for (n, t) in [("mappa-ar.bin", "MAPPA-C"), ("diario-posizione.txt", "DIARIO-C"), ("mio.m4a", "AUDIO-C"), ("voce1.m4a", "AUDIO-C1")] { try Data(t.utf8).write(to: c.allegati(p.id).appending(path: n)) }
    try c.salvaCestino([], di: p.id); try Data("CESTINO-C".utf8).write(to: c.cartella(p.id).appending(path: "eliminati-illeggibili.json"))
    // Qui cambiano solo impianti e Wi-Fi, che non hanno una revisione propria.
    var q = try c.apri(p.id); q.impianti![0].nota = "SOLO-QUI"; q.wifi = nil; try c.salvaWifi(q); q = try c.apri(p.id)
    p.nome = "Nuova"; p = try a.salva(p); let k = try manda(a, p.id, .mio), prima = try tutto(c.cartella(p.id))
    // Guardare non scrive.
    #expect(k.confronta(con: q, stato: c.stato(p.id)) == .conflitto(mia: 1)); #expect(try tutto(c.cartella(p.id)) == prima)
    try c.ricevi(k, adesso: ora); let dopo = try tutto(c.cartella(p.id))
    #expect(try c.apri(p.id) == p)
    for (n, d) in prima where !["rilievo.json", "condivisione.json"].contains(n) { #expect(dopo[n] == d, "\(n)") }
    // Torna tutto, anche ciò che il ripristino delle altre versioni lascia com'è.
    let e = try #require(c.stato(p.id).prima.last), r = try c.tornaAPrima(e.revisione, di: p.id)
    #expect(r.impianti?.first?.nota == "SOLO-QUI" && r.wifi == nil && r.impronta == q.impronta)
    // E da lì si può tornare avanti.
    let f = try #require(c.stato(p.id).prima.last); #expect(f.ricevendo == nil); #expect(try c.tornaAPrima(f.revisione, di: p.id).impronta == p.impronta)
}

@Test func R60_chiRiceveTornaIndietroELaNuovaSiRipropone() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    try c.ricevi(manda(a, p.id, .altri)); p.nome = "Due"; p = try a.salva(p); let v2 = try manda(a, p.id, .altri); try c.ricevi(v2)
    try c.tornaAPrima(#require(c.stato(p.id).prima.last).revisione, di: p.id)
    #expect(try c.apri(p.id).nome == "Casa inventata" && c.stato(p.id).attuale?.numero == 1 && !c.stato(p.id).autore)
    #expect(v2.confronta(con: try c.apri(p.id), stato: c.stato(p.id)) == .piuNuova(mia: 1)); try c.ricevi(v2); #expect(try c.apri(p.id).nome == "Due")
    #expect(try c.ricevi(v2) == .uguale); #expect(c.stato(p.id).prima.count == 3)
}

@Test func R60_unFileRovinatoOFalsoNonEntra() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), p = try pieno(a), (k, _) = try a.preparaInvio(p.id, a: .altri, adesso: ora), buono = try k.codifica()
    #expect(try Pacchetto.leggi(buono).proprieta == k.proprieta)
    for n in stride(from: 0, to: buono.count, by: max(1, buono.count / 97)) { #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(buono.prefix(n)) } }
    for t in ["", "ciao", "PK", String(repeating: "x", count: 5000)] { #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(Data(t.utf8)) } }
    // Un archivio ben fatto, ma con dentro altro.
    func rifai(_ f: (inout [String: Data]) throws -> Void, testa g: (inout [String: Any]) -> Void = { _ in }) throws -> Data {
        var v = try Zip.leggi(buono), t = try #require(JSONSerialization.jsonObject(with: v.removeValue(forKey: "progetto.json")!) as? [String: Any])
        try f(&v); t["file"] = v.map { ["nome": $0.key, "byte": $0.value.count, "sha256": $0.value.sha256] }; g(&t)
        return Zip.scrivi([("progetto.json", try JSONSerialization.data(withJSONObject: t))] + v.map { ($0.key, $0.value) })
    }
    #expect(try Pacchetto.leggi(rifai { _ in }).proprieta == k.proprieta)
    for n in ["Allegati/../x.m4a", "../rilievo.json", "/etc/x.m4a", "Allegati/a/b.m4a", "Allegati/.x.m4a", "Allegati/mappa-ar.bin", "Allegati/x\\y.m4a", "Versioni/1.json", "condivisione.json"] {
        #expect(throws: ErroreProgetto.incompleto, "\(n)") { try Pacchetto.leggi(rifai({ $0[n] = Data("x".utf8) }) { $0["destinazione"] = "mio" }) }
    }
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(rifai { $0["Allegati/voce.m4a"] = Data("x".utf8) }) }
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(rifai({ _ in }) { $0["progetto"] = UUID().uuidString }) }
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(rifai({ _ in }) { $0["numero"] = 0 }) }
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(rifai { $0["rilievo.json"] = Data("{}".utf8) }) }
    // Numeri impossibili, che bloccherebbero l'app a ogni apertura.
    func col(_ f: @escaping (inout Proprieta) -> Void) throws -> Data { try rifai { var q = k.proprieta; f(&q); $0["rilievo.json"] = try Formato.codifica(q) } }
    #expect(try Pacchetto.leggi(col { $0.nome = "Altro" }).proprieta.nome == "Altro")
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(col { $0.modificata = Date(timeIntervalSince1970: 1e30) }) }
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(col { q in q.edifici[0].piani[0].stanze[0].superfici[0].trasformata = Trasformata(q.stanze[0].superfici[0].trasformata.m.map { $0 * 1e30 })! }) }
    #expect(throws: ErroreProgetto.incompleto) { try Pacchetto.leggi(col { $0.edifici[0].piani[0].stanze[0].collocazione = Trasformata(x: 1e6) }) }
    #expect(throws: ErroreProgetto.versioneFutura) { try Pacchetto.leggi(rifai({ _ in }) { $0["versione"] = 2 }) }
    #expect(throws: ErroreProgetto.versioneFutura) { try Pacchetto.leggi(rifai { v in v["rilievo.json"] = Data(String(decoding: v["rilievo.json"]!, as: UTF8.self).replacingOccurrences(of: "\"versione\" : \(Proprieta.versioneCorrente)", with: "\"versione\" : 9999").utf8) }) }
}

@Test func R60_unoStatoIllegibileNonBloccaIlProgetto() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"); var p = try pieno(a); let v1 = try manda(a, p.id, .mio)
    try Data("rovinato".utf8).write(to: a.cartella(p.id).appending(path: "condivisione.json"))
    #expect(a.stato(p.id).illeggibile); #expect(try a.apri(p.id) == p)
    p.nome = "Cambiata"; p = try a.salva(p); #expect(v1.confronta(con: p, stato: a.stato(p.id)) == .conflitto(mia: nil))
    // Chi l'aveva ricevuto non resta bloccato: sceglie, e torna a riceverlo.
    let c = b.app("c"); try c.ricevi(manda(a, p.id, .altri)); try Data().write(to: c.cartella(p.id).appending(path: "condivisione.json"))
    p.nome = "Dopo"; _ = try a.salva(p); #expect(try c.ricevi(manda(a, p.id, .altri)) == .conflitto(mia: nil)); #expect(try !c.stato(p.id).autore && c.apri(p.id).nome == "Dopo")
}

@Test func R60_ilRiepilogoDiceCheCosaCambia() throws {
    let a = Dimostrativa.infissi(); var b = a
    #expect(Pacchetto.differenze(da: a, a: a).isEmpty)
    b.nome = "Altro nome"; b.note.append(Nota(creata: ora, testo: "x")); b.edifici[0].piani[0].stanze[0].superfici[0].larghezza += 0.1
    #expect(Pacchetto.differenze(da: a, a: b) == ["Nome: Altro nome", "Misure: 1 da aggiornare", "Note: 1 in più"])
    b = a; b.edifici[0].piani[0].stanze.removeLast(); #expect(Pacchetto.differenze(da: a, a: b).contains("Stanze: 1 in meno"))
    b = a; b.edifici[0].piani[0].stanze[0].superfici[0].provenienza = .confermato; #expect(Pacchetto.differenze(da: a, a: b) == ["Piccole correzioni"])
}

@Test func R60_ilProprioFileRiapertoNonCopreIlLavoroDopo() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"); var p = try pieno(a); let v1 = try manda(a, p.id, .mio)
    func ora_() throws -> Situazione { v1.confronta(con: try a.apri(p.id), stato: a.stato(p.id)) }
    #expect(try ora_() == .uguale); p.nome = "Dopo"; p = try a.salva(p); #expect(try ora_() == .cambiataQui(mia: 1))
    // Se lo si vuole proprio, il lavoro dopo si recupera e il prossimo invio ha un numero nuovo solo se serve.
    try a.ricevi(v1); #expect(try ora_() == .uguale); #expect(try a.prossimaVersione(p.id) == (1, false))
    #expect(try a.tornaAPrima(#require(a.stato(p.id).prima.last).revisione, di: p.id).nome == "Dopo"); #expect(try a.prossimaVersione(p.id) == (2, true))
}

@Test func R59_tornandoIndietroTornaAncheIlRuolo() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    try c.ricevi(manda(a, p.id, .altri)); p.nome = "Due"; p = try a.salva(p); try c.ricevi(manda(a, p.id, .mio))
    var q = try c.apri(p.id); q.nome = "Mia"; _ = try c.salva(q)
    try c.tornaAPrima(#require(c.stato(p.id).prima.last).revisione, di: p.id); #expect(!c.stato(p.id).autore)
    #expect(try c.tornaAPrima(#require(c.stato(p.id).prima.last).revisione, di: p.id).nome == "Mia"); #expect(c.stato(p.id).autore)
    let k = try manda(c, p.id, .mio); #expect(k.testa.numero == 3 && k.confronta(con: p, stato: a.stato(p.id)) == .piuNuova(mia: 2))
}

@Test func R60_unaVersionePiuVecchiaSiPuoVolereLoStesso() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    let m1 = try manda(a, p.id, .mio), v1 = try manda(a, p.id, .altri); try c.ricevi(v1); p.nome = "Due"; p = try a.salva(p); let v2 = try manda(a, p.id, .altri); try c.ricevi(v2)
    #expect(try c.ricevi(v1) == .piuVecchia(mia: 2)); #expect(try c.apri(p.id).nome == "Due")
    try c.ricevi(v1, comunque: true); #expect(try c.apri(p.id).nome == "Casa inventata"); #expect(v2.confronta(con: try c.apri(p.id), stato: c.stato(p.id)) == .piuNuova(mia: 1))
    // Un vecchio file dell'autore non rende autore chi ha già una versione dopo.
    try c.ricevi(v2); #expect(try c.ricevi(m1, comunque: true) == .piuVecchia(mia: 2)); #expect(!c.stato(p.id).autore)
    try a.ricevi(m1, comunque: true); #expect(try a.apri(p.id).nome == "Casa inventata"); let v3 = try manda(a, p.id, .altri); #expect(v3.testa.numero == 3 && v3.testa.catena.contains(v2.testa.identificativo))
}

@Test func R60_interrottaAMetaSiPuoRiprendere() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"); var p = try pieno(a)
    try c.ricevi(manda(a, p.id, .altri)); p.nome = "Due"; p = try a.salva(p); let v2 = try manda(a, p.id, .altri); try c.ricevi(v2)
    let stato = c.stato(p.id); try c.tornaAPrima(#require(stato.prima.last).revisione, di: p.id)
    // Come se l'app si fosse chiusa prima di scrivere lo stato: il contenuto è della 1, lo stato dice 2.
    try c.salvaStato(stato, di: p.id); #expect(v2.confronta(con: try c.apri(p.id), stato: c.stato(p.id)) == .cambiataQui(mia: 2)); try c.ricevi(v2); #expect(try c.apri(p.id).nome == "Due")
}

@Test func R61_senzaNordNelFileNonCEIlNord() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), p = try pieno(a)
    #expect(!contiene(try a.preparaInvio(p.id, a: .altri, parti: [.impianti], nord: false).pacchetto.codifica(), "orientamento"))
    #expect(contiene(try a.preparaInvio(p.id, a: .altri, parti: [.impianti]).pacchetto.codifica(), "orientamento"))
}

@Test func R59_nellaCopiaMiaIlNordGiraConIlPiano() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), c = b.app("c"), p = try pieno(a), f = p.edifici[0].piani[0].id
    try c.ricevi(manda(a, p.id, .altri)); let m = try c.copiaMia(p.id, nome: "Mia", adesso: ora)
    #expect(m.edifici[0].piani[0].orientamento == nil); #expect(abs(try #require(m.nord(su: f)).gradi - 12) < 1e-6)
    var q = m; q.spostaPiano(f, Trasformata(rotazioneY: .pi / 2)); #expect(abs(abs(Nord.normale(try #require(q.nord(su: f)).gradi - 12)) - 90) < 1e-6)
}

@Test func R60_leCoseNonIncluseNonSembranoTolte() throws {
    let b = Banco(); defer { b.via() }
    let a = b.app("a"), p = try pieno(a), con = p.perAltri(Set(ParteCondivisa.allCases)), senza = p.perAltri([])
    #expect(Pacchetto.differenze(da: con, a: senza, senza: Set(ParteCondivisa.allCases)).isEmpty); #expect(Pacchetto.differenze(da: con, a: senza).count >= 4)
}

/// Con PIANTA_RILIEVO=<rilievo.json> si controlla, senza scrivere niente, che un rilievo vero passi e torni uguale.
@Test(.enabled(if: ProcessInfo.processInfo.environment["PIANTA_RILIEVO"] != nil)) func R60_unRilievoVeroPassa() throws {
    let p = try Formato.decodifica(Data(contentsOf: URL(filePath: ProcessInfo.processInfo.environment["PIANTA_RILIEVO"]!)))
    func giro(_ q: Proprieta, _ d: Destinazione) throws -> Proprieta { try Pacchetto.leggi(Pacchetto(testa: .init(progetto: p.id, numero: 1, identificativo: UUID(), catena: [], creata: ora, destinazione: d, parti: []), proprieta: q).codifica()).proprieta }
    let uguale = try giro(p, .mio) == p, ridotta = p.perAltri([]), anche = try giro(ridotta, .altri) == ridotta; #expect(uguale && anche)
}
