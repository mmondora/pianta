import Foundation
import Testing
@testable import PiantaCore

private func muro(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double, _ tipo: TipoSuperficie = .muro, di g: UUID? = nil, h: Double = 2.7) -> Superficie {
    Superficie(tipo: tipo, genitoreID: g, larghezza: hypot(bx - ax, bz - az), altezza: h, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: h / 2, z: (az + bz) / 2))
}
/// SIMULATA, 8 x 5 m: a destra un muro con apertura, in basso a sinistra uno stanzino con porta, come nei rilievi veri.
private func casa() -> (p: Proprieta, s: Stanza, sotto: Superficie, stanzino: Superficie) {
    let sotto = muro(0, 5, 8, 5), stanzino = muro(0, 3.5, 2.94, 3.52)
    var s = Stanza(nome: "Living", acquisita: .distantPast, superfici: [
        muro(0, 0, 8, 0), sotto, muro(0, 0, 0, 5), muro(8, 0, 8, 5),
        muro(5, 0.06, 5, 1.5), muro(5.02, 1.5, 5.04, 3.4, .apertura, h: 2.2), muro(5, 3.4, 5, 4.96),
        stanzino, muro(3, 3.5, 3, 4.9), muro(1, 3.5, 1.8, 3.5, .porta, di: stanzino.id, h: 2.1),
        muro(6, 0, 7, 0, .finestra, h: 1.2), muro(6.5, 2, 7, 2),
        Superficie.pavimento([Punto(0, 0, 0), Punto(8, 0, 0), Punto(8, 0, 5), Punto(0, 0, 5)], provenienza: .osservato),
    ], oggetti: [Oggetto(categoria: "wc", dimensioni: Punto(0.4, 0.4, 0.6), trasformata: Trasformata(x: 0.5, z: 4.5))])
    s.riferimento = UUID()
    return (Proprieta(nome: "x", modificata: .distantPast, edifici: [Edificio(nome: "e", piani: [Piano(nome: "P1", indice: 0, quota: 0, stanze: [s])])]), s, sotto, stanzino)
}
private func area(_ s: Stanza) -> Double { Geometria.areaPavimento(s) ?? 0 }

@Test func iMuriInterniPropongonoGliAmbienti() throws {
    var d = try #require(Divisione(casa().s))
    // Il muretto isolato in mezzo alla stanza grande non divide nulla.
    #expect(d.aree.count == 3)
    let a = d.aree.map(Geometria.area); #expect(abs(a.reduce(0, +) - 40) < 0.01 && abs(a[0] - 20.5) < 0.3 && abs(a[1] - 15) < 0.3 && abs(a[2] - 4.5) < 0.2)
    #expect(d.confinanti(2) == [0] && Set(d.confinanti(0)) == [1, 2])
    d.unisci(0, 2); #expect(d.aree.count == 2 && abs(d.aree.map(Geometria.area).reduce(0, +) - 40) < 0.01)
    // Un taglio a mano, prolungato fino ai muri; uno inutile non cambia nulla.
    let fatto = d.taglia(Punto(1, 0, 1), Punto(4, 0, 1)); #expect(fatto && d.aree.count == 3)
    let prima = d.aree, inutile = d.taglia(Punto(1, 0, 1), Punto(4, 0, 1)); #expect(!inutile && d.aree == prima)
    #expect(try #require(Divisione(Dimostrativa.dueStanze().stanze[0])).aree.count == 1)
}

@Test func dividendoOgniAmbienteHaISuoiMuri() throws {
    let c = casa(), d = try #require(Divisione(c.s)), r = c.s.divisa(in: d.aree, nomi: ["Cucina", "Salotto", "Bagno"])
    #expect(r.map(\.nome) == ["Cucina", "Salotto", "Bagno"] && r[0].id == c.s.id && r.allSatisfy { $0.divisaDa == c.s.id && $0.riferimento == c.s.riferimento })
    #expect(abs(r.map(area).reduce(0, +) - 40) < 0.01)
    #expect(r[2].oggetti.count == 1 && r[0].oggetti.isEmpty)
    // Il muro in basso, lungo 8 m, si spezza dove cambiano gli ambienti.
    let sotto = r.map { s in s.superfici.filter { $0.tipo == .muro && abs(Geometria.base($0).0.z - 5) < 0.01 && abs(Geometria.base($0).1.z - 5) < 0.01 }.map(\.larghezza) }
    #expect(sotto.allSatisfy { $0.count == 1 } && abs(sotto[0][0] - 2) < 0.1 && abs(sotto[1][0] - 3) < 0.1 && abs(sotto[2][0] - 3) < 0.1)
    // La porta dello stanzino è di entrambi, ciascuna sul proprio lato del muro; la finestra solo del salotto.
    let porte = r.map { s in s.superfici.filter { $0.tipo == .porta } }
    #expect(porte.map(\.count) == [1, 0, 1])
    for (s, p) in zip(r, porte) { for x in p { #expect(s.superfici.contains { $0.id == x.genitoreID && $0.tipo == .muro }) } }
    #expect(r.map { s in s.superfici.filter { $0.tipo == .finestra }.count } == [0, 1, 0] && r.map { s in s.superfici.filter { $0.tipo == .apertura }.count } == [1, 1, 0])
    // Nessun identificatore ripetuto e tutto leggibile.
    var p = c.p; let riuscita = p.dividi(c.s.id, in: d.aree, nomi: ["Cucina", "Salotto", "Bagno"]); #expect(riuscita); #expect(try Formato.decodifica(Formato.codifica(p)) == p)
}

@Test func muroInclinatoOMisuratoSiSpezzaBene() throws {
    var m = muro(0, 0, 4, 0); m.contorno = [Punto(-2, -1.35, 0), Punto(2, -1.35, 0), Punto(2, 1.35, 0), Punto(-2, 0.35, 0)]
    let t = m.tratto(1, 3, id: UUID()), (a, b) = Geometria.base(t)
    #expect(abs(a.x - 1) < 1e-9 && abs(b.x - 3) < 1e-9 && t.contorno.count == 4 && abs(t.contorno.map(\.y).max()! - 1.1) < 1e-9 && abs(t.contorno.map(\.x).max()! - 1) < 1e-9)
    var n = muro(0, 0, 4, 0); try n.misura(Misure(larghezza: 4.02, altezza: 2.8))
    let u = n.tratto(0, 2, id: UUID()); #expect(u.aMano == Misure(altezza: 2.8) && u.scansione == Misure(altezza: 2.7) && u.larghezza == 2)
}

@Test func ciòCheStaNellaStanzaSegueLAmbiente() throws {
    let c = casa(); var p = c.p; let f = p.edifici[0].piani[0].id, d = try #require(Divisione(c.s))
    p.note = [Nota(creata: .distantPast, testo: "scarico", stanzaID: c.s.id, superficieID: c.sotto.id, posizione: Punto(1, 1, 4.9), condivisibile: true)]
    p.wifi = [MisuraWifi(pianoID: f, stanzaID: c.s.id, posizione: Punto(7, 0, 2), creata: .distantPast), MisuraWifi(pianoID: f, stanzaID: c.s.id, posizione: Punto(1, 0, 1), creata: .distantPast)]
    p.impianti = [Impianto(tipo: .acqua, creato: .distantPast, pianoID: f, stanzaID: c.s.id, superficieID: c.sotto.id, posizione: Punto(1, 0.5, 4.97))]
    p.nord = [LetturaNord(stanzaID: c.s.id, verso: Punto(0, 0, -1), azimut: 10, errore: 5, creata: .distantPast, modo: .bussola)]
    let intera = p
    let riuscita = p.dividi(c.s.id, in: d.aree, nomi: ["Cucina", "Salotto", "Bagno"]); #expect(riuscita)
    let s = p.stanze, bagno = s[2]
    #expect(p.note[0].stanzaID == bagno.id && bagno.superfici.contains { $0.id == p.note[0].superficieID })
    #expect(p.wifi!.map(\.stanzaID) == [s[1].id, s[0].id] && p.impianti![0].stanzaID == bagno.id && bagno.superfici.contains { $0.id == p.impianti![0].superficieID })
    #expect(p.nord(su: f)?.gradi == intera.nord(su: f)?.gradi)
    // Ripristinando la stanza intera, e poi di nuovo quella divisa, nulla si perde.
    let indietro = intera.conRete(di: p); #expect(indietro.wifi!.allSatisfy { $0.stanzaID == c.s.id } && indietro.impianti![0].stanzaID == c.s.id && indietro.nord == intera.nord)
    let avanti = p.conRete(di: indietro); #expect(avanti.wifi!.map(\.stanzaID) == p.wifi!.map(\.stanzaID) && avanti.impianti![0].stanzaID == bagno.id)
    // Una copia del browser fatta prima non rimette insieme i muri.
    var copia = Scambio.copiaCondivisibile(intera); copia.note.append(Nota(creata: .distantPast, testo: "dal browser", stanzaID: c.s.id, superficieID: c.stanzino.id, condivisibile: true))
    let u = try Scambio.unisci(copia, in: p, forza: true); #expect(u.stanze == p.stanze && u.note.count == 2)
}

@Test func laMappaDellaStanzaDivisaSiRitrova() throws {
    let c = casa(), a = Archivio(radice: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)), d = try #require(Divisione(c.s))
    defer { try? FileManager.default.removeItem(at: a.radice) }
    try FileManager.default.createDirectory(at: a.allegati(c.p.id), withIntermediateDirectories: true)
    try Data([1]).write(to: a.mappa(c.s.id.uuidString, di: c.p.id))
    for s in c.s.divisa(in: d.aree, nomi: []) { #expect(a.mappa(di: s, proprieta: c.p.id) == a.mappa(c.s.id.uuidString, di: c.p.id)) }
}

@Test func muroCheProsegueOltreLAmbiente() throws {
    // Pavimento a L; il muro lungo 8 m divide i due ambienti solo per metà.
    let s = Stanza(nome: "L", acquisita: .distantPast, superfici: [muro(0, 3, 8, 3), muro(0, 0, 8, 0), muro(0, 0, 0, 6), muro(8, 0, 8, 3), muro(4, 3, 4, 6), muro(0, 6, 4, 6),
        Superficie.pavimento([Punto(0, 0, 0), Punto(8, 0, 0), Punto(8, 0, 3), Punto(4, 0, 3), Punto(4, 0, 6), Punto(0, 0, 6)], provenienza: .osservato)])
    let d = try #require(Divisione(s)); #expect(d.aree.count == 2)
    let r = s.divisa(in: d.aree, nomi: ["A", "B"])
    let lunghi = r.map { x in x.superfici.filter { $0.tipo == .muro && abs(Geometria.base($0).0.z - 3) < 0.01 && abs(Geometria.base($0).1.z - 3) < 0.01 }.map(\.larghezza) }
    #expect(lunghi[0] == [8] && lunghi[1].count == 1 && abs(lunghi[1][0] - 4) < 0.35)
}

@Test func unMonconeSiCompletaConUnTaglio() throws {
    // Un muretto parte dal basso e si ferma: da solo non divide, ma un taglio dalla sua punta chiude l'angolo.
    var s = Dimostrativa.daDividere().stanze[0]
    s.superfici.removeAll { $0.tipo == .muro || $0.tipo == .apertura || $0.tipo == .porta }
    s.superfici += [muro(0, 0, 8, 0), muro(0, 5, 8, 5), muro(0, 0, 0, 5), muro(8, 0, 8, 5), muro(3, 5, 3, 3)]
    var d = try #require(Divisione(s)); #expect(d.aree.count == 1)
    let punta = try #require(d.aggancio(Punto(3.1, 0, 2.95))); #expect(hypot(punta.x - 3, punta.z - 3) < 0.001)
    let ok = d.taglia(punta, Punto(0.5, 0, 3)); #expect(ok && d.aree.count == 2 && abs(Geometria.area(d.aree[1]) - 6) < 0.01)
    // Un muro scartato unendo non torna con il taglio dopo.
    var e = try #require(Divisione(casa().s)); e.unisci(0, 1); #expect(e.aree.count == 2)
    let fatto = e.taglia(Punto(6, 0, 0.5), Punto(6, 0, 4)); #expect(fatto && e.aree.count == 3)
}

@Test func unAmbienteRientranteSiDivideAncora() throws {
    let u = Stanza(nome: "U", acquisita: .distantPast, superfici: [Superficie.pavimento([Punto(0, 0, 0), Punto(8, 0, 0), Punto(8, 0, 5), Punto(5, 0, 5), Punto(5, 0, 3), Punto(3, 0, 3), Punto(3, 0, 5), Punto(0, 0, 5)], provenienza: .osservato)])
    var d = try #require(Divisione(u)); let ok = d.taglia(Punto(4, 0, 1), Punto(4, 0, 2)); #expect(ok && d.aree.count == 2)
    #expect(Geometria.siIncrocia([Punto(0, 0, 0), Punto(4, 0, 0), Punto(4, 0, 2), Punto(3, 0, 0), Punto(1, 0, 0), Punto(0, 0, 2)]))
}

@Test func laNotaSegueIlMuroNonIlTelefono() throws {
    let c = casa(); var p = c.p; let d = try #require(Divisione(c.s)), finestra = c.s.superfici.first { $0.tipo == .finestra }!
    // Dal soggiorno verso la finestra dell'altro ambiente; e sul muro lungo, puntando il tratto dello stanzino.
    p.note = [Nota(creata: .distantPast, testo: "finestra", stanzaID: c.s.id, superficieID: finestra.id, posizione: Punto(1, 1.5, 1), direzione: Punto(1, 0, -0.1)),
              Nota(creata: .distantPast, testo: "muro", stanzaID: c.s.id, superficieID: c.sotto.id, posizione: Punto(1, 1.5, 1), direzione: Punto(0, 0, 1))]
    let intera = p, ok = p.dividi(c.s.id, in: d.aree, nomi: ["Cucina", "Salotto", "Bagno"]); #expect(ok)
    #expect(p.note.map(\.stanzaID) == [p.stanze[1].id, p.stanze[2].id] && p.note[0].superficieID == finestra.id && p.stanze[2].superfici.contains { $0.id == p.note[1].superficieID })
    // Un oggetto segnato dopo la divisione ritrova il muro intero ripristinando, anche se la stanza era altrove.
    let muro = p.note[1].superficieID!, f = p.edifici[0].piani[0].id
    p.impianti = [Impianto(tipo: .acqua, creato: .distantPast, pianoID: f, stanzaID: p.stanze[2].id, superficieID: muro, posizione: Punto(1, 0.5, 4.97))]
    p.spostaPiano(f, Trasformata(x: 3).componi(Trasformata(rotazioneY: 1)))
    let i = intera.conRete(di: p).impianti![0]; #expect(i.stanzaID == c.s.id && i.superficieID == c.sotto.id && abs(i.posizione.x - 1) < 1e-9)
}

@Test func noteDalBrowserDopoAltreDivisioni() throws {
    let c = casa(); var p = c.p; let d = try #require(Divisione(c.s)), ok = p.dividi(c.s.id, in: d.aree, nomi: ["Cucina", "Salotto", "Bagno"]); #expect(ok)
    let salotto = p.stanze[1]; var copia = Scambio.copiaCondivisibile(p)
    let finestra = salotto.superfici.first { $0.tipo == .finestra }!.id
    copia.note = [Nota(creata: .distantPast, testo: "nuova", stanzaID: salotto.id, superficieID: finestra, condivisibile: true)]
    // Il telefono è tornato alla stanza intera: la nota la segue e l'importazione non si blocca.
    let a = try Scambio.unisci(copia, in: c.p, forza: true); #expect(a.note.first?.stanzaID == c.s.id && a.note.first?.superficieID == finestra)
    // Oppure ha diviso ancora: la nota va dove è finita la finestra.
    var q = p, e = try #require(Divisione(salotto)); let t = e.taglia(Punto(6, 0, 2.5), Punto(7, 0, 2.5)), ok2 = q.dividi(salotto.id, in: e.aree, nomi: ["Uno", "Due"]); #expect(t && ok2)
    let b = try Scambio.unisci(copia, in: q, forza: true); #expect(q.stanze.first { $0.id == b.note.first?.stanzaID }?.superfici.contains { $0.id == finestra } == true)
}
