import Foundation
import Testing
@testable import PiantaCore

// Usati da Studio/prova-browser.mjs, che passa i percorsi nelle variabili d'ambiente.
private let env = ProcessInfo.processInfo.environment

@Test(.enabled(if: env["PIANTA_FASE"] == "esporta")) func browserEsporta() throws {
    let dir = URL(filePath: env["PIANTA_DIR"]!)
    var p = Dimostrativa.dueStanze()
    p.note.append(Nota(creata: p.modificata, testo: "PRIVATA"))
    p.nord = [LetturaNord(stanzaID: p.stanze[0].id, verso: Punto(0, 0, -1), azimut: 90, errore: 8, creata: p.modificata, modo: .bussola)]
    try Formato.codifica(p).write(to: dir.appending(path: "originale.json"))
    let html = try Scambio.html(p, modello: String(contentsOfFile: env["PIANTA_STUDIO"]!, encoding: .utf8))
    try Data(html.utf8).write(to: dir.appending(path: "esportato.html"))
}

@Test(.enabled(if: env["PIANTA_FASE"] == "rientra")) func browserRientra() throws {
    let dir = URL(filePath: env["PIANTA_DIR"]!)
    let p = try Formato.decodifica(Data(contentsOf: dir.appending(path: "originale.json")))
    let fuori = try Scambio.leggi(html: String(contentsOfFile: env["PIANTA_MODIFICATO"]!, encoding: .utf8))
    let r = try Scambio.unisci(fuori, in: p)
    #expect(r.stanze[0].nome == "Salotto")
    let prima = p.stanze[0].superfici, dopo = r.stanze[0].superfici
    let i = try #require(prima.firstIndex { $0.tipo == .finestra })
    #expect(dopo[i].larghezza == 1.5 && dopo[i].altezza == prima[i].altezza && dopo[i].provenienza == .dichiarato)
    #expect(abs(dopo[i].trasformata.origine.x - 2.25) < 1e-9)
    #expect(dopo[i].aMano == Misure(larghezza: 1.5) && dopo[i].scansione == prima[i].scansione)
    #expect(prima.indices.allSatisfy { $0 == i || prima[$0] == dopo[$0] })
    #expect(r.stanze[1] == p.stanze[1] && r.nord == p.nord && r.edifici[0].piani[0].orientamento == nil)
    #expect(Set(r.note.map(\.testo)) == ["PRIVATA", "Triplo vetro", "Nuova nota"])
}
