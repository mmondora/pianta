import Foundation
import Testing
@testable import PiantaCore

@Test func oggettoSulMuroGiusto() {
    let f = Dimostrativa.dueStanze().edifici[0].piani[0]
    // Presa sul divisorio, x = 4: appartiene alla stanza da cui la si guarda.
    let p = Punto(4.02, 0.3, 1), a = f.appartenenza(p, visto: Punto(2, 1.4, 1)), b = f.appartenenza(p, visto: Punto(5.5, 1.4, 1))
    #expect(a.stanza?.nome == "Soggiorno" && a.muro != nil && b.stanza?.nome == "Camera")
    // Lampadario al centro: stanza sì, muro no.
    let l = f.appartenenza(Punto(2, 2.6, 1.5), visto: Punto(1, 1.4, 1)); #expect(l.stanza?.nome == "Soggiorno" && l.muro == nil)
    // Visto attraverso la porta: è della stanza in cui si trova, non di chi guarda.
    #expect(f.appartenenza(Punto(6.98, 1.1, 1.5), visto: Punto(2, 1.4, 1.5)).stanza?.nome == "Camera")
}

@Test func impiantiSeguonoLaStanzaENonSiCondividono() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], s = f.stanze[0]
    let i = Impianto(tipo: .presa, nota: "dietro il divano", creato: Date(timeIntervalSince1970: 1), pianoID: f.id, stanzaID: s.id, posizione: Punto(1, 0.3, 0))
    p.impianti = [i]
    #expect(abs(f.altezza(i) - 0.3) < 1e-9)
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    let copia = Scambio.copiaCondivisibile(p), testo = String(decoding: try Formato.codifica(copia), as: UTF8.self)
    #expect(copia.impianti == nil && !testo.contains("impianti") && !testo.contains("divano"))
    #expect(try Scambio.unisci(copia, in: p).impianti == [i])
    let vecchia = p
    Allineamento.applica([s.id: Trasformata(x: 2)], piano: f.id, a: &p); #expect(p.impianti?[0].posizione == Punto(3, 0.3, 0))
    #expect(vecchia.conRete(di: p).impianti == [i])
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(copia)) as? [String: Any]); j["versione"] = 8
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.impianti == nil)
}

@Test func oggettiViciniEFuoriDalleStanze() {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], s = f.stanze[0], c = f.stanze[1]
    func o(_ x: Double, stanza: UUID?) -> Impianto { Impianto(tipo: .presa, creato: .distantPast, pianoID: f.id, stanzaID: stanza, riferimentoID: s.id, posizione: Punto(x, 0.3, 0)) }
    let a = o(1, stanza: s.id), b = o(1.05, stanza: s.id), lontano = o(1.4, stanza: s.id), oltreMuro = o(1.05, stanza: c.id), fuori = o(-3, stanza: nil)
    #expect(Piano.vicini(a: a, fra: [a, lontano, oltreMuro, b]) == [b])
    // Fuori dalle stanze l'oggetto non ne prende una a caso, ma segue quella usata per orientarsi.
    p.impianti = [fuori, oltreMuro]
    Allineamento.applica([s.id: Trasformata(x: 2)], piano: f.id, a: &p)
    #expect(p.impianti?[0].posizione.x == -1 && p.impianti?[0].stanzaID == nil && p.impianti?[1].posizione.x == 1.05)
}

@Test func R40_ilPavimentoSiTrovaAncheDaSeduti() {
    // Riconosciuto come pavimento: vale a qualunque altezza si tenga il telefono, e vince su tavoli e divani.
    func q(_ y: Double, _ c: [(quota: Double, area: Double)], _ s: Double?) -> Double? { Pavimento.quota(telefono: y, certe: c, sotto: s)?.quota }
    #expect(q(0.7, [(0, 3)], 0.45) == 0 && q(1.5, [(0, 6), (0.4, 0.5)], 0.5) == 0)
    // Non riconosciuto: solo se lontano come di solito, e resta incerto, perché può essere un letto.
    #expect(q(1.5, [], 0) == 0 && q(0.9, [], 0.45) == nil && q(1.5, [(-2, 9)], nil) == nil)
    #expect(Pavimento.quota(telefono: 1.5, certe: [], sotto: 0.5)?.certa == false)
}

@Test func R41_unOggettoSiSegnaSullaPianta() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], s = f.stanze[0], c = f.stanze[1], ora = Date(timeIntervalSince1970: 9)
    let i = try #require(f.impianto(sullaPianta: Punto(3.8, 0, 1), stanza: s.id, adesso: ora)), oltre = try #require(f.impianto(sullaPianta: Punto(3.8, 0, 1), stanza: c.id, adesso: ora))
    // Vicino al muro sta sul muro; il divisorio è della stanza che si sta guardando.
    #expect(abs(i.posizione.x - 4) < 1e-9 && i.stanzaID == s.id && s.superfici.contains { $0.id == i.superficieID } && oltre.stanzaID == c.id && abs(oltre.posizione.x - 4) < 1e-9)
    // L'altezza è quella abituale e cambia con il tipo; lontano dai muri un punto luce sta al soffitto.
    #expect(abs(f.altezza(f.con(.interruttore, i)) - 1.1) < 1e-9 && abs(f.altezza(f.con(.presa, i)) - 0.3) < 1e-9)
    let centro = try #require(f.impianto(sullaPianta: Punto(2, 0, 1.5), stanza: s.id, adesso: ora)); #expect(centro.superficieID == nil && f.altezza(f.con(.puntoLuce, centro)) > 2.3)
    #expect(f.impianto(sullaPianta: Punto(2, 0, -5), stanza: s.id, adesso: ora) == nil)
    // Un'altezza misurata non cambia cambiando tipo.
    var m = f.con(.presa, i); m.altezzaTipica = nil; m.posizione.y = 0.42; #expect(f.con(.interruttore, m).posizione.y == 0.42)
    p.impianti = [f.con(.interruttore, i)]; #expect(try Formato.decodifica(Formato.codifica(p)) == p && p.impianti?[0].indicato == true)
    // Prima della versione 21 non si sapeva: assente.
    p.impianti = [Impianto(tipo: .presa, creato: ora, pianoID: f.id, stanzaID: s.id, posizione: Punto(1, 0.3, 0))]
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any]); j["versione"] = 20
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.impianti?[0].altezzaTipica == nil && v.impianti?[0].indicato == nil)
}

@Test func R41_corridoiEStanzeSenzaPavimento() throws {
    let ora = Date(timeIntervalSince1970: 9)
    func muro(_ a: Punto, _ b: Punto) -> Superficie {
        let t = Trasformata(rotazioneY: -atan2(b.z - a.z, b.x - a.x), x: (a.x + b.x) / 2, y: 1.35, z: (a.z + b.z) / 2)
        return Superficie(tipo: .muro, larghezza: hypot(b.x - a.x, b.z - a.z), altezza: 2.7, trasformata: t)
    }
    let c = [Punto(0, 0, 0), Punto(5, 0, 0), Punto(5, 0, 0.8), Punto(0, 0, 0.8)], muri = c.indices.map { muro(c[$0], c[($0 + 1) % 4]) }
    let corridoio = Stanza(nome: "Corridoio", acquisita: ora, superfici: muri + [.pavimento(c, provenienza: .osservato)]), senza = Stanza(nome: "Senza", acquisita: ora, superfici: muri)
    let g = Piano(nome: "", indice: 0, quota: 0, stanze: [corridoio, senza])
    // Nel mezzo di un corridoio stretto la luce sta al soffitto; vicino al muro, sul muro.
    let luce = g.con(.puntoLuce, try #require(g.impianto(sullaPianta: Punto(2, 0, 0.4), stanza: corridoio.id, adesso: ora)))
    #expect(luce.superficieID == nil && abs(luce.posizione.y - 2.7) < 1e-9 && luce.posizione.z == 0.4)
    #expect(g.impianto(sullaPianta: Punto(2, 0, 0.1), stanza: corridoio.id, adesso: ora)?.superficieID == muri[0].id)
    // Senza pavimento rilevato il centro è comunque dentro.
    #expect(g.impianto(sullaPianta: Punto(2, 0, 0.4), stanza: senza.id, adesso: ora) != nil)
    #expect(g.impianto(sullaPianta: Punto(2, 0, 3), stanza: senza.id, adesso: ora) == nil)
}

@Test func R40_ciòCheEraIndicatoDiventaMisurato() throws {
    let f = Dimostrativa.dueStanze().edifici[0].piani[0], s = f.stanze[0], ora = Date(timeIntervalSince1970: 9)
    var v = f.con(.presa, try #require(f.impianto(sullaPianta: Punto(1, 0, 0.1), stanza: s.id, adesso: ora))); v.nota = "forno"
    let m = Impianto(tipo: .altro, creato: ora, pianoID: f.id, stanzaID: s.id, posizione: Punto(1.2, 1.12, 0.01))
    // Si riconosce anche se l'altezza abituale è lontana da quella vera, e prende la misura tenendo ciò che si sa.
    #expect(Piano.vicini(a: m, fra: [v]) == [v])
    let r = v.misurato(da: m)
    #expect(r.id == v.id && r.tipo == .presa && r.nota == "forno" && r.posizione == m.posizione && r.indicato == nil && r.altezzaTipica == nil)
    // Una misura già presa non si tocca, e a quote diverse sono due oggetti.
    let bassa = Impianto(tipo: .presa, creato: ora, pianoID: f.id, stanzaID: s.id, posizione: Punto(1.2, 0.3, 0))
    #expect(r.misurato(da: v) == r && Piano.vicini(a: m, fra: [bassa]).isEmpty)
}

@Test func R55_ilCaloreSiCollocaConIlSuoTipo() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], s = f.stanze[0], ora = Date(timeIntervalSince1970: 9)
    // Ogni tipo sta in un gruppo solo; chi produce il calore è distinto da chi lo porta nelle stanze.
    #expect(Impianto.Tipo.Gruppo.allCases.flatMap(\.tipi).count == Impianto.Tipo.allCases.count)
    #expect(Impianto.Tipo.caldaia.gruppo == .fonti && Impianto.Tipo.termosifone.gruppo == .scaldano && Impianto.Tipo.termostato.gruppo == .oggetti)
    let i = try #require(f.impianto(sullaPianta: Punto(3.8, 0, 1), stanza: s.id, adesso: ora)); #expect(i.superficieID != nil)
    let stufa = f.con(.stufa, energia: .pellet, i); #expect(stufa.cosa == "Stufa a pellet" && stufa.superficieID == i.superficieID)
    // Non saperlo è una risposta: resta assente. Un'energia impossibile per quel tipo non si annota, e cambiando tipo non resta quella di prima.
    #expect(f.con(.stufa, i).cosa == "Stufa" && f.con(.termosifone, energia: .gas, i).energia == nil && f.con(.presa, stufa).energia == nil)
    #expect(f.con(.scaldabagno, energia: .elettrica, i).cosa == "Scaldabagno elettrico")
    // Il riscaldamento a pavimento sta nel pavimento, non sul muro toccato.
    let terra = f.con(.pavimentoRadiante, i); #expect(terra.superficieID == nil && abs(f.altezza(terra)) < 1e-9)
    p.impianti = [stufa]; #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    #expect(Scambio.copiaCondivisibile(p).impianti == nil)
    // Prima della versione 23 l'energia non c'era.
    p.impianti = [f.con(.termosifone, i)]
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any]); j["versione"] = 22
    let v = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(v.versione == Proprieta.versioneCorrente && v.impianti?[0].energia == nil && v.impianti?[0].tipo == .termosifone)
}
