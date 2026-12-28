import Foundation

/// Dove va messo un piano perché stia sopra o sotto gli altri: un solo nord, scale in colonna, muri che coincidono.
/// È una proposta: chi la applica la mostra prima all'utente (G4).
public struct PosaPiano: Sendable, Equatable, Identifiable {
    public enum Motivo: Sendable, Equatable { case riferimento, fermo, scala, muri, insieme, circa, messo }
    public let id: UUID
    public let nome: String
    public let indice: Int
    /// Dalle coordinate del rilievo a quelle del piano di riferimento, solo in pianta.
    public let trasformata: Trasformata
    /// Giro in senso orario visto dall'alto.
    public let gradi: Double
    /// Quanto si sposta il centro del piano, m.
    public let spostamento: Double
    public let motivo: Motivo
    public var avvisi: [String]
    /// Quanto sale o scende, m. Zero finché non si è controllata l'altezza.
    public var salita = 0.0
    public var mosso: Bool { abs(gradi) > 0.05 || spostamento > 0.005 || abs(salita) > 0.005 }

    public var descrizione: String {
        var v: [String] = []
        if abs(gradi) > 0.05 { v.append("gira di \(Int(abs(gradi).rounded()))°") }
        if spostamento > 0.005 { v.append("si sposta di \(Disegno.metri(spostamento)) m") }
        if abs(salita) > 0.005 { v.append("\(salita > 0 ? "sale" : "scende") di \(Disegno.metri(abs(salita))) m") }
        if v.isEmpty { return switch motivo { case .riferimento: "resta fermo, gli altri si allineano a questo"; case .messo: "è dove l'hai messo"; default: "è già a posto" } }
        let perche = switch motivo { case .scala: ", per mettere le scale in colonna"; case .muri: ", per far coincidere i muri"; case .insieme: ", insieme al piano accanto"; case .messo: ", insieme al piano su cui l'hai messo"; default: "" }
        return v.joined(separator: ", ") + (spostamento > 0.005 ? perche : "")
    }
}

extension Proprieta {
    /// Il risultato di Allinea piani, da mostrare prima di salvarlo. Nil se non ci sono almeno due piani con stanze.
    /// I piani in `fermi` restano dove sono e gli altri ne tengono conto. Con `confermando` falso le stanze provvisorie restano tali: serve solo a guardare.
    public func conPianiAllineati(fermi: Set<UUID> = [], confermando: Bool = true) -> (proprieta: Proprieta, pose: [PosaPiano])? {
        let fermi = fermi.reduce(into: Set<UUID>()) { $0.formUnion(legati(a: $1)) }
        var pose = posePiani(fermi: fermi)
        guard pose.count > 1, let rif = pose.first(where: { $0.motivo == .riferimento })?.id else { return nil }
        func quote(_ x: Proprieta) -> [UUID: Double] { Dictionary(x.edifici.flatMap(\.piani).map { ($0.id, $0.quota) }, uniquingKeysWith: { a, _ in a }) }
        let prima = quote(self); var p = self
        // Un terrazzo o un giardino messo rispetto a un piano non ha una posa sua: segue quella.
        var mosse = Dictionary(pose.map { ($0.id, $0.trasformata) }, uniquingKeysWith: { a, _ in a })
        for q in pose { for k in legati(a: q.id) where mosse[k] == nil { mosse[k] = q.trasformata } }
        for f in edifici.flatMap(\.piani) { if let t = mosse[f.id], t != .identita { if confermando { p.spostaPiano(f.id, t) } else { p.muoviPiano(f, t, come: nil) } } }
        // Ogni correzione d'altezza può farne emergere un'altra al piano accanto. Il riferimento resta fermo anche in altezza.
        for _ in 0..<(pose.count * 2) {
            let v = pose.lazy.flatMap { p.contrastiAltezza(su: $0.id) }.filter { $0.rimedio != .controlla }.compactMap { c -> Proprieta? in
                var n = p; guard n.applica(c), let ora = quote(n)[rif], let era = prima[rif] else { return nil }
                if abs(ora - era) > 1e-9 { for f in n.edificioPrincipale?.piani ?? [] { n.muoviPiano(f, Trasformata(y: era - ora), come: nil) } }
                // Un rimedio che muoverebbe un piano lasciato fermo non si applica: resta l'avviso.
                let q = quote(n); return fermi.allSatisfy { abs((q[$0] ?? 0) - (prima[$0] ?? 0)) < 1e-6 } ? n : nil
            }.first
            guard let v else { break }
            p = v
        }
        let dopo = quote(p)
        for i in pose.indices {
            pose[i].salita = (dopo[pose[i].id] ?? 0) - (prima[pose[i].id] ?? 0)
            if !p.contrastiAltezza(su: pose[i].id).isEmpty { pose[i].avvisi.append("altezza da controllare") }
        }
        return (p, pose)
    }

    /// Il piano all'altezza del terreno, per disegnare la casa sul prato: quello che si chiama così, altrimenti lo zero, altrimenti il più basso.
    public var pianoTerra: Piano? {
        let v = (edificioPrincipale?.piani ?? []).filter { !$0.stanze.isEmpty }.sorted { $0.indice < $1.indice }
        // "Interrato" e "seminterrato" contengono "terra", ma non sono il piano terra.
        return v.first { $0.nome.lowercased().filter { !$0.isWhitespace }.contains("pianoterra") || $0.nome.lowercased().split(separator: " ").contains("terra") } ?? v.first { $0.indice == 0 } ?? v.first
    }

    /// Piani sotto il terreno, dal più basso: nella vista 3D il terreno li coprirebbe (R34).
    public var pianiInterrati: [Piano] {
        guard let t = pianoTerra else { return [] }
        return (edificioPrincipale?.piani ?? []).filter { !$0.interne.isEmpty && $0.quota < t.quota - 0.5 }.sorted { $0.quota < $1.quota }
    }

    /// Il piano più sicuro, che resta fermo quando si allineano gli altri: nord suo, stanze confermate, più vicino all'ingresso.
    /// Le schermate lo chiedono di continuo: trovarlo non deve allineare tutta la casa (R35).
    public var pianoDiRiferimento: Piano? {
        func voto(_ f: Piano) -> Int { (nord(su: f.id)?.suo == true ? 0 : 100) + (f.stanze.allSatisfy(\.posata) ? 0 : 50) + abs(f.indice) }
        return (edificioPrincipale?.piani ?? []).filter { !$0.interne.flatMap(\.pianta).isEmpty }.map { (f: $0, v: voto($0)) }.min { ($0.v, $0.f.indice) < ($1.v, $1.f.indice) }?.f
    }

    /// L'edificio principale: gli altri non si sovrappongono a questo.
    public var edificioPrincipale: Edificio? { edifici.max { $0.piani.flatMap(\.stanze).count < $1.piani.flatMap(\.stanze).count } }

    public var posePiani: [PosaPiano] { posePiani(fermi: []) }

    /// Una posa per ogni piano con stanze al chiuso, dal più basso.
    public func posePiani(fermi: Set<UUID>) -> [PosaPiano] {
        guard let e = edificioPrincipale else { return [] }
        let fermi = fermi.reduce(into: Set<UUID>()) { $0.formUnion(legati(a: $1)) }
        let pieni = e.piani.filter { !$0.interne.flatMap(\.pianta).isEmpty }.sorted { $0.indice < $1.indice }
        guard let rif = pianoDiRiferimento else { return [] }
        let nordRif = nord(su: rif.id).flatMap { $0.suo ? $0 : nil }
        func pronto(_ f: Piano) -> Piano { let c = f.certo; return c.con(c.ruoliProposti) }
        var fatte: [(piano: Piano, posa: PosaPiano)] = [(pronto(rif), PosaPiano(id: rif.id, nome: rif.nome, indice: rif.indice, trasformata: .identita, gradi: 0, spostamento: 0, motivo: .riferimento, avvisi: rif.avvisiPosa))]
        for f in pieni.filter({ $0.id != rif.id }).sorted(by: { abs($0.indice - rif.indice) < abs($1.indice - rif.indice) }) {
            let mio = pronto(f)
            if fermi.contains(f.id) { fatte.append((mio, PosaPiano(id: f.id, nome: f.nome, indice: f.indice, trasformata: .identita, gradi: 0, spostamento: 0, motivo: .fermo, avvisi: f.avvisiPosa))); continue }
            // Se l'ha messo l'utente rispetto a un altro, i due restano come sono fra loro e non c'è nulla da calcolare.
            let suoi = legati(a: f.id)
            if let g = fatte.filter({ suoi.contains($0.posa.id) }).min(by: { abs($0.piano.indice - f.indice) < abs($1.piano.indice - f.indice) }) {
                let t = g.posa.trasformata, c = Allineamento.centro(f.interne)!, q = t.applica(c)
                fatte.append((mio.mosso(t), PosaPiano(id: f.id, nome: f.nome, indice: f.indice, trasformata: t, gradi: g.posa.gradi, spostamento: hypot(q.x - c.x, q.z - c.z), motivo: .messo, avvisi: f.avvisiPosa + (g.posa.motivo == .circa ? ["posizione da confermare"] : [])))); continue
            }
            // Il piano già posato più vicino sta fra questo e il riferimento.
            let v = fatte.min { abs($0.piano.indice - f.indice) < abs($1.piano.indice - f.indice) }!
            let n = nord(su: f.id).flatMap { $0.suo ? $0 : nil }
            // Accanto a un piano lasciato fermo ci si orienta su quello, non sul riferimento.
            let guida = fermi.contains(v.posa.id) ? pieni.first { $0.id == v.posa.id }! : rif, nordGuida = guida.id == rif.id ? nordRif : nord(su: guida.id).flatMap { $0.suo ? $0 : nil }
            func quarto(_ verso: Double) -> Double { let m = guida.inclinazioneMuri - f.inclinazioneMuri, g = Nord.normale(m + 90 * ((verso - m) / 90).rounded()); return abs(g) < 5 ? 0 : g }
            // Senza un nord suo segue il piano accanto, ma solo come ipotesi.
            let sicuro = n != nil && nordGuida != nil, atteso = sicuro ? Nord.normale(n!.gradi - nordGuida!.gradi) : v.posa.gradi
            var avvisi = f.avvisiPosa, giro = quarto(atteso)
            let ora = quarto(0)
            if giro != ora, sicuro {
                // Due bussole che possono andare d'accordo non bastano per girare un piano. Nemmeno due che discordano, se scale e muri tornano già.
                let compatibili = abs(atteso) <= (n!.errore ?? 1) + (nordGuida!.errore ?? 1)
                if compatibili || (ora == 0 && Self.prova(mio, su: v.piano, Punto(0, 0, 0)).piena) { giro = ora; avvisi.append("orientamento da confermare") }
            }
            if avvisi.last != "orientamento da confermare", giro != 0 || (!sicuro && v.posa.gradi != 0) || abs(Nord.normale(atteso - giro)) > 30 { avvisi.append("orientamento da confermare") }
            let c = Allineamento.centro(f.interne)!
            // Rilevati nello stesso verso, i due piani si muovono insieme: la loro posizione reciproca è un punto di partenza migliore.
            let insieme = abs(Nord.normale(giro - v.posa.gradi)) < 5 && !fermi.contains(v.posa.id)
            let base = insieme ? v.posa.trasformata : giro == 0 ? .identita : Trasformata.rotazione(-giro * .pi / 180, attorno: c)
            if insieme { giro = v.posa.gradi }
            let girato = mio.mosso(base)
            var (d, motivo) = Self.posto(girato, su: v.piano, libero: !insieme && giro != 0)
            if d == Punto(0, 0, 0), motivo == .fermo, base != .identita { motivo = v.posa.motivo == .circa ? .circa : .insieme }
            if motivo == .circa || (v.posa.motivo == .circa && base != .identita) { motivo = .circa; avvisi.append("posizione da confermare") }
            let sposta = d == Punto(0, 0, 0) ? Trasformata.identita : Trasformata(x: d.x, z: d.z), t = sposta.componi(base), q = t.applica(c)
            fatte.append((girato.mosso(sposta), PosaPiano(id: f.id, nome: f.nome, indice: f.indice, trasformata: t, gradi: giro, spostamento: hypot(q.x - c.x, q.z - c.z), motivo: motivo, avvisi: avvisi)))
        }
        return fatte.map(\.posa).sorted { $0.indice < $1.indice }
    }

    /// Che cosa coincide mettendo `a` su `b` spostato di `d`. I muri si contano per file parallele: una sola fila dice poco, perché un piano arretrato si può appoggiare da qualunque parte.
    struct Prova { var muri = 0.0, scala = false, vicini = 0.0, file = (x: 0, z: 0)
        var totale: Double { muri + (scala ? 0.5 : 0) + 0.3 * vicini }
        /// Le prove bastano da sole a fissare la posizione.
        var certa: Bool { file.x >= 2 && file.z >= 2 || scala && file.x >= 1 && file.z >= 1 }
        var piena: Bool { scala && file.x >= 2 && file.z >= 2 }
    }
    private typealias R = (x0: Double, x1: Double, z0: Double, z1: Double)
    private static func riquadro(_ p: [Punto]) -> R? { p.isEmpty ? nil : (p.map(\.x).min()!, p.map(\.x).max()!, p.map(\.z).min()!, p.map(\.z).max()!) }
    private static func centro(_ r: R) -> Punto { Punto((r.x0 + r.x1) / 2, 0, (r.z0 + r.z1) / 2) }
    private static func comune(_ r: R, _ s: R, _ d: Punto) -> Double {
        let w = min(r.x1 + d.x, s.x1) - max(r.x0 + d.x, s.x0), h = min(r.z1 + d.z, s.z1) - max(r.z0 + d.z, s.z0)
        return w > 0 && h > 0 ? w * h / max(min((r.x1 - r.x0) * (r.z1 - r.z0), (s.x1 - s.x0) * (s.z1 - s.z0)), 0.01) : 0
    }
    /// Le rampe dello stesso verso, a coppie.
    private static func rampe(_ a: Piano, _ b: Piano) -> [(R, R)] {
        let rb = b.rampe.compactMap { riquadro($0.angoli) }
        return a.rampe.compactMap { riquadro($0.angoli) }.flatMap { x in rb.filter { ($0.x1 - $0.x0 > $0.z1 - $0.z0) == (x.x1 - x.x0 > x.z1 - x.z0) }.map { (x, $0) } }
    }
    private static func vano(_ f: Piano) -> R? { riquadro(f.interne.filter(\.vanoScala).flatMap(\.pianta)) }
    static func prova(_ a: Piano, su b: Piano, _ d: Punto) -> Prova {
        let assi = Trasformata(rotazioneY: b.inclinazioneMuri * .pi / 180); return provaDritta(a.mosso(assi), su: b.mosso(assi), assi.ruota(d))
    }
    private static func provaDritta(_ a: Piano, su b: Piano, _ d: Punto) -> Prova {
        var r = Prova()
        r.muri = Sovrapposizione.concordanza(a, su: b, spostato: d); r.file = Sovrapposizione.file(a, su: b, spostato: d)
        let rampa = rampe(a, b).contains { let p = centro($0.0), q = centro($0.1); return hypot(q.x - p.x - d.x, q.z - p.z - d.z) < 0.3 }
        let v = vano(a).flatMap { x in vano(b).map { comune(x, $0, d) } } ?? 0
        r.scala = rampa || v > 0.8
        if let x = riquadro(a.interne.flatMap(\.pianta)), let y = riquadro(b.interne.flatMap(\.pianta)) { r.vicini = comune(x, y, d) }
        return r
    }

    /// Lo spostamento migliore di `f`, già girato, su `v`. Un piano rilevato nello stesso verso si muove solo se le prove sono più forti di dov'è ora, lungo ogni asse in cui si sposta.
    private static func posto(_ f: Piano, su v: Piano, libero: Bool) -> (Punto, PosaPiano.Motivo) {
        // Si confronta con gli assi lungo i muri, altrimenti i riquadri non dicono nulla.
        let assi = Trasformata(rotazioneY: v.inclinazioneMuri * .pi / 180), a = f.mosso(assi), b = v.mosso(assi), zero = Punto(0, 0, 0)
        guard let ia = riquadro(a.interne.flatMap(\.pianta)), let ib = riquadro(b.interne.flatMap(\.pianta)) else { return (zero, .circa) }
        var prove: [Punto] = []
        for (x, y) in rampe(a, b) { let p = centro(x), q = centro(y); prove.append(Punto(q.x - p.x, 0, q.z - p.z)) }
        if let va = vano(a), let vb = vano(b) { for x in [vb.x0 - va.x0, (vb.x0 + vb.x1 - va.x0 - va.x1) / 2, vb.x1 - va.x1] { for z in [vb.z0 - va.z0, (vb.z0 + vb.z1 - va.z0 - va.z1) / 2, vb.z1 - va.z1] { prove.append(Punto(x, 0, z)) } } }
        for s in Sovrapposizione.proposte(a, su: b) where abs(s.gradi) < 5 { let c = centro(ia), q = s.trasformata.applica(c); prove.append(Punto(q.x - c.x, 0, q.z - c.z)) }
        let voti = prove.map { (d: $0, p: provaDritta(a, su: b, $0)) }, meglio = voti.sorted { $0.p.totale > $1.p.totale }
        func fuori(_ d: Punto) -> Punto { let g = assi.inversa.ruota(d); return hypot(g.x, g.z) < 0.005 ? zero : Punto(g.x, 0, g.z) }
        if libero {
            let p = centro(ia), q = centro(ib), circa = Punto(q.x - p.x, 0, q.z - p.z)
            guard let m = meglio.first(where: { $0.p.certa }) else {
                // Senza prove: sotto la scala, se resta dentro la casa, altrimenti al centro. Una sola fila di muri che coincide è un caso.
                return (fuori(meglio.filter { $0.p.scala && $0.p.vicini > 0.6 }.max { $0.p.vicini < $1.p.vicini }?.d ?? circa), .circa)
            }
            // Un'altra posizione lontana che vale quasi altrettanto: i dati non le distinguono (G4).
            let dubbio = meglio.contains { $0.p.certa && hypot($0.d.x - m.d.x, $0.d.z - m.d.z) > 0.5 && $0.p.totale > m.p.totale - 0.1 }
            return (fuori(m.d), dubbio ? .circa : m.p.scala ? .scala : .muri)
        }
        let ora = provaDritta(a, su: b, zero)
        func vale(_ q: Prova, _ d: Punto) -> Bool {
            guard q.totale > ora.totale + 0.1 else { return false }
            return [(abs(d.x), q.file.x, ora.file.x), (abs(d.z), q.file.z, ora.file.z)].allSatisfy { s, n, p in s < 0.05 || n >= 2 && n > p || q.scala && !ora.scala && n >= max(1, p) }
        }
        let buone = meglio.filter { vale($0.p, $0.d) }
        guard let m = buone.first else { return (zero, .fermo) }
        // Oltre 3 m, un piano rilevato nello stesso verso non è un errore di posa: può essere un'altra scala, o un'altra ala. Non si sposta e lo si dice.
        guard hypot(m.d.x, m.d.z) <= 3 else { return (zero, .circa) }
        if buone.contains(where: { hypot($0.d.x - m.d.x, $0.d.z - m.d.z) > 0.5 && $0.p.totale > m.p.totale - 0.1 }) { return (zero, .circa) }
        return (fuori(m.d), m.p.scala && !ora.scala ? .scala : .muri)
    }
}

extension Stanza { var pianta: [Punto] { superfici.filter { $0.tipo == .pavimento }.flatMap(Geometria.contorno) } }
extension Piano {
    public var interne: [Stanza] { stanze.filter { !$0.allAperto } }
    var avvisiPosa: [String] { stanze.allSatisfy(\.posata) ? [] : ["rilievo in corso"] }
    func mosso(_ t: Trasformata) -> Piano { guard t != .identita else { return self }; var f = self; for i in f.stanze.indices { Allineamento.colloca(&f.stanze[i], t, come: nil) }; return f }
    /// Le sole stanze confermate, se ce ne sono: una provvisoria può essere storta e non deve girare le altre.
    var certo: Piano { guard interne.contains(where: { $0.posata && !$0.pianta.isEmpty }) else { return self }; var f = self; f.stanze.removeAll { !$0.posata }; return f }
    /// Direzione prevalente dei muri, fra -45 e 45 gradi in senso orario.
    var inclinazioneMuri: Double { (Allineamento.direzione(certo.interne) ?? 0) * 180 / .pi }
}
