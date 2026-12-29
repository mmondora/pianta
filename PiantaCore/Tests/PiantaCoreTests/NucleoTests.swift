import Foundation
import Testing
@testable import PiantaCore

private let modello = "<html><script id=\"pianta-dati\" type=\"application/json\">{}</script><script>let x</script></html>"
private func archivio() -> Archivio { Archivio(radice: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)) }

@Test func areeDelleDueStanze() throws {
    let s = Dimostrativa.dueStanze().stanze
    #expect(abs(try #require(Geometria.areaPavimento(s[0])) - 12) < 1e-9)
    #expect(abs(try #require(Geometria.areaPavimento(s[1])) - 9) < 1e-9)
    #expect(abs(Geometria.areaParetiNetta(s[0]) - (14 * 2.7 - 1.2 * 1.4 - 0.8 * 2.1)) < 1e-9)
    #expect(Geometria.areaPavimento(Stanza(nome: "x", acquisita: .now)) == nil)
}

@Test func trasformateComposteEBase() {
    let t = Trasformata(rotazioneY: .pi / 2, x: 1, y: 2, z: 3), u = Trasformata(rotazioneY: 0.3, x: -4, z: 2), p = Punto(1, 2, 3)
    let a = t.componi(u).applica(p), b = t.applica(u.applica(p))
    #expect(abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) < 1e-9)
    let q = Trasformata(rotazioneY: .pi / 2).applica(Punto(1, 0, 0))
    #expect(abs(q.x) < 1e-9 && abs(q.z + 1) < 1e-9)
    #expect(Trasformata([1, 2]) == nil)
}

@Test func ilRaggioTrovaLaFinestraENonIlMuro() {
    let s = Dimostrativa.dueStanze().stanze[0].superfici
    let finestra = s.first { $0.tipo == .finestra }!.id, nord = s[0].id, sud = s[1].id
    let o = Punto(2, 1.5, 1.5)
    for ordine in [s, s.reversed()] {
        #expect(Geometria.superficieColpita(da: o, verso: Punto(0, 0, -1), in: ordine) == finestra)
        #expect(Geometria.superficieColpita(da: Punto(0.5, 1.5, 1.5), verso: Punto(0, 0, -1), in: ordine) == nord)
        #expect(Geometria.superficieColpita(da: o, verso: Punto(0, 0, 1), in: ordine) == sud)
        #expect(Geometria.superficieColpita(da: o, verso: Punto(0, 1, 0), in: ordine) == nil)
    }
}

@Test func salvaChiudiRiapri() throws {
    let a = archivio(), p = try a.salva(Dimostrativa.dueStanze())
    #expect(try Archivio(radice: a.radice).apri(p.id) == p)
    var q = p; q.nome = "Nuovo nome"; q = try a.salva(q)
    #expect(q.revisione != p.revisione)
    let v = try FileManager.default.contentsOfDirectory(atPath: a.cartella(p.id).appending(path: "Versioni").path)
    #expect(v.count == 1)
}

@Test func proprietaIsolateEFileCorrottiSegnalati() throws {
    let a = archivio(), uno = try a.salva(Dimostrativa.dueStanze()), due = try a.salva(Dimostrativa.dueStanze())
    try Data("rotto".utf8).write(to: a.cartella(due.id).appending(path: "rilievo.json"))
    let e = try a.elenco()
    #expect(e.proprieta == [uno]); #expect(e.illeggibili == [due.id.uuidString])
}

@Test func condivisioneEliminaIDatiPrivati() throws {
    var p = Dimostrativa.dueStanze()
    p.note.append(Nota(creata: p.modificata, testo: "CODICE-ALLARME", audio: "privata.m4a"))
    p.note[0].testo = "</script><script>alert(1)</script>"
    let h = try Scambio.html(p, modello: modello)
    #expect(!h.contains("CODICE-ALLARME") && !h.contains(".m4a") && !h.contains("alert(1)</script>"))
    #expect(try Scambio.leggi(html: h) == Scambio.copiaCondivisibile(p))
}

@Test func modificaNelBrowserERientro() throws {
    var p = Dimostrativa.dueStanze()
    p.note.append(Nota(creata: p.modificata, testo: "privata"))
    var fuori = try Scambio.leggi(html: Scambio.html(p, modello: modello))
    fuori.edifici[0].piani[0].stanze[0].nome = "Salotto"
    fuori.note[0].testo = "Triplo vetro"
    let r = try Scambio.unisci(fuori, in: p)
    #expect(r.stanze[0].nome == "Salotto" && r.stanze[0].superfici == p.stanze[0].superfici)
    #expect(Set(r.note.map(\.testo)) == ["privata", "Triplo vetro"])
    #expect(r.note.contains { $0.audio == "demo.m4a" })
}

@Test func conflittiEProprietaDiverse() throws {
    let p = Dimostrativa.dueStanze(); var avanti = p; avanti.revisione = UUID()
    #expect(throws: ErrorePianta.conflitto) { try Scambio.unisci(p, in: avanti) }
    #expect(throws: ErrorePianta.proprietaDiversa) { try Scambio.unisci(Dimostrativa.dueStanze(), in: p) }
    _ = try Scambio.unisci(p, in: avanti, forza: true)
}

@Test func formatoFuturoENonValido() throws {
    var p = Dimostrativa.dueStanze(); p.versione = 99
    let futuro = try Formato.codifica(p)
    #expect(throws: ErrorePianta.versioneFutura(99)) { try Formato.decodifica(futuro) }
    var d = Dimostrativa.dueStanze(); d.edifici[0].piani[0].stanze.append(d.stanze[0])
    #expect(throws: ErrorePianta.self) { try Formato.valida(d) }
    var a = Dimostrativa.dueStanze(); a.note[0].audio = "../../fuori"
    #expect(throws: ErrorePianta.self) { try Formato.valida(a) }
}

@Test func rientroForzatoNonCancellaNulla() throws {
    var p = Dimostrativa.dueStanze()
    p.note.append(Nota(creata: p.modificata, testo: "prima privata"))
    var fuori = Scambio.copiaCondivisibile(p)
    fuori.edifici[0].piani[0].stanze[0].nome = "Salotto"
    p.note[1].condivisibile = true
    p.note.append(Nota(creata: p.modificata, testo: "registrata dopo", condivisibile: true))
    p.edifici[0].piani[0].stanze.append(Stanza(nome: "Bagno", acquisita: p.modificata))
    p.revisione = UUID()
    let r = try Scambio.unisci(fuori, in: p, forza: true)
    #expect(r.note.count == 3 && r.stanze.map(\.nome) == ["Salotto", "Camera", "Bagno"])
    var vuota = p; vuota.edifici = []
    #expect(try Scambio.unisci(vuota, in: p).stanze == p.stanze)
}

@Test func rientroRifiutaCollegamentiInesistentiENonToccaNotePrivate() throws {
    var p = Dimostrativa.dueStanze()
    p.note.append(Nota(creata: p.modificata, testo: "privata"))
    var fuori = p
    fuori.note[1].testo = "manomessa"
    #expect(try Scambio.unisci(fuori, in: p).note[1].testo == "privata")
    fuori.note.append(Nota(creata: p.modificata, testo: "x", stanzaID: UUID()))
    #expect(throws: ErrorePianta.self) { try Scambio.unisci(fuori, in: p) }
}

@Test func versioniRecuperabiliEPianoFuoriScala() throws {
    let a = archivio(), p = try a.salva(Dimostrativa.dueStanze())
    var q = p; q.nome = "Dopo"; q = try a.salva(q)
    #expect(a.versioni(p.id) == [p])
    #expect(try a.salva(p).nome == p.nome)
    #expect(a.versioni(p.id).count == 2)
    q.edifici[0].piani[0].indice = .max
    #expect(throws: ErrorePianta.self) { try Formato.valida(q) }
}

@Test func pianiSopraESottoInOrdine() throws {
    var p = Dimostrativa.dueStanze(); let attico = p.edifici[0].piani[0].id
    let aggiunto = p.aggiungiPiano(nome: "Piano terra", sopra: false, di: attico), terra = try #require(aggiunto)
    _ = p.aggiungiPiano(nome: "Primo", sopra: false, di: attico)
    _ = p.aggiungiPiano(nome: "Cantina", sopra: false, di: terra)
    _ = p.aggiungiPiano(nome: "Soppalco", sopra: true, di: terra)
    _ = p.aggiungiPiano(nome: "Tetto", sopra: true, di: attico)
    let nomi = p.edifici[0].piani.sorted { $0.indice < $1.indice }.map(\.nome)
    #expect(nomi == ["Cantina", "Piano terra", "Soppalco", "Primo", p.edifici[0].piani[0].nome, "Tetto"])
    #expect(Set(p.edifici[0].piani.map(\.indice)).count == 6 && p.edifici[0].piani[0].stanze.count == 2)
    try Formato.valida(p)
    let assente = p.aggiungiPiano(nome: "x", sopra: true, di: UUID())
    #expect(assente == nil)
}

@Test func R54_laProprietaSiRinominaSenzaToccareIlRilievo() throws {
    let prima = Dimostrativa.dueStanze(); var p = prima
    #expect(p.rinomina("  Casa\n al  mare ") && p.nome == "Casa al mare")
    #expect(!p.rinomina("   \n") && !p.rinomina("Casa al mare ") && p.nome == "Casa al mare")
    var q = p; q.nome = prima.nome; #expect(q == prima)
    // Resta la stessa proprietà anche dopo il salvataggio, e la versione di prima si può ripristinare.
    let d = FileManager.default.temporaryDirectory.appending(path: "r54-\(UUID())"); defer { try? FileManager.default.removeItem(at: d) }
    let a = Archivio(radice: d); _ = try a.salva(prima); _ = try a.salva(p)
    #expect(try a.apri(prima.id).nome == "Casa al mare" && a.elenco().0.count == 1)
}
