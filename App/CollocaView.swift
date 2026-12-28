import MapKit
import PiantaCore
import SwiftUI

/// Senza mappa non si può indicare un punto dall'alto: lo si dice e si offre di accenderla qui.
private struct ServeMappa: View {
    let testo: String
    @Binding var accesa: Bool
    var body: some View {
        ContentUnavailableView {
            Label("Serve la mappa", systemImage: "map")
        } description: { Text(testo + " Accendendo Mappe di Apple, Apple sa quale zona stai guardando; pianta, confini e note non le vengono inviati. Puoi spegnerle nelle impostazioni.") } actions: {
            Button("Accendi Mappe di Apple") { accesa = true }.buttonStyle(.borderedProminent)
        }
    }
}

/// Da dove far partire la mappa: la casa, i confini o le bandierine. Altrimenti dove si trova il telefono.
@MainActor private func partenza(_ p: Proprieta?) -> CLLocationCoordinate2D? {
    guard let p else { return nil }
    if let o = ScenaCasa.origine(p) { return .init(latitude: o.latitudine, longitude: o.longitudine) }
    let v = (p.confini ?? []).flatMap(\.angoli).map { ($0.latitudine, $0.longitudine) } + (p.bandierine ?? []).map { ($0.latitudine, $0.longitudine) }
    guard !v.isEmpty else { return nil }
    return .init(latitude: v.reduce(0) { $0 + $1.0 } / Double(v.count), longitude: v.reduce(0) { $0 + $1.1 } / Double(v.count))
}
private func inquadra(_ c: CLLocationCoordinate2D, _ metri: Double) -> MapCameraPosition { .region(MKCoordinateRegion(center: c, latitudinalMeters: metri, longitudinalMeters: metri)) }

/// La pianta sta ferma al centro e sotto si muove la mappa: si sovrappone al tetto e si gira.
/// È disegnata sullo schermo, non dentro la mappa: una mappa che si inquadra da sola sul proprio contenuto rincorrerebbe all'infinito una pianta che la segue (R35).
struct CollocaView: View {
    let proprietaID: UUID
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @AppStorage(Impostazioni.mappeApple) private var mappeApple = false
    @State private var vista = MapCameraPosition.automatic
    @State private var mira = Mira()
    @State private var pronta = false
    @State private var gradi = 0.0
    /// Quanto è ingrandito il disegno per farlo combaciare con il tetto. Le misure della casa restano quelle (R36).
    @State private var scala = 1.0
    @State private var gps = FonteGPS()
    @State private var cerca = false
    @State private var errore: String?
    /// Metri dal centro del piano, preparati una volta sola.
    @State private var pianta: Pianta?
    private struct Pianta { let nome: String; let confini: [Confine]; let aree: [Sagoma.Area] }

    var body: some View {
        NavigationStack {
            Group {
            if !mappeApple { ServeMappa(testo: "Per collocare la casa la si sovrappone al tetto visto dall'alto.", accesa: $mappeApple) } else if let pianta {
                VStack(spacing: 0) {
                    MapReader { lettore in
                        Map(position: $vista, interactionModes: [.pan, .zoom]) { contorni(pianta.confini) }
                            .mapStyle(.imagery(elevation: .flat)).mapControls { MapScaleView() }
                            .onMapCameraChange(frequency: .continuous) { c in
                                mira.aggiorna(c.camera.centerCoordinate, lettore)
                                // Da lontano la pianta è un puntino e la casa finirebbe chissà dove.
                                if pronta != (mira.metro >= 1) { pronta = mira.metro >= 1 }
                                if cerca, vista.positionedByUser { cerca = false }
                            }
                            .overlay { Sagoma(aree: pianta.aree, gradi: gradi, scala: scala, mira: mira) }
                    }
                    .overlay(alignment: .top) { if cerca { ProgressView("Cerco dove sei…").padding(10).background(.regularMaterial, in: .rect(cornerRadius: 12)).padding() } }
                    .accessibilityIdentifier("mappa-colloca")
                    VStack(spacing: 12) {
                        Text("Sposta la mappa finché il tetto sta sotto la casa, poi girala. In azzurro \(pianta.nome), tratteggiati gli altri piani. Il nord è in alto.").font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 16) {
                            Button("Gira a sinistra di 1 grado", systemImage: "rotate.left") { gira(-1) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                            Slider(value: Binding { gradi } set: { gradi = $0.rounded() }, in: -180...180).accessibilityLabel("Giro della casa").accessibilityValue("\(Int(gradi.rounded()))°")
                            Button("Gira a destra di 1 grado", systemImage: "rotate.right") { gira(1) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                        }.font(.title2)
                        HStack(spacing: 16) {
                            Button("Rimpicciolisci il disegno", systemImage: "minus.magnifyingglass") { ingrandisci(-0.01) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                            Slider(value: Binding { scala } set: { scala = ($0 * 100).rounded() / 100 }, in: Sito.scale).accessibilityLabel("Grandezza del disegno").accessibilityValue("\(Int((scala * 100).rounded()))%")
                            Button("Ingrandisci il disegno", systemImage: "plus.magnifyingglass") { ingrandisci(0.01) }.labelStyle(.iconOnly).buttonRepeatBehavior(.enabled)
                        }.font(.title2)
                        HStack {
                            Text(scala == 1 ? "Disegno a misura vera. Il tetto sporge dai muri." : "Disegno al \(Int((scala * 100).rounded()))%. Le misure della casa non cambiano.").accessibilityIdentifier("grandezza")
                            Spacer()
                            if scala != 1 { Button("Misura vera") { scala = 1 } }
                        }.font(.footnote)
                        if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red) }
                        Button { metti() } label: { Label(pronta ? "La casa è qui" : "Avvicinati alla casa con due dita", systemImage: pronta ? "checkmark" : "plus.magnifyingglass").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.extraLarge).disabled(!pronta)
                        Text("Vale anche come nord della casa. Precisione: qualche metro.").font(.caption).foregroundStyle(.secondary)
                    }.padding()
                }
            } else { ContentUnavailableView("Niente da collocare", systemImage: "house", description: Text("Serve almeno una stanza con il pavimento.")) }
            }
            .navigationTitle("Colloca la casa").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } } }
        }
        .onAppear { prepara() }
        .task(id: mappeApple) { if mappeApple { await parti() } }
        .onDisappear { gps.ferma() }
    }

    private func prepara() {
        guard let p = modello.trova(proprietaID), let f = p.pianoDelSito, let m = Allineamento.centro(f.interne) else { return }
        func aree(_ f: Piano, _ t: Trasformata, altro: Bool) -> [Sagoma.Area] {
            f.stanze.flatMap { s in s.superfici.filter { $0.tipo == .pavimento }.map { q in Sagoma.Area(esterna: s.allAperto, altro: altro, punti: Geometria.contorno(q).map { let k = t.applica($0); return CGPoint(x: k.x - m.x, y: k.z - m.z) }) } }
        }
        // Dall'alto si vede il tetto, che copre tutti i piani: si mostrano tutti, già allineati, attorno a quello che si colloca.
        let casa = p.conPianiAllineati(confermando: false)?.proprieta ?? p, t = p.mossa(di: f.id, verso: casa).inversa
        let altri = (casa.edifici.first { $0.piani.contains { $0.id == f.id } }?.piani ?? []).filter { $0.id != f.id }
        pianta = Pianta(nome: f.nome, confini: p.confini ?? [], aree: altri.flatMap { aree($0, t, altro: true) } + aree(f, .identita, altro: false))
    }
    private func parti() async {
        let p = modello.trova(proprietaID)
        gradi = p.flatMap { p in p.pianoDelSito.flatMap { p.nord(su: $0.id) } }?.gradi.rounded() ?? 0
        scala = p?.sito?.scala ?? 1
        if let c = partenza(p) { vista = inquadra(c, 70); return }
        cerca = true; gps.avvia(); defer { cerca = false; gps.ferma() }
        for _ in 0..<40 {
            // Chi ha già spostato la mappa la cerca da sé: non gliela si toglie da sotto.
            guard cerca else { return }
            if let l = gps.nuove().last { let c = CLLocationCoordinate2D(latitude: l.lat, longitude: l.lon); vista = inquadra(c, 120); return }
            if let e = gps.errore { errore = e; return }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
        }
        errore = "Posizione non trovata: cerca la casa spostando la mappa."
    }
    private func gira(_ g: Double) { let n = gradi + g; gradi = n > 180 ? n - 360 : n < -180 ? n + 360 : n }
    private func ingrandisci(_ d: Double) { scala = min(Sito.scale.upperBound, max(Sito.scale.lowerBound, ((scala + d) * 100).rounded() / 100)) }
    private func metti() {
        guard let centro = mira.centro else { return }
        errore = modello.colloca(proprietaID, latitudine: centro.latitude, longitudine: centro.longitude, gradi: gradi, scala: scala)
        if errore == nil { chiudi() }
    }
}

/// Dove sta il centro della mappa sullo schermo e quanto è grande un metro. La guarda solo la sagoma: la mappa non dipende da ciò che la segue.
@MainActor @Observable
private final class Mira {
    @ObservationIgnored private(set) var centro: CLLocationCoordinate2D?
    private(set) var punto = CGPoint.zero
    private(set) var metro = 0.0
    func aggiorna(_ c: CLLocationCoordinate2D, _ lettore: MapProxy) {
        centro = c
        // Misurato sulla mappa stessa, 20 m verso nord.
        let g = Reticolo(latitudine: c.latitude, longitudine: c.longitude).gradi(est: 0, nord: 20)
        guard let a = lettore.convert(c, to: .local), let b = lettore.convert(.init(latitude: g.latitudine, longitude: g.longitudine), to: .local) else { return }
        let k = hypot(b.x - a.x, b.y - a.y) / 20
        if a != punto { punto = a }; if k != metro { metro = k }
    }
}

private struct Sagoma: View {
    struct Area { let esterna, altro: Bool; let punti: [CGPoint] }
    let aree: [Area]
    let gradi, scala: Double
    let mira: Mira
    var body: some View {
        Canvas { g, _ in
            guard mira.metro > 0 else { return }
            let t = CGAffineTransform(translationX: mira.punto.x, y: mira.punto.y).scaledBy(x: mira.metro * scala, y: mira.metro * scala).rotated(by: gradi * .pi / 180)
            for a in aree {
                var p = Path(); p.addLines(a.punti); p.closeSubpath(); p = p.applying(t)
                if a.altro { g.stroke(p, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])); continue }
                g.fill(p, with: .color((a.esterna ? Color.green : .blue).opacity(0.3))); g.stroke(p, with: .color(a.esterna ? .green : .cyan), lineWidth: 2)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Un angolo alla volta: dalla mappa, con il mirino, oppure andandoci e usando il GPS. Ogni angolo si salva subito.
struct ConfineView: View {
    let proprietaID, confineID: UUID
    let nuovo: Confine
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @AppStorage(Impostazioni.mappeApple) private var mappeApple = false
    @State private var vista = MapCameraPosition.automatic
    /// Il punto sotto la croce. Muovere la mappa non ridisegna la schermata: serve solo quando si segna l'angolo (R35).
    @State private var mirino = Mirino()
    @State private var pronta = false
    @State private var aree: [AreaMappa] = []
    @MainActor private final class Mirino { var centro: CLLocationCoordinate2D? }
    @State private var gps = FonteGPS()
    @State private var lettura: Task<Void, Never>?
    @State private var errore: String?
    /// Com'era prima di ogni aggiunta, per tornare indietro anche se l'angolo è finito in mezzo.
    @State private var storia: [[Confine.Angolo]] = []
    /// Spostamento tipico fra le immagini da satellite e il terreno.
    private static let erroreMappa = 3.0

    static func riassunto(_ c: Confine) -> String {
        let n = c.angoli.count == 1 ? "1 angolo" : "\(c.angoli.count) angoli"
        if let a = c.area { return "\(n), circa \(Int(a.rounded())) m², ± \(Int((c.angoli.map(\.errore).max() ?? 0).rounded(.up))) m per angolo" }
        return c.angoli.count < 3 ? "\(n): ne servono almeno tre" : "\(n): i lati si incrociano, togli l'ultimo e segui il bordo"
    }
    private var c: Confine { modello.trova(proprietaID)?.confini?.first { $0.id == confineID } ?? vuoto }
    /// Tolto l'ultimo angolo il contorno sparisce dal rilievo: qui resta vuoto, non torna com'era all'apertura.
    private var vuoto: Confine { var v = nuovo; v.angoli = []; return v }

    var body: some View {
        let p = modello.trova(proprietaID), altri = (p?.confini ?? []).filter { $0.id != confineID }
        NavigationStack {
            VStack(spacing: 0) {
                Group {
                    if mappeApple {
                        Map(position: $vista, interactionModes: [.pan, .zoom]) {
                            contorni(altri + [c])
                            ForEach(aree) { a in MapPolygon(coordinates: a.punti).foregroundStyle(.blue.opacity(0.25)).stroke(.cyan, lineWidth: 1) }
                        }
                        .mapStyle(.imagery(elevation: .flat)).mapControls { MapScaleView() }
                        .onMapCameraChange(frequency: .continuous) { mirino.centro = $0.camera.centerCoordinate; if !pronta { pronta = true } }
                        .overlay { Image(systemName: "plus").font(.system(size: 34, weight: .light)).foregroundStyle(.white).shadow(color: .black, radius: 2).allowsHitTesting(false).accessibilityHidden(true) }
                        .accessibilityIdentifier("mappa-confine")
                    } else if c.angoli.isEmpty { ServeMappa(testo: "Per segnare gli angoli dall'alto serve la mappa. Oppure vai su ogni angolo e usa il GPS qui sotto.", accesa: $mappeApple) } else {
                        SchemaNord(aree: aree, bandierine: p?.bandierine ?? [], confini: altri + [c])
                    }
                }.frame(maxHeight: .infinity)
                VStack(spacing: 12) {
                    Text(Self.riassunto(c)).font(.headline).accessibilityIdentifier("confine-esito")
                    Text("Vai da un angolo al successivo seguendo il bordo.").font(.footnote).foregroundStyle(.secondary)
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red) }
                    if mappeApple { Button { if let centro = mirino.centro { aggiungi(.init(latitudine: centro.latitude, longitudine: centro.longitude, errore: Self.erroreMappa, fonte: .mappa)) } } label: { Label("Angolo qui, sotto la croce", systemImage: "plus.viewfinder").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.extraLarge).disabled(!pronta || lettura != nil) }
                    HStack {
                        Button { if lettura == nil { leggi() } else { smetti() } } label: { Group { if lettura != nil { HStack { ProgressView(); Text("Resta fermo. Annulla") } } else { Label("Sono sull'angolo", systemImage: "location.fill") } }.frame(maxWidth: .infinity) }.buttonStyle(.bordered).controlSize(.large)
                        Button("Togli l'ultimo", systemImage: "arrow.uturn.backward") { togli() }.buttonStyle(.bordered).controlSize(.large).disabled(c.angoli.isEmpty || lettura != nil)
                    }
                }.padding()
            }
            .navigationTitle(c.nome).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } } }
        }
        .onAppear { let p = modello.trova(proprietaID); aree = AreaMappa.di(p?.pianoDelSito, p?.georeferenzaDisegnata) }
        .task(id: mappeApple) { if mappeApple, let k = partenza(p) { mirino.centro = k; pronta = true; vista = inquadra(k, 90) } else if mappeApple { await dove() } }
        .onDisappear { smetti() }
    }

    private func salva(_ a: [Confine.Angolo]) {
        var x = c; x.angoli = a
        errore = modello.modificaConfini(proprietaID) { v in
            if let i = v.firstIndex(where: { $0.id == confineID }) { if a.isEmpty { v.remove(at: i) } else { v[i] = x } } else if !a.isEmpty { v.append(x) }
        }
    }
    private func aggiungi(_ a: Confine.Angolo) {
        // Due tocchi nello stesso punto sono lo stesso angolo.
        let r = Reticolo(latitudine: a.latitudine, longitudine: a.longitudine)
        if c.angoli.contains(where: { let q = r.metri($0.latitudine, $0.longitudine); return hypot(q.est, q.nord) < 0.3 }) { errore = "Questo angolo c'è già: sposta la mappa sul prossimo."; return }
        let prima = c.angoli; var x = c; x.aggiungi(a); salva(x.angoli); if errore == nil { storia.append(prima) }
    }
    private func togli() { let t = storia.popLast() ?? Array(c.angoli.dropLast()); salva(t) }

    private func smetti() { lettura?.cancel(); lettura = nil; gps.ferma() }
    /// Una decina di secondi da fermi, come per le bandierine.
    private func leggi() {
        errore = nil
        #if targetEnvironment(simulator)
        gps.finta = c.angoli.count
        #endif
        gps.avvia()
        lettura = Task {
            defer { gps.ferma(); lettura = nil }
            var m = MediaGPS(), giri = 0
            while m.quante < 12, giri < 90 {
                do { try await Task.sleep(for: .milliseconds(gps.attesa)) } catch { return }
                giri += 1; for l in gps.nuove() { m.aggiungi(latitudine: l.lat, longitudine: l.lon, errore: l.errore) }
                if let e = gps.errore { errore = e; return }
                if giri > 30, m.quante >= MediaGPS.minimoLetture { break }
            }
            guard let r = m.risultato else { errore = "Il GPS qui non è abbastanza preciso. Spostati a cielo aperto, o segna l'angolo sulla mappa."; return }
            aggiungi(.init(latitudine: r.latitudine, longitudine: r.longitudine, errore: r.errore, fonte: .gps))
        }
    }
    private func dove() async {
        gps.avvia()
        for _ in 0..<40 {
            if lettura != nil { return }
            if vista.positionedByUser || !c.angoli.isEmpty { break }
            if let l = gps.nuove().last { let k = CLLocationCoordinate2D(latitude: l.lat, longitude: l.lon); mirino.centro = k; pronta = true; vista = inquadra(k, 120); break }
            if gps.errore != nil { break }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { break }
        }
        if lettura == nil { gps.ferma() }
    }
}
