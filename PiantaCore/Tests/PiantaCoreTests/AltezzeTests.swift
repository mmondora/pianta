import Foundation
import Testing
@testable import PiantaCore

private func circa(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
/// Pavimento e pareti alte 2,7 m, alla quota indicata.
private func piano(_ nome: String, _ i: Int, _ y: Double) -> Piano {
    var s = Dimostrativa.dueStanze().stanze[0]; s.nome = nome; s.id = UUID()
    Allineamento.colloca(&s, Trasformata(y: y))
    return Piano(nome: nome, indice: i, quota: Allineamento.quota(s)!, stanze: [s])
}
private func casa(_ f: [Piano]) -> Proprieta { Proprieta(nome: "x", modificata: .distantPast, edifici: [Edificio(nome: "e", piani: f)]) }
private func alte(_ f: Piano) -> Double { f.stanze[0].superfici.filter { $0.tipo == .muro }.map(\.altezza).max()! }
private func voci(_ p: Proprieta, _ i: Int) -> [Mancanza] { p.mancanze(su: p.edifici[0].piani[i].id).filter { $0.tipo == .altezza } }

@Test func R24_iPianiNonSiSovrappongonoInAltezza() throws {
    let h = alte(piano("a", 0, 0))
    #expect(voci(casa([piano("Terra", 0, 0), piano("Primo", 1, h)]), 0).isEmpty)
    #expect(voci(casa([piano("Terra", 0, 0), piano("Primo", 1, h - 0.05)]), 0).isEmpty)
    var p = casa([piano("Primo", 1, 0.4), piano("Terra", 0, 0), piano("Cantina", -1, -h)]); let prima = p
    // Si vede da entrambi i piani, non dal terzo.
    #expect(voci(p, 0).count == 1 && voci(p, 1).count == 1 && voci(p, 2).isEmpty)
    let c = try #require(voci(p, 0).first?.contrasto); #expect(c.rimedio == .allontana(h - 0.4) && c.scale.isEmpty)
    let ok = p.applica(c), f = p.edifici[0].piani
    #expect(ok && voci(p, 0).isEmpty && voci(p, 2).isEmpty && f[0] == prima.edifici[0].piani[0])
    // Scende anche ciò che sta sotto; provenienza e pianta non cambiano.
    #expect(circa(f[1].quota, 0.4 - h) && circa(f[2].quota, 0.4 - 2 * h))
    #expect(f[1].stanze[0].superfici.map(\.provenienza) == prima.edifici[0].piani[1].stanze[0].superfici.map(\.provenienza))
}

@Test func R24_unPianoAggiuntoInMezzoSiSegnala() throws {
    // Il piano più basso è stato messo sotto quello più alto quando quello di mezzo non c'era ancora.
    let h = alte(piano("a", 0, 0))
    var p = casa([piano("Cantina", -2, -h - 0.4), piano("Terra", -1, -h), piano("Primo", 0, 0)])
    var s = Scala(creata: .distantPast, bassoID: p.edifici[0].piani[0].id, altoID: p.edifici[0].piani[1].id); s.gradini = 17; s.alzata = 0.2; p.scale = [s]
    let c = try #require(voci(p, 1).first?.contrasto)
    #expect(c.rimedio == .scala(s) && c.pareti == h && circa(c.scale[0], 3.4) && circa(c.distanza, 0.4))
    p.applica(c); let f = p.edifici[0].piani
    #expect(circa(f[1].quota - f[0].quota, 3.4) && circa(f[2].quota - f[1].quota, h) && voci(p, 0).isEmpty && voci(p, 1).isEmpty)
}

@Test func R24_laScalaTroppoCortaSiRicontrolla() throws {
    let h = alte(piano("a", 0, 0))
    var p = casa([piano("Terra", 0, 0), piano("Primo", 1, h)])
    var s = Scala(creata: .distantPast, bassoID: p.edifici[0].piani[0].id, altoID: p.edifici[0].piani[1].id); s.gradini = 10; s.alzata = 0.17; p.scale = [s]
    let c = try #require(voci(p, 0).first?.contrasto), prima = p, ok = p.applica(c)
    #expect(c.rimedio == .controlla && !ok && p == prima)
    // Lo stesso se il dislivello sbagliato era già stato applicato.
    p.applicaDislivello(s); #expect(voci(p, 0).first?.contrasto?.rimedio == .controlla)
    // Solo la scala non torna: il solaio non era misurato.
    s.gradini = 17; s.alzata = 0.18; var q = prima; q.scale = [s]
    #expect(voci(q, 0).first?.contrasto?.rimedio == .scala(s) && voci(q, 0).first?.contrasto?.pareti == nil)
}

@Test func R25_ilNordDeiPianiDeveConcordare() {
    var p = casa([piano("Terra", 0, 0), piano("Primo", 1, 3), piano("Secondo", 2, 6)]); let f = p.edifici[0].piani
    func l(_ i: Int, _ az: Double, _ m: LetturaNord.Modo = .bussola) -> LetturaNord { LetturaNord(stanzaID: f[i].stanze[0].id, verso: Punto(0, 0, -1), azimut: az, errore: 10, creata: .distantPast, modo: m) }
    func voce(_ i: Int) -> String? { p.mancanze(su: f[i].id).first { $0.tipo == .nordPiani }?.dettaglio }
    p.nord = [l(0, 350, .aMano), l(1, 80)]
    // Anche a cavallo dello zero; il piano senza letture sue non ha nulla da confrontare.
    #expect(voce(0) == "differisce di 90° da quello di Primo" && voce(1) == "differisce di 90° da quello di Terra" && voce(2) == nil)
    p.nord = [l(0, 60), l(1, 77)]; #expect(voce(0) == nil && voce(1) == nil)
}

/// Un rettangolo con pavimento a quota y e pareti alte h.
private func locale(_ n: String, _ x0: Double, _ x1: Double, y: Double, h: Double = 2.7, aperto: Bool = false) -> Stanza {
    func m(_ x: Double, _ z: Double, _ l: Double, _ g: Double) -> Superficie { Superficie(tipo: .muro, larghezza: l, altezza: h, trasformata: .init(rotazioneY: g, x: x, y: y + h / 2, z: z), affidabilita: .alta) }
    var s = Stanza(nome: n, acquisita: .distantPast, superfici: [m((x0 + x1) / 2, 0, x1 - x0, 0), m((x0 + x1) / 2, 4, x1 - x0, 0), m(x0, 2, 4, .pi / 2), m(x1, 2, 4, .pi / 2),
        Superficie.pavimento([Punto(x0, y, 0), Punto(x1, y, 0), Punto(x1, y, 4), Punto(x0, y, 4)], provenienza: .osservato)])
    s.esterna = aperto ? true : nil; return s
}
private func due(_ sotto: [Stanza], _ sopra: [Stanza]) -> Proprieta {
    casa([Piano(nome: "T", indice: 0, quota: 0, stanze: sotto), Piano(nome: "P", indice: 1, quota: Allineamento.riferimento(sopra).flatMap(Allineamento.quota)!, stanze: sopra)])
}
private func scala(_ p: Proprieta, _ n: Int, _ a: Double, da: Stanza? = nil) -> Scala {
    var s = Scala(creata: .distantPast, bassoID: p.edifici[0].piani[0].id, altoID: p.edifici[0].piani[1].id); s.gradini = n; s.alzata = a
    if let da { s.partenza = Scala.Capo(a: Punto(1, 0, 1), b: Punto(2, 0, 1), verso: Punto(0, 0, 1), stanzaID: da.id) }
    return s
}

@Test func R24_pianiSfalsatiEDoppieAltezzeSonoNormali() {
    // Affiancati a mezzo piano di distanza; poi una camera sopra la cucina, accanto a un soggiorno a doppia altezza.
    for (p0, n) in [(due([locale("a", 0, 6, y: 0)], [locale("b", 6.2, 11, y: 1.36)]), 8), (due([locale("sogg", 0, 6, y: 0, h: 5.6), locale("cucina", 6.1, 10, y: 0)], [locale("camera", 6.1, 10, y: 3)]), 15)] {
        var p = p0; #expect(voci(p, 0).isEmpty)
        p.scale = [scala(p, n, n == 8 ? 0.17 : 0.2)]; #expect(voci(p, 0).isEmpty && voci(p, 1).isEmpty)
    }
}

@Test func R24_leParetiDelVanoScalaAttraversanoIlSolaio() {
    var vano = locale("vano", 0, 6, y: 0, h: 5.4); vano.oggetti = [Oggetto(categoria: "scala", dimensioni: Punto(1, 1.35, 2.5), trasformata: .init(x: 2, y: 0.7, z: 2))]
    let p = due([vano], [locale("b", 0, 6, y: 2.7)]); #expect(voci(p, 0).isEmpty)
    // Senza rampa riconosciuta basta che la scala parta da lì.
    vano.oggetti = []; var q = due([vano], [locale("b", 0, 6, y: 2.7)]); #expect(voci(q, 0).count == 1)
    q.scale = [scala(q, 0, 0, da: vano)]; q.scale![0].gradini = nil; q.scale![0].alzata = nil; #expect(voci(q, 0).isEmpty)
    // Una rampa in una stanza normale non nasconde una vera sovrapposizione, né fa accettare una scala troppo corta.
    var stanza = locale("s", 0, 6, y: 0); stanza.oggetti = [Oggetto(categoria: "scala", dimensioni: Punto(1.2, 3.5, 0.3), trasformata: .init(x: 2, y: 0.7, z: 2))]
    #expect(voci(due([stanza, locale("c", 6.1, 9, y: 0)], [locale("b", 0, 6, y: 1.5)]), 0).count == 1)
    var corta = due([stanza, locale("c", 6.1, 9, y: 0)], [locale("b", 0, 6, y: 2.7)]); corta.scale = [scala(corta, 10, 0.17)]
    #expect(voci(corta, 0).first?.contrasto?.rimedio == .controlla)
}

@Test func R24_ilPianerottoloNonÈIlPavimento() {
    // Il vano ripreso al piano di sopra ha per pavimento il pianerottolo intermedio.
    var vano = locale("vano", 6.1, 9, y: 1.36, h: 4); vano.oggetti = [Oggetto(categoria: "scala", dimensioni: Punto(1, 1.36, 2.5), trasformata: .init(x: 7, y: 2, z: 2))]
    var p = due([locale("a", 0, 9, y: 0)], [locale("corridoio", 0, 6, y: 2.72), vano]); var s = scala(p, 16, 0.17)
    s.arrivo = Scala.Capo(a: Punto(7, 2.72, 1), b: Punto(8, 2.72, 1), verso: Punto(0, 0, 1), stanzaID: vano.id); p.scale = [s]
    #expect(circa(p.correzione(s)!, 0) && voci(p, 0).isEmpty && voci(p, 1).isEmpty)
}

@Test func R24_scaleInDisaccordoNonPropongonoNulla() {
    var p = due([locale("a", 0, 6, y: 0)], [locale("b", 0, 6, y: 3)]); p.scale = [scala(p, 15, 0.2), scala(p, 16, 0.2)]
    let c = voci(p, 0).first?.contrasto
    #expect(c?.rimedio == .controlla && c?.scale.count == 2 && c?.descrizione.contains("le scale danno 3,00 e 3,20 m") == true)
    p.scale = [scala(p, 15, 0.2), scala(p, 15, 0.202)]; #expect(voci(p, 0).isEmpty)
    // Una scala giusta che scavalca il piano di mezzo: allontanare i piani la smentirebbe.
    p = casa([Piano(nome: "C", indice: -1, quota: -3, stanze: [locale("c", 0, 6, y: -3)]), Piano(nome: "T", indice: 0, quota: 2, stanze: [locale("t", 0, 6, y: 2)]), Piano(nome: "P", indice: 1, quota: 3, stanze: [locale("p", 0, 6, y: 3)])])
    var s = scala(p, 30, 0.2); s.altoID = p.edifici[0].piani[2].id; p.scale = [s]
    #expect(voci(p, 1).map(\.contrasto?.rimedio) == [.controlla])
}

@Test func R24_contaLaStanzaDaCuiParteLaScala() throws {
    // La scala parte da una stanza rialzata: 2,52 m bastano, perché dal pavimento di sotto sono 3,02.
    let rialzata = locale("r", 6.1, 8, y: 0.5, h: 2.2)
    var p = due([locale("a", 0, 6, y: 0), rialzata], [locale("b", 0, 6, y: 2.4)]); p.scale = [scala(p, 14, 0.18, da: rialzata)]
    let c = try #require(voci(p, 0).first?.contrasto); #expect(c.rimedio == .scala(p.scale![0]))
    p.applica(c); #expect(voci(p, 0).isEmpty && circa(p.edifici[0].piani[1].quota, 3.02))
    // La scala torna con la stanza d'arrivo rialzata, ma il resto del piano è troppo basso: niente frasi sui gradini sbagliati.
    let su = locale("t", 7, 9, y: 2.9)
    p = due([locale("a", 0, 6, y: 0)], [locale("b", 0, 6, y: 2.4), su]); var s = scala(p, 10, 0.29); s.arrivo = Scala.Capo(a: Punto(7, 2.9, 1), b: Punto(8, 2.9, 1), verso: Punto(0, 0, 1), stanzaID: su.id); p.scale = [s]
    #expect(voci(p, 0).first?.contrasto?.rimedio == .controlla)
}

@Test func R24_ilPianoSiMuoveConTuttoCiòCheContiene() throws {
    var p = due([locale("a", 0, 6, y: 0)], [locale("b", 0, 6, y: 0.4)]); let f = p.edifici[0].piani
    p.impianti = f.map { Impianto(tipo: .presa, creato: .distantPast, pianoID: $0.id, posizione: Punto(9, $0.quota + 1.1, 9)) }
    var q = p; let c = try #require(voci(p, 0).first?.contrasto); p.applica(c)
    #expect(circa(p.impianti![0].posizione.y, 1.1 - 2.3) && circa(p.impianti![1].posizione.y, 1.5))
    q.scale = [scala(q, 15, 0.2)]; let d = try #require(voci(q, 0).first?.contrasto); q.applica(d)
    #expect(circa(q.impianti![0].posizione.y, 1.1) && circa(q.impianti![1].posizione.y, 4.1))
}

@Test func R25_rileggereNonNascondeLErrore() {
    var p = casa([piano("Terra", 0, 0), piano("Primo", 1, 3)]); let f = p.edifici[0].piani
    func l(_ i: Int, _ az: Double) -> LetturaNord { LetturaNord(stanzaID: f[i].stanze[0].id, verso: Punto(0, 0, -1), azimut: az, errore: 10, creata: .distantPast, modo: .bussola) }
    func tipi(_ i: Int) -> Set<Mancanza.Tipo> { Set(p.mancanze(su: f[i].id).map(\.tipo)).intersection([.nord, .nordPiani]) }
    // La lettura sbagliata resta finché non si elimina: le nuove giuste non devono far sparire l'avviso.
    p.nord = [l(0, 0), l(1, 90), l(1, 0), l(1, 2)]; #expect(tipi(1) == [.nord, .nordPiani] && tipi(0) == [.nordPiani])
    p.nord = [l(0, 0), l(1, 90), l(1, 0), l(1, 2), l(1, 1)]; #expect(tipi(1).contains(.nord))
    p.nord = [l(0, 0), l(1, 0), l(1, 2)]; #expect(tipi(0).isEmpty && tipi(1).isEmpty)
}
