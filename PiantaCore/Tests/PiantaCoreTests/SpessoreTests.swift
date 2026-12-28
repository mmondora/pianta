import Foundation
import Testing
@testable import PiantaCore

private func area(_ s: Stanza) -> Double { Geometria.areaPavimento(s) ?? 0 }

@Test func ilPezzoGiaInUnAltraStanzaSiToglie() throws {
    var p = Dimostrativa.muroCentrale(); let f = p.edifici[0].piani[0], s = f.stanze[0], ufficio = f.stanze[1]
    let d = try #require(Divisione(s, altre: f.stanze)); #expect(d.aree.count == 2 && d.doppia(0) == nil && d.doppia(1)?.id == ufficio.id && abs(Geometria.area(d.aree[1]) - 6) < 0.01)
    // Il pezzo comune si propone solo nella stanza più grande, e senza altre stanze non c'è.
    let u1 = try #require(Divisione(ufficio, altre: f.stanze)), u2 = try #require(Divisione(s)); #expect(u1.aree.count == 1 && u2.aree.count == 1)
    let nota = Nota(creata: .distantPast, testo: "parete", stanzaID: s.id, superficieID: s.superfici[1].id, posizione: Punto(1, 1, 5), direzione: Punto(-1, 0, 0))
    p.note = [nota]; p.wifi = [MisuraWifi(pianoID: f.id, stanzaID: s.id, posizione: Punto(1, 1, 5), creata: .distantPast, ricezione: 1, invio: nil, ritardo: nil), MisuraWifi(pianoID: f.id, stanzaID: s.id, posizione: Punto(1, 1, 2), creata: .distantPast, ricezione: 1, invio: nil, ritardo: nil)]
    p.edifici[0].piani[0].stanze[0].oggetti = [Oggetto(categoria: "tavolo", dimensioni: Punto(1, 1, 1), trasformata: Trasformata(x: 1, z: 5)), Oggetto(categoria: "divano", dimensioni: Punto(1, 1, 1), trasformata: Trasformata(x: 6, z: 2))]
    let prima = p, copia = Scambio.copiaCondivisibile(p)
    let ok = p.dividi(s.id, in: d.aree, nomi: ["Sala", "x"], senza: [1]); #expect(ok)
    let r = p.edifici[0].piani[0].stanze; #expect(r.map(\.nome) == ["Sala", "Ufficio", "Living"] && r[0].id == s.id && abs(area(r[0]) - 32) < 0.01 && r[1] == ufficio)
    #expect(r[0].oggetti.map(\.categoria) == ["divano"])
    let ovest = r[0].superfici.filter { $0.tipo == .muro && abs($0.trasformata.origine.x) < 0.01 }; #expect(ovest.count == 1 && abs(ovest[0].larghezza - 4) < 0.35)
    // Nota e misura vanno alla stanza che occupa quel posto; la nota ritrova la stessa parete.
    #expect(p.note[0].stanzaID == ufficio.id && p.note[0].superficieID == ufficio.superfici[2].id && p.wifi!.map(\.stanzaID) == [ufficio.id, s.id])
    #expect(try #require(Divisione(r[0], altre: r)).aree.count == 1)
    _ = try Formato.decodifica(Formato.codifica(p))
    // Una copia esportata prima non riporta il pavimento intero, e ripristinando tutto torna.
    let u = try Scambio.unisci(copia, in: p, forza: true); #expect(abs(area(u.stanze[0]) - 32) < 0.01)
    let i = prima.conRete(di: p); #expect(abs(area(i.stanze[0]) - 38) < 0.01 && i.note[0].stanzaID == s.id)
    // Si può togliere anche quando il pezzo comune è il più grande: resta l'identità della stanza.
    var q = prima; let ok2 = q.dividi(s.id, in: [d.aree[1], d.aree[0]], nomi: ["x", "Sala"], senza: [0]); #expect(ok2 && q.stanze[0].id == s.id && q.stanze[0].nome == "Sala")
    let nulla = q.dividi(s.id, in: d.aree, nomi: [], senza: [0, 1]); #expect(!nulla)
}

@Test func unaStanzaRipresaDueVolteNonHaUnPezzoDaTogliere() throws {
    let f = Dimostrativa.dueStanze().edifici[0].piani[0]; var s = f.stanze[0]; s.id = UUID()
    s.superfici = s.superfici.filter { $0.tipo != .pavimento } + [Superficie.pavimento([Punto(0.05, 0, 0.05), Punto(3.95, 0, 0.05), Punto(3.95, 0, 2.95), Punto(0.05, 0, 2.95)], provenienza: .osservato)]
    let d = try #require(Divisione(f.stanze[0], altre: [s])); #expect(d.aree.count == 1 && d.doppia(0)?.id == s.id)
}

@Test func leStanzeAccostateNonSonoDoppie() throws {
    // Venti centimetri di accavallamento per tutta la parete sono un errore di posizione, non una stanza ripresa due volte.
    var f = Dimostrativa.dueStanze().edifici[0].piani[0]; Allineamento.sposta(&f.stanze[1], Punto(-0.4, 0, 0))
    #expect(try #require(Divisione(f.stanze[0], altre: f.stanze)).aree.count == 1)
}

@Test func ilMuroCentralePrendeIlSuoSpessore() throws {
    var p = Dimostrativa.muroCentrale(); let id = p.edifici[0].piani[0].id
    func terra() -> Piano { p.edifici[0].piani[0] }
    p.segnaMuri(terra().ruoliProposti, piano: id)
    let intero = try #require(terra().muriMaestri.first { $0.ruolo == .portante }), a = try #require(terra().separazione(intero))
    // La sala passa sotto il muro: prima va tolto il pezzo di ufficio.
    #expect(a.traverse == ["Sala"] && a.mossa(0.4, lato: 0) == nil)
    let d = try #require(Divisione(terra().stanze[0], altre: terra().stanze)), ok = p.dividi(terra().stanze[0].id, in: d.aree, nomi: ["Sala"], senza: [1]); #expect(ok)
    let m = try #require(terra().muriMaestri.first { $0.ruolo == .portante }), s = try #require(terra().separazione(m)), nomi = s.lati.map { l in terra().stanze.filter { l.contains($0.id) }.map(\.nome) }
    let ora = try #require(s.attuale); #expect(s.traverse.isEmpty && abs(ora) < 0.001 && Set(nomi) == [["Sala"], ["Ufficio", "Living"]])
    #expect(s.mossa(0.8, lato: 0) == nil && s.mossa(0.01, lato: 0) == nil)
    let sopra = p.edifici[0].piani[1]; #expect(abs(try #require(terra().corrispondente(di: m, su: sopra)?.spessore) - 0.4) < 0.001)
    let sud = nomi[0] == ["Sala"] ? 1 : 0, scarto = try #require(Sovrapposizione.scarto(terra(), da: sopra)), porta = terra().stanze[1].superfici[1].trasformata.origine
    p.wifi = [MisuraWifi(pianoID: id, stanzaID: terra().stanze[1].id, posizione: Punto(1, 1, 5), creata: .distantPast, ricezione: 1, invio: nil, ritardo: nil)]
    let prima = p, fatto = p.separa(m.id, spessore: 0.4, lato: sud, piano: id); #expect(fatto && scarto > 0.1)
    #expect(try #require(Sovrapposizione.scarto(terra(), da: sopra)) < 0.001 && terra().stanze[0] == prima.edifici[0].piani[0].stanze[0])
    #expect(abs(terra().stanze[1].superfici[1].trasformata.origine.z - porta.z - 0.4) < 1e-9 && abs(p.wifi![0].posizione.z - 5.4) < 1e-9)
    // Una stanza nuova ripresa vicino al muro non si fida della posizione della precedente; lontano sì.
    let nord = terra().stanze[0], spostata = terra().stanze[2]; let quanto = try #require(spostata.scostamento); #expect(nord.scostamento == nil && abs(abs(quanto.z) - 0.4) < 0.001)
    var nuova = nord; nuova.id = UUID(); #expect(nuova.oltreIlMuro(da: nord, in: terra().stanze) && !nuova.oltreIlMuro(da: nord, in: [nord]))
    Allineamento.sposta(&nuova, Punto(0, 0, -5)); #expect(!nuova.oltreIlMuro(da: nord, in: terra().stanze))
    // Una stanza provvisoria disegnata a cavallo del muro non blocca.
    var bozza = terra(), b = nord; b.id = UUID(); Allineamento.colloca(&b, Trasformata(x: 9, z: 2), come: .ipotizzato); bozza.stanze.append(b)
    let conBozza = bozza.muriMaestri.first { $0.ruolo == .portante }.flatMap(bozza.separazione); #expect(conBozza?.traverse == [])
    // Lo spessore ora si legge, e scriverne un altro corregge soltanto la differenza.
    let n = try #require(terra().muriMaestri.first { $0.ruolo == .portante }); #expect(abs(try #require(n.spessore) - 0.4) < 0.001)
    let ancora = p.separa(n.id, spessore: 0.6, lato: sud, piano: id), t = try #require(terra().muriMaestri.first { $0.ruolo == .portante })
    let largo = try #require(t.spessore); #expect(ancora && abs(largo - 0.6) < 0.001 && abs(p.wifi![0].posizione.z - 5.6) < 1e-9)
    // Anche con un muro spesso la proposta riconosce tutte e due le facce.
    #expect(terra().ruoliProposti.values.count { $0 == .portante } == t.facce.count)
    // Un muro perimetrale ha stanze da un lato solo.
    let bordo = try #require(terra().muriMaestri.first { $0.ruolo == .perimetrale }); #expect(terra().separazione(bordo) == nil)
}
