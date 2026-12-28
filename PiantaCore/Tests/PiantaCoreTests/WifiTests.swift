import Foundation
import Testing
@testable import PiantaCore

@Test func velocitaSenzaAvvioEConBlocco() {
    // 100 Mbit/s dopo un avvio lento: 12,5 MB al secondo.
    var c: [(t: Double, byte: Int)] = []
    for i in 1...30 { c.append((t: Double(i) / 10, byte: i <= 8 ? i * 1000 : 8000 + (i - 8) * 1_250_000)) }
    #expect(abs(MisuraWifi.velocita(c, fine: 3) - 100) < 1e-6)
    // Fermo per altri 2,2 secondi: la media si dimezza.
    #expect(abs(MisuraWifi.velocita(c, fine: 5.2) - 50) < 1e-6)
    #expect(MisuraWifi.velocita([], fine: 3) == 0)
    #expect(MisuraWifi.percentile([5, 1, 9, 3, 7], 0.5) == 5 && MisuraWifi.percentile([], 0.5) == nil)
}

@Test func wifiSeguelaStanzaENonSiCondivide() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], punto = Punto(1, 0, 1)
    let st = try #require(f.stanza(in: punto)); #expect(f.stanza(in: Punto(50, 0, 50)) == nil)
    p.wifi = [MisuraWifi(pianoID: f.id, stanzaID: st.id, posizione: punto, creata: Date(timeIntervalSince1970: 1), ricezione: 200, invio: 90, ritardo: 4)]
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    let copia = Scambio.copiaCondivisibile(p)
    let testo = String(decoding: try Formato.codifica(copia), as: UTF8.self)
    #expect(copia.wifi == nil && !testo.contains("ricezione"))
    #expect(try Scambio.unisci(copia, in: p).wifi == p.wifi)
    Allineamento.applica([st.id: Trasformata(x: 2, y: 0, z: 0)], piano: f.id, a: &p)
    #expect(p.wifi?[0].posizione == Punto(3, 0, 1))
    p.wifi?[0].ricezione = -1
    #expect(throws: ErrorePianta.self) { try Formato.valida(p) }
}

@Test func giudizioSulValorePeggiore() {
    func g(_ r: Double?, _ i: Double?, _ t: Double?) -> MisuraWifi.Giudizio { MisuraWifi(pianoID: UUID(), posizione: Punto(0, 0, 0), creata: .now, ricezione: r, invio: i, ritardo: t).giudizio }
    #expect(g(300, 100, 5) == .buono && g(300, 100, 45) == .medio && g(300, 4, 5) == .debole && g(nil, nil, nil) == .assente)
}

@Test func formato4SiApre() throws {
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(Dimostrativa.dueStanze())) as? [String: Any]); j["versione"] = 4
    let r = try Formato.decodifica(JSONSerialization.data(withJSONObject: j))
    #expect(r.versione == Proprieta.versioneCorrente && r.wifi == nil)
}

@Test func ancheSullaSogliaIlPuntoSegueUnaStanza() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], fuori = Punto(-1, 0, 1)
    #expect(f.stanza(in: fuori) == nil && f.stanza(vicina: fuori)?.id == f.stanze[0].id)
    p.wifi = [MisuraWifi(pianoID: f.id, stanzaID: f.stanza(vicina: fuori)?.id, posizione: fuori, creata: .now)]
    let t = Trasformata(x: 0, y: 0, z: 3)
    Allineamento.applica(Dictionary(uniqueKeysWithValues: f.stanze.map { ($0.id, t) }), piano: f.id, a: &p)
    #expect(p.wifi?[0].posizione == Punto(-1, 0, 4))
}

@Test func unaMisuraWifiNonCreaConflitti() throws {
    let a = Archivio(radice: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)); defer { try? FileManager.default.removeItem(at: a.radice) }
    var p = try a.salva(Dimostrativa.dueStanze()); var copia = Scambio.copiaCondivisibile(p); copia.nome = "Dal browser"
    p.wifi = [MisuraWifi(pianoID: p.edifici[0].piani[0].id, posizione: Punto(1, 0, 1), creata: Date(timeIntervalSince1970: 9), ricezione: 50, invio: 20, ritardo: 8)]
    try a.salvaWifi(p)
    let r = try Scambio.unisci(copia, in: a.apri(p.id))
    #expect(r.nome == "Dal browser" && r.wifi == p.wifi)
}

@Test func soloIndirizziDiCasa() {
    for s in ["computer", "computer.local", "192.168.1.20", "10.0.0.3", "172.20.1.1", "127.0.0.1", "fe80::1"] { #expect(MisuraWifi.indirizzoLocale(s)) }
    for s in ["", "8.8.8.8", "example.com", "172.40.1.1", "192.168.1", "2001:db8::1", "a b", "1234"] { #expect(!MisuraWifi.indirizzoLocale(s)) }
}

/// Camminata SIMULATA lungo X a 0,7 m/s, dieci campioni al secondo.
private func cammina(_ r: inout RaccoltaWifi, secondi: ClosedRange<Int>, mbit: Double, rete: RaccoltaWifi.Rete = .attiva, posizione: (Double) -> Punto? = { Punto($0 * 0.7, 0, 0) }) -> [RaccoltaWifi.Tratto] {
    var u: [RaccoltaWifi.Tratto] = []
    for i in (secondi.lowerBound * 10)...(secondi.upperBound * 10) { let t = Double(i) / 10; u += r.campione(t: t, byte: Int(t * mbit * 125_000), p: posizione(t), rete: rete) }
    return u
}

@Test func laCamminataDiventaPunti() {
    var r = RaccoltaWifi(); let u = cammina(&r, secondi: 0...20, mbit: 80)
    // 14 metri, un punto ogni 0,8 o poco più.
    #expect((14...17).contains(u.count) && u.allSatisfy { abs($0.ricezione! - 80) < 0.1 })
    #expect(abs(u[0].posizione.x - 0.42) < 0.05)
    // Da fermi non si accumulano punti.
    r = RaccoltaWifi(); let fermo = cammina(&r, secondi: 0...20, mbit: 80, posizione: { _ in Punto(1, 0, 1) }); #expect(fermo.isEmpty)
}

@Test func posizionePersaOCorrettaNonFaPunti() {
    var r = RaccoltaWifi(); let persa = cammina(&r, secondi: 0...5, mbit: 80, posizione: { _ in nil }); #expect(persa.isEmpty)
    // Un salto di 5 metri a metà: nessun punto nel mezzo.
    r = RaccoltaWifi(); let salto = cammina(&r, secondi: 0...10, mbit: 80, posizione: { Punto($0 * 0.7 + ($0 > 5 ? 5 : 0), 0, 0) })
    #expect(!salto.isEmpty && salto.allSatisfy { !(3.6...8.4).contains($0.posizione.x) })
}

@Test func ilSilenzioContaSoloSeIlComputerTorna() {
    var r = RaccoltaWifi(); _ = cammina(&r, secondi: 0...5, mbit: 80)
    let muti = cammina(&r, secondi: 6...10, mbit: 80, rete: .muta); #expect(muti.isEmpty && r.sospesi.count >= 2)
    let n = r.sospesi.count, dopo = cammina(&r, secondi: 11...14, mbit: 80)
    #expect(dopo.filter { $0.ricezione == 0 }.count == n && r.sospesi.isEmpty)
    // Collegato ma senza un byte: resta in sospeso, non diventa zero.
    let fermo = cammina(&r, secondi: 15...18, mbit: 0); #expect(fermo.allSatisfy { $0.ricezione != 0 } && !r.sospesi.isEmpty)
    let senza = cammina(&r, secondi: 19...24, mbit: 80, rete: .assente); #expect(!senza.isEmpty && senza.allSatisfy { $0.ricezione == nil })
}

@Test func dueToccOrientanoLaPianta() throws {
    let vera = Trasformata(x: 4, y: -2, z: 1).componi(Trasformata(rotazioneY: 1.1)), a = Punto(0.2, 1.4, 0.1), b = Punto(3.9, 1.4, 1.6)
    let t = try #require(Allineamento.daDuePunti(fotocamera: a, b, pianta: vera.applica(a), vera.applica(b)))
    let q = Punto(-3, 1.4, 5), x = t.applica(q), y = vera.applica(q)
    #expect(abs(x.x - y.x) < 1e-9 && abs(x.z - y.z) < 1e-9)
    #expect(Allineamento.daDuePunti(fotocamera: a, b, pianta: Punto(0, 0, 0), Punto(6, 0, 0)) == nil)
    #expect(Allineamento.daDuePunti(fotocamera: a, a, pianta: Punto(0, 0, 0), Punto(2, 0, 0)) == nil)
}

@Test func formato5SiApre() throws {
    var p = Dimostrativa.dueStanze(); p.wifi = [MisuraWifi(pianoID: p.edifici[0].piani[0].id, posizione: Punto(1, 0, 1), creata: Date(timeIntervalSince1970: 5), ricezione: 90, invio: 50, ritardo: 3)]
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(p)) as? [String: Any]); j["versione"] = 5
    let r = try Formato.decodifica(JSONSerialization.data(withJSONObject: j))
    #expect(r.versione == Proprieta.versioneCorrente && r.wifi == p.wifi && r.wifi?[0].percorsoID == nil)
}

@Test func unaStanzaProvvisoriaNonOrienta() {
    var s = Dimostrativa.dueStanze().stanze[0]; #expect(s.posata)
    Allineamento.colloca(&s, Trasformata(x: 1), come: .ipotizzato); #expect(!s.posata)
}

@Test func accessPointSeguelaStanzaENonSiCondivide() throws {
    var p = Dimostrativa.dueStanze(); let f = p.edifici[0].piani[0], st = f.stanze[0]
    p.accessPoint = [AccessPoint(pianoID: f.id, stanzaID: st.id, posizione: Punto(1, 0, 1), nome: "Salotto")]
    #expect(try Formato.decodifica(Formato.codifica(p)) == p)
    let copia = Scambio.copiaCondivisibile(p), testo = String(decoding: try Formato.codifica(copia), as: UTF8.self)
    #expect(copia.accessPoint == nil && !testo.contains("accessPoint"))
    #expect(try Scambio.unisci(copia, in: p).accessPoint == p.accessPoint)
    Allineamento.applica([st.id: Trasformata(x: 2)], piano: f.id, a: &p); #expect(p.accessPoint?[0].posizione == Punto(3, 0, 1))
    var j = try #require(JSONSerialization.jsonObject(with: Formato.codifica(copia)) as? [String: Any]); j["versione"] = 6
    let r = try Formato.decodifica(JSONSerialization.data(withJSONObject: j)); #expect(r.versione == Proprieta.versioneCorrente && r.accessPoint == nil)
}

@Test func riepilogoEConfronto() {
    let f = Dimostrativa.dueStanze().edifici[0].piani[0], s = f.stanze[0].id, a = UUID(), b = UUID()
    func m(_ v: [Double?], _ c: UUID, _ t: Double, _ p: Punto = Punto(1, 0, 1)) -> [MisuraWifi] { v.map { MisuraWifi(pianoID: f.id, stanzaID: s, posizione: p, creata: Date(timeIntervalSince1970: t), ricezione: $0, percorsoID: c) } }
    let prima = m([10, 20, 30, nil, 40, 25], a, 1), dopo = m([80, 90, 85, 60, 88], b, 2)
    let elenco = CamminataWifi.elenco(prima + dopo); #expect(elenco.map(\.id) == [b, a])
    // I punti sul terrazzo, a due metri dal muro, non contano per la stanza accanto; quelli sulla soglia sì.
    let x = RiepilogoWifi.perStanza(prima + m([1, 1, 1], a, 1, Punto(-2, 0, 1)), in: f)[s]!, y = RiepilogoWifi.perStanza(dopo, in: f)[s]!
    #expect(x.tipico == 22.5 && x.minimo == 0 && x.punti == 6 && x.giudizio == .debole)
    #expect(y.tipico == 85 && y.minimo == 60 && y.giudizio == .buono)
    #expect(RiepilogoWifi.perStanza(m([50], a, 1, Punto(-0.2, 0, 1)), in: f)[s]?.punti == 1)
    #expect(RiepilogoWifi.perStanza(m([nil, nil, 90], a, 1), in: f)[s]?.giudizio == .assente)
    #expect(RiepilogoWifi.esito(prima: x, dopo: y) == .migliore && RiepilogoWifi.esito(prima: y, dopo: x) == .peggiore)
    #expect(RiepilogoWifi.esito(prima: y, dopo: RiepilogoWifi(tipico: 92, minimo: 5, punti: 9, giudizio: .buono)) == .uguale)
    #expect(RiepilogoWifi.esito(prima: y, dopo: RiepilogoWifi(tipico: 5, minimo: 5, punti: 2, giudizio: .debole)) == .pochiPunti)
}

@Test func ilRipristinoTieneLaRete() {
    let vecchia = Dimostrativa.dueStanze(); var p = vecchia; let f = p.edifici[0].piani[0], st = f.stanze[0]
    let t = Trasformata(x: 3, y: 0, z: -1).componi(Trasformata(rotazioneY: 0.6)), q = t.inversa.applica(t.applica(Punto(1, 2, 3)))
    #expect(abs(q.x - 1) < 1e-9 && abs(q.y - 2) < 1e-9 && abs(q.z - 3) < 1e-9)
    p.accessPoint = [AccessPoint(pianoID: f.id, stanzaID: st.id, posizione: Punto(1, 0, 1), nome: "A")]
    p.wifi = [MisuraWifi(pianoID: f.id, stanzaID: st.id, posizione: Punto(2, 0, 1), creata: .now)]
    Allineamento.applica([st.id: t], piano: f.id, a: &p)
    let r = vecchia.conRete(di: p)
    #expect(hypot(r.accessPoint![0].posizione.x - 1, r.accessPoint![0].posizione.z - 1) < 1e-9 && hypot(r.wifi![0].posizione.x - 2, r.wifi![0].posizione.z - 1) < 1e-9)
    #expect(r.stanze == vecchia.stanze)
}
