import Foundation

/// Uno strato di un muro. La scansione vede solo le superfici: gli strati li dichiara l'utente, ognuno con la sua origine (M9).
public struct Strato: Codable, Sendable, Equatable, Identifiable {
    public enum Origine: String, Codable, Sendable, CaseIterable {
        case visto, documento, ipotesi
        public var nome: String { switch self { case .visto: "visto"; case .documento: "da un documento"; case .ipotesi: "ipotesi" } }
    }
    public enum Materiale: String, Codable, Sendable, CaseIterable {
        case intonaco, intonacoCalce, intonacoCalceCemento, intonacoCemento, intonacoGesso
        case mattonePieno, mattoneForato, foratino, mattoneAlveolato, mattoneFacciaVista, bloccoCalcestruzzo, pietra, calcestruzzo, cementoArmato
        case isolante, fibraLegno, aria, cartongesso, legno, assito, piastrelle
        case tegoleCemento, tegoleLaterizio, tegoleGres, guaina, altro
        public var nome: String {
            switch self {
            case .intonaco: "Intonaco, tipo non noto"; case .intonacoCalce: "Intonaco di calce"; case .intonacoCalceCemento: "Intonaco di calce e cemento"; case .intonacoCemento: "Intonaco di cemento"; case .intonacoGesso: "Intonaco di gesso"
            case .mattonePieno: "Mattoni pieni"; case .mattoneForato: "Mattoni forati"; case .mattoneAlveolato: "Mattoni alveolati"; case .mattoneFacciaVista: "Mattoni a faccia vista"; case .foratino: "Foratini (quadrelli)"; case .bloccoCalcestruzzo: "Blocchi di calcestruzzo (bolognini)"; case .pietra: "Pietra"; case .calcestruzzo: "Calcestruzzo"; case .cementoArmato: "Cemento armato"
            case .isolante: "Isolante"; case .aria: "Intercapedine d'aria"; case .cartongesso: "Cartongesso"; case .legno: "Legno"; case .piastrelle: "Piastrelle"; case .altro: "Altro"
            case .fibraLegno: "Fibra di legno"; case .assito: "Assito o perline di legno"; case .tegoleCemento: "Tegole di cemento"; case .tegoleLaterizio: "Tegole o coppi di laterizio"; case .tegoleGres: "Tegole di grès"; case .guaina: "Guaina o telo impermeabile"
            }
        }
        /// Come si chiama nelle norme e in cantiere, per riconoscerlo. Il nome dialettale da solo cambia da zona a zona.
        public var precisazione: String? {
            switch self {
            case .bloccoCalcestruzzo: "Elemento per muratura di calcestruzzo vibrocompresso (UNI EN 771-3), forato, semipieno o multicamera. In alcune zone si chiama bolognino. Un formato comune è 25x20x40 cm: lo spessore dipende da come è posato."
            case .foratino: "Mattone forato in laterizio da tramezza, a 4 o 6 fori, di solito spesso 6-10 cm. In alcune zone si chiama quadrello."
            case .mattoneForato: "Laterizio forato, con più del 45% di fori. Se è un pezzo da tramezza di 6-10 cm scegli Foratini."
            default: nil
            }
        }
        /// W/(m K), valori indicativi della Provincia autonoma di Bolzano (CasaClima). Dove manca non se ne mette uno a caso: lo scrive l'utente dalla scheda del prodotto.
        public var conducibilita: Double? {
            switch self {
            case .intonacoCalce: 0.80; case .intonacoCalceCemento: 1.0; case .intonacoCemento: 1.4; case .intonacoGesso: 0.70
            case .mattonePieno: 0.70; case .mattoneForato, .foratino: 0.36; case .mattoneFacciaVista: 1.0; case .pietra: 2.3; case .calcestruzzo: 1.6; case .cementoArmato: 2.3
            default: nil
            }
        }
    }
    public var id: UUID
    public var materiale: Materiale
    /// Metri. Assente se non si sa.
    public var spessore: Double?
    public var origine: Origine
    /// W/(m K), scritta dall'utente: vale più di quella indicativa.
    public var conducibilita: Double?
    public init(id: UUID = UUID(), _ materiale: Materiale, spessore: Double? = nil, origine: Origine, conducibilita: Double? = nil) {
        self.id = id; self.materiale = materiale; self.spessore = spessore; self.origine = origine; self.conducibilita = conducibilita
    }
    public static let possibili = 0.001...2.0, conducibili = 0.005...10.0
    var valido: Bool { (spessore.map(Self.possibili.contains) ?? true) && (conducibilita.map(Self.conducibili.contains) ?? true) }

    /// Resistenza al calore, m² K/W. Nil se manca qualcosa.
    public var resistenza: Double? {
        guard let d = spessore else { return nil }
        if materiale == .aria {
            // Aria ferma, calore orizzontale: UNI EN ISO 6946. Oltre 30 cm la tabella non vale.
            let t: [(Double, Double)] = [(0, 0), (0.005, 0.11), (0.007, 0.13), (0.01, 0.15), (0.015, 0.17), (0.025, 0.18), (0.3, 0.18)]
            guard let k = t.indices.dropFirst().first(where: { d <= t[$0].0 }) else { return nil }
            return t[k - 1].1 + (t[k].1 - t[k - 1].1) * (d - t[k - 1].0) / (t[k].0 - t[k - 1].0)
        }
        return (conducibilita ?? materiale.conducibilita).map { d / $0 }
    }
}

/// Com'è fatto dentro un muro, su un piano (M9-M11). È distinta dallo spessore totale: le due cose si confrontano.
public struct Stratigrafia: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    /// Facce che formavano il muro quando è stata indicata.
    public var facce: [UUID]
    /// Il lato da cui comincia l'elenco. Assente se non si sa più quale fosse.
    public var da: SpessoreMuro.Rivestimento?
    public var strati: [Strato]
    public var indicata: Date
    public init(id: UUID = UUID(), facce: [UUID] = [], da: SpessoreMuro.Rivestimento? = nil, strati: [Strato], indicata: Date) {
        self.id = id; self.facce = facce; self.da = da; self.strati = strati; self.indicata = indicata
    }
    public var valida: Bool { !strati.isEmpty && strati.count <= 20 && strati.allSatisfy(\.valido) }
    /// Somma degli spessori noti; `completa` se ci sono tutti.
    public var somma: (metri: Double, completa: Bool) { (strati.compactMap(\.spessore).reduce(0, +), strati.allSatisfy { $0.spessore != nil }) }
    public var certa: Bool { strati.allSatisfy { $0.origine != .ipotesi } }

    /// Quanto calore passa, W/(m² K), per strati continui (UNI EN ISO 6946). Nil se di uno strato manca lo spessore o la conducibilità.
    public func trasmittanza(versoEsterno: Bool) -> Double? {
        let r = strati.compactMap(\.resistenza); guard r.count == strati.count, !r.isEmpty else { return nil }
        return 1 / (0.13 + r.reduce(0, +) + (versoEsterno ? 0.04 : 0.13))
    }
    /// Che cosa serve ancora per calcolarla.
    public var mancano: [String] {
        strati.filter { $0.resistenza == nil }.map { s in
            s.spessore == nil ? "lo spessore di «\(s.materiale.nome)»" : s.materiale == .aria ? "un'intercapedine non più larga di 30 cm" : "la conducibilità di «\(s.materiale.nome)»"
        }
    }
    /// Se si conosce il totale misurato e manca un solo spessore, quanto resta per quello strato. È un conto, non una misura: non si scrive da solo (M10).
    public func resto(su t: SpessoreMuro?) -> (strato: Strato, metri: Double)? {
        guard let v = t?.misura else { return nil }
        let ignoti = strati.filter { $0.spessore == nil }, r = v - somma.metri
        return ignoti.count == 1 && Strato.possibili.contains(r) ? (ignoti[0], r) : nil
    }
    func riportata(da prima: [Stanza], su dopo: [Stanza]) -> Stratigrafia? {
        guard let s = SpessoreMuro(facce: facce, origine: .stimato, minimo: nil, massimo: nil, rivestimento: da, indicato: indicata).riportato(da: prima, su: dopo) else { return nil }
        var r = self; r.da = s.rivestimento; return r
    }
}

extension Piano {
    /// Gli strati indicati per questo muro, i più recenti.
    public func strati(di m: MuroMaestro) -> Stratigrafia? {
        (stratigrafie ?? []).filter { !Set($0.facce).isDisjoint(with: m.facce) && muro(facce: $0.facce)?.facce.contains(m.id) == true }.max { $0.indicata < $1.indicata }
    }
    /// Gli strati non tornano con lo spessore indicato (M10). Con uno strato ignoto si vede solo se gli altri sono già troppi.
    public func dubbioStrati(_ s: Stratigrafia, di m: MuroMaestro) -> String? {
        s.dubbio(su: indicato(per: m), "il muro")
    }
}

extension Stratigrafia {
    func dubbio(su t: SpessoreMuro?, _ nome: String) -> String? {
        guard let t, t.minimo != nil || t.massimo != nil else { return nil }
        let (v, completa) = somma
        if completa ? t.ammette(v) : v <= (t.massimo ?? .infinity) + SpessoreMuro.tolleranza { return nil }
        return "gli strati fanno \(completa ? "" : "già ")\(SpessoreMuro.cm(v)), \(nome) è \(t.descrizione)"
    }
}

extension Proprieta {
    /// Annota gli strati di un muro, al posto di quelli che c'erano. Senza strati li toglie. Non sposta mai niente. Falso se non si può.
    public mutating func indica(_ s: Stratigrafia, muro: UUID, piano id: UUID) -> Bool {
        guard s.valida || s.strati.isEmpty, let f = edifici.flatMap(\.piani).first(where: { $0.id == id }), let m = f.muriMaestri.first(where: { $0.facce.contains(muro) }) else { return false }
        var s = s; s.facce = m.facce
        let vecchie = Set((f.stratigrafie ?? []).filter { f.muro(facce: $0.facce)?.facce.contains(m.id) == true }.map(\.id)).union([s.id])
        let altre = (f.stratigrafie ?? []).filter { !vecchie.contains($0.id) }.compactMap { x -> Stratigrafia? in var x = x; x.facce.removeAll(where: m.facce.contains); return x.facce.isEmpty ? nil : x }
        let tutte = altre + (s.strati.isEmpty ? [] : [s])
        for e in edifici.indices { for k in edifici[e].piani.indices where edifici[e].piani[k].id == id { edifici[e].piani[k].stratigrafie = tutte.isEmpty ? nil : tutte } }
        return true
    }
}

extension Proprieta {
    /// Gli altri muri con lo stesso ruolo che non hanno ancora strati: su quel piano, o in tutta la casa (M12).
    public func muriSenzaStrati(come muro: UUID, piano id: UUID, ovunque: Bool) -> [(piano: UUID, muro: Piano.MuroMaestro)] {
        let piani = edifici.flatMap(\.piani)
        guard let r = piani.first(where: { $0.id == id })?.muriMaestri.first(where: { $0.facce.contains(muro) }) else { return [] }
        return piani.filter { ovunque || $0.id == id }.flatMap { f in f.muriMaestri.filter { $0.ruolo.esterno == r.ruolo.esterno && !$0.facce.contains(muro) && f.strati(di: $0) == nil }.map { (f.id, $0) } }
    }
    /// Gli altri muri con lo stesso ruolo sono fatti allo stesso modo: prendono materiali e origine, dallo stesso lato, interno o esterno.
    /// Gli spessori valgono solo dove il muro ha indicato lo stesso totale (M2). Restituisce quanti ne ha riempiti.
    public mutating func estendiStrati(da muro: UUID, piano id: UUID, ovunque: Bool) -> Int {
        guard let f = edifici.flatMap(\.piani).first(where: { $0.id == id }), let m = f.muriMaestri.first(where: { $0.facce.contains(muro) }), let s = f.strati(di: m) else { return 0 }
        func interno(_ f: Piano, _ m: Piano.MuroMaestro) -> Punto? { f.facce.first { $0.id == m.id }?.interno }
        let dentro: Bool? = s.da.flatMap(f.versoRivestito).flatMap { v in interno(f, m).map { v.x * $0.x + v.z * $0.z > 0 } }
        var n = 0
        for x in muriSenzaStrati(come: muro, piano: id, ovunque: ovunque) {
            guard let g = edifici.flatMap(\.piani).first(where: { $0.id == x.piano }) else { continue }
            let t = g.indicato(per: x.muro), uguale = s.somma.completa && t.map { ($0.minimo != nil || $0.massimo != nil) && $0.ammette(s.somma.metri) } == true
            var c = Stratigrafia(strati: s.strati.map { Strato($0.materiale, spessore: uguale ? $0.spessore : nil, origine: $0.origine, conducibilita: $0.conducibilita) }, indicata: s.indicata)
            if let dentro, let i = interno(g, x.muro) { c.da = g.rivestimento(di: x.muro, verso: dentro ? i : Punto(-i.x, 0, -i.z), spessore: nil) }
            if indica(c, muro: x.muro.id, piano: x.piano) { n += 1 }
        }
        return n
    }
}

/// Com'è fatto un tramezzo tipico di un piano: vale per i muri interni non segnati come perimetrali o portanti (M14).
public struct Tramezzi: Codable, Sendable, Equatable {
    /// Totale misurato, intonaci compresi. Metri; assente se non si sa.
    public var spessore: Double?
    public var strati: [Strato]
    public var indicati: Date
    public init(spessore: Double?, strati: [Strato], indicati: Date) { self.spessore = spessore; self.strati = strati; self.indicati = indicati }
    var valido: Bool { (spessore.map(SpessoreMuro.possibili.contains) ?? true) && (strati.isEmpty ? spessore != nil : stratigrafia.valida) }
    public var totale: SpessoreMuro? { spessore.map { .misurato($0, indicato: indicati) } }
    public var stratigrafia: Stratigrafia { Stratigrafia(strati: strati, indicata: indicati) }
    public var dubbio: String? { stratigrafia.dubbio(su: totale, "il tramezzo") }
    public var descrizione: String { [spessore.map { "misurati \(SpessoreMuro.cm($0))" }, strati.isEmpty ? nil : strati.count == 1 ? "1 strato" : "\(strati.count) strati"].compactMap { $0 }.joined(separator: ", ") }
}

extension Proprieta {
    /// Annota com'è fatto un tramezzo tipico, su un piano o su tutti. Non sposta mai niente. Senza spessore né strati lo toglie. Falso se non si può.
    public mutating func indicaTramezzi(_ t: Tramezzi, piano id: UUID, ovunque: Bool) -> Bool {
        let vuoto = t.spessore == nil && t.strati.isEmpty
        guard vuoto || t.valido, edifici.flatMap(\.piani).contains(where: { $0.id == id }) else { return false }
        for e in edifici.indices { for f in edifici[e].piani.indices where ovunque || edifici[e].piani[f].id == id {
            var c = t; c.strati = t.strati.map { var s = $0; s.id = UUID(); return s }
            edifici[e].piani[f].tramezzi = vuoto ? nil : c
        } }
        return true
    }
}

/// Muri diffusi in Italia per periodo e spessore: servono a proporre un'ipotesi, mai a dire com'è un muro (M11).
/// Dati: IEE Projects TABULA + EPISCOPE (www.episcope.eu), Fascicolo sulla tipologia edilizia italiana, Politecnico di Torino, 2014, tabella 4.
public struct TipoMuro: Sendable, Equatable, Identifiable {
    public let nome: String
    let dal, al: Int
    /// Metri e W/(m² K).
    public let spessore, trasmittanza: Double
    let oltre: Bool
    let sequenza: [Strato.Materiale]
    public var id: String { "\(nome) \(spessore)" }
    public static let fonte = "IEE Projects TABULA + EPISCOPE (www.episcope.eu)"
    public var periodo: String { dal == 0 ? "fino al \(al)" : al == 9999 ? "dal \(dal)" : "\(dal)-\(al)" }
    public var descrizione: String { "\(oltre ? "da " : "")\(SpessoreMuro.cm(spessore)), \(periodo)" }
    /// Strati tutti ipotizzati e senza spessore: la fonte dà solo quello totale.
    public var strati: [Strato] { sequenza.map { Strato($0, origine: .ipotesi) } }

    private static func v(_ n: String, _ dal: Int, _ al: Int, _ s: [Strato.Materiale], oltre: Bool = false, _ t: [(Double, Double)]) -> [TipoMuro] {
        t.map { TipoMuro(nome: n, dal: dal, al: al, spessore: $0.0, trasmittanza: $0.1, oltre: oltre, sequenza: s) }
    }
    public static let tutti: [TipoMuro] =
        v("Pietra intonacata", 0, 1920, [.intonaco, .pietra, .intonaco], [(0.45, 2.40), (0.60, 2.00)])
        + v("Pietra listata con mattoni", 0, 1930, [.intonaco, .pietra, .mattonePieno, .intonaco], [(0.40, 1.61), (0.60, 1.19)])
        + v("Mattoni pieni", 1900, 1950, [.intonaco, .mattonePieno, .intonaco], [(0.25, 2.01), (0.38, 1.48), (0.50, 1.14), (0.62, 1.02)])
        + v("Cassa vuota con forati", 1930, 1975, [.intonaco, .mattoneForato, .aria, .mattoneForato, .intonaco], [(0.30, 1.15), (0.40, 1.10)])
        + v("Cassa vuota, faccia vista e forati", 1930, 1975, [.intonaco, .mattoneForato, .aria, .mattoneFacciaVista], [(0.40, 1.26)])
        + v("Mattoni forati", 1950, 1975, [.intonaco, .mattoneForato, .intonaco], [(0.25, 1.76), (0.40, 1.26)])
        + v("Calcestruzzo", 1955, 1975, [.intonaco, .calcestruzzo, .intonaco], [(0.18, 3.40), (0.30, 2.80)])
        + v("Cassa vuota con forati, poco isolata", 1976, 1990, [.intonaco, .mattoneForato, .isolante, .aria, .mattoneForato, .intonaco], [(0.30, 0.78), (0.40, 0.76)])
        + v("Mattoni forati, poco isolati", 1976, 1990, [.intonaco, .mattoneForato, .isolante, .intonaco], [(0.25, 0.80), (0.40, 0.76)])
        + v("Calcestruzzo, poco isolato", 1976, 1990, [.intonaco, .calcestruzzo, .isolante, .intonaco], [(0.18, 0.82), (0.30, 0.79)])
        + v("Cassa vuota con forati, isolata", 1991, 2005, [.intonaco, .mattoneForato, .isolante, .aria, .mattoneForato, .intonaco], oltre: true, [(0.30, 0.59)])
        + v("Mattoni forati, isolati", 1991, 2005, [.intonaco, .mattoneForato, .isolante, .intonaco], [(0.25, 0.61), (0.40, 0.59)])
        + v("Calcestruzzo, isolato", 1991, 2005, [.intonaco, .calcestruzzo, .isolante, .intonaco], [(0.18, 0.62), (0.30, 0.60)])

    /// I tipi compatibili con ciò che si sa, dal più vicino per spessore. Senza anno e senza spessore non si propone niente.
    public static func compatibili(anno: Int?, spessore s: SpessoreMuro?) -> [TipoMuro] {
        // La fonte non dice se l'intonaco è compreso: qualche centimetro in più o in meno non esclude.
        let margine = 0.04, basso = s?.minimo ?? s?.massimo, alto = s?.massimo ?? s?.minimo
        guard anno != nil || basso != nil else { return [] }
        func scarto(_ t: TipoMuro) -> Double {
            guard let s, let basso, let alto else { return 0 }
            if t.oltre, alto >= t.spessore { return 0 }
            if s.origine == .stimato, s.massimo == nil, t.spessore >= basso { return 0 }
            if s.origine == .stimato, s.minimo == nil, t.spessore <= alto { return 0 }
            return max(0, basso - t.spessore, t.spessore - alto)
        }
        return tutti.enumerated().filter { x in (anno.map { $0 >= x.element.dal && $0 <= x.element.al } ?? true) && scarto(x.element) <= margine + 1e-9 }
            .sorted { (scarto($0.element), $0.offset) < (scarto($1.element), $1.offset) }.map(\.element)
    }
}
