import Foundation
import Testing
@testable import PiantaCore

private let ora = Date(timeIntervalSince1970: 1_700_000_000), lat = 41.9, lon = 12.5
private let sonda = Abbinamento(id: "abc", nome: "Netatmo di prova")

@Test func R36_ingrandireIlDisegnoNonCambiaLaCasa() throws {
    var p = Dimostrativa.casaGrande(); let casa = p.edifici, f = try #require(p.pianoDelSito), c = try #require(Allineamento.centro(f.interne)), r = Reticolo(latitudine: lat, longitudine: lon)
    let messa = p.colloca(latitudine: lat, longitudine: lon, gradi: 0, scala: 1.2, adesso: ora); #expect(messa && p.sito?.scala == 1.2)
    let vera = try #require(p.georeferenza), grande = try #require(p.georeferenzaDisegnata), q = Punto(c.x + 5, 0, c.z)
    #expect(abs(vera.metri(q, da: r).x - 5) < 1e-4 && abs(grande.metri(q, da: r).x - 6) < 1e-4 && abs(grande.metri(c, da: r).x) < 1e-6)
    // Misure, piani e file esportati restano quelli veri.
    var senza = p; senza.sito?.scala = nil
    #expect(p.edifici == casa && Cartografia.kml(p) == Cartografia.kml(senza))
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    // In giardino il terreno del disegno è rimpicciolito; vicino ai muri e nelle stanze no.
    #expect(f.sulTerreno(Punto(-6, 0, -6)) && !f.sulTerreno(Punto(-0.3, 0, 2)) && !f.sulTerreno(Punto(1, 0, 1)) && !f.sulTerreno(Punto(15, 0, 2)))
    // A misura vera non si scrive nulla; una grandezza impossibile non si accetta.
    let ancora = p.colloca(latitudine: lat, longitudine: lon, gradi: 0, adesso: ora); #expect(ancora && p.sito?.scala == nil)
    p.sito?.scala = 9; #expect(throws: (any Error).self) { try Formato.valida(p) }
}

@Test func R38_unOggettoMessoIn3DStaNellaSuaStanza() throws {
    let p = Dimostrativa.casaGrande(), f = p.edifici[0].piani[1], s = f.stanze[0], q = Punto(3.2, 1.2, 1.5)
    // Sul divisorio è della stanza da cui lo si guarda.
    let a = try #require(p.impianto(.sensore, in: q, visto: Punto(2.9, 1.2, 1.5), piano: f.id, adesso: ora)), b = try #require(p.impianto(.sensore, in: q, visto: Punto(3.5, 1.2, 1.5), piano: f.id, adesso: ora))
    #expect(a.stanzaID == s.id && a.superficieID != nil && b.stanzaID != nil && b.stanzaID != s.id && abs(f.altezza(a) - 1.2) < 1e-9)
    // In giardino non ha stanza, ma segue la casa se si sposta.
    let g = try #require(p.impianto(.sensore, in: Punto(-6, 0, -6), visto: Punto(-6, 1, -6), piano: f.id, adesso: ora)); #expect(g.stanzaID == nil && g.segue != nil)
    // Una stanza dalla posizione incerta non trascina con sé la sonda, anche se è la più grande.
    var dubbia = p; let grande = try #require(Allineamento.riferimento(f.stanze)), k0 = try #require(f.stanze.firstIndex { $0.id == grande.id })
    for n in dubbia.edifici[0].piani[1].stanze[k0].superfici.indices { dubbia.edifici[0].piani[1].stanze[k0].superfici[n].provenienza = .ipotizzato }
    #expect(!dubbia.edifici[0].piani[1].stanze[k0].posata && dubbia.impianto(.sensore, in: Punto(-6, 0, -6), visto: Punto(-6, 1, -6), piano: f.id, adesso: ora)?.segue != grande.id)
    // Segnato con la fotocamera sta sul foglio del muro: in 3D si disegna sulla faccia della sua stanza, da una parte o dall'altra.
    #expect(abs(f.davanti(a).x - 3.14) < 1e-9 && abs(f.davanti(b).x - 3.26) < 1e-9 && f.davanti(a).z == a.posizione.z && f.davanti(g) == g.posizione)
    // Se la vista mostra i piani già allineati, il punto torna nelle coordinate del rilievo.
    var storta = p; let t = Trasformata(rotazioneY: 0.4, x: 2, z: -1), id = p.edifici[0].piani[2].id
    Allineamento.applica(Dictionary(uniqueKeysWithValues: p.edifici[0].piani[2].stanze.map { ($0.id, t) }), piano: id, a: &storta)
    let m = storta.mossa(di: id, verso: p), k = m.applica(t.applica(q)); #expect(hypot(k.x - q.x, k.z - q.z) < 1e-6 && p.mossa(di: f.id, verso: p) == .identita)
}

@Test func R39_lAbbinamentoRestaSulTelefonoEArrivaNelDiorama() throws {
    var p = Dimostrativa.casaGrande(); let f = p.edifici[0].piani[1]
    let i = try #require(p.impianto(.sensore, casa: sonda, in: Punto(1, 1.1, 1), visto: Punto(1, 1.4, 1), piano: f.id, adesso: ora)), solo = try #require(p.impianto(.presa, in: Punto(2, 0.3, 1), visto: Punto(2, 1, 1), piano: f.id, adesso: ora))
    p.impianti = [i, solo]; #expect(i.titolo == "Netatmo di prova" && solo.titolo == "Presa")
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    let testo = String(decoding: try Formato.codifica(Scambio.copiaCondivisibile(p)), as: UTF8.self); #expect(!testo.contains("Netatmo") && !testo.contains("abc"))
    // Nel diorama c'è solo ciò che è abbinato, dentro la sua stanza.
    let d = try #require(p.diorama), livello = try #require(d.piani.first { $0.nome == "Piano terra" }), s = try #require(livello.strumenti)
    let c = try #require(livello.stanze.first { $0.id == i.stanzaID }).contorni[0]
    #expect(s.count == 1 && s[0].dispositivo == "abc" && s[0].h == 1.1 && c.map { $0[0] }.min()! < s[0].x && s[0].x < c.map { $0[0] }.max()! && c.map { $0[1] }.min()! < s[0].y && s[0].y < c.map { $0[1] }.max()!)
    // Eliminato e recuperato, l'abbinamento torna.
    var senza = p; senza.impianti = nil; let e = try #require(Eliminato(da: p, a: senza, quando: ora)); _ = senza.recupera(e); #expect(senza.impianti == p.impianti)
}

@Test func R39_lElencoProponePrimaLaStanzaELeSonde() throws {
    let d = [CasaConnessa.Dispositivo(id: "1", nome: "Luce", area: "Cucina", classi: ["light"]), .init(id: "2", nome: "Sonda", area: "Ufficio", classi: ["temperature", "humidity"]), .init(id: "3", nome: "Àncora", area: "Garage", classi: ["temperature"]), .init(id: "4", nome: "Bagno", classi: ["climate", "temperature"]), .init(id: "5", nome: "Aaa computer", classi: ["rete"])]
    let c = CasaConnessa(creato: ora, dispositivi: d)
    for k in ["cover", "lock", "fan", "vacuum"] { #expect(CasaConnessa.Dispositivo(id: k, nome: k, classi: [k]).tipo == .altro) }
    func q(_ g: [CasaConnessa.Gruppo]) -> [String] { g.flatMap(\.dispositivi).map(\.id) }
    // I computer in rete per ultimi; la stanza prima di tutto; si cerca con le parole di ciò che misura.
    #expect(c.gruppi().last?.dispositivi.map(\.id) == ["5"] && c.gruppi(nome: "ufficio").first == .init(nome: CasaConnessa.inStanza, dispositivi: [d[1]]))
    #expect(q(c.gruppi(cerca: "temp gar")) == ["3"] && q(c.gruppi(cerca: "ancora")) == ["3"] && Set(q(c.gruppi())) == ["1", "2", "3", "4", "5"])
    #expect(CasaConnessa.Dispositivo(id: "p", nome: "Uscita", modello: "Shelly Plug S", classi: ["power", "switch"]).tipo == .presa)
    #expect(d.map(\.tipo) == [.puntoLuce, .sensore, .sensore, .termostato, .rete] && d[1].misure == "temperatura, umidità")
    let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970
    #expect(CasaConnessa.leggi(try e.encode(c)) == c && CasaConnessa.leggi(Data("{}".utf8)) == nil)
}

@Test func R43_ilDispositivoSiRiconosce() throws {
    // Come lo scrive il Mac: i campi in più sono facoltativi, un elenco vecchio si legge lo stesso.
    let living = UUID(), json = """
    {"versione":1,"creato":1,"dispositivi":[
      {"id":"r","nome":"Netatmo","area":null,"modello":null,"classi":["rete"],"cosa":"Computer o apparecchio in rete","gruppo":"Computer e apparecchi in rete"},
      {"id":"s","nome":"Soggiorno","area":"Soggiorno","piano":"P1","modello":"NAMain","marca":"Netatmo","classi":["temperature"],"cosa":"Stazione meteo, unità interna","gruppo":"Sonde e meteo","fa":"Misura temperatura","adesso":"20,0°","stanze":["\(living.uuidString)"]},
      {"id":"l","nome":"Luce A","alias":"Luce ripostiglio","area":"Ripostiglio","modello":null,"classi":["switch"],"gruppo":"Luci e interruttori"},
      {"id":"p","nome":"Presa lavatrice","area":null,"modello":null,"classi":["switch","power"],"gruppo":"Prese comandate"},
      {"id":"v","nome":"Vecchio","area":null,"modello":null,"classi":["humidity"]}]}
    """
    let c = try #require(CasaConnessa.leggi(Data(json.utf8)))
    // Cercando «netatmo» la stazione vera viene prima della sua presenza in rete, e nella sua stanza è la prima anche se lì ha un altro nome.
    #expect(c.gruppi(cerca: "netatmo").flatMap(\.dispositivi).map(\.id) == ["s", "r"] && c.gruppi(cerca: "ripostiglio").flatMap(\.dispositivi).map(\.id) == ["l"])
    #expect(c.gruppi(stanza: living, nome: "Living").first?.dispositivi.map(\.id) == ["s"] && c.gruppi(stanza: UUID(), nome: "Soggiorno").first?.nome != CasaConnessa.inStanza)
    // La riga mostra il nome del rilievo: si cerca anche con quello. Una stanza ripresa ha un altro identificatore: torna a valere il nome dell'area.
    #expect(c.gruppi(cerca: "living", note: [living: "Living, P1"]).flatMap(\.dispositivi).map(\.id) == ["s"])
    let nuova = UUID(), altra = UUID(), s = c.dispositivi[1]
    #expect(c.gruppi(stanza: nuova, nome: "Soggiorno", note: [nuova: "Soggiorno, P1"]).first?.dispositivi.map(\.id) == ["s"] && !s.altrove(da: nuova, note: [nuova: "Soggiorno, P1"]))
    #expect(s.altrove(da: altra, note: [altra: "Bagno, P1", living: "Living, P1"]) && !s.altrove(da: living, note: [living: "Living, P1"]) && !s.altrove(da: nil, note: [living: "Living, P1"]))
    // Stesso nome su un altro piano, secondo il Mac: non è questa.
    var k = CasaConnessa.Dispositivo(id: "k", nome: "Luce", area: "Bagno", classi: ["light"]); k.stanze = []
    #expect(CasaConnessa(creato: ora, dispositivi: [k]).gruppi(stanza: altra, nome: "Bagno", note: [altra: "Bagno, P1"]).first?.nome == "Luci e interruttori")
    // Un contatore è un «sensore», ma chi segna una sonda vuole prima le sonde.
    let m = CasaConnessa(creato: ora, dispositivi: [{ var d = CasaConnessa.Dispositivo(id: "e", nome: "Lavatrice", classi: ["energy", "switch"]); d.gruppo = "Elettrodomestici"; return d }(), s])
    #expect(m.gruppi(tipo: .sensore).first?.nome == "Sonde e meteo" && m.gruppi(tipo: .interruttore).first?.nome == "Sonde e meteo")
    // Se si sta segnando una presa, le prese vengono prima.
    #expect(c.gruppi(tipo: .presa).first?.nome == "Prese comandate" && c.dispositivi[3].tipo == .presa && c.dispositivi[4].famiglia == "Sonde e meteo")
}
