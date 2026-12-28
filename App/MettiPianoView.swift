import PiantaCore
import SwiftUI

/// L'utente mette un piano sopra o sotto un altro: tocca un bordo del suo e poi il muro su cui deve stare. Il nord è in alto. Nulla cambia finché non si salva.
struct MettiPianoView: View {
    let proprietaID, pianoID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var suID: UUID?
    @State private var mossa = Trasformata.identita
    @State private var passate: [Trasformata] = []
    @State private var bordo: UUID?
    /// L'ultima coppia allineata: per ritoccare lo spessore se in mezzo c'è un muro.
    @State private var coppia: Coppia?
    @State private var spessore = 0.0
    /// Perpendicolare al muro su cui sta il primo bordo: allineando il secondo ci si scorre sopra.
    @State private var primo: Punto?
    @State private var avviso: String?
    @State private var errore: String?
    // Vista: metri al centro, con il nord in alto, e punti per metro.
    @State private var centro = CGPoint.zero
    @State private var scala = 0.0
    @State private var scalaIniziale: Double?
    @State private var presa: Presa?

    private struct Coppia: Equatable { let mio, suo: UUID; let opposti: Bool; let prima: Trasformata; let lungo: Punto? }
    private struct Presa { let piano: Bool; let mossa: Trasformata; let centro: CGPoint; var annullata = false }

    private var casa: Proprieta? { modello.trova(proprietaID) }
    private var piano: Piano? { casa?.edifici.flatMap(\.piani).first { $0.id == pianoID } }
    /// Gli altri piani dello stesso edificio, dal più vicino.
    private var altri: [Piano] {
        guard let p = piano, let e = casa?.edifici.first(where: { $0.piani.contains { $0.id == pianoID } }) else { return [] }
        return e.piani.filter { $0.id != pianoID && !$0.interne.isEmpty }.sorted { (abs($0.indice - p.indice), $0.indice) < (abs($1.indice - p.indice), $1.indice) }
    }
    private var su: Piano? { altri.first { $0.id == suID } }
    private var mosso: Piano? { piano.map { var f = $0; for i in f.stanze.indices { Allineamento.colloca(&f.stanze[i], mossa, come: nil) }; return f } }
    /// Il nord del piano fermo. Preso da un altro piano lo si dice; preso proprio da quello da sistemare non vale.
    private var nord: Nord? {
        guard let casa, let suID, let n = casa.nord(su: suID) else { return nil }
        return n.suo || altri.contains { casa.nord(su: $0.id)?.suo == true } ? n : nil
    }
    private var giroNord: Double { (nord?.gradi ?? 0) * .pi / 180 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(guida).font(.headline).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 48).padding(.horizontal).accessibilityIdentifier("metti-guida")
                pianta
                comandi.padding().background(.bar)
            }
            .navigationTitle(piano?.nome ?? "").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva") { salva() }.disabled(su == nil) }
            }
        }
        .onAppear { if suID == nil { parti(piano?.posto.flatMap { p in altri.first { $0.id == p.su }?.id } ?? altri.first?.id) } }
    }

    private var guida: String {
        if let avviso { return avviso }
        return bordo == nil ? "Tocca un bordo di \(piano?.nome ?? "") da allineare" : "Ora tocca il muro di \(su?.nome ?? "") su cui deve stare"
    }

    // MARK: Pianta

    private func schermo(_ p: Punto, _ z: CGSize) -> CGPoint {
        let c = cos(giroNord), s = sin(giroNord)
        return CGPoint(x: (p.x * c - p.z * s - centro.x) * scala + z.width / 2, y: (p.x * s + p.z * c - centro.y) * scala + z.height / 2)
    }
    /// Uno spostamento sullo schermo, in pianta.
    private func pianta(_ x: Double, _ y: Double) -> Punto { let c = cos(giroNord), s = sin(giroNord); return Punto(x * c + y * s, 0, y * c - x * s) }
    private func punto(_ p: CGPoint, _ z: CGSize) -> Punto { pianta((p.x - z.width / 2) / scala + centro.x, (p.y - z.height / 2) / scala + centro.y) }

    private var pianta: some View {
        GeometryReader { geo in
            let _ = (scala, centro, mossa, bordo, suID, coppia)
            Canvas { g, z in disegna(g, z) }
                .contentShape(.rect)
                .gesture(gesto(geo.size))
                .simultaneousGesture(MagnifyGesture()
                    .onChanged { v in
                        let k = scalaIniziale ?? scala; scalaIniziale = k; scala = min(max(k * v.magnification, 5), 400)
                        // Con due dita si ingrandisce soltanto: il piano torna dov'era.
                        if let p = presa, p.piano { mossa = p.mossa }
                        presa?.annullata = true
                    }
                    .onEnded { _ in scalaIniziale = nil })
                .onChange(of: geo.size, initial: true) { if scala == 0 { adatta(geo.size) } }
                .onChange(of: suID) { adatta(geo.size) }
                .overlay { muriAccessibili(geo.size) }
                .overlay(alignment: .topLeading) {
                    if let nord { VStack(spacing: 0) { Image(systemName: "arrow.up").foregroundStyle(.red); Text("N"); if !nord.suo { Text("preso da un\naltro piano").font(.caption2).multilineTextAlignment(.center) } }.font(.caption.bold()).padding(8).accessibilityElement().accessibilityLabel(nord.suo ? "Nord in alto" : "Nord in alto, preso da un altro piano").allowsHitTesting(false) }
                }
                .overlay(alignment: .topTrailing) { Button("Vedi tutto", systemImage: "arrow.up.left.and.arrow.down.right") { adatta(geo.size) }.labelStyle(.iconOnly).buttonStyle(.bordered).padding(8) }
        }.clipped().accessibilityIdentifier("pianta-metti")
    }

    /// I muri si possono scegliere anche con VoiceOver: ognuno sta dove si vede.
    private func muriAccessibili(_ z: CGSize) -> some View {
        ForEach([(mosso, true), (su, false)].flatMap { f, mio in f.map { f in f.interneSole.facce.map { (nome: "\(f.nome), \($0.stanza) \($0.sigla)", id: $0.id, p: schermo($0.medio, z), mio: mio) } } ?? [] }.filter { CGRect(origin: .zero, size: z).contains($0.p) }, id: \.id) { m in
            Color.clear.frame(width: 4, height: 4).accessibilityElement().accessibilityLabel(m.nome).accessibilityAddTraits(m.id == bordo ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { if m.mio { avviso = nil; bordo = m.id } else { accosta(m.id) } }
                .position(m.p).allowsHitTesting(false)
        }
    }

    private func disegna(_ g: GraphicsContext, _ z: CGSize) {
        guard scala > 0, let mosso else { return }
        func q(_ p: Punto) -> CGPoint { schermo(p, z) }
        func linea(_ a: Punto, _ b: Punto) -> Path { var t = Path(); t.move(to: q(a)); t.addLine(to: q(b)); return t }
        for (f, mio) in [(su, false), (Optional(mosso), true)] {
            guard let f else { continue }
            let tinta: Color = mio ? .accentColor : .secondary
            for s in f.interne { for k in s.superfici where k.tipo == .pavimento {
                var t = Path(); t.addLines(Geometria.contorno(k).map(q)); t.closeSubpath(); g.fill(t, with: .color(tinta.opacity(mio ? 0.2 : 0.12)))
            } }
            for s in f.interne { for k in s.superfici where k.tipo != .pavimento && k.tipo != .finestra {
                let (a, b) = Geometria.base(k)
                g.stroke(linea(a, b), with: .color(k.tipo == .muro ? tinta : .orange), lineWidth: k.tipo == .muro ? (mio ? 3 : 4) : 5)
            } }
            for r in f.rampe { var t = Path(); t.addLines(r.angoli.map(q)); t.closeSubpath(); g.stroke(t, with: .color(.purple), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            for s in f.interne {
                guard let c = s.superfici.first(where: { $0.tipo == .pavimento }).map({ Geometria.puntoInterno(Geometria.contorno($0)) }) else { continue }
                g.draw(Text(s.nome).font(.caption2.weight(mio ? .bold : .regular)).foregroundStyle(tinta), at: CGPoint(x: q(c).x, y: q(c).y + (mio ? 0 : 12)))
            }
        }
        for (f, id) in [(mosso, bordo ?? coppia?.mio), (su, bordo == nil ? coppia?.suo : nil)] { if let e = f?.facce.first(where: { $0.id == id }) { g.stroke(linea(e.a, e.b), with: .color(.pink), lineWidth: 6) } }
    }

    private func adatta(_ z: CGSize) {
        let c = cos(giroNord), s = sin(giroNord), p = [mosso, su].compactMap { $0 }.flatMap(\.interne).flatMap(\.superfici).flatMap(Geometria.contorno)
        guard !p.isEmpty, z.width > 24, z.height > 24 else { return }
        let x = p.map { $0.x * c - $0.z * s }, y = p.map { $0.x * s + $0.z * c }
        centro = CGPoint(x: (x.min()! + x.max()!) / 2, y: (y.min()! + y.max()!) / 2)
        scala = min(z.width / (x.max()! - x.min()! + 2), z.height / (y.max()! - y.min()! + 2))
    }

    private func gesto(_ z: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if presa == nil {
                    let q = punto(v.startLocation, z)
                    let sopra = mosso?.interne.contains { s in s.superfici.contains { $0.tipo == .pavimento && Geometria.contiene(Geometria.contorno($0), q) } } ?? false
                    presa = Presa(piano: sopra, mossa: mossa, centro: centro)
                }
                guard scalaIniziale == nil, let p = presa, !p.annullata, hypot(v.translation.width, v.translation.height) > 8 else { return }
                let x = v.translation.width / scala, y = v.translation.height / scala
                if p.piano { let d = pianta(x, y); mossa = Trasformata(x: d.x, z: d.z).componi(p.mossa) } else { centro = CGPoint(x: p.centro.x - x, y: p.centro.y - y) }
            }
            .onEnded { v in
                defer { presa = nil }
                guard let p = presa, !p.annullata else { return }
                if p.mossa != mossa { passate.append(p.mossa); dimentica() }
                else if hypot(v.translation.width, v.translation.height) <= 8 { tocca(v.location, z) }
            }
    }

    // MARK: Bordi

    /// Il muro più vicino al dito, entro 32 punti. Con un bordo già scelto contano solo quelli paralleli.
    private func vicino(_ f: Piano?, _ p: CGPoint, _ z: CGSize, a bordo: Disegno.Elemento? = nil) -> (id: UUID, d: Double)? {
        (f?.interneSole.facce ?? []).filter { e in bordo.map { abs($0.interno.x * e.interno.x + $0.interno.z * e.interno.z) > 0.978 } ?? true }.map { e -> (id: UUID, d: Double) in
            let a = schermo(e.a, z), b = schermo(e.b, z), l = max(pow(b.x - a.x, 2) + pow(b.y - a.y, 2), 1e-6)
            let t = min(max(((p.x - a.x) * (b.x - a.x) + (p.y - a.y) * (b.y - a.y)) / l, 0), 1)
            return (e.id, hypot(a.x + (b.x - a.x) * t - p.x, a.y + (b.y - a.y) * t - p.y))
        }.filter { $0.d < 32 }.min { $0.d < $1.d }
    }
    private func tocca(_ p: CGPoint, _ z: CGSize) {
        avviso = nil
        guard let id = bordo, let e = mosso?.facce.first(where: { $0.id == id }) else { bordo = vicino(mosso, p, z)?.id; if bordo == nil { avviso = "Qui non c'è un muro di \(piano?.nome ?? ""): tocca una linea blu" }; return }
        let suo = vicino(su, p, z, a: e), altro = vicino(mosso, p, z)
        // Il dito è proprio su un altro muro del suo piano: ha cambiato idea. Se i due sono vicini conta quello su cui appoggiarsi.
        if let altro, altro.id != id, altro.d + 8 < suo?.d ?? .infinity { bordo = altro.id }
        else if let suo { accosta(suo.id) }
        else if altro != nil { bordo = nil }
        else { avviso = "Tocca una linea grigia parallela a quella rosa" }
    }
    private func accosta(_ suo: UUID) {
        guard let id = bordo, let su, case let s = su.spessoreNoto(suo) ?? 0, let a = mosso?.accosta(id, a: suo, di: su, spessore: s, lungo: primo) else { if bordo != nil { avviso = "Questi due muri non sono paralleli" }; return }
        passate.append(mossa); coppia = Coppia(mio: id, suo: suo, opposti: a.opposti, prima: mossa, lungo: primo); spessore = s; bordo = nil; avviso = nil
        if let n = su.facce.first(where: { $0.id == suo })?.interno, primo.map({ abs($0.x * n.x + $0.z * n.z) >= 0.7 }) ?? true { primo = n }
        mossa = a.mossa.componi(mossa)
    }
    /// Cambiato lo spessore del muro fra i due bordi, si rifà la stessa mossa.
    private func ritocca() {
        guard let k = coppia, k.opposti, let su, var f = piano else { return }
        for i in f.stanze.indices { Allineamento.colloca(&f.stanze[i], k.prima, come: nil) }
        if let a = f.accosta(k.mio, a: k.suo, di: su, spessore: spessore, lungo: k.lungo) { mossa = a.mossa.componi(k.prima) }
    }

    // MARK: Comandi

    private var comandi: some View {
        VStack(spacing: 12) {
            if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
            if coppia?.opposti == true, let su {
                Stepper("Muro fra i due bordi: \(spessore == 0 ? "non noto" : "\(Int((spessore * 100).rounded())) cm")", value: $spessore, in: 0...1, step: 0.05).onChange(of: spessore) { ritocca() }.accessibilityHint("Lo spessore del muro di \(su.nome)")
            }
            HStack(spacing: 6) {
                freccia("Sposta a sinistra", "arrow.left", -1, 0); freccia("Sposta a destra", "arrow.right", 1, 0); freccia("Sposta in alto", "arrow.up", 0, -1); freccia("Sposta in basso", "arrow.down", 0, 1)
                Spacer()
                Button("90°") { gira() }.frame(minHeight: 44).accessibilityLabel("Ruota di 90 gradi")
                Button("Annulla mossa", systemImage: "arrow.uturn.backward") { if let p = passate.popLast() { mossa = p; dimentica() } }.labelStyle(.iconOnly).frame(minHeight: 44).disabled(passate.isEmpty)
            }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            if altri.count > 1 { Picker("Confronta con", selection: Binding { suID } set: { confronta($0) }) { ForEach(altri) { Text($0.nome).tag(Optional($0.id)) } }.pickerStyle(.segmented) }
            if piano?.posto != nil { Button("Lascia decidere all'app", systemImage: "wand.and.sparkles") { liberalo() } }
            Text("In blu \(piano?.nome ?? ""), in grigio \(su?.nome ?? ""). Due bordi, uno per direzione, bastano. Puoi anche trascinare; frecce: 1 cm.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    private func freccia(_ nome: String, _ icona: String, _ x: Double, _ y: Double) -> some View {
        Button(nome, systemImage: icona) { let d = pianta(x * 0.01, y * 0.01); passate.append(mossa); dimentica(); mossa = Trasformata(x: d.x, z: d.z).componi(mossa) }.labelStyle(.iconOnly).frame(minHeight: 44).buttonRepeatBehavior(.enabled)
    }
    private func gira() {
        guard let c = Allineamento.centro(mosso?.interne ?? []) else { return }
        passate.append(mossa); dimentica(); mossa = Trasformata.rotazione(-.pi / 2, attorno: c).componi(mossa)
    }

    /// Si parte da dove lo metterebbe l'app rispetto a questo piano: di solito il verso è già giusto. Annullando si torna a com'è nel rilievo.
    private func parti(_ id: UUID?) {
        suID = id; dimentica(); passate = []; mossa = .identita
        guard let id, let casa, !casa.legati(a: pianoID).contains(id) else { return }
        let pose = casa.posePiani
        guard let a = pose.first(where: { $0.id == pianoID })?.trasformata, let b = pose.first(where: { $0.id == id })?.trasformata else { return }
        let t = b.inversa.componi(a)
        if zip(t.m, Trasformata.identita.m).contains(where: { abs($0 - $1) > 1e-6 }) { mossa = t; passate = [.identita] }
    }
    /// Cambiando piano di confronto, ciò che è già stato allineato resta: gli altri piani non si sono mossi.
    private func confronta(_ id: UUID?) {
        if passate.isEmpty || passate == [.identita] { parti(id) } else { suID = id; bordo = nil; coppia = nil; avviso = nil }
    }
    /// Mosso in altro modo, il piano non sta più per forza sul bordo di prima.
    private func dimentica() { bordo = nil; coppia = nil; primo = nil; avviso = nil }
    private func liberalo() {
        if modello.modifica(proprietaID, { $0.segnaPosto(pianoID, su: nil) }) { chiudi() } else { errore = modello.errore ?? "Non salvato"; modello.errore = nil }
    }
    private func salva() {
        guard let suID else { return }
        if modello.modifica(proprietaID, { $0.collocaPiano(pianoID, mossa, su: suID) }) { chiudi() } else { errore = modello.errore ?? "Non salvato"; modello.errore = nil }
    }
}

private extension Piano {
    /// Terrazzi e giardini non hanno muri da far coincidere.
    var interneSole: Piano { var f = self; f.stanze = interne; return f }
}
