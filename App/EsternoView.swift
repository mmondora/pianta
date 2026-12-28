import ARKit
import PiantaCore
import SwiftUI

struct EsternoView: View {
    @State var ripresa: RipresaEsterna
    /// Dentro un'altra ripresa: vero se l'utente conferma la posizione, falso se torna indietro. Assente se la schermata è a sé.
    var concludi: ((Bool) -> Void)?
    @Environment(\.dismiss) private var chiudi
    @State private var nome = "Terrazzo"
    @State private var salva = false
    @State private var guida = false
    @State private var provvisorio = false
    @Environment(ModelloApp.self) private var modello
    @State private var conferma = false
    @State private var ricomincia = false
    @State private var daCapo = false
    @State private var errore: String?

    var body: some View {
        ZStack {
            Scena(sessione: ripresa.sessione, angoli: ripresa.capo.isEmpty ? ripresa.angoli : ripresa.capo, chiuso: soloArea, aste: ripresa.aste.map(\.p), versoPianta: ripresa.versoPianta, oggetti: ripresa.impianti) { ripresa.toccaOggetto($0) }.ignoresSafeArea()
            if (ripresa.fase == .angoloSinistro || ripresa.fase == .angoloDestro || (ripresa.fase == .attiva && (soloArea || capoScala != nil))) && ripresa.attesa == nil {
                Image(systemName: ripresa.mira == nil ? "circle.dotted" : "plus.circle").font(.system(size: 44, weight: .light))
                    .foregroundStyle(ripresa.mira == nil ? .yellow : .green).shadow(radius: 3).accessibilityHidden(true).ignoresSafeArea().allowsHitTesting(false)
            }
            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    stato
                    if fuori, ripresa.attesa == nil { Button("Come si fa", systemImage: "questionmark.circle") { guida = true }.labelStyle(.iconOnly).font(.title2) }
                }.padding(12).background(.regularMaterial, in: .rect(cornerRadius: 12))
                if [.dove, .angoloSinistro, .angoloDestro].contains(ripresa.fase) || (ripresa.fase == .attiva && ripresa.conPianta) {
                    PiantaGuida(ripresa: ripresa).frame(height: ripresa.fase == .dove ? 330 : 150).frame(maxWidth: ripresa.fase == .dove ? .infinity : 260)
                }
                Spacer()
                if let a = errore ?? ripresa.avviso { Text(a).accessibilityIdentifier("esterno-avviso").padding(12).background(.regularMaterial, in: .rect(cornerRadius: 12)) }
                comandi.controlSize(.extraLarge).buttonStyle(.borderedProminent)
            }.padding()
        }
        .task { if fuori, !UserDefaults.standard.bool(forKey: GuidaEsterno.vista(!soloArea)) { guida = true }; await ripresa.avvia() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in ripresa.interrotta() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in ripresa.tornata() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { if concludi == nil { UIApplication.shared.isIdleTimerDisabled = false }; ripresa.chiudi() }
        .sheet(item: $ripresa.toccato) { i in
            FoglioOggetto(ripresa: ripresa, nuovo: i)
        }
        .alert("Salvare l'area?", isPresented: $salva) {
            TextField("Nome", text: $nome)
            Button("Salva") { let n = nome.trimmingCharacters(in: .whitespacesAndNewlines); errore = ripresa.salva(nome: n.isEmpty ? "Terrazzo" : n); if errore == nil { if ripresa.finita { chiudi() } else { provvisorio = true } } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Dalle un nome: Terrazzo, Veranda, Cortile.") }
        .alert("Area salvata", isPresented: $provvisorio) { Button("OK") { chiudi() } } message: { Text("La posizione è provvisoria: sistemala in Correggi la pianta, Allinea stanze.") }
        .sheet(isPresented: $guida) { GuidaEsterno(bandierine: !soloArea) }
        .confirmationDialog(soloArea ? "L'area non è ancora salvata" : "Uscire senza salvare?", isPresented: $conferma, titleVisibility: .visible) {
            if ripresa.angoli.count >= 3 { Button("Salva area") { errore = nil; salva = true } }
            Button("Esci senza salvare", role: .destructive) { chiudi() }
            Button("Continua", role: .cancel) {}
        } message: { Text(perdita) }
        .confirmationDialog("Buttare gli angoli segnati?", isPresented: $daCapo, titleVisibility: .visible) {
            Button("Butta gli angoli", role: .destructive) { errore = nil; ripresa.buttaAngoli() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Sono \(ripresa.angoli.count) e non si possono recuperare. Poi ricominci indicando dove sei.") }
        .confirmationDialog("La posizione è sbagliata?", isPresented: $ricomincia, titleVisibility: .visible) {
            Button("Sì, indico di nuovo dove sono", role: .destructive) { errore = nil; ripresa.riposiziona() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Gli angoli segnati con questa posizione vengono tolti, gli oggetti segnati anche, e le bandierine perdono il legame con la pianta.") }
    }

    @ViewBuilder private var stato: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let a = ripresa.attesa {
                Text("Resta fermo in questo punto").font(.headline)
                Text(a.inizio == nil ? "Aspetto un segnale preciso…" : a.restano > 0 ? "Secondi rimasti: \(a.restano)" : "Aspetto un segnale migliore…").monospacedDigit()
                Text(ripresa.gps.precisione.map { "Errore stimato ora: ± \(Int($0.rounded(.up))) m" } ?? "Cerco il GPS…").font(.footnote)
            } else {
                switch ripresa.fase {
                case .preparazione: ProgressView("Preparo la fotocamera")
                case .dove:
                    Text(passo(1) + "Dove sei?").font(.headline)
                    Text("Tocca sulla pianta il punto in cui ti trovi." + (!fuori ? (ripresa.scopo == .stanza ? " Devi essere in una stanza già acquisita." : "") : " Parti da dentro, dalla stanza da cui esci.")).font(.footnote)
                case .angoloSinistro, .angoloDestro:
                    Text(passo(2) + (ripresa.fase == .angoloSinistro ? "Mira l'angolo a sinistra (S) del muro blu" : "Ora mira l'angolo a destra (D)")).font(.headline)
                    Text(ripresa.inAvvio ? "Muovi piano il telefono: la fotocamera si sta orientando." : ripresa.mira == nil ? "Avvicinati: serve una superficie visibile entro 6 metri." : "È lo spigolo dove il muro finisce, a qualsiasi altezza." + (ripresa.fase == .angoloSinistro && ripresa.altriMuri ? " Se i mobili lo coprono, tocca Altro muro." : "")).font(.footnote)
                case .attiva where capoScala != nil:
                    let alto = capoScala == true
                    Text(ripresa.capo.isEmpty ? (alto ? "Mira un estremo dell'ultimo gradino" : "Mira un estremo del primo gradino") : ripresa.capo.count == 1 ? "Ora l'altro estremo dello stesso gradino" : "Bordo segnato").font(.headline)
                    Text(ripresa.inAvvio ? "Muovi piano il telefono inquadrando il pavimento." : ripresa.capo.count >= 2 ? "Se la scala gira, da fermo mira il punto in cui gira e segnalo. Altrimenti salva. Dall'altro capo potrai segnare i giri che da qui non vedi."
                         : ripresa.mira == nil ? "Resta fermo e mira il pavimento, entro 4 metri." : alto ? "Resta sul piano, lontano dal bordo: è lo spigolo in cui il pavimento finisce e la scala comincia a scendere." : "Mira a terra, dove il primo gradino tocca il pavimento, da un lato della scala.").font(.footnote)
                case .attiva where ripresa.scopo == .stanza:
                    Text("L'omino è dove sei tu?").font(.headline)
                    Text("Spostati di un paio di passi e guarda se ti segue. Se è nel posto sbagliato, tocca Posizione sbagliata.").font(.footnote)
                    if !ripresa.riallineata { Text("Questa stanza ha una posizione provvisoria: lo sarà anche quella nuova.").font(.footnote) }
                case .attiva where soloOggetti:
                    Text(ripresa.inAvvio ? "Muovi piano il telefono" : "Tocca un oggetto nell'immagine").font(.headline)
                    Text("Prese, interruttori, luci: tocca l'oggetto e scegli cos'è. L'omino sulla pianta è dove sei tu? Se no, tocca Posizione sbagliata." + (ripresa.pavimentoVisto || ripresa.inAvvio ? "" : " Non vedo ancora il pavimento: le altezze sono quelle abituali finché non lo inquadri.")).font(.footnote)
                case .attiva where ripresa.scopo == .bandierine:
                    Text("3 di 3 · Metti le bandierine").font(.headline)
                    Text("Esci tenendo la fotocamera scoperta. Fermati a cielo aperto, lontano dai muri, tocca \"Metti bandierina qui\" e resta fermo mezzo minuto. Poi spostati di almeno 20 metri e mettine un'altra: ne bastano 3 o 4.").font(.footnote)
                    if messe > 0 { Text("Bandierine in tutto: \(messe)").font(.footnote.bold()) }
                case .attiva:
                    let n = ripresa.angoli.count
                    Text(n == 0 ? "3 di 4 · Vai al primo angolo" : n < 3 ? "3 di 4 · Vai all'angolo successivo" : "4 di 4 · Altri angoli, oppure salva").font(.headline)
                    Text(ripresa.inAvvio ? "Muovi piano il telefono inquadrando il pavimento: la fotocamera si sta orientando."
                         : ripresa.mira == nil ? "Il mirino è giallo: puntalo a terra, a meno di 4 metri da te."
                         : n == 0 ? "Esci tenendo la fotocamera scoperta. Punta il mirino a terra, in un angolo del terrazzo, e tocca Segna angolo."
                         : n < 3 ? "Segui il bordo, senza saltare angoli, e segna il prossimo. Ne \(n == 2 ? "manca" : "mancano") almeno \(3 - n)."
                         : "Se il bordo ha altri angoli continua. Se li hai segnati tutti, tocca Ho finito, salva: l'ultimo lato si chiude da solo.").font(.footnote)
                    if n > 0 { Text("Angoli: \(n)" + (ripresa.area.map { " · area \(metri($0)) m²" } ?? "") + (ripresa.latoInCorso.map { " · dal precedente \(metri($0)) m" } ?? "")).font(.footnote.bold()).monospacedDigit() }
                    if !ripresa.riallineata { Text("Posizione provvisoria, da sistemare dopo in Allinea stanze.").font(.footnote) }
                case .errore(let e): Text(e)
                }
            }
        }
    }

    private func metri(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(2))) }

    @ViewBuilder private var comandi: some View {
        if ripresa.attesa != nil {
            Button { ripresa.annullaBandierina() } label: { Text("Annulla bandierina").frame(maxWidth: .infinity) }.tint(.gray)
        } else {
            VStack {
                if ripresa.fase == .attiva && capoScala != nil {
                    HStack {
                        if !ripresa.capo.isEmpty { Button { errore = nil; ripresa.togliCapo() } label: { Label("Togli ultimo punto", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly) }.tint(.gray) }
                        Button { errore = nil; ripresa.segnaCapo() } label: { Label(ripresa.capo.count < 2 ? "Segna estremo" : "La scala gira qui", systemImage: "plus.viewfinder").frame(maxWidth: .infinity) }.disabled(ripresa.mira == nil).tint(ripresa.capo.count < 2 ? .blue : .orange)
                    }
                    if ripresa.capo.count >= 2 { Button { errore = ripresa.salvaCapo(); if ripresa.finita { chiudi() } } label: { Text(capoScala == true ? "Salva arrivo" : "Salva partenza").frame(maxWidth: .infinity) }.tint(.green) }
                }
                if ripresa.fase == .attiva && soloArea {
                    HStack {
                        if !ripresa.angoli.isEmpty {
                            Button { errore = nil; ripresa.togliAngolo() } label: { Label("Togli ultimo angolo", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly) }.tint(.gray)
                        }
                        Button { errore = nil; ripresa.segnaAngolo() } label: { Label("Segna angolo", systemImage: "plus.viewfinder").frame(maxWidth: .infinity) }.disabled(ripresa.mira == nil)
                    }
                }
                if ripresa.fase == .dove {
                    if fuori { Button { if daPerdere { daCapo = true } else { ripresa.senzaPianta() } } label: { Text(ripresa.angoli.isEmpty ? "Continua senza pianta" : "Butta gli angoli e ricomincia").frame(maxWidth: .infinity) }.tint(.gray) }
                }
                if ripresa.fase == .angoloSinistro || ripresa.fase == .angoloDestro {
                    Button { errore = nil; ripresa.segnaAngoloMuro() } label: { Label(ripresa.fase == .angoloSinistro ? "Segna angolo sinistro" : "Segna angolo destro", systemImage: "plus.viewfinder").frame(maxWidth: .infinity) }.disabled(ripresa.mira == nil)
                    HStack {
                        if ripresa.altriMuri, ripresa.fase == .angoloSinistro { Button { errore = nil; ripresa.altroMuro() } label: { Text("Altro muro").frame(maxWidth: .infinity) }.tint(.gray) }
                        Button { errore = nil; ripresa.tornaAlPunto() } label: { Text("Ricomincia").frame(maxWidth: .infinity) }.tint(.gray)
                    }
                }
                if ripresa.fase == .attiva && ripresa.conPianta { Button("Posizione sbagliata") { if ripresa.daRifare { ricomincia = true } else { errore = nil; ripresa.riposiziona() } }.tint(.gray).controlSize(.regular) }
                if ripresa.fase == .attiva && ripresa.scopo == .stanza { Button { concludi?(true) } label: { Text("Sì, sono qui").frame(maxWidth: .infinity) }.tint(.green) }
                HStack {
                    if ripresa.fase == .attiva && ripresa.scopo == .bandierine {
                        Button { errore = nil; ripresa.mettiBandierina() } label: { Label("Metti bandierina qui", systemImage: "flag.fill").frame(maxWidth: .infinity) }.tint(.orange)
                    }
                    if ripresa.angoli.count >= 3 { Button { errore = nil; salva = true } label: { Text("Ho finito, salva").frame(maxWidth: .infinity) }.tint(.green) }
                    else { Button { esci() } label: { Text(concludi == nil ? "Termina" : "Indietro").frame(maxWidth: .infinity) }.tint(.gray) }
                }
                if ripresa.angoli.count >= 3 { Button("Esci senza salvare") { esci() }.tint(.gray).controlSize(.regular) }
            }
        }
    }
    private var soloOggetti: Bool { ripresa.scopo == .impianti }
    private var soloArea: Bool { ripresa.scopo == .esterno }
    private var fuori: Bool { soloArea || ripresa.scopo == .bandierine }
    private var messe: Int { modello.trova(ripresa.proprietaID)?.bandierine?.count ?? 0 }
    private func passo(_ n: Int) -> String { soloArea ? "\(n) di 4 · " : ripresa.scopo == .bandierine ? "\(n) di 3 · " : "" }
    /// Vero per l'arrivo, falso per la partenza, nil se non si segna una scala.
    private var capoScala: Bool? { if case .scala(_, let alto) = ripresa.scopo { alto } else { nil } }
    private var daPerdere: Bool { !ripresa.capo.isEmpty || !ripresa.angoli.isEmpty }
    private var perdita: String {
        [ripresa.capo.isEmpty ? nil : "Il capo della scala non è salvato.",
         ripresa.angoli.isEmpty ? nil : "Angoli non salvati: \(ripresa.angoli.count)." + (ripresa.conPianta ? " Li ritrovi riaprendo questa schermata." : "")].compactMap { $0 }.joined(separator: " ")
    }
    private func esci() { if let concludi { concludi(false) } else if daPerdere { conferma = true } else { chiudi() } }
}

/// I passi, prima di cominciare: fuori si cammina e non c'è tempo di leggere.
struct GuidaEsterno: View {
    let bandierine: Bool
    @Environment(\.dismiss) private var chiudi
    static func vista(_ bandierine: Bool) -> String { bandierine ? "guida-bandierine" : "guida-terrazzo" }

    var body: some View {
        NavigationStack {
            List {
                riga(1, "In casa, tocca sulla pianta dove sei", "Parti dalla stanza da cui esci.")
                riga(2, "Mira i due angoli di un muro", "Così l'app capisce dove ti trovi. Controlla che l'omino sulla pianta sia al posto giusto.")
                if bandierine {
                    riga(3, "Esci e metti le bandierine", "Tieni la fotocamera scoperta. A cielo aperto tocca \"Metti bandierina qui\" e resta fermo mezzo minuto. Ripeti in 3 o 4 punti, ad almeno 20 metri l'uno dall'altro. Ognuna si salva da sola.")
                } else {
                    riga(3, "Esci e segna gli angoli a terra", "Tieni la fotocamera scoperta. In ogni angolo punta il mirino sul pavimento e tocca Segna angolo. Segui il bordo in ordine, senza saltarne.")
                    riga(4, "Tocca \"Ho finito, salva\"", "Compare dopo il terzo angolo. Solo allora il terrazzo entra nella pianta.")
                    Label("Una veranda chiusa, con pareti e soffitto, è una stanza: usa Acquisisci stanze.", systemImage: "info.circle").font(.footnote)
                }
            }
            .navigationTitle(bandierine ? "Bandierine GPS" : "Terrazzo o veranda aperta").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button { chiudi() } label: { Text("Ho capito").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.extraLarge).padding()
            }
        }
        .onDisappear { UserDefaults.standard.set(true, forKey: Self.vista(bandierine)) }
    }
    private func riga(_ n: Int, _ titolo: String, _ testo: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.headline).foregroundStyle(.white).frame(width: 30, height: 30).background(.blue, in: .circle)
            VStack(alignment: .leading, spacing: 4) { Text(titolo).font(.headline); Text(testo).font(.subheadline).foregroundStyle(.secondary) }
        }.accessibilityElement(children: .combine)
    }
}

/// Pianta su cui indicare dove si è, con il muro da mirare; poi mostra l'omino e l'area segnata.
private struct PiantaGuida: View {
    let ripresa: RipresaEsterna
    @Environment(ModelloApp.self) private var modello
    var body: some View {
        let scale = modello.trova(ripresa.proprietaID)?.segniScale(su: ripresa.pianoID) ?? []
        let nord = modello.trova(ripresa.proprietaID)?.nord(su: ripresa.pianoID)?.gradi
        let piano = ripresa.mostrato, muro = ripresa.fase == .attiva ? nil : ripresa.muro
        GeometryReader { geo in
            if let v = Inquadratura(piano, geo.size, altri: scale.flatMap(\.punti) + ripresa.capo, nord: nord) {
                ZStack(alignment: .topLeading) {
                    PiantaCanvas(piano: piano, sigle: false, impianti: ripresa.impianti, scale: scale, altri: ripresa.capo, nord: nord).contentShape(.rect)
                        .onTapGesture { ripresa.sono(qui: v.punto($0, quota: piano.quota)) }
                        .accessibilityElement().accessibilityLabel("Pianta di \(piano.nome)").accessibilityIdentifier("pianta-guida")
                    if let muro {
                        let a = v.schermo(muro.sinistra), b = v.schermo(muro.destra)
                        Path { $0.move(to: a); $0.addLine(to: b) }.stroke(.blue, style: StrokeStyle(lineWidth: 7, lineCap: .round)).allowsHitTesting(false)
                        segno("S", a, attivo: ripresa.fase != .angoloDestro); segno("D", b, attivo: ripresa.fase != .angoloSinistro)
                    }
                    if ripresa.capo.count > 1 { Path { $0.move(to: v.schermo(ripresa.capo[0])); $0.addLine(to: v.schermo(ripresa.capo[1])) }.stroke(.purple, lineWidth: 5).allowsHitTesting(false) }
                    if let q = (ripresa.fase == .attiva ? ripresa.io : muro?.qui).map(v.schermo) {
                        Image(systemName: "figure.stand").font(.callout.bold()).foregroundStyle(.white).padding(6).background(.blue, in: .circle)
                            // Fuori dalla pianta l'omino resta sul bordo, dalla parte giusta.
                            .position(x: min(max(q.x, 14), geo.size.width - 14), y: min(max(q.y, 14), geo.size.height - 14)).allowsHitTesting(false).accessibilityLabel("La tua posizione")
                    }
                }
            }
        }
        .background(Color(.systemBackground).opacity(0.92), in: .rect(cornerRadius: 12))
    }
    private func segno(_ t: String, _ p: CGPoint, attivo: Bool) -> some View {
        Text(t).font(.caption.bold()).foregroundStyle(.white).frame(width: 24, height: 24).background(attivo ? .orange : .gray, in: .circle).position(p).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Fotocamera con angoli, lati e bandierine già segnati, per vedere se sono al posto giusto.
private struct Scena: UIViewRepresentable {
    let sessione: ARSession
    let angoli: [Punto]
    let chiuso: Bool
    let aste: [Punto]
    let versoPianta: Trasformata
    let oggetti: [Impianto]
    /// Punto della scena sotto il dito, nelle coordinate della ripresa.
    let tocco: (Punto?) -> Void

    func makeUIView(context: Context) -> ARSCNView {
        let v = ARSCNView(); v.session = sessione; v.autoenablesDefaultLighting = true
        v.scene.rootNode.addChildNode(context.coordinator.segni)
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Segni.toccata)))
        v.isAccessibilityElement = true; v.accessibilityIdentifier = "immagine"; v.accessibilityLabel = "Immagine della fotocamera"
        return v
    }
    func makeCoordinator() -> Segni { Segni() }
    @MainActor final class Segni: NSObject {
        let segni = SCNNode()
        var angoli: [Punto] = [], aste: [Punto] = [], oggetti: [Impianto] = []
        var tocco: (Punto?) -> Void = { _ in }
        @objc func toccata(_ g: UITapGestureRecognizer) {
            guard let v = g.view as? ARSCNView else { return }
            let q = v.raycastQuery(from: g.location(in: v), allowing: .estimatedPlane, alignment: .any)
            tocco(q.flatMap { v.session.raycast($0).first }.map { Punto(simd_make_float3($0.worldTransform.columns.3)) })
        }
    }

    func updateUIView(_ v: ARSCNView, context: Context) {
        let c = context.coordinator, m = versoPianta.inversa.m.map(Float.init)
        c.tocco = tocco
        // Angoli e bandierine sono in coordinate della pianta, la scena in quelle della ripresa.
        c.segni.simdTransform = simd_float4x4(columns: (simd_float4(m[0], m[1], m[2], m[3]), simd_float4(m[4], m[5], m[6], m[7]), simd_float4(m[8], m[9], m[10], m[11]), simd_float4(m[12], m[13], m[14], m[15])))
        guard c.angoli != angoli || c.aste != aste || c.oggetti != oggetti else { return }
        c.angoli = angoli; c.aste = aste; c.oggetti = oggetti
        c.segni.childNodes.forEach { $0.removeFromParentNode() }
        for o in oggetti { c.segni.addChildNode(nodo(SCNSphere(radius: 0.025), UIColor(o.tipo.colore), o.posizione)) }
        for p in angoli { c.segni.addChildNode(nodo(SCNSphere(radius: 0.05), .systemGreen, p)) }
        for (a, b) in zip(angoli, angoli.dropFirst()) { c.segni.addChildNode(lato(a, b)) }
        if chiuso, angoli.count >= 3 { c.segni.addChildNode(lato(angoli.last!, angoli[0], chiaro: true)) }
        for p in aste {
            // La posizione è quella del telefono: l'asta scende fin quasi a terra.
            c.segni.addChildNode(nodo(SCNCylinder(radius: 0.015, height: 1.2), .white, Punto(p.x, p.y - 0.7, p.z)))
            c.segni.addChildNode(nodo(SCNBox(width: 0.3, height: 0.2, length: 0.01, chamferRadius: 0), .systemOrange, Punto(p.x + 0.15, p.y - 0.2, p.z)))
        }
    }

    /// La sessione può servire ancora alla ripresa di una stanza: la vista che si chiude la lascia.
    static func dismantleUIView(_ v: ARSCNView, coordinator: Segni) { v.session = ARSession() }

    private func nodo(_ g: SCNGeometry, _ c: UIColor, _ p: Punto) -> SCNNode {
        g.firstMaterial?.diffuse.contents = c; g.firstMaterial?.lightingModel = .constant
        let n = SCNNode(geometry: g); n.position = SCNVector3(p.x, p.y, p.z); return n
    }
    private func lato(_ a: Punto, _ b: Punto, chiaro: Bool = false) -> SCNNode {
        let l = hypot(hypot(b.x - a.x, b.z - a.z), b.y - a.y)
        let n = nodo(SCNBox(width: 0.02, height: 0.02, length: l, chamferRadius: 0), chiaro ? .white.withAlphaComponent(0.5) : .systemGreen, Punto((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2))
        n.simdOrientation = simd_quatf(from: simd_float3(0, 0, 1), to: simd_normalize(simd_float3(Float(b.x - a.x), Float(b.y - a.y), Float(b.z - a.z)))); return n
    }
}

extension RipresaEsterna: Identifiable {}
