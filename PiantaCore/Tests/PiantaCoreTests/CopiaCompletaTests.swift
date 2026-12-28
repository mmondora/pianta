import Foundation
import Testing
@testable import PiantaCore

private func nuova() -> URL { FileManager.default.temporaryDirectory.appending(path: "copia-" + UUID().uuidString) }
private func contenuto(_ c: URL) throws -> [String: Data] {
    var r: [String: Data] = [:]
    for p in try FileManager.default.subpathsOfDirectory(atPath: c.path) { if let d = try? Data(contentsOf: c.appending(path: p)) { r[p] = d } }
    return r
}

@Test func R52_laCopiaCompletaTornaUgualeInUnAltraApp() throws {
    let base = nuova(), fm = FileManager.default; defer { try? fm.removeItem(at: base) }
    let a = Archivio(radice: base.appending(path: "vecchia")), b = Archivio(radice: base.appending(path: "nuova"))
    var p = try a.salva(Dimostrativa.dueStanze()); p.nome = "Casa/di: prova"; p = try a.salva(p)
    try Data("audio".utf8).write(to: a.allegati(p.id).appending(path: "demo.m4a"))
    let mappa = a.mappa("ar", di: p.id), ieri = Date(timeIntervalSince1970: 1_700_000_000)
    try Data("mappa".utf8).write(to: mappa); try fm.setAttributes([.modificationDate: ieri], ofItemAtPath: mappa.path)
    try Data("{}".utf8).write(to: a.casaConnessa(p.id))
    let c = try a.creaCopia(p.id, in: base.appending(path: "uscita"))
    #expect(!c.lastPathComponent.contains("/") && !c.lastPathComponent.contains(":"))
    // Passando da AirDrop le date possono cambiare: valgono quelle dell'indice.
    try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: c.appending(path: "Allegati/mappa-ar.bin").path)
    #expect(Archivio.copie(in: base.appending(path: "uscita")).map(\.lastPathComponent) == [c.lastPathComponent])
    let i = try b.ripristina(c); #expect(i.proprieta == p); #expect(i.verificata); #expect(i.audioMancanti == 0)
    #expect(try contenuto(b.cartella(p.id)) == contenuto(a.cartella(p.id)))
    #expect(b.versioni(p.id) == a.versioni(p.id) && b.versioni(p.id).count == 1)
    #expect(try fm.attributesOfItem(atPath: b.mappa("ar", di: p.id).path)[.modificationDate] as? Date == ieri)
    #expect(try b.elenco().proprieta == [p] && b.elenco().illeggibili.isEmpty)
}

@Test func R52_unaCopiaNonSostituisceEUnaRovinataNonEntra() throws {
    let base = nuova(), fm = FileManager.default; defer { try? fm.removeItem(at: base) }
    let a = Archivio(radice: base.appending(path: "vecchia")), b = Archivio(radice: base.appending(path: "nuova"))
    let p = try a.salva(Dimostrativa.dueStanze()); try Data("audio".utf8).write(to: a.allegati(p.id).appending(path: "voce.m4a"))
    let c = try a.creaCopia(p.id, in: base), prima = try contenuto(a.cartella(p.id))
    #expect(throws: ErroreCopia.giaPresente(p.nome, copiaPiuRecente: false)) { try a.ripristina(c) }
    #expect(try contenuto(a.cartella(p.id)) == prima)
    // Un file della stessa lunghezza ma rovinato, uno più corto, poi uno che manca.
    let voce = c.appending(path: "Allegati/voce.m4a"); try Data("AUDIO".utf8).write(to: voce)
    #expect(throws: ErroreCopia.incompleta(1)) { try b.ripristina(c) }
    try Data("au".utf8).write(to: voce)
    #expect(throws: ErroreCopia.incompleta(1)) { try b.ripristina(c) }
    try fm.removeItem(at: voce)
    #expect(throws: ErroreCopia.incompleta(1)) { try b.ripristina(c) }
    #expect(try b.elenco().proprieta.isEmpty)
    // Un collegamento non porta dentro file di fuori.
    try fm.createSymbolicLink(at: voce, withDestinationURL: a.casaConnessa(p.id))
    #expect(throws: ErroreCopia.incompleta(1)) { try b.ripristina(c) }
    #expect(throws: ErroreCopia.nessuna) { try b.ripristina(base.appending(path: "vecchia")) }
    #expect(((try? fm.contentsOfDirectory(atPath: b.radice.path)) ?? []).isEmpty)
}

@Test func R52_valeAncheLaCartellaCopiataDalMac() throws {
    let base = nuova(), fm = FileManager.default; defer { try? fm.removeItem(at: base) }
    let a = Archivio(radice: base.appending(path: "Documents/Rilievi")), b = Archivio(radice: base.appending(path: "nuova"))
    let p = try a.salva(Dimostrativa.dueStanze())
    let trovate = Archivio.copie(in: base.appending(path: "Documents")); #expect(trovate.count == 1)
    let i = try b.ripristina(#require(trovate.first)); #expect(i.proprieta == p && !i.verificata)
    // Se l'app era stata chiusa a metà di un'importazione, i resti non si vedono e poi spariscono.
    let resti = b.radice.appending(path: ".ripristino-x"); try fm.createDirectory(at: resti, withIntermediateDirectories: true)
    #expect(try b.elenco().illeggibili.isEmpty)
    b.togliImportazioniInterrotte(); #expect(b.versioni(p.id) == a.versioni(p.id)); #expect(!fm.fileExists(atPath: resti.path))
}

@Test func R52_diDueCopieEntraLaPiuRecente() throws {
    let base = nuova(), fm = FileManager.default; defer { try? fm.removeItem(at: base) }
    let a = Archivio(radice: base.appending(path: "vecchia")), b = Archivio(radice: base.appending(path: "nuova")), c = Archivio(radice: base.appending(path: "terza")), insieme = base.appending(path: "copie")
    let g1 = Date(timeIntervalSince1970: 1_766_700_000), g2 = g1.addingTimeInterval(86_400)
    var p = try a.salva(Dimostrativa.dueStanze(), adesso: g1); let prima = try a.creaCopia(p.id, in: insieme, adesso: g1)
    p.edifici[0].piani[0].nome = "Dopo"; p = try a.salva(p, adesso: g2); let dopo = try a.creaCopia(p.id, in: insieme, adesso: g2)
    let r = b.importa(da: insieme); #expect(r.count == 1); let i = try r[0].get(); #expect(i.proprieta == p && i.piuVecchie == 1)
    // Se la più recente è rovinata lo dice, e non entra quella vecchia al suo posto.
    try Data("{}".utf8).write(to: dopo.appending(path: "rilievo.json"))
    #expect(throws: ErroreCopia.incompleta(1)) { try c.importa(da: insieme)[0].get() }; #expect(try c.elenco().proprieta.isEmpty)
    // Nell'app c'è una versione più vecchia della copia: non si tocca, ma si dice.
    try c.ripristina(prima); let buona = try a.creaCopia(p.id, in: base.appending(path: "altra"))
    #expect(throws: ErroreCopia.giaPresente(p.nome, copiaPiuRecente: true)) { try c.ripristina(buona) }
}

@Test func R52_laCopiaÈDiUnSoloMomentoEConUnNomeSuo() throws {
    let base = nuova(), fm = FileManager.default; defer { try? fm.removeItem(at: base) }
    let a = Archivio(radice: base.appending(path: "vecchia")), b = Archivio(radice: base.appending(path: "nuova")), u = base.appending(path: "copie")
    let p = try a.salva(Dimostrativa.dueStanze()), ora = Date()
    // Un salvataggio durante la copia: si rifà, e quella che esce si importa.
    var volte = 0
    let c = try a.creaCopia(p.id, in: u, adesso: ora) { volte += 1; if volte == 1 { var q = p; q.nome = "Cambiata"; try a.salva(q) } }
    let i = try b.ripristina(c); #expect(volte == 2 && i.proprieta.nome == "Cambiata")
    #expect(throws: ErroreCopia.cambiata) { try a.creaCopia(p.id, in: base.appending(path: "mai")) { try Data(UUID().uuidString.utf8).write(to: a.casaConnessa(p.id)) } }
    #expect(((try? fm.contentsOfDirectory(atPath: base.appending(path: "mai").path)) ?? []).isEmpty)
    var altra = Dimostrativa.dueStanze(); altra.id = UUID(); altra.nome = "Cambiata"; altra = try a.salva(altra)
    #expect(try a.creaCopia(altra.id, in: u, adesso: ora) != c && fm.fileExists(atPath: c.path))
}

@Test func R52_senzaIndiceSiDiceCheNonSiPuòControllare() throws {
    let base = nuova(), fm = FileManager.default; defer { try? fm.removeItem(at: base) }
    let a = Archivio(radice: base.appending(path: "vecchia")), b = Archivio(radice: base.appending(path: "nuova"))
    var p = Dimostrativa.dueStanze(); p.note[0].audio = "voce.m4a"; p = try a.salva(p)
    let i = try b.ripristina(a.cartella(p.id)); #expect(!i.verificata && i.audioMancanti == 1)
}
