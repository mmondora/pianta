import ARKit
import CoreLocation
import Observation
import PiantaCore

/// Terrazzi e spazi aperti: si segnano gli angoli del pavimento con la fotocamera e si mettono bandierine con il GPS.
/// Per partire l'utente indica sulla pianta dove si trova e mira i due angoli di un muro. Nessuna immagine viene salvata.
@MainActor @Observable
final class RipresaEsterna {
    enum Fase: Equatable { case preparazione, dove, angoloSinistro, angoloDestro, attiva, errore(String) }

    /// Stessa ripresa, cinque usi: segnare un'area all'aperto, mettere bandierine GPS, indicare gli oggetti di una stanza o un capo di una scala,
    /// oppure solo dire dove si è, prima di acquisire una stanza.
    enum Scopo: Equatable { case esterno, bandierine, impianti, scala(Scala, alto: Bool), stanza }
    let scopo: Scopo
    /// Oggetti e scale seguono la stanza in cui ci si orienta; terrazzi e bandierine valgono per tutta la casa.
    private var perStanza: Bool { switch scopo { case .esterno, .bandierine: false; case .impianti, .scala, .stanza: true } }
    /// Bordo del gradino, due punti, e poi i punti in cui la scala gira.
    private(set) var capo: [Punto] = []
    private var davanti: Punto?
    private(set) var finita = false
    /// Oggetto toccato nell'immagine, in attesa di sapere cos'è.
    var toccato: Impianto?
    private var quotaToccata = 0.0
    /// Falso finché l'altezza della ripresa è solo presunta: gli oggetti avrebbero un'altezza sbagliata.
    private(set) var pavimentoVisto = false
    /// Vero se il telefono l'ha riconosciuto come pavimento: quello soltanto visto sotto il telefono può essere un letto.
    private var pavimentoCerto = false
    private var quotaPavimento = 0.0

    private(set) var fase = Fase.preparazione
    /// Coordinate della pianta; senza pianta, quelle della ripresa.
    private(set) var angoli: [Punto] = []
    private(set) var aste: [Asta] = []
    struct Asta: Equatable { let id: UUID; var p: Punto }
    private(set) var io: Punto?
    /// Punto al centro dello schermo. Nil se non è affidabile.
    private(set) var mira: Punto?
    private(set) var avviso: String?
    private(set) var messe = 0
    private(set) var attesa: Attesa?
    /// Il muro da mirare e gli altri fra cui passare.
    private(set) var muro: MuroDavanti?
    private var scelte: [MuroDavanti] = []
    private var primoAngolo: Punto?
    let gps = FonteGPS()
    /// Per acquisire una stanza è quella della ripresa, che deve continuare: qui non si ferma.
    let sessione: ARSession

    /// Il tempo si conta dalla prima lettura buona: il GPS può metterci un po' a partire.
    struct Attesa { var media = MediaGPS(); let tocco: Double; var inizio: Double?; let ripresa: Punto?; var restano: Int }

    private let modello: ModelloApp
    let proprietaID: UUID
    let pianoID: UUID
    /// La stanza su cui ci si è orientati. Nil se si continua senza pianta.
    private var base: Stanza?
    /// Dalla ripresa alla pianta.
    private(set) var versoPianta = Trasformata.identita
    /// Ciò che dipende dall'ultimo orientamento: se era sbagliato, si toglie.
    private var sicuri = 0
    private var recenti: [UUID] = []
    private var impiantiRecenti: [UUID] = []
    /// Oggetti segnati prima di vedere il pavimento, con l'altezza letta nella ripresa: appena lo si vede diventa quella vera.
    private var senzaPavimento: [UUID: Double] = [:]
    /// Oggetti la cui altezza conta dal pavimento di questa ripresa.
    private var misuratiQui: [UUID] = []
    /// Oggetti già segnati e misurati ora, com'erano prima: se la posizione era sbagliata, tornano così.
    private var primaDiMisurare: [UUID: Impianto] = [:]
    private let inCorsoID = UUID()
    private var ciclo: Task<Void, Never>?
    private var ignoraFino: TimeInterval = 0
    private var ultimoFotogramma: TimeInterval = 0
    /// Nil finché ARKit non dà la prima posizione: avviarsi richiede qualche secondo e non è una perdita.
    private var ultimoBuono: Double?
    private let guardia = Guardia()
    private var fermata = false
    private var ultimaPosa: Punto?

    #if targetEnvironment(simulator)
    static let durata = 2.0
    #else
    static let durata = 30.0
    #endif

    init(modello: ModelloApp, proprietaID: UUID, pianoID: UUID, scopo: Scopo = .esterno, sessione: ARSession = ARSession()) { self.sessione = sessione; self.scopo = scopo; self.modello = modello; self.proprietaID = proprietaID; self.pianoID = pianoID }

    private var piano: Piano? { modello.trova(proprietaID)?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    /// Le stanze di posizione certa e l'area che si sta segnando.
    var mostrato: Piano {
        let conPianta = base != nil || angoli.isEmpty
        // Gli oggetti seguono la loro stanza: per segnarli basta quella in cui ci si orienta, anche se la sua posizione è provvisoria.
        let tutte = perStanza && (fase != .attiva || base == nil)
        let stanze = conPianta ? (piano?.stanze ?? []).filter { tutte || (perStanza && base?.posata == false ? $0.id == base?.id : $0.posata || $0.id == base?.id) } : []
        return Piano(nome: piano?.nome ?? "", indice: 0, quota: piano?.quota ?? 0, stanze: stanze + [Stanza.inCorso(angoli, id: inCorsoID)].compactMap { $0 })
    }
    var riallineata: Bool { base?.posata == true }
    /// Dove ci si trova, da passare alla ripresa della stanza.
    var ancora: Ancora? { fase == .attiva ? base.map { Ancora(stanza: $0, versoPianta: versoPianta, pavimentoVisto: pavimentoVisto) } : nil }
    var conPianta: Bool { base != nil }
    var inAvvio: Bool { ultimoBuono == nil }
    var altriMuri: Bool { scelte.count > 1 }
    /// Ciò che si perde se l'ultimo orientamento era sbagliato.
    var daRifare: Bool { angoli.count > sicuri || !recenti.isEmpty || !impiantiRecenti.isEmpty || !primaDiMisurare.isEmpty || !capo.isEmpty }
    var latoInCorso: Double? { fase != .attiva ? nil : angoli.last.flatMap { a in mira.map { distanza(a, $0) } } }
    var area: Double? { angoli.count >= 3 && !Geometria.siIncrocia(angoli) ? Geometria.area(angoli) : nil }
    private func distanza(_ a: Punto, _ b: Punto) -> Double { hypot(a.x - b.x, a.z - b.z) }

    func avvia() async {
        guard fase == .preparazione, ciclo == nil else { return }
        if scopo == .bandierine { gps.riscalda() }
        #if !targetEnvironment(simulator)
        guardia.ferma = { [weak self] in self?.interrotta() }; guardia.riparte = { [weak self] in self?.tornata() }
        // Nella ripresa di una stanza il delegato può essere di RoomPlan: le interruzioni si riconoscono dai fotogrammi fermi.
        if scopo != .stanza { sessione.delegate = guardia }
        guard await AVCaptureDevice.requestAccess(for: .video) else { fase = .errore("Consenti la fotocamera in Impostazioni."); return }
        guard ARWorldTrackingConfiguration.isSupported else { fase = .errore("Questo dispositivo non può seguire la posizione."); return }
        guard fase == .preparazione else { return }
        #endif
        riprendiBozza()
        if mostrato.stanze.isEmpty { if perStanza { fase = .errore("Su questo piano non ci sono ancora stanze: rilevane una, poi torna qui."); return }; senzaPianta() } else { esegui(); fase = .dove }
        ciclo = Task { [weak self] in while !Task.isCancelled { self?.passo(); try? await Task.sleep(for: .milliseconds(100)) } }
    }

    private func esegui() {
        ignoraFino = sessione.currentFrame?.timestamp ?? 0; ultimaPosa = nil; mira = nil; io = nil; ultimoBuono = nil
        #if !targetEnvironment(simulator)
        let c = ARWorldTrackingConfiguration()
        c.planeDetection = [.horizontal, .vertical]
        // Con la mesh del LiDAR muri e pavimento si trovano anche dove sono uniformi.
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) { c.sceneReconstruction = .mesh }
        sessione.run(c, options: [.resetTracking, .removeExistingAnchors])
        #endif
    }

    /// Coordinate nuove, senza legame con le stanze: il terrazzo andrà sistemato in Allinea stanze.
    func senzaPianta() {
        if scopo == .esterno { Self.togliBozza(pianoID) }
        base = nil; versoPianta = .identita; angoli = []; aste = []; sicuri = 0; recenti = []; impiantiRecenti = []; senzaPavimento = [:]; misuratiQui = []; toccato = nil; avviso = nil; muro = nil
        esegui(); fase = .attiva
    }

    /// Via gli angoli segnati, ma la pianta resta: si ricomincia indicando dove si è.
    func buttaAngoli() {
        guard fase == .dove else { return }
        angoli = []; sicuri = 0; base = nil; muro = nil; avviso = nil; Self.togliBozza(pianoID)
        if mostrato.stanze.isEmpty { senzaPianta() }
    }

    // MARK: orientamento

    /// L'utente ha toccato la pianta nel punto in cui si trova.
    func sono(qui p: Punto) {
        guard fase == .dove || fase == .angoloSinistro else { return }
        scelte = MuroDavanti.scelte(da: p, in: mostrato, inCorso: inCorsoID); muro = scelte.first; primoAngolo = nil; mira = nil
        fase = muro == nil ? .dove : .angoloSinistro
        avviso = muro == nil ? "Qui non c'è un muro da mirare. Tocca l'interno di una stanza" + (angoli.count >= 2 ? " o vicino a un lato già segnato." : ".") : nil
    }
    func altroMuro() {
        guard fase == .angoloSinistro, let muro, let i = scelte.firstIndex(of: muro) else { return }
        self.muro = scelte[(i + 1) % scelte.count]; avviso = nil; mira = nil
    }
    /// Il punto toccato era sbagliato, o l'angolo sinistro è da rifare.
    func tornaAlPunto() { if fase == .angoloSinistro || fase == .angoloDestro { avviso = nil; primoAngolo = nil; muro = nil; fase = .dove } }

    func segnaAngoloMuro() {
        guard let muro, let p = mira, let f = fotocamera() else { return }
        if fase == .angoloSinistro { primoAngolo = p; avviso = nil; fase = .angoloDestro; mira = nil; return }
        guard fase == .angoloDestro, let sx = primoAngolo else { return }
        let terra = pavimento(sotto: f)
        switch muro.orienta(sinistra: sx, destra: p, pavimento: terra?.quota ?? f.y - 1.4, fotocamera: f) {
        case .orientata(let t):
            pavimentoVisto = terra != nil; pavimentoCerto = terra?.certa == true; quotaPavimento = terra?.quota ?? f.y - 1.4
            versoPianta = t
            let prima = base?.id
            if muro.stanzaID != inCorsoID { base = piano?.stanze.first { $0.id == muro.stanzaID } }
            sicuri = angoli.count; recenti = []; impiantiRecenti = []; senzaPavimento = [:]; misuratiQui = []; primaDiMisurare = [:]; primoAngolo = nil; mira = nil; avviso = nil; fase = .attiva
            // I punti della scala valgono rispetto alla stanza di prima: due stanze possono non essere allineate fra loro.
            if !capo.isEmpty, prima != base?.id { capo = []; davanti = nil; avviso = "Ora sei in un'altra stanza: segna di nuovo i due estremi del gradino." }
        case .lunghezza(let d):
            primoAngolo = nil; mira = nil; fase = .angoloSinistro
            let m = { (v: Double) in v.formatted(.number.precision(.fractionLength(2))) }
            avviso = "Fra i due angoli ho misurato \(m(d)) m, ma questo muro è lungo \(m(muro.lunghezza)) m. Riprova, oppure scegli un altro muro."
        case .scambiati:
            primoAngolo = nil; mira = nil; fase = .angoloSinistro
            avviso = "I due angoli sembrano scambiati. Comincia da quello a sinistra, guardando il muro."
        }
    }

    /// L'omino è nel posto sbagliato: ciò che è stato segnato con questo orientamento non vale.
    func riposiziona() {
        guard fase == .attiva, conPianta else { return }
        attesa = nil
        angoli.removeLast(max(0, angoli.count - sicuri)); salvaBozza()
        capo = []; davanti = nil
        let tolte = recenti; recenti = []
        aste.removeAll { tolte.contains($0.id) }
        if !tolte.isEmpty { avviso = modello.modificaBandierine(proprietaID, conserva: false) { v in for i in v.indices where tolte.contains(v[i].id) { v[i].posizione = nil; v[i].stanzaID = nil } } } else { avviso = nil }
        let oggetti = impiantiRecenti; impiantiRecenti = []; senzaPavimento = [:]; misuratiQui = []; toccato = nil
        let tornano = primaDiMisurare, f = piano; primaDiMisurare = [:]
        if !oggetti.isEmpty || !tornano.isEmpty, let e = modello.modificaImpianti(proprietaID, conserva: false, { v in
            v.removeAll { oggetti.contains($0.id) }
            for k in v.indices { if var o = tornano[v[k].id] { o = f?.con(v[k].tipo, energia: v[k].energia, o) ?? o; o.nota = v[k].nota; o.casa = v[k].casa; v[k] = o } }
        }) { avviso = e }
        muro = nil; esegui(); fase = .dove
    }

    /// App in secondo piano, chiamata o fotocamera usata da altri.
    func interrotta() {
        fermata = true
        let c = attesa != nil
        attesa = nil
        if (fase == .attiva && !(scopo == .bandierine && !conPianta)) || fase == .angoloDestro { perdi() }
        if c { avviso = "Bandierina annullata: tieni Pianta aperta e resta fermo." }
    }
    /// Dopo un'interruzione ARKit può ripartire con un'altra origine: si riparte da capo, dichiaratamente.
    func tornata() { if fermata { fermata = false; if fase != .preparazione, !inErrore { esegui() } } }
    private var inErrore: Bool { if case .errore = fase { true } else { false } }

    private func perdi() {
        // Una bandierina legata alla pianta richiede di sapere che non ci si è mossi.
        let coda = attesa?.ripresa != nil ? " La bandierina va rifatta." : ""
        if !coda.isEmpty { attesa = nil }
        // Un oggetto già toccato è già misurato: il foglio resta aperto e si può ancora salvare.
        primoAngolo = nil
        if fase == .angoloDestro {
            esegui(); fase = .angoloSinistro; avviso = "Ho perso la posizione: ricomincia dall'angolo a sinistra."; return
        }
        muro = nil
        // Gli angoli sono in coordinate della pianta: orientandosi di nuovo restano validi, anche solo sui lati già segnati.
        if conPianta || zip(angoli, angoli.dropFirst()).contains(where: { distanza($0, $1) >= MuroDavanti.minimo }) {
            esegui(); fase = .dove
            avviso = "Ho perso la posizione. Indica di nuovo dove sei" + (!capo.isEmpty ? ": i punti segnati restano." : angoli.isEmpty ? "." : ": gli angoli segnati restano, e puoi mirare anche un lato già segnato.") + coda
        } else {
            senzaPianta(); avviso = "Ho perso la posizione: ricomincia dal primo angolo." + coda
        }
    }

    // MARK: fotocamera

    #if targetEnvironment(simulator)
    /// Origine della ripresa SIMULATA rispetto alla pianta: l'orientamento deve ritrovarla.
    static let finta = Trasformata(rotazioneY: 0.4, x: 2, y: 0.5, z: -1)
    #endif

    /// Posizione della fotocamera nella ripresa, solo se ARKit la considera affidabile.
    private func fotocamera() -> Punto? {
        #if targetEnvironment(simulator)
        let q = fase == .attiva && perStanza ? Punto(2, 1.4 + (piano?.quota ?? 0), 1.5) : fase == .attiva ? Punto([0, 30, 30, 0][messe % 4], 1.4, [0, 0, 24, 24][messe % 4]) : Punto(muro?.qui.x ?? 0, 1.4, muro?.qui.z ?? 0)
        return Self.finta.inversa.applica(q)
        #else
        guard let f = sessione.currentFrame, f.timestamp > ignoraFino, case .normal = f.camera.trackingState else { return nil }
        return Punto(simd_make_float3(f.camera.transform.columns.3))
        #endif
    }

    private func pavimento(sotto f: Punto) -> (quota: Double, certa: Bool)? {
        #if targetEnvironment(simulator)
        if scopo == .impianti, impiantiRecenti.isEmpty, ProcessInfo.processInfo.arguments.contains("-prova-senza-pavimento") { return nil }
        return (Self.finta.inversa.applica(Punto(0, 0, 0)).y, true)
        #else
        guard let foto = sessione.currentFrame else { return nil }
        let certe = foto.anchors.compactMap { a -> (quota: Double, area: Double)? in
            guard let p = a as? ARPlaneAnchor, p.alignment == .horizontal, p.classification == .floor else { return nil }
            return (Double((p.transform * simd_float4(p.center, 1)).y), Double(p.planeExtent.width * p.planeExtent.height))
        }
        let giu = ARRaycastQuery(origin: simd_float3(Float(f.x), Float(f.y), Float(f.z)), direction: simd_float3(0, -1, 0), allowing: .estimatedPlane, alignment: .horizontal)
        return Pavimento.quota(telefono: f.y, certe: certe, sotto: sessione.raycast(giu).first.map { Double($0.worldTransform.columns.3.y) })
        #endif
    }

    /// Al centro dello schermo, nelle coordinate della ripresa: il pavimento per i terrazzi, qualunque superficie per gli angoli dei muri.
    private func alCentro(_ f: Punto) -> Punto? {
        #if targetEnvironment(simulator)
        let q = switch fase { case .angoloSinistro: muro?.sinistra; case .angoloDestro: muro?.destra
        case .attiva where perStanza:
            // Scala SIMULATA: larga 1 m, parte a ovest e gira una volta.
            if case .scala(_, let alto) = scopo { Optional((alto ? [Punto(-2, 0, 3.5), Punto(-1, 0, 3.5), Punto(-1.5, -1, 5)] : [Punto(1, 0, 0.5), Punto(1, 0, 1.5), Punto(-1.5, 1, 1)])[capo.count % 3]) } else { Punto?.none }
        // Terrazzo SIMULATO di 4 x 3 m accanto alle stanze dimostrative.
        default: [Punto(7.2, -0.1, 0), Punto(11.2, -0.1, 0), Punto(11.2, -0.1, 3), Punto(7.2, -0.1, 3)][angoli.count % 4] }
        return q.map(Self.finta.inversa.applica)
        #else
        let terrazzo = fase == .attiva
        guard let q = sessione.currentFrame?.raycastQuery(from: CGPoint(x: 0.5, y: 0.5), allowing: .estimatedPlane, alignment: terrazzo ? .horizontal : .any),
              let r = sessione.raycast(q).first else { return nil }
        let p = Punto(simd_make_float3(r.worldTransform.columns.3)), d = distanza(f, p)
        // Lontano dai piedi un piccolo errore d'angolo diventa decine di centimetri.
        return terrazzo ? (d <= 4 && f.y - p.y > 0.5 ? p : nil) : (0.3...6).contains(d) ? p : nil
        #endif
    }

    private func passo() {
        let ora = ProcessInfo.processInfo.systemUptime
        aggiornaBandierina(ora)
        guard fase != .preparazione, !inErrore, !fermata else { return }
        let f = fotocamera()
        #if targetEnvironment(simulator)
        ultimoBuono = ora
        #else
        let t = sessione.currentFrame?.timestamp ?? 0, fermo = t == ultimoFotogramma
        ultimoFotogramma = t
        // Fotocamera coperta, interrotta o posizione che salta: ARKit può ripartire spostato di metri.
        // Camminando con la posizione incerta per un attimo si fa più di un metro: la soglia cresce con il tempo passato.
        let salto = f.flatMap { q in ultimaPosa.map { distanza(q, $0) > 1 + 2 * (ora - (ultimoBuono ?? ora)) } } ?? false
        if f != nil && !fermo { ultimoBuono = ora; ultimaPosa = f }
        if salto || ultimoBuono.map({ ora - $0 > 2 }) ?? false {
            // Prima di aver segnato qualcosa non c'è nulla da perdere.
            // Senza pianta le bandierine usano solo il GPS: la posizione della fotocamera non serve.
            if (fase == .attiva && !(scopo == .bandierine && !conPianta)) || fase == .angoloDestro { perdi() } else { ultimaPosa = nil; ultimoBuono = nil; mira = nil }
            return
        }
        #endif
        let m = fase == .dove || (fase == .attiva && [.impianti, .bandierine, .stanza].contains(scopo)) ? nil : f.flatMap(alCentro)
        mira = fase == .attiva ? m.map(versoPianta.applica) : m
        if scopo == .impianti || scopo == .stanza, fase == .attiva, let f { correggiPavimento(f) }
        io = fase == .attiva ? f.map(versoPianta.applica) : nil
    }

    /// L'altezza degli oggetti parte dal pavimento. Se si scopre che era sbagliato, si correggono anche gli oggetti appena segnati.
    private func correggiPavimento(_ f: Punto) {
        guard toccato == nil, let (y, certa) = pavimento(sotto: f), !pavimentoVisto || (certa && !pavimentoCerto) || (certa == pavimentoCerto && y < quotaPavimento - 0.03) else { return }
        let salto = quotaPavimento - y, misurati = pavimentoVisto && abs(salto) > 0.03 ? Set(misuratiQui) : []
        if !misurati.isEmpty { guard modello.modificaImpianti(proprietaID, { v in for k in v.indices where misurati.contains(v[k].id) { v[k].posizione.y += salto } }) == nil else { return } }
        versoPianta = Trasformata(y: salto).componi(versoPianta)
        quotaPavimento = y; pavimentoVisto = true; pavimentoCerto = certa
        let attesi = senzaPavimento; senzaPavimento = [:]
        guard !attesi.isEmpty else { return }
        // Le altezze erano già state lette: mancava solo da dove contarle.
        if modello.modificaImpianti(proprietaID, { v in for k in v.indices { if let h = attesi[v[k].id], v[k].altezzaTipica == true { v[k].posizione.y = self.versoPianta.applica(Punto(0, h, 0)).y; v[k].altezzaTipica = nil } } }) == nil { misuratiQui += attesi.keys; avviso = "Ora vedo il pavimento: l'altezza è misurata." } else { senzaPavimento = attesi; pavimentoVisto = false }
    }

    // MARK: scale

    func segnaCapo() {
        guard fase == .attiva, base != nil, let p = mira, let io else { return }
        if let a = capo.first, capo.count == 1, !Scala.larghezze.contains(distanza(a, p)) {
            avviso = "Fra i due estremi ci sono \(Disegno.metri(distanza(a, p))) m: mira l'altro estremo dello stesso gradino."; return
        }
        if capo.count == 1 { davanti = io }
        capo.append(p); avviso = nil
    }
    func togliCapo() { if !capo.isEmpty { capo.removeLast() }; avviso = nil }

    /// Restituisce il messaggio d'errore, o nil se salvato.
    func salvaCapo() -> String? {
        guard case .scala(let s, let alto) = scopo, capo.count >= 2, let davanti, let base else { return "Segna prima i due estremi del gradino." }
        // Il bordo sta sul pavimento della stanza: l'altezza la dà quella.
        let y = Allineamento.quota(base) ?? capo[0].y, bordo = capo.prefix(2).map { Punto($0.x, y, $0.z) }
        guard let c = Scala.Capo(bordo: bordo[0], bordo[1], giri: Array(capo.dropFirst(2)), da: davanti, stanzaID: base.id) else { return "I due estremi sono troppo vicini o troppo lontani." }
        guard modello.modifica(proprietaID, { $0.segna(s, alto: alto, c) }) else { return "Non salvato: riprova." }
        capo = []; finita = true
        return nil
    }

    // MARK: bozza

    /// Gli angoli di un'area non ancora salvata, su disco: sopravvivono a uscita, chiusura dell'app e batteria scarica.
    private struct Bozza: Codable { var angoli: [Punto]; var stanzaID: UUID; var collocazione: Trasformata? }
    private static func chiave(_ piano: UUID) -> String { "bozza-area-\(piano)" }
    static func haBozza(_ piano: UUID) -> Bool { UserDefaults.standard.data(forKey: chiave(piano)) != nil }
    static func togliBozza(_ piano: UUID) { UserDefaults.standard.removeObject(forKey: chiave(piano)) }
    private func salvaBozza() {
        guard scopo == .esterno else { return }
        // Senza pianta le coordinate valgono solo per questa ripresa.
        guard let base, !angoli.isEmpty, let d = try? JSONEncoder().encode(Bozza(angoli: angoli, stanzaID: base.id, collocazione: base.collocazione)) else { Self.togliBozza(pianoID); return }
        UserDefaults.standard.set(d, forKey: Self.chiave(pianoID))
    }
    private func riprendiBozza() {
        guard scopo == .esterno, angoli.isEmpty, let d = UserDefaults.standard.data(forKey: Self.chiave(pianoID)), let b = try? JSONDecoder().decode(Bozza.self, from: d),
              let s = piano?.stanze.first(where: { $0.id == b.stanzaID }) else { return }
        // Se intanto la stanza è stata spostata, gli angoli la seguono.
        let t = (s.collocazione ?? .identita).componi((b.collocazione ?? .identita).inversa)
        base = s; angoli = b.angoli.map(t.applica); sicuri = angoli.count
        avviso = "Ho ritrovato un'area non salvata, con \(angoli.count) angoli. Indica dove sei per continuarla" + (angoli.count >= 3 ? ", oppure salvala così." : ".")
    }

    // MARK: oggetti

    var impianti: [Impianto] { (modello.trova(proprietaID)?.impianti ?? []).filter { $0.pianoID == pianoID } }
    func connessi(_ i: Impianto) -> Connessi { modello.connessi(proprietaID, stanza: i.stanzaID, tranne: i.id) }
    func luogo(_ i: Impianto) -> String { piano.map { luogoImpianto(i, in: $0) } ?? "" }
    func vicini(a i: Impianto) -> [Impianto] { Piano.vicini(a: i, fra: impianti) }
    func giaSegnato(_ i: Impianto) -> Bool { impianti.contains { $0.id == i.id } }

    /// Tocco sull'immagine: `p` è il punto colpito, nelle coordinate della ripresa.
    func toccaOggetto(_ p: Punto?) {
        guard scopo == .impianti, fase == .attiva, attesa == nil, toccato == nil else { return }
        guard conPianta else { avviso = "Per segnare un oggetto serve la pianta: prima indica dove sei."; return }
        #if targetEnvironment(simulator)
        // Punti SIMULATI sul muro nord del soggiorno: il terzo è accanto al secondo, come in una placca doppia.
        let p: Punto? = Self.finta.inversa.applica(Punto([1, 1.5, 1.55][impianti.count % 3], 1.1, 0.01))
        #endif
        guard let f = fotocamera(), let p, hypot(distanza(f, p), f.y - p.y) <= 5 else { avviso = "Non riesco a misurare quel punto: avvicinati e tocca di nuovo."; return }
        correggiPavimento(f)
        let q = versoPianta.applica(p), io = versoPianta.applica(f)
        avviso = nil
        let a = mostrato.appartenenza(q, visto: io), area = a.stanza?.id == inCorsoID
        var i = Impianto(tipo: .altro, creato: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()), pianoID: pianoID,
                         stanzaID: area ? nil : a.stanza?.id, riferimentoID: base?.id, superficieID: area ? nil : a.muro?.id, posizione: q)
        // Senza pavimento si segna lo stesso: l'altezza è quella abituale, e lo si dice, finché non la si misura (R40).
        if !pavimentoVisto { i.altezzaTipica = true; quotaToccata = p.y; i = piano?.con(.altro, i) ?? i }
        toccato = i
    }

    /// Restituisce il messaggio d'errore, o nil se salvato.
    func salva(_ i: Impianto, tipo: Impianto.Tipo, energia: Impianto.Energia? = nil, nota: String?, casa: Abbinamento? = nil) -> String? {
        let prima = impianti.first { $0.id == i.id }, nuovo = prima == nil
        var i = piano?.con(tipo, energia: energia, i) ?? i; i.tipo = tipo; i.nota = nota; i.casa = casa
        if let e = modello.modificaImpianti(proprietaID, { v in if let k = v.firstIndex(where: { $0.id == i.id }) { v[k] = i } else { v.append(i) } }) { return e }
        if nuovo { impiantiRecenti.append(i.id) } else if let v = prima, v.posizione != i.posizione, v.indicato == true || v.altezzaTipica == true, i.indicato != true { primaDiMisurare[i.id] = primaDiMisurare[i.id] ?? v } else { return nil }
        if i.altezzaTipica == true { senzaPavimento[i.id] = quotaToccata } else { misuratiQui.append(i.id) }
        avviso = "\(i.titolo): \(luogo(i))." + (fase == .attiva ? "" : " Ho perso la posizione: indica di nuovo dove sei.")
        return nil
    }
    func elimina(_ i: Impianto) -> String? { impiantiRecenti.removeAll { $0 == i.id }; return modello.modificaImpianti(proprietaID) { $0.removeAll { $0.id == i.id } } }

    // MARK: angoli

    func segnaAngolo() {
        guard fase == .attiva, let p = mira else { return }
        if let v = angoli.last, distanza(v, p) < 0.1 { avviso = "È lo stesso angolo di prima."; return }
        let quote = angoli.map(\.y).sorted()
        angoli.append(p); salvaBozza()
        avviso = quote.isEmpty || abs(p.y - quote[quote.count / 2]) <= 0.2 ? nil : "Questo punto è più alto o più basso degli altri: se hai mirato un muretto, toglilo e mira il pavimento."
    }
    func togliAngolo() { if !angoli.isEmpty { angoli.removeLast(); sicuri = min(sicuri, angoli.count) }; salvaBozza(); avviso = nil }

    /// Restituisce il messaggio d'errore, o nil se salvato.
    func salva(nome: String) -> String? {
        var s: Stanza
        do { s = try .esterna(nome: nome, angoli: angoli, adesso: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded())) }
        catch ErrorePianta.nonValido(let m) { return "Non salvato: \(m)." } catch { return error.localizedDescription }
        var t = Trasformata.identita
        let ok = modello.modifica(proprietaID) { p in
            if let base {
                s.riferimento = base.riferimento
                // Gli oggetti segnati fuori mentre si misurava ora hanno la loro area.
                let qui = Piano(nome: "", indice: 0, quota: 0, stanze: [s])
                if base.posata { for i in (p.impianti ?? []).indices where p.impianti![i].pianoID == pianoID && p.impianti![i].stanzaID == nil && p.impianti![i].sulTetto != true {
                    let q = p.impianti![i].posizione
                    if qui.appartenenza(q, visto: q).stanza != nil { p.impianti![i].stanzaID = s.id }
                } }
                if !base.posata { for i in s.superfici.indices { s.superfici[i].provenienza = .ipotizzato } }
            } else {
                s.riferimento = UUID()
                t = Allineamento.collocazioneIniziale(s, piano: pianoID, in: p) ?? .identita
                Allineamento.colloca(&s, t, come: .ipotizzato)
            }
            for e in p.edifici.indices { for f in p.edifici[e].piani.indices where p.edifici[e].piani[f].id == pianoID {
                if p.edifici[e].piani[f].stanze.isEmpty, let q = Allineamento.quota(s) { p.edifici[e].piani[f].quota = q }
                p.edifici[e].piani[f].stanze.append(s)
            } }
        }
        guard ok else { return "Non salvato: riprova." }
        Self.togliBozza(pianoID)
        angoli = []; sicuri = 0; versoPianta = t.componi(versoPianta); aste = aste.map { Asta(id: $0.id, p: t.applica($0.p)) }
        // Salvando a metà dell'orientamento la pianta è cambiata: il muro si sceglie di nuovo.
        if fase != .attiva { muro = nil; scelte = []; primoAngolo = nil; mira = nil; fase = .dove }
        avviso = "\(nome) salvato." + (s.posata ? "" : " La posizione è provvisoria: sistemala in Correggi la pianta, Allinea stanze.")
        // Senza riallineare, il terrazzo appena salvato fa da riferimento per ciò che si segna dopo.
        if base == nil { base = s }
        finita = s.posata
        return nil
    }

    // MARK: bandierine

    func mettiBandierina() {
        guard attesa == nil else { return }
        #if targetEnvironment(simulator)
        gps.finta = messe
        #endif
        gps.avvia(); avviso = nil
        attesa = Attesa(tocco: ProcessInfo.processInfo.systemUptime, ripresa: fase == .attiva && conPianta ? fotocamera().map(versoPianta.applica) : nil, restano: Int(Self.durata))
    }
    func annullaBandierina() { attesa = nil }

    private func aggiornaBandierina(_ ora: Double) {
        guard var a = attesa else { return }
        if let e = gps.errore { attesa = nil; avviso = e; return }
        if fase == .attiva, let p = a.ripresa, let q = fotocamera().map(versoPianta.applica), distanza(p, q) > 1.5 {
            attesa = nil; avviso = "Ti sei spostato: torna nel punto e riprova, restando fermo."; return
        }
        for l in gps.nuove() { a.media.aggiungi(latitudine: l.lat, longitudine: l.lon, errore: l.errore) }
        if a.inizio == nil, a.media.quante > 0 { a.inizio = ora }
        let passati = a.inizio.map { ora - $0 } ?? 0
        a.restano = max(0, Int((Self.durata - passati).rounded(.up)))
        attesa = a
        guard passati >= Self.durata, let r = a.media.risultato else {
            if ora - a.tocco > Self.durata * 3 { attesa = nil; avviso = "Il GPS qui non è abbastanza preciso. Spostati a cielo aperto, lontano dai muri." }
            return
        }
        attesa = nil
        let usati = Set((modello.trova(proprietaID)?.bandierine ?? []).map(\.nome)), n = (1...).first { !usati.contains("Bandierina \($0)") }!
        var b = Bandierina(nome: "Bandierina \(n)", creata: Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded()), latitudine: r.latitudine, longitudine: r.longitudine, errore: r.errore)
        if let p = a.ripresa, let base { b.posizione = p; b.stanzaID = base.id }
        if let e = modello.modificaBandierine(proprietaID, { $0.append(b) }) { avviso = e; return }
        if let p = a.ripresa { aste.append(Asta(id: b.id, p: p)); recenti.append(b.id) }
        messe += 1
        avviso = "\(b.nome) salvata, errore stimato ± \(Int(r.errore.rounded(.up))) m."
            + (a.ripresa == nil ? " Non è legata alla pianta: la posizione non era nota." : "")
    }

    func chiudi() { ciclo?.cancel(); ciclo = nil; attesa = nil; gps.ferma(); if scopo != .stanza { sessione.pause() }; if fase == .preparazione { fase = .errore("") } }
}

/// La mappa pesa decine di MB: si legge fuori dal main actor e poi la usa solo quello.
struct MappaAR: @unchecked Sendable {
    let ar: ARWorldMap
    init?(_ u: URL) {
        guard let d = try? Data(contentsOf: u), let m = try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: d) else { return nil }
        ar = m
    }
}

/// Letture del GPS, solo mentre la schermata è aperta.
@MainActor @Observable
final class FonteGPS: NSObject, @preconcurrency CLLocationManagerDelegate {
    private(set) var errore: String?
    /// Errore dell'ultima lettura, in metri.
    private(set) var precisione: Double?
    private var letture: [(lat: Double, lon: Double, errore: Double)] = []
    private var richiesto = false
    @ObservationIgnored private lazy var gestore: CLLocationManager = {
        let g = CLLocationManager(); g.delegate = self; g.desiredAccuracy = kCLLocationAccuracyBest; return g
    }()

    /// Se il permesso c'è già, il GPS parte subito: dopo qualche decina di secondi è più preciso. Altrimenti lo si chiede alla prima bandierina.
    func riscalda() {
        #if !targetEnvironment(simulator)
        if [.authorizedWhenInUse, .authorizedAlways].contains(gestore.authorizationStatus) { gestore.startUpdatingLocation() }
        #endif
    }

    func avvia() {
        errore = nil; letture = []; richiesto = true
        #if targetEnvironment(simulator)
        simula()
        #else
        controlla()
        #endif
    }
    func ferma() { richiesto = false; gestore.stopUpdatingLocation() }
    /// Millisecondi fra una lettura e l'altra.
    #if targetEnvironment(simulator)
    let attesa = 60
    #else
    let attesa = 1000
    #endif

    func nuove() -> [(lat: Double, lon: Double, errore: Double)] {
        #if targetEnvironment(simulator)
        if richiesto { simula() }
        #endif
        defer { letture = [] }; return letture
    }

    private func controlla() {
        guard richiesto else { return }
        switch gestore.authorizationStatus {
        case .notDetermined: gestore.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if gestore.accuracyAuthorization == .reducedAccuracy { errore = "Serve la posizione esatta: attivala in Impostazioni, Privacy, Localizzazione, Pianta."; return }
            gestore.startUpdatingLocation()
        default: errore = "Per le bandierine consenti la localizzazione a Pianta in Impostazioni."
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { controlla() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        // iOS può consegnare per prima una posizione vecchia.
        for x in l where x.horizontalAccuracy > 0 && abs(x.timestamp.timeIntervalSinceNow) < 3 {
            precisione = x.horizontalAccuracy
            letture.append((x.coordinate.latitude, x.coordinate.longitude, x.horizontalAccuracy))
        }
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError e: any Error) {
        if (e as? CLError)?.code == .denied { controlla() }
    }

    #if targetEnvironment(simulator)
    /// Coordinate SIMULATE, in un luogo pubblico qualunque.
    var finta = 0
    private func simula() {
        // Al chiuso il GPS può non rispondere mai.
        if ProcessInfo.processInfo.arguments.contains("-prova-senza-gps") { return }
        let g = Reticolo(latitudine: 41.8902, longitudine: 12.4922).gradi(est: [0, 30, 30, 0][finta % 4], nord: [0, 0, -24, -24][finta % 4])
        precisione = 4; letture.append((g.latitudine, g.longitudine, 4))
    }
    #endif
}

/// Eventi della sessione. ARKit chiama il delegato sulla coda principale.
private final class Guardia: NSObject, ARSessionDelegate, @unchecked Sendable {
    @MainActor var ferma: (() -> Void)?
    @MainActor var riparte: (() -> Void)?
    nonisolated func sessionWasInterrupted(_ session: ARSession) { Task { @MainActor in ferma?() } }
    nonisolated func sessionInterruptionEnded(_ session: ARSession) { Task { @MainActor in riparte?() } }
    nonisolated func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { true }
}
