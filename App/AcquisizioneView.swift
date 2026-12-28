import PiantaCore
import RoomPlan
import SwiftUI

private struct VistaRoomPlan: UIViewRepresentable {
    let vista: RoomCaptureView
    func makeUIView(context: Context) -> RoomCaptureView { vista }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

struct AcquisizioneView: View {
    @State var acquisizione: Acquisizione
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        ZStack {
            if let v = acquisizione.vista { VistaRoomPlan(vista: v).ignoresSafeArea() } else { Color.black.ignoresSafeArea() }
            if let r = acquisizione.orientamento { EsternoView(ripresa: r) { acquisizione.orientata($0) } } else { VStack(spacing: 12) {
                stato.padding(12).background(.regularMaterial, in: .rect(cornerRadius: 12))
                Spacer()
                if let m = acquisizione.messaggio { Text(m).padding(12).background(.regularMaterial, in: .rect(cornerRadius: 12)) }
                comandi.controlSize(.extraLarge).buttonStyle(.borderedProminent)
            }.padding() }
        }
        .alert("Manca qualcosa", isPresented: Binding { acquisizione.daCompletare != nil } set: { _ in }, presenting: acquisizione.daCompletare) { _ in
            Button("Continua la ripresa") { acquisizione.continua() }
            Button("Finisci lo stesso") { acquisizione.fineStanza() }
        } message: { Text($0 + " Le parti dietro i mobili non contano.") }
        .task { await acquisizione.avvia() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in acquisizione.interrotta() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; acquisizione.chiudi() }
    }

    private var guida: (String, String)? {
        let q = acquisizione.quadro
        if let c = q.consiglio { return (c.testo, c.icona) }
        guard acquisizione.muri >= 3, !q.superfici.isEmpty else { return nil }
        // Il bersaglio è rimasto al centro a lungo senza che si vedesse: insistere non serve.
        guard q.zone > 0 || q.superfici.contains(where: { $0.tipo == .pavimento }) else { return ("Pareti riconosciute viste. Il pavimento non risulta ancora", "square.dashed") }
        return q.zone == 0 ? ("Pareti e pavimento visti", "checkmark.circle.fill") : ("Il resto non si vede da qui. Cambia posto, o finisci", "eye.slash")
    }

    @ViewBuilder private var stato: some View {
        switch acquisizione.fase {
        case .preparazione: ProgressView("Preparo la fotocamera")
        case .rilocalizzazione: VStack(alignment: .leading, spacing: 4) {
            Text(acquisizione.senzaMappa ? "Dimmi dove sei" : "Cerco di capire dove sei").font(.headline)
            Text((acquisizione.senzaMappa ? "Mettiti in una stanza già acquisita di questo piano e indicala sulla pianta." : "Inquadra una stanza già acquisita di questo piano, oppure indica tu sulla pianta dove sei.") + " Così la stanza nuova va al suo posto.").font(.footnote)
        }
        case .pronta: VStack(alignment: .leading, spacing: 4) {
            Label(acquisizione.allineamentoIncerto ? "Ho perso la posizione" : "So dove sei", systemImage: acquisizione.allineamentoIncerto ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").font(.headline)
            Text(acquisizione.allineamentoIncerto ? "Torna in una stanza già acquisita e indica di nuovo dove sei." : "Vai nella stanza da acquisire, piano e con la fotocamera scoperta. Tocca Inizia stanza quando sei dentro: così non riprendi due volte quella di prima.").font(.footnote)
        }
        case .ripresa: HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                if let g = guida { Label(g.0, systemImage: g.1).font(.headline).accessibilityElement(children: .ignore).accessibilityLabel(g.0).accessibilityIdentifier("guida") }
                Text("\(acquisizione.suggerimento) · pareti: \(acquisizione.muri)").font(.footnote)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !acquisizione.quadro.superfici.isEmpty { MappaRipresa(quadro: acquisizione.quadro).frame(width: 120, height: 120) }
        }
        case .elaborazione: ProgressView("Elaboro la stanza")
        case .traStanze(let esito, let riuscita):
            VStack(alignment: .leading, spacing: 4) {
                Label(esito, systemImage: riuscita && !acquisizione.interruzione ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(riuscita ? .primary : Color.red)
                if riuscita { Text(acquisizione.allineamentoIncerto ? "Posizione persa: alla prossima stanza indica prima sulla pianta dove sei, oppure continua e sistemala a mano." : "Vai piano nella stanza comunicante. Tieni il telefono davanti a te, con la fotocamera scoperta, e inquadra la porta mentre passi.").font(.footnote) }
            }
        case .errore(let e): Text(e)
        }
    }

    @ViewBuilder private var comandi: some View {
        switch acquisizione.fase {
        case .ripresa:
            HStack {
                Button { Task { await acquisizione.alternaNota() } } label: {
                    Label(acquisizione.registrando ? "Ferma nota" : "Nota vocale", systemImage: acquisizione.registrando ? "stop.fill" : "mic.fill").frame(maxWidth: .infinity)
                }.tint(acquisizione.registrando ? .red : .indigo)
                Button { acquisizione.chiediFine() } label: { Text("Fine stanza").frame(maxWidth: .infinity) }
            }
        case .traStanze(_, let riuscita):
            VStack { Button("Indica dove sei sulla pianta") { acquisizione.orienta() }.tint(.gray).controlSize(.regular); HStack {
                Button { acquisizione.altraStanza() } label: { Text(riuscita ? "Altra stanza" : "Ripeti stanza").frame(maxWidth: .infinity) }
                Button { chiudi() } label: { Text("Termina").frame(maxWidth: .infinity) }.tint(.gray)
            } }
        case .rilocalizzazione:
            VStack {
                Button { acquisizione.orienta() } label: { Label("Indica dove sei sulla pianta", systemImage: "mappin.and.ellipse").frame(maxWidth: .infinity) }
                Button { acquisizione.ricomincia() } label: { Text("Continua senza riallineare").frame(maxWidth: .infinity) }.tint(.gray)
                Button { chiudi() } label: { Text("Chiudi").frame(maxWidth: .infinity) }.tint(.gray)
            }
        case .pronta:
            VStack {
                Button { acquisizione.iniziaStanza() } label: { Text(acquisizione.allineamentoIncerto ? "Trova di nuovo la posizione" : "Inizia stanza").frame(maxWidth: .infinity) }
                if !acquisizione.allineamentoIncerto { Button("Posizione sbagliata") { acquisizione.orienta() }.tint(.gray).controlSize(.regular) }
                Button { chiudi() } label: { Text("Chiudi").frame(maxWidth: .infinity) }.tint(.gray)
            }
        case .elaborazione: EmptyView()
        default: Button("Chiudi") { chiudi() }.tint(.gray)
        }
    }
}

extension Guida.Consiglio {
    var icona: String {
        switch azione { case .voltati: "arrow.uturn.down"; case .destra: "arrow.right"; case .sinistra: "arrow.left"; case .alza: "arrow.up"; case .abbassa: "arrow.down"; case .avvicinati: "figure.walk"; case .fermo: "viewfinder" }
    }
    var testo: String {
        let cosa = switch zona.tipo { case .vuoto: "qui non vedo una parete"; case .pavimento: "manca un pezzo di pavimento"; case .parete: zona.parte == .alta ? "manca la parte alta della parete" : zona.parte == .bassa ? "manca la parte bassa della parete" : "manca un pezzo di parete" }
        return switch azione {
        case .voltati: "Voltati: \(cosa)"
        case .destra: "A destra: \(cosa)"
        case .sinistra: "A sinistra: \(cosa)"
        case .alza: "Più in alto: \(cosa)"
        case .abbassa: "Più in basso: \(cosa)"
        case .avvicinati: "Avvicinati: \(cosa)"
        case .fermo: "Inquadra qui, muovendoti piano: \(cosa)"
        }
    }
}

/// La stanza in corso vista dall'alto, girata come il telefono. Colore e tratto dicono la stessa cosa.
struct MappaRipresa: View {
    let quadro: Acquisizione.Quadro
    var body: some View {
        Canvas { g, size in
            let muri = quadro.superfici.filter { $0.tipo == .muro }, punti = muri.flatMap { let b = Geometria.base($0); return [b.0, b.1] } + (quadro.dove.map { [$0] } ?? [])
            guard let a = punti.first else { return }
            // Davanti al telefono è in alto.
            let f = quadro.verso ?? Punto(0, 0, -1), l = max(hypot(f.x, f.z), 1e-6), c = -f.z / l, s = -f.x / l
            func gira(_ p: Punto) -> CGPoint { CGPoint(x: (p.x - a.x) * c - (p.z - a.z) * s, y: (p.x - a.x) * s + (p.z - a.z) * c) }
            let q = punti.map(gira), x0 = q.map(\.x).min()!, x1 = q.map(\.x).max()!, y0 = q.map(\.y).min()!, y1 = q.map(\.y).max()!
            let k = min((size.width - 20) / max(x1 - x0, 1), (size.height - 20) / max(y1 - y0, 1))
            func qui(_ p: Punto) -> CGPoint { let v = gira(p); return CGPoint(x: size.width / 2 + (v.x - (x0 + x1) / 2) * k, y: size.height / 2 + (v.y - (y0 + y1) / 2) * k) }
            func linea(_ a: Punto, _ b: Punto, _ colore: Color, _ tratto: StrokeStyle) { g.stroke(Path { $0.move(to: qui(a)); $0.addLine(to: qui(b)) }, with: .color(colore), style: tratto) }
            for m in muri {
                let b = Geometria.base(m)
                switch quadro.esiti[m.id] {
                case .intera, .coperta: linea(b.0, b.1, .green, StrokeStyle(lineWidth: 5))
                case .parziale: linea(b.0, b.1, .orange, StrokeStyle(lineWidth: 4, dash: [7, 4]))
                default: linea(b.0, b.1, .red, StrokeStyle(lineWidth: 3, dash: [2, 4]))
                }
            }
            for v in quadro.vuoti { let p = qui(Punto((v[0].x + v[1].x) / 2, 0, (v[0].z + v[1].z) / 2)); g.draw(Text("?").font(.headline).foregroundStyle(.red), at: p) }
            if let z = quadro.consiglio?.zona.centro { let p = qui(z); g.stroke(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(.primary), lineWidth: 2) }
            if let d = quadro.dove { let p = qui(d); g.fill(Path { $0.move(to: CGPoint(x: p.x, y: p.y - 9)); $0.addLine(to: CGPoint(x: p.x + 6, y: p.y + 6)); $0.addLine(to: CGPoint(x: p.x - 6, y: p.y + 6)); $0.closeSubpath() }, with: .color(.blue)) }
        }
        .accessibilityElement().accessibilityLabel("Pareti riprese").accessibilityValue(valore).accessibilityIdentifier("mappa-ripresa")
    }
    private var valore: String {
        let e = quadro.superfici.filter { $0.tipo == .muro }.map { quadro.esiti[$0.id] ?? .mai }
        return "viste: \(e.count { $0 == .intera || $0 == .coperta }), in parte: \(e.count { $0 == .parziale }), da vedere: \(e.count { $0 == .mai })"
    }
}
