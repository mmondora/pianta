import PiantaCore
import SwiftUI

/// Si trascina la stanza sulla pianta, la calamita la attira su muri, angoli e porte, le frecce rifiniscono. Nulla cambia finché non si applica.
struct AllineaView: View {
    let proprietaID: UUID
    let piano: Piano
    /// Piani con stanze, da mostrare in trasparenza. Il primo è il più vicino.
    let altri: [Piano]
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @State private var scelta: UUID?
    @State private var mosse: [UUID: Trasformata] = [:]
    @State private var passate: [[UUID: Trasformata]] = []
    @State private var ombraID: UUID?
    @State private var calamita = true
    @State private var livella = true
    @State private var agganci = 0
    @State private var guide: [Allineamento.Guida] = []
    @State private var fermo: Punto?
    @State private var fallito = false
    // Vista: metri al centro e punti per metro. Resta ferma mentre si trascina.
    @State private var centro = CGPoint.zero
    @State private var scala = 0.0
    @State private var scalaIniziale: Double?
    @State private var presa: Presa?

    init(proprietaID: UUID, piano: Piano, altri: [Piano]) {
        self.proprietaID = proprietaID; self.piano = piano; self.altri = altri
        _scelta = State(initialValue: piano.stanze.min { (Geometria.areaPavimento($0) ?? 0) < (Geometria.areaPavimento($1) ?? 0) }?.id)
        // Con una stanza sola l'unico confronto utile è l'altro piano.
        _ombraID = State(initialValue: piano.stanze.count == 1 ? altri.first?.id : nil)
    }

    private struct Presa { let stanza: UUID?; let mosse: [UUID: Trasformata]; let centro: CGPoint; var annullata = false }

    private var stanze: [Stanza] { piano.stanze.map { s in var s = s; if let t = mosse[s.id] { Allineamento.colloca(&s, t) }; return s } }
    private var ombra: [Stanza] { altri.first { $0.id == ombraID }?.stanze ?? [] }
    /// Le stanze che si muovono: una, oppure tutte quando è scelto il piano.
    private func gruppo(_ id: UUID) -> [Stanza] { id == piano.id ? stanze : stanze.filter { $0.id == id } }
    /// Ciò che attira: le altre stanze del piano o, se non ce ne sono, il piano in trasparenza.
    private func appoggi(_ id: UUID) -> [Stanza] { let a = id == piano.id ? [] : stanze.filter { $0.id != id }; return a.isEmpty ? ombra : a }
    private func muovi(_ id: UUID, _ t: Trasformata, da base: [UUID: Trasformata]? = nil) {
        var m = base ?? mosse
        for s in gruppo(id) { m[s.id] = t.componi(m[s.id] ?? .identita) }
        // La mossa del piano intero si ricorda a parte: poi una stanza si può ritoccare da sola.
        if id == piano.id { m[id] = t.componi(m[id] ?? .identita) }
        mosse = m
    }
    private func sposta(_ id: UUID, _ x: Double, _ z: Double) { muovi(id, Trasformata(x: x, z: z)) }
    private func gira(_ a: Double) {
        guard let id = scelta, let c = Allineamento.centro(gruppo(id)) else { return }
        ricorda(); togliGuide(); muovi(id, .rotazione(a, attorno: c))
    }
    private func togliGuide() { guide = []; fermo = nil }

    /// La mossa del piano intero, a parte i ritocchi alle singole stanze. Con una stanza sola il piano è lei.
    private var intero: Trasformata? { mosse[piano.stanze.count > 1 ? piano.id : piano.stanze[0].id].flatMap { $0 == .identita ? nil : $0 } }
    /// Raddrizzare non dice dove sta il piano: conta averlo spostato.
    private func spostato(_ t: Trasformata) -> Bool { Allineamento.centro(piano.stanze).map { let q = t.applica($0); return hypot(q.x - $0.x, q.z - $0.z) > 0.005 } ?? false }

    /// Mosse da salvare, con i pavimenti riportati alla quota della stanza più grande.
    private var finali: [UUID: Trasformata] {
        var r = mosse
        if livella, let q = Allineamento.riferimento(piano.stanze).flatMap(Allineamento.quota) {
            // Un terrazzo può avere un gradino vero.
            for s in stanze where !s.allAperto { if let v = Allineamento.quota(s), abs(q - v) > 0.0005 { r[s.id] = Trasformata(y: q - v).componi(r[s.id] ?? .identita) } }
        }
        return r.filter { zip($0.value.m, Trasformata.identita.m).contains { abs($0 - $1) > 0.0004 } }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                pianta
                comandi.padding().background(.bar)
            }
            .navigationTitle("Allinea stanze").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Applica") {
                        let d = finali
                        if modello.modifica(proprietaID, { p in
                            Allineamento.applica(d, piano: piano.id, a: &p)
                            // Mosso tutto insieme: è l'utente a dire dove sta il piano rispetto a quello in trasparenza (R32).
                            if let t = intero { p.segnaPosto(piano.id, su: (spostato(t) ? ombraID : nil) ?? piano.posto?.su, trascinando: t) }
                        }) { chiudi() } else { fallito = true }
                    }.disabled(finali.isEmpty)
                }
            }
            .alert("Modifica non salvata", isPresented: $fallito) { Button("OK") { modello.errore = nil } } message: { Text(modello.errore ?? "") }
            .sensoryFeedback(.impact, trigger: agganci)

        }
    }

    private var pianta: some View {
        GeometryReader { geo in
            // SwiftUI non segue lo stato letto solo dentro Canvas: va letto qui, altrimenti all'apertura resta vuota.
            let _ = (scala, centro, mosse, scelta, ombraID, guide, fermo)
            Canvas { g, size in disegna(g, size) }
                .contentShape(.rect)
                .gesture(trascina(geo.size))
                .simultaneousGesture(MagnifyGesture()
                    .onChanged { v in
                        let k = scalaIniziale ?? scala; scalaIniziale = k; scala = min(max(k * v.magnification, 5), 400)
                        // Con due dita si ingrandisce soltanto: la stanza torna dov'era.
                        if let p = presa, p.stanza != nil { mosse = p.mosse }
                        presa?.annullata = true
                    }
                    .onEnded { _ in scalaIniziale = nil })
                .onChange(of: geo.size, initial: true) { if scala == 0 { adatta(geo.size) } }
                .overlay(alignment: .topLeading) {
                    // Qui la pianta resta com'è: si raddrizzano i muri. La freccia dice dov'è il nord.
                    if let n = nordOra {
                        VStack(spacing: 0) { Image(systemName: "arrow.up").foregroundStyle(.red).rotationEffect(.degrees(-n.gradi)); Text("N") }.font(.caption.bold()).padding(8).accessibilityElement().accessibilityLabel("Direzione del nord").allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) { Button("Vedi tutto", systemImage: "arrow.up.left.and.arrow.down.right") { adatta(geo.size) }.labelStyle(.iconOnly).buttonStyle(.bordered).padding(8) }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Pianta: trascina la stanza scelta").accessibilityIdentifier("pianta-allinea")
    }

    /// Con le mosse non ancora salvate: girando una stanza girano anche le sue letture.
    private var nordOra: Nord? {
        guard var p = modello.trova(proprietaID) else { return nil }
        Allineamento.applica(mosse, piano: piano.id, a: &p); return p.nord(su: piano.id)
    }

    private var comandi: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(piano.stanze) { s in scheda(s.nome, s.id) }
                    if piano.stanze.count > 1 { scheda("Tutto il piano", piano.id) }
                }
            }.scrollIndicators(.hidden)
            HStack(spacing: 6) {
                freccia("Sposta a sinistra", "arrow.left", -1, 0); freccia("Sposta a destra", "arrow.right", 1, 0)
                freccia("Sposta in alto", "arrow.up", 0, -1); freccia("Sposta in basso", "arrow.down", 0, 1)
                Spacer()
                Toggle("Calamita", isOn: $calamita).toggleStyle(StileCalamita())
                    .onChange(of: calamita) { if calamita { attira() } else { togliGuide() } }
                Button("Annulla mossa", systemImage: "arrow.uturn.backward") { if let p = passate.popLast() { mosse = p; togliGuide() } }.labelStyle(.iconOnly).disabled(passate.isEmpty)
                Menu("Suggerimenti", systemImage: "lightbulb") { suggerimenti }.labelStyle(.iconOnly)
            }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            HStack(spacing: 6) {
                giro("Ruota a sinistra di 1 grado", "rotate.left", .pi / 180); giro("Ruota a destra di 1 grado", "rotate.right", -.pi / 180)
                Button("90°") { gira(-.pi / 2) }.frame(minHeight: 44).accessibilityLabel("Ruota di 90 gradi")
                Button("Raddrizza") { if let id = scelta { gira(Allineamento.rotazioneParallela(gruppo(id), a: appoggi(id))) } }
                    .frame(minHeight: 44).disabled(scelta.map { appoggi($0).isEmpty } ?? true)
                Spacer()
                if !altri.isEmpty {
                    Menu("Piano in trasparenza", systemImage: "square.3.layers.3d") {
                        Picker("Piano in trasparenza", selection: $ombraID) { Text("Nessun altro piano").tag(UUID?.none); ForEach(altri) { Text($0.nome).tag(Optional($0.id)) } }
                    }.labelStyle(.iconOnly).tint(ombraID == nil ? .gray : .accentColor)
                }
            }.buttonStyle(.bordered).buttonBorderShape(.capsule)
            Text(stato).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("spostamento")
            Toggle("Pavimenti alla stessa quota", isOn: $livella)
        }
    }

    private var stato: String {
        guard let id = scelta, let ora = Allineamento.centro(gruppo(id)), let prima = Allineamento.centro(id == piano.id ? piano.stanze : piano.stanze.filter { $0.id == id }) else { return "Scegli una stanza e trascinala" }
        let s = gruppo(id), gradi = (mosse[s[0].id]?.angoloY ?? 0) * 180 / .pi
        let comune = presa != nil || id == piano.id ? 0 : stanze.filter { $0.id != id }.reduce(0) { $0 + Allineamento.sovrapposizione(s[0], Punto(0, 0, 0), $1) }
        return "\(id == piano.id ? piano.nome : s[0].nome): spostata di \(Disegno.metri(hypot(ora.x - prima.x, ora.z - prima.z))) m"
            + (abs(gradi) > 0.05 ? ", ruotata di \(String(format: "%.0f", -gradi))°" : "")
            + (comune >= 0.1 ? " · in comune con le altre \(Disegno.metri(comune)) m²" : "") + ". Frecce: 1 cm."
    }

    private func scheda(_ nome: String, _ id: UUID) -> some View {
        Button(nome) { scelta = id; togliGuide(); if id == piano.id && ombraID == nil { ombraID = altri.first?.id } }
            .buttonStyle(.bordered).tint(id == scelta ? .accentColor : .gray).accessibilityAddTraits(id == scelta ? .isSelected : [])
    }
    private func freccia(_ nome: String, _ icona: String, _ x: Double, _ z: Double) -> some View {
        Button(nome, systemImage: icona) { if let id = scelta { ricorda(); togliGuide(); sposta(id, x * 0.01, z * 0.01) } }
            .labelStyle(.iconOnly).frame(minHeight: 44).buttonRepeatBehavior(.enabled).disabled(scelta == nil)
    }
    private func giro(_ nome: String, _ icona: String, _ a: Double) -> some View {
        Button(nome, systemImage: icona) { gira(a) }.labelStyle(.iconOnly).frame(minHeight: 44).buttonRepeatBehavior(.enabled).disabled(scelta == nil)
    }

    @ViewBuilder private var suggerimenti: some View {
        if let id = scelta, let s = stanze.first(where: { $0.id == id }) {
            let altre = stanze.filter { $0.id != id }, p = Allineamento.proposte(per: s, contro: altre)
            let sigle = Dictionary(uniqueKeysWithValues: Disegno(piano).elementi.map { ($0.id, $0.sigla) })
            if p.isEmpty { Text("Nessuna porta compatibile") }
            ForEach(p) { q in
                Button("Porta \(sigle[q.porta] ?? "?") su \(sigle[q.altraPorta] ?? "?") di \(altre.first { $0.id == q.altraStanza }?.nome ?? "")") {
                    ricorda(); togliGuide(); sposta(id, q.spostamento.x, q.spostamento.z)
                }
            }
        }
    }

    /// Accendendo la calamita la stanza scelta va subito al muro più vicino.
    private func attira() {
        guard let id = scelta else { return }
        let prima = mosse
        calamitato(id)
        if mosse != prima { passate.append(prima) }
    }

    /// La soglia segue l'ingrandimento: ingrandendo si può fermare la stanza vicino a un muro senza agganciarla.
    private func calamitato(_ id: UUID) {
        let prima = guide.map(\.id)
        var tutte = Stanza(nome: "", acquisita: .now); tutte.superfici = gruppo(id).flatMap(\.superfici)
        let g = Allineamento.aggancia(tutte, a: appoggi(id), soglia: min(0.35, 18 / max(scala, 1)))
        guide = g?.guide ?? []; fermo = g?.punto
        if let g { sposta(id, g.spostamento.x, g.spostamento.z) }
        if !guide.isEmpty && guide.map(\.id) != prima { agganci += 1 }
    }

    private func ricorda() { passate.append(mosse) }

    private func adatta(_ size: CGSize) {
        guard let l = Allineamento.limiti(stanze + ombra), size.width > 0, size.height > 0 else { return }
        let (x0, x1, z0, z1) = l
        // Un metro di margine per avere spazio dove trascinare.
        centro = CGPoint(x: (x0 + x1) / 2, y: (z0 + z1) / 2); scala = min(size.width / (x1 - x0 + 2), size.height / (z1 - z0 + 2))
    }
    private func metri(_ p: CGPoint, _ size: CGSize) -> Punto { Punto((p.x - size.width / 2) / scala + centro.x, 0, (p.y - size.height / 2) / scala + centro.y) }

    private func trascina(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if presa == nil {
                    let q = metri(v.startLocation, size)
                    let sotto = stanze.filter { s in s.superfici.contains { $0.tipo == .pavimento && Geometria.contiene(Geometria.contorno($0), q) } }
                    // Dove due stanze si sovrappongono vince quella già scelta.
                    let id = sotto.first { $0.id == scelta }?.id ?? sotto.min { (Geometria.areaPavimento($0) ?? 0) < (Geometria.areaPavimento($1) ?? 0) }?.id
                    // Con "Tutto il piano" si trascina il piano intero, da qualunque stanza.
                    if let id, scelta != piano.id { scelta = id }
                    presa = Presa(stanza: id == nil ? nil : scelta, mosse: mosse, centro: centro)
                }
                guard scalaIniziale == nil, let p = presa, !p.annullata, hypot(v.translation.width, v.translation.height) > 6 else { return }
                let dx = v.translation.width / scala, dz = v.translation.height / scala
                // La posizione del dito comanda sempre: allontanandosi dalla soglia la calamita lascia andare.
                if let id = p.stanza { muovi(id, Trasformata(x: dx, z: dz), da: p.mosse); if calamita { calamitato(id) } }
                else { centro = CGPoint(x: p.centro.x - dx, y: p.centro.y - dz) }
            }
            .onEnded { _ in
                defer { presa = nil }
                if let p = presa, p.mosse != mosse { passate.append(p.mosse) }
            }
    }

    private func disegna(_ g: GraphicsContext, _ size: CGSize) {
        guard scala > 0 else { return }
        func q(_ p: Punto) -> CGPoint { CGPoint(x: (p.x - centro.x) * scala + size.width / 2, y: (p.z - centro.y) * scala + size.height / 2) }
        // Le sigle sono quelle delle altre schermate; la stanza scelta si disegna per ultima, sopra.
        var mosso = piano; mosso.stanze = stanze
        let elementi = Disegno(mosso).elementi
        var occupati: [CGRect] = []
        for s in ombra { for m in s.superfici where m.tipo != .pavimento {
            let (a, b) = Geometria.base(m); var t = Path(); t.move(to: q(a)); t.addLine(to: q(b))
            g.stroke(t, with: .color(.purple.opacity(0.45)), lineWidth: m.tipo == .muro ? 2 : 4)
        } }
        for s in stanze.sorted(by: { a, b in a.id != scelta && b.id == scelta }) {
            let mia = s.id == scelta || scelta == piano.id, ids = Set(s.superfici.map(\.id))
            for f in s.superfici where f.tipo == .pavimento {
                var t = Path(); t.addLines(Geometria.contorno(f).map(q)); t.closeSubpath()
                g.fill(t, with: .color((mia ? Color.accentColor : .secondary).opacity(mia ? 0.25 : 0.12)))
            }
            let miei = elementi.filter { ids.contains($0.id) }
            for e in miei.filter({ $0.superficie.tipo == .muro }) + miei.filter({ $0.superficie.tipo != .muro }) {
                var t = Path(); t.move(to: q(e.a)); t.addLine(to: q(e.b))
                let colore: Color = switch e.superficie.tipo { case .muro: mia ? .accentColor : .primary; case .porta: .orange; case .finestra: .cyan; default: .gray }
                g.stroke(t, with: .color(colore), lineWidth: e.superficie.tipo == .muro ? 3 : 5)
            }
        }
        // Le guide della calamita: i muri su cui la stanza è agganciata, prolungati.
        for l in guide {
            let a = q(l.a), b = q(l.b), n = max(hypot(b.x - a.x, b.y - a.y), 1), u = CGPoint(x: (b.x - a.x) / n * 40, y: (b.y - a.y) / n * 40)
            var t = Path(); t.move(to: CGPoint(x: a.x - u.x, y: a.y - u.y)); t.addLine(to: CGPoint(x: b.x + u.x, y: b.y + u.y))
            g.stroke(t, with: .color(.pink), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
        if let f = fermo { let c = q(f); g.stroke(Path(ellipseIn: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16)), with: .color(.pink), lineWidth: 2) }
        for e in elementi {
            let m = q(e.medio), k = (e.superficie.tipo == .muro ? 10.0 : 22.0) * (1 + 0.6 * abs(e.interno.x))
            let t = g.resolve(Text(e.sigla).font(.caption2)), z = t.measure(in: size)
            let r = CGRect(x: m.x + e.interno.x * k - z.width / 2, y: m.y + e.interno.z * k - z.height / 2, width: z.width, height: z.height)
            guard !occupati.contains(where: { $0.intersects(r) }) else { continue }
            occupati.append(r); g.draw(t, in: r)
        }
    }
}

/// Calamita: nessun simbolo di sistema la raffigura, si disegna.
private struct StileCalamita: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: {
            Canvas { g, z in
                var t = Path()
                t.move(to: CGPoint(x: 4, y: 3)); t.addLine(to: CGPoint(x: 4, y: 11))
                t.addArc(center: CGPoint(x: z.width / 2, y: 11), radius: z.width / 2 - 4, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
                t.addLine(to: CGPoint(x: z.width - 4, y: 3))
                g.stroke(t, with: .foreground, style: StrokeStyle(lineWidth: 5))
                // Le due punte staccate.
                for x in [4, z.width - 4] { var p = Path(); p.move(to: CGPoint(x: x - 3, y: 6.5)); p.addLine(to: CGPoint(x: x + 3, y: 6.5)); g.blendMode = .clear; g.stroke(p, with: .color(.black), lineWidth: 1.5); g.blendMode = .normal }
            }.frame(width: 22, height: 22)
        }
        .foregroundStyle(c.isOn ? Color.white : .secondary)
        .buttonStyle(.borderedProminent).tint(c.isOn ? .pink : Color(.systemGray5))
        .accessibilityLabel("Calamita").accessibilityValue(c.isOn ? "Attiva" : "Spenta").accessibilityAddTraits(c.isOn ? .isSelected : [])
    }
}
