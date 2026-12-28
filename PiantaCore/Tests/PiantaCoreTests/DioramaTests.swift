import Foundation
import Testing
@testable import PiantaCore

/// La stanza dimostrativa, girata e spostata, con una rampa dentro. `nord`: quanto va girata la pianta di questo piano.
private func aggiungi(_ nome: String, _ i: Int, gradi: Double = 0, x: Double = 0, z: Double = 0, nord: Double?, rampa: Bool = true, a p: inout Proprieta) {
    var s = Dimostrativa.dueStanze().stanze[0]; s.id = UUID(); s.nome = nome;
    if rampa { s.oggetti.append(Oggetto(categoria: "scala", dimensioni: Punto(1, 1.4, 2.5), trasformata: .init(x: 1, y: 0.7, z: 1.4), affidabilita: .alta)) }
    // Una rotazione oraria vista dall'alto è negativa attorno a Y.
    Allineamento.colloca(&s, Trasformata(rotazioneY: -gradi * .pi / 180, x: x, y: Double(i) * 3, z: z))
    p.edifici[0].piani.append(Piano(nome: nome, indice: i, quota: Double(i) * 3, stanze: [s]))
    if let nord { p.nord = (p.nord ?? []) + [LetturaNord(stanzaID: s.id, verso: Punto(0, 0, -1), azimut: nord < 0 ? nord + 360 : nord, errore: 5, creata: .distantPast, modo: .aMano)] }
}
private func casa(_ f: (inout Proprieta) -> Void) -> Proprieta { var p = Proprieta(nome: "x", modificata: .distantPast, edifici: [Edificio(nome: "e")]); f(&p); return p }
private func vicini(_ a: [[Double]], _ b: [[Double]], _ e: Double = 0.03) -> Bool { a.count == b.count && a.allSatisfy { p in b.contains { hypot($0[0] - p[0], $0[1] - p[1]) < e } } }

@Test func R27_iPianiHannoUnSoloNordEStannoSullaScala() throws {
    // Il piano di sotto è stato posato girato di 90° e spostato: nel disegno torna sotto l'altro, per nord e scala.
    let p = casa { aggiungi("Primo", 0, gradi: 20, nord: -12, a: &$0); aggiungi("Terra", -1, gradi: 110, x: 6, z: -4, nord: -102, a: &$0) }
    let d = try #require(p.diorama)
    #expect(d.piani.map(\.nome) == ["Terra", "Primo"] && d.nord == -8)
    let sotto = d.piani[0], sopra = d.piani[1]
    #expect(vicini(sotto.stanze[0].contorni[0], sopra.stanze[0].contorni[0]) && vicini(sotto.rampe[0], sopra.rampe[0]))
    #expect(sotto.avvisi == ["orientamento da confermare"] && sopra.avvisi.isEmpty)
    // I muri sono paralleli agli assi.
    #expect(sopra.muri.allSatisfy { abs($0[0] - $0[2]) < 0.02 || abs($0[1] - $0[3]) < 0.02 })
}

@Test func R27_unoScartoPiccoloSiCorreggeUnoGrandeNo() throws {
    let con = casa { aggiungi("Primo", 0, nord: 0, a: &$0); aggiungi("Terra", -1, x: 1.2, z: 1.4, nord: 0, a: &$0) }
    let a = try #require(con.diorama); #expect(vicini(a.piani[0].stanze[0].contorni[0], a.piani[1].stanze[0].contorni[0]))
    // Una scala lontana è un'altra scala.
    let lontana = casa { aggiungi("Primo", 0, nord: 0, a: &$0); aggiungi("Terra", -1, x: 9, nord: 0, a: &$0) }
    let c = try #require(lontana.diorama); #expect(!vicini(c.piani[0].stanze[0].contorni[0], c.piani[1].stanze[0].contorni[0]))
}

@Test func R27_ilDioramaContieneSoloFormeENomi() throws {
    var p = casa { aggiungi("Primo", 0, nord: nil, a: &$0) }; p.note = [Nota(creata: .distantPast, testo: "segreto")]
    let d = try #require(p.diorama), testo = String(decoding: try JSONEncoder().encode(d), as: UTF8.self)
    #expect(d.nord == nil && !testo.contains("segreto") && !testo.contains("scala") && testo.contains("Primo"))
    #expect(try JSONDecoder().decode(Diorama.self, from: Data(testo.utf8)) == d)
    #expect(casa { _ in }.diorama == nil)
}

private func riga(_ d: Diorama, _ i: Int) -> [[Double]] { d.piani[i].stanze[0].contorni[0] }
private func angoli(_ f: Piano) -> [[Double]] { f.stanze[0].superfici.filter { $0.tipo == .pavimento }.flatMap(Geometria.contorno).map { [$0.x, $0.z] } }

@Test func R28_unPianoGiratoInMezzoNonTrascinaGliAltri() throws {
    // Terra è girato e lontano; la cantina è già al suo posto sotto il primo.
    for rampa in [true, false] {
        let p = casa { aggiungi("Primo", 0, nord: 0, rampa: rampa, a: &$0); aggiungi("Terra", -1, gradi: 90, x: 20, z: 5, nord: -90, rampa: rampa, a: &$0); aggiungi("Cantina", -2, nord: 0, rampa: rampa, a: &$0) }
        let d = try #require(p.diorama)
        #expect(vicini(riga(d, 0), riga(d, 2), 0.1) && vicini(riga(d, 1), riga(d, 2), 0.1) && d.piani[0].avvisi.isEmpty && d.piani[1].avvisi.contains("orientamento da confermare"))
    }
}

@Test func R28_dueNordQuasiUgualiNonGiranoIPiani() throws {
    let p = casa { aggiungi("Primo", 0, nord: 44, rampa: false, a: &$0); aggiungi("Terra", -1, nord: 46, rampa: false, a: &$0) }
    #expect(p.posePiani.allSatisfy { !$0.mosso && $0.avvisi.isEmpty })
    // Girato di 30°, e il suo nord lo dice: si raddrizza.
    let q = casa { aggiungi("Primo", 0, nord: 0, a: &$0); aggiungi("Terra", -1, gradi: 30, nord: -30, a: &$0) }, d = try #require(q.diorama)
    #expect(vicini(riga(d, 0), riga(d, 1), 0.05))
}

@Test func R28_unAltraRampaNonSpostaPianiGiaSovrapposti() throws {
    // Scala a due rampe: la scansione ne ha riconosciuta una diversa per piano.
    var p = casa { aggiungi("Primo", 0, nord: 0, a: &$0); aggiungi("Terra", -1, nord: 0, a: &$0) }
    let i = p.edifici[0].piani[1].stanze[0].oggetti.count - 1
    p.edifici[0].piani[1].stanze[0].oggetti[i].trasformata = .init(x: 2.1, y: -2.3, z: 1.4)
    #expect(p.posePiani.allSatisfy { !$0.mosso })
}

@Test func R28_senzaScalaValgonoIMuri() throws {
    let p = casa { aggiungi("Primo", 0, nord: 0, rampa: false, a: &$0); aggiungi("Terra", -1, x: 1.2, z: -0.8, nord: 0, rampa: false, a: &$0) }
    let r = try #require(p.conPianiAllineati()), t = try #require(r.pose.first)
    #expect(t.motivo == .muri && abs(t.spostamento - hypot(1.2, 0.8)) < 0.05 && r.pose[1].motivo == .riferimento)
    #expect(vicini(angoli(r.proprieta.edifici[0].piani[0]), angoli(r.proprieta.edifici[0].piani[1]), 0.05))
}

@Test func R28_allineaPianiSistemaAncheLeAltezzeESiFerma() throws {
    // Un vano scala non dice l'altezza del piano: qui servono stanze comuni.
    var p = casa { aggiungi("Primo", 0, nord: 0, rampa: false, a: &$0); aggiungi("Terra", -1, x: 1, nord: 0, rampa: false, a: &$0) }
    p.spostaPiano(p.edifici[0].piani[1].id, Trasformata(y: 1.5))
    let r = try #require(p.conPianiAllineati()), t = try #require(r.pose.first)
    #expect(abs(t.salita + 1.2) < 1e-6 && t.avvisi.isEmpty && !r.pose[1].mosso)
    // Rifarlo non cambia nulla, e il rilievo di partenza è intatto.
    let ancora = try #require(r.proprieta.conPianiAllineati()); #expect(ancora.pose.allSatisfy { !$0.mosso })
    #expect(casa { aggiungi("Solo", 0, nord: 0, a: &$0) }.conPianiAllineati() == nil)
}

@Test func R28_ilGiardinoELAltroEdificioNonContano() throws {
    var p = casa { aggiungi("Primo", 0, nord: 0, rampa: false, a: &$0); aggiungi("Terra", -1, gradi: 90, nord: -90, rampa: false, a: &$0) }
    var g = Dimostrativa.studio(); g.id = UUID(); g.nome = "Giardino"; g.esterna = true; Allineamento.colloca(&g, Trasformata(x: 14, y: -3, z: 9)); p.edifici[0].piani[1].stanze.append(g)
    p.edifici.append(Edificio(nome: "Rimessa", piani: [Piano(nome: "G", indice: 0, quota: 0, stanze: [Dimostrativa.studio()])]))
    let d = try #require(p.diorama)
    #expect(d.piani.map(\.nome) == ["Terra", "Primo"] && vicini(riga(d, 0), riga(d, 1), 0.1) && d.piani[0].stanze.last?.allAperto == true)
}

@Test func R28_unPianoEsclusoRestaFermo() throws {
    var p = casa { aggiungi("Primo", 0, nord: 0, rampa: false, a: &$0); aggiungi("Piano terra", -1, x: 1, nord: 0, rampa: false, a: &$0); aggiungi("Interrato", -2, x: -1, nord: 0, rampa: false, a: &$0) }
    p.spostaPiano(p.edifici[0].piani[1].id, Trasformata(y: 1.5))
    let terra = p.edifici[0].piani[1], r = try #require(p.conPianiAllineati(fermi: [terra.id])), dopo = r.proprieta.edifici[0].piani[1]
    #expect(vicini(angoli(terra), angoli(dopo), 1e-9) && abs(dopo.quota - terra.quota) < 1e-9 && !vicini(angoli(p.edifici[0].piani[2]), angoli(r.proprieta.edifici[0].piani[2]), 0.5))
    #expect(p.pianoTerra?.id == terra.id && Dimostrativa.duePiani().pianoTerra?.indice == 0)
}

/// Una stanza rettangolare, con una rampa facoltativa centrata in `rampa`.
private func rettangolo(_ x0: Double, _ z0: Double, _ x1: Double, _ z1: Double, y: Double, rampa: Double? = nil, gira: Double = 0) -> Stanza {
    func muro(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double) -> Superficie { Superficie(tipo: .muro, larghezza: hypot(bx - ax, bz - az), altezza: 2.7, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: y + 1.35, z: (az + bz) / 2)) }
    var s = Stanza(nome: "S", acquisita: .distantPast, superfici: [muro(x0, z0, x1, z0), muro(x1, z0, x1, z1), muro(x1, z1, x0, z1), muro(x0, z1, x0, z0), Superficie.pavimento([Punto(x0, y, z0), Punto(x1, y, z0), Punto(x1, y, z1), Punto(x0, y, z1)], provenienza: .osservato)])
    if let rampa { s.oggetti.append(Oggetto(categoria: "scala", dimensioni: Punto(1, 1.4, 2.5), trasformata: .init(x: rampa, y: y + 0.7, z: (z0 + z1) / 2), affidabilita: .alta)) }
    if gira != 0 { Allineamento.colloca(&s, .rotazione(-gira * .pi / 180, attorno: Punto((x0 + x1) / 2, 0, (z0 + z1) / 2))) }
    return s
}
private func pila(_ v: [(Int, [Stanza], nord: Double?, errore: Double)]) -> Proprieta {
    casa { p in for (i, s, n, e) in v { p.edifici[0].piani.append(Piano(nome: "P\(i)", indice: i, quota: Double(i) * 3, stanze: s)); if let n { p.nord = (p.nord ?? []) + [LetturaNord(stanzaID: s[0].id, verso: Punto(0, 0, -1), azimut: (n + 360).truncatingRemainder(dividingBy: 360), errore: e, creata: .distantPast, modo: .bussola)] } } }
}

@Test func R28_unAtticoArretratoNonSiAppoggiaAUnLato() throws {
    // Arretrato da due lati, poi da tutti: nessuna fila di muri basta a dire che è fuori posto.
    for a in [(2.0, 0.0, 10.0, 8.0), (1.5, 1.5, 10.5, 6.5), (0, 0, 8, 8)] {
        let p = pila([(0, [rettangolo(0, 0, 12, 8, y: 0)], 0, 3), (1, [rettangolo(a.0, a.1, a.2, a.3, y: 3)], 0, 3)])
        #expect(p.posePiani.allSatisfy { !$0.mosso }, "\(p.posePiani.map(\.descrizione))")
    }
    // Scala a due rampe: sopra se ne è vista un'altra. La mansarda è più corta e sta già bene.
    for x in [(0.0, 9.0), (2, 10)] {
        let p = pila([(0, [rettangolo(0, 0, 12, 5, y: 0, rampa: 6)], 0, 3), (1, [rettangolo(x.0, 0, x.1, 5, y: 3, rampa: 4.9)], 0, 3)])
        #expect(p.posePiani.allSatisfy { !$0.mosso }, "\(p.posePiani.map(\.descrizione))")
    }
}

@Test func R28_laBussolaIncertaNonGiraUnPiano() throws {
    for z in [8.0, 6] {
        let incerta = pila([(0, [rettangolo(0, 0, 8, z, y: 0, rampa: 3)], 0, 28), (1, [rettangolo(0, 0, 8, z, y: 3, rampa: 3)], 50, 28)])
        #expect(incerta.posePiani.allSatisfy { !$0.mosso } && incerta.posePiani[1].avvisi == ["orientamento da confermare"])
        // Nemmeno una precisa, se scale e muri tornano già: è più facile che sbagli la bussola.
        let precisa = pila([(0, [rettangolo(0, 0, 8, z, y: 0, rampa: 3)], 0, 3), (1, [rettangolo(0, 0, 8, z, y: 3, rampa: 3)], 90, 3)])
        #expect(precisa.posePiani.allSatisfy { !$0.mosso } && precisa.posePiani[1].avvisi == ["orientamento da confermare"])
    }
}

@Test func R28_unaStanzaProvvisoriaNonGiraLeAltre() throws {
    for g in [20.0, 40] {
        var storta = rettangolo(11, 0, 16, 5, y: 3, gira: g); storta.segna(.ipotizzato)
        let p = pila([(0, [rettangolo(0, 0, 10, 8, y: 0, rampa: 3)], 0, 3), (1, [rettangolo(0, 0, 10, 8, y: 3, rampa: 3), storta], 0, 3)])
        #expect(!storta.posata && p.posePiani.allSatisfy { !$0.mosso } && p.posePiani[1].avvisi == ["rilievo in corso"])
    }
}

@Test func R28_chiDipendeDaUnPianoIncertoOFermoNonSiSeparaDaLui() throws {
    // Terra e cantina rilevate insieme, girate di 90° e lontane: senza prove per Terra non è certa nemmeno la cantina, e restano in colonna.
    let p = pila([(0, [rettangolo(0, 0, 10, 7, y: 0)], 0, 3), (-1, [rettangolo(18, 0, 22, 5, y: -3)], -90, 3), (-2, [rettangolo(18, 0, 22, 5, y: -6)], -90, 3)])
    let v = p.posePiani; #expect(v[1].motivo == .circa && v[0].motivo == .circa && v[0].trasformata == v[1].trasformata)
    let fermi: Set<UUID> = [v[0].id, v[1].id], r = try #require(p.conPianiAllineati(fermi: fermi)); #expect(r.proprieta == p)
    let solo = try #require(p.conPianiAllineati(fermi: [v[1].id])), c = try #require(Allineamento.centro(solo.proprieta.edifici[0].piani[2].stanze)); #expect(abs(c.x - 20) < 0.1 && abs(c.z - 2.5) < 0.1, "la cantina resta sotto Terra")
}

@Test func R28_lasciareFermoUnPianoNonNeSpingeAltriENonLoConferma() throws {
    var p = pila([(0, [rettangolo(0, 0, 10, 8, y: 0)], 0, 3), (-1, [rettangolo(0, 0, 10, 8, y: -1.5)], 0, 3), (-2, [rettangolo(0, 0, 10, 8, y: -4.5)], 0, 3)])
    p.edifici[0].piani[1].quota = -1.5; p.edifici[0].piani[2].quota = -4.5; p.edifici[0].piani[1].stanze[0].segna(.ipotizzato)
    let terra = p.edifici[0].piani[1].id, r = try #require(p.conPianiAllineati(fermi: [terra]))
    #expect(r.proprieta == p && r.pose[1].avvisi.contains("altezza da controllare") && !r.proprieta.edifici[0].piani[1].stanze[0].posata)
    // Solo guardando, una stanza provvisoria resta tale anche se il piano si muove.
    let visto = try #require(p.conPianiAllineati(confermando: false)); #expect(!visto.proprieta.edifici[0].piani[1].stanze[0].posata && visto.pose[1].salita < -1)
}

/// Case inventate a caso, sempre le stesse: rifare Allinea piani non deve muovere più nulla.
@Test func R28_unaVoltaSolaBasta() throws {
    var seme: UInt64 = 7; func caso(_ a: Double, _ b: Double) -> Double { seme = seme &* 6364136223846793005 &+ 1442695040888963407; return a + (b - a) * Double(seme >> 40) / Double(1 << 24) }
    var ancora: [String] = []
    for k in 0..<250 {
        let w = caso(6, 13), h = caso(5, 10), r = caso(1.5, w - 1.5)
        let p = pila((-1...1).map { i in
            let g = [0.0, 0, 90, 180][Int(caso(0, 3.99))], dx = i == 0 ? 0 : caso(-4, 4), dz = i == 0 ? 0 : caso(-4, 4), corto = caso(0, 1) < 0.4 ? caso(0, 2) : 0
            var s = rettangolo(corto, 0, w, h, y: Double(i) * 3, rampa: caso(0, 1) < 0.7 ? r : nil); let giro = i == 0 ? 0 : g
            Allineamento.colloca(&s, Trasformata(x: dx, z: dz).componi(.rotazione(-giro * .pi / 180, attorno: Punto(w / 2, 0, h / 2)))); return (i, [s], -giro, 5)
        })
        guard let a = p.conPianiAllineati(), let b = a.proprieta.conPianiAllineati() else { Issue.record("nessun risultato"); return }
        if let m = b.pose.first(where: { $0.gradi != 0 || $0.spostamento > 0.05 }) { ancora.append("\(k): \(a.pose.map(\.descrizione)) poi \(m.descrizione)") }
    }
    #expect(ancora.isEmpty, "\(ancora.count): \(ancora.prefix(4))")
}

// MARK: R32, un piano messo a mano

/// Muro di una stanza rettangolare che guarda da quella parte: 0 nord, 1 est, 2 sud, 3 ovest, come le crea `rettangolo`.
private func lato(_ s: Stanza, _ k: Int) -> UUID { s.superfici.filter { $0.tipo == .muro }[k].id }
private func estremi(_ f: Piano) -> (x0: Double, x1: Double, z0: Double, z1: Double) { let p = f.interne.flatMap(\.pianta); return (p.map(\.x).min()!, p.map(\.x).max()!, p.map(\.z).min()!, p.map(\.z).max()!) }

/// Dati SIMULATI: un piano interrato più piccolo, senza muri né scale in comune, girato di 90° e lontano da quello sopra, che copre solo una parte della casa.
private func conCantina() -> Proprieta {
    pila([(1, [rettangolo(0, 0, 12, 10, y: 3)], 0, 3), (0, [rettangolo(4, -6, 12, 0, y: 0)], 0, 3), (-1, [rettangolo(30, 0, 35, 4, y: -3)], -90, 3)])
}

@Test func R32_dueBordiMettonoIlPianoAlSuoPosto() throws {
    var p = conCantina(); let base = p.edifici[0].piani[1], id = p.edifici[0].piani[2].id
    #expect(p.posePiani[0].motivo == .circa)
    // Si gira il piano, poi si accostano due bordi dalla stessa parte e due opposti, separati da un muro di 40 cm.
    func messa(_ t: Trasformata) -> Piano { p.edifici[0].piani[2].mosso(t) }
    var t = Trasformata.rotazione(.pi / 2, attorno: Punto(32.5, 0, 2)); let f = messa(t), s = f.stanze[0]
    let est = try #require(f.facce.first { $0.interno.x < -0.99 }?.id), nord = try #require(f.facce.first { $0.interno.z > 0.99 }?.id)
    #expect(f.accosta(est, a: lato(base.stanze[0], 0), di: base) == nil && s.superfici.count == 5)
    let a = try #require(f.accosta(est, a: lato(base.stanze[0], 1), di: base)); #expect(!a.opposti && abs(a.mossa.origine.z) < 1e-9)
    t = a.mossa.componi(t)
    let b = try #require(messa(t).accosta(nord, a: lato(base.stanze[0], 2), di: base, spessore: 0.4, lungo: Punto(-1, 0, 0))); #expect(b.opposti && abs(b.mossa.origine.x) < 1e-9)
    t = b.mossa.componi(t)
    let fatto = p.collocaPiano(id, t, su: base.id), r = estremi(p.edifici[0].piani[2]); #expect(fatto && abs(r.x1 - 12) < 1e-6 && abs(r.z0 - 0.4) < 1e-6 && abs(r.x0 - 8) < 1e-6)
    // Bussola, muri e scale non la spostano più, nemmeno nel diorama, e non c'è nulla da confermare.
    let pose = p.posePiani; #expect(pose[0].motivo == .messo && !pose[0].mosso && pose[0].avvisi.isEmpty && pose[0].descrizione == "è dove l'hai messo")
    #expect(p.diorama?.piani[0].avvisi.isEmpty == true)
    let ancora = try #require(p.conPianiAllineati()); #expect(ancora.proprieta == p)
    try Formato.valida(p); #expect(try Formato.decodifica(Formato.codifica(p)) == p)
}

@Test func R32_iPianiMessiInsiemeSiMuovonoInsieme() throws {
    // Il piano terra è girato: Allinea piani lo raddrizza, e la cantina messa sotto di lui lo segue.
    var p = pila([(1, [rettangolo(0, 0, 10, 8, y: 3, rampa: 3)], 0, 3), (0, [rettangolo(0, 0, 10, 8, y: 0, rampa: 3)], -90, 3), (-1, [rettangolo(20, 0, 25, 4, y: -3)], nil, 3)])
    let gira = Trasformata.rotazione(.pi / 2, attorno: Punto(5, 0, 4)), terra = p.edifici[0].piani[1].id, cantina = p.edifici[0].piani[2].id
    p.spostaPiano(terra, gira); p.collocaPiano(cantina, Trasformata(x: -15), su: terra)
    p.nord![1].verso = gira.ruota(Punto(0, 0, -1))
    func distanza(_ x: Proprieta) -> Double { let a = Allineamento.centro(x.edifici[0].piani[1].stanze)!, b = Allineamento.centro(x.edifici[0].piani[2].stanze)!; return hypot(a.x - b.x, a.z - b.z) }
    let r = try #require(p.conPianiAllineati()); #expect(r.pose[0].motivo == .messo && r.pose[0].trasformata == r.pose[1].trasformata && abs(distanza(r.proprieta) - distanza(p)) < 1e-6)
    // Lasciando fermo uno dei due restano fermi entrambi.
    for f in [terra, cantina] { let q = try #require(p.conPianiAllineati(fermi: [f])); #expect(q.pose[0].trasformata == .identita && q.pose[1].trasformata == .identita) }
    // Spostato a mano il piano terra, la cantina lo segue; messo il piano terra sulla cantina, vale l'indicazione nuova.
    var q = p; q.collocaPiano(terra, Trasformata(x: 2), su: p.edifici[0].piani[0].id); #expect(abs(distanza(q) - distanza(p)) < 1e-6 && q.legati(a: cantina).count == 3)
    q = p; q.collocaPiano(terra, Trasformata(x: 2), su: cantina); #expect(q.edifici[0].piani[2].posto == nil && q.edifici[0].piani[1].posto?.su == cantina && abs(distanza(q) - distanza(p)) > 0.1); try Formato.valida(q)
    let sola = q.collocaPiano(terra, .identita, su: terra); #expect(!sola)
}

@Test func R32_unPianoRifattoDaCapoNonRestaDoveEra() throws {
    var p = conCantina(); let v0 = p, base = p.edifici[0].piani[1].id, cantina = p.edifici[0].piani[2].id
    p.collocaPiano(cantina, Trasformata(x: -25), su: base); let prima = p
    _ = p.elimina(p.edifici[0].piani[2].stanze[0].id); #expect(p.edifici[0].piani[2].posto == nil); try Formato.valida(p)
    // Eliminato e riportato, il legame torna solo se l'altro piano non si è mosso.
    for (piano, altro) in [(base, cantina), (cantina, base)] {
        var q = prima; let via = q.eliminaPiano(piano); #expect(via && q.edifici[0].piani.allSatisfy { $0.posto == nil }); try Formato.valida(q)
        var spostato = q; spostato.spostaPiano(altro, Trasformata(x: 1))
        let a = q.riportaPiano(piano, da: prima), b = spostato.riportaPiano(piano, da: prima)
        #expect(a && b && q.edifici[0].piani.first { $0.id == cantina }?.posto?.su == base && spostato.edifici[0].piani.allSatisfy { $0.posto == nil })
    }
    // I rilievi della versione 18 non hanno il campo, e un riferimento inesistente non è valido.
    var d = try #require(JSONSerialization.jsonObject(with: Formato.codifica(v0)) as? [String: Any]); d["versione"] = 18
    #expect(try Formato.decodifica(JSONSerialization.data(withJSONObject: d)) == v0)
    var rotta = prima; rotta.edifici[0].piani[2].posto?.su = UUID(); #expect(throws: ErrorePianta.self) { try Formato.valida(rotta) }
}

@Test func R32_ilSecondoBordoNonSpostaIlPrimoAncheFuoriSquadra() throws {
    // Un muro del piano fermo è storto di 8°, il piano da accostare è girato di 4° e lontano.
    func muro(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double) -> Superficie { Superficie(tipo: .muro, larghezza: hypot(bx - ax, bz - az), altezza: 2.7, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: 1.35, z: (az + bz) / 2)) }
    let dz = 8 * tan(8 * Double.pi / 180), angoli = [(4.0, -6.0), (12, -6), (12, dz), (4, 0)]
    let g = Stanza(nome: "Rimessa", acquisita: .distantPast, superfici: angoli.indices.map { let a = angoli[$0], b = angoli[($0 + 1) % 4]; return muro(a.0, a.1, b.0, b.1) } + [.pavimento(angoli.map { Punto($0.0, 0, $0.1) }, provenienza: .osservato)])
    let base = Piano(nome: "Terra", indice: 0, quota: 0, stanze: [g]), cantina = Piano(nome: "Cantina", indice: -1, quota: -3, stanze: [rettangolo(-20, 20, -15, 24, y: -3, gira: 4)])
    func faccia(_ f: Piano, _ k: Int) -> Disegno.Elemento { f.facce.first { $0.id == lato(f.stanze[0], k) }! }
    let a = try #require(cantina.accosta(faccia(cantina, 1).id, a: faccia(base, 1).id, di: base)); var f = cantina.mosso(a.mossa)
    #expect([faccia(f, 1).a, faccia(f, 1).b].allSatisfy { abs($0.x - 12) < 1e-6 }, "raddrizzata e sul muro est")
    let b = try #require(f.accosta(faccia(f, 0).id, a: faccia(base, 2).id, di: base, lungo: faccia(base, 1).interno)); f = f.mosso(b.mossa)
    let n = faccia(base, 2), m = faccia(f, 0).medio
    #expect([faccia(f, 1).a, faccia(f, 1).b].allSatisfy { abs($0.x - 12) < 1e-6 } && abs((m.x - n.medio.x) * n.interno.x + (m.z - n.medio.z) * n.interno.z) < 1e-6)
}

@Test func R32_salvareSenzaMuovereConfermaEUnTerrazzoSegueIlSuoPiano() throws {
    var p = conCantina(); p.edifici[0].piani[2].stanze[0].segna(.ipotizzato); let base = p.edifici[0].piani[1].id, cantina = p.edifici[0].piani[2].id
    #expect(p.posePiani[0].avvisi.contains("rilievo in corso"))
    p.collocaPiano(cantina, .identita, su: base); #expect(p.edifici[0].piani[2].stanze[0].posata && p.posePiani[0].avvisi.isEmpty)
    // Solo in parte da sistemare: quella parte resta da sistemare.
    var q = conCantina(); var altra = rettangolo(40, 0, 44, 4, y: -3); altra.segna(.ipotizzato); q.edifici[0].piani[2].stanze.append(altra); q.collocaPiano(cantina, .identita, su: base)
    #expect(q.edifici[0].piani[2].stanze.map(\.posata) == [true, false])
    // Il terzo piano è solo un terrazzo, messo sul primo: quando il primo si sposta, lo segue.
    var t = pila([(0, [rettangolo(0, 0, 10, 8, y: 0, rampa: 3)], 0, 3), (1, [rettangolo(1, 0, 11, 8, y: 3, rampa: 4)], 0, 3), (2, [rettangolo(3, 1, 7, 5, y: 6)], nil, 3)])
    t.edifici[0].piani[2].stanze[0].esterna = true; t.segnaPosto(t.edifici[0].piani[2].id, su: t.edifici[0].piani[1].id)
    let r = try #require(t.conPianiAllineati()); func x(_ p: Proprieta, _ i: Int) -> Double { Allineamento.centro(p.edifici[0].piani[i].stanze)!.x }
    #expect(abs(x(r.proprieta, 1) - 5) < 0.05 && abs(x(r.proprieta, 2) - x(r.proprieta, 1) - (x(t, 2) - x(t, 1))) < 1e-6)
}

@Test func R35_sapereQualePianoRestaFermoNonAllineaTuttaLaCasa() {
    // Le schermate lo chiedono a ogni disegno: con una casa vera deve costare quasi nulla.
    let p = Dimostrativa.casaGrande(); #expect(p.pianoDelSito?.id == p.posePiani.first { $0.motivo == .riferimento }?.id)
    let c = ContinuousClock(), uno = c.measure { _ = p.posePiani }, cento = c.measure { for _ in 0..<100 { _ = p.pianoDelSito; _ = p.georeferenza } }
    #expect(cento < max(uno * 10, .milliseconds(300)), "allineare: \(uno), cento domande: \(cento)")
}

@Test func R34_iPianiSottoIlTerrenoSiSannoRiconoscere() {
    #expect(Dimostrativa.casaGrande().pianiInterrati.map(\.nome) == ["Cantina"])
    #expect(Dimostrativa.dueStanze().pianiInterrati.isEmpty)
    // Un piano terra su due livelli non è interrato.
    var p = Dimostrativa.casaGrande(); let f = p.edifici[0].piani[0]; p.muoviPiano(f, Trasformata(y: 2.7), come: nil); #expect(p.pianiInterrati.isEmpty)
}

@Test func R45_ilDisegnoSaDoveStaSullaMappa() throws {
    for gradi in [0.0, 20, -30, 120] {
        var p = casa { aggiungi("Terra", 0, nord: 0, a: &$0) }
        #expect(p.luogoDelDiorama == nil)
        let messa = p.colloca(latitudine: 45, longitudine: 9, gradi: gradi, adesso: .distantPast); #expect(messa)
        let l = try #require(p.luogoDelDiorama), d = try #require(p.diorama)
        // Il punto collocato sulla mappa è il centro della casa, e il nord della mappa è quello del disegno.
        #expect(hypot(l.x, l.y) < 0.1 && l.latitudine == 45 && l.longitudine == 9)
        #expect(abs(Nord.normale(l.gradi + (d.nord ?? 999))) < 0.2, "\(gradi): \(l.gradi) \(String(describing: d.nord))")
        // Un angolo della proprietà dieci metri a nord della casa sta a dieci metri dalla parte del nord.
        let r = Reticolo(latitudine: 45, longitudine: 9)
        p.confini = [Confine(nome: "x", tipo: .giardino, angoli: [(0, 10), (10, 0), (0, 0)].map { let q = r.gradi(est: $0.0, nord: $0.1); return .init(latitudine: q.latitudine, longitudine: q.longitudine, errore: 1, fonte: .mappa) }, creato: .distantPast)]
        let b = try #require(p.luogoDelDiorama?.confini.first), n = (d.nord ?? 0) * .pi / 180
        #expect(b.tipo == "giardino" && hypot(b.p[0][0] - l.x - 10 * sin(n), b.p[0][1] - l.y + 10 * cos(n)) < 0.2)
        // Il luogo non finisce nel diorama, che va nella domotica.
        #expect(!String(decoding: try JSONEncoder().encode(d), as: UTF8.self).contains("latitudine"))
    }
}
