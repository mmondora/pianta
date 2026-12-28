import PiantaCore
import SceneKit
import SwiftUI

/// Muove lo sguardo nella Vista 3D: attorno alla casa, dall'alto, oppure dentro a piedi. E dice che cosa si è toccato (R38).
@MainActor @Observable
final class Sguardo: NSObject, UIGestureRecognizerDelegate {
    enum Tocco {
        case strumento(UUID)
        /// Coordinate della casa mostrata. `visto`: un po' staccato dalla superficie, dalla parte di chi guarda.
        case superficie(Punto, visto: Punto, piano: UUID)
        case terreno(Punto)
    }
    private(set) var dentro = false
    /// Mentre si sta mettendo un oggetto il tocco non fa camminare né apre gli altri.
    @ObservationIgnored var mette = false
    @ObservationIgnored var alTocco: ((Tocco) -> Void)?
    @ObservationIgnored private weak var vista: SCNView?
    @ObservationIgnored private var scena: ScenaCasa?
    @ObservationIgnored private var occhio: SCNNode?
    @ObservationIgnored private let passo: SCNNode = { let n = SCNNode(), c = SCNCamera(); c.zNear = 0.05; c.zFar = 2000; c.fieldOfView = 88; c.projectionDirection = .vertical; n.camera = c; return n }()
    @ObservationIgnored private var giro = 0.0
    @ObservationIgnored private var inclina = 0.0
    /// Com'era la vista da fuori prima di entrare: uscendo si torna lì.
    @ObservationIgnored private(set) var fuori: SCNMatrix4?
    @ObservationIgnored private var piano: UUID?
    /// Se vicino alla casa il terreno lascia vedere i piani interrati.
    @ObservationIgnored var trasparente = false
    @ObservationIgnored private var trascina: UIPanGestureRecognizer?
    static let occhi = 1.6

    func prendi(_ v: SCNView) {
        vista = v
        let t = UITapGestureRecognizer(target: self, action: #selector(tocca)); t.delegate = self; v.addGestureRecognizer(t)
        let p = UIPanGestureRecognizer(target: self, action: #selector(guarda)); p.maximumNumberOfTouches = 1; p.isEnabled = false; v.addGestureRecognizer(p); trascina = p
    }
    func nuova(_ s: ScenaCasa, occhio o: SCNNode) {
        // Se la casa ha girato o si è spostata, chi ci cammina dentro resta nella stessa stanza.
        if dentro, let v = scena {
            passo.position = s.interno.convertPosition(v.interno.convertPosition(passo.position, from: nil), to: nil); giro += (v.gradi - s.gradi) * .pi / 180; gira()
        }
        scena = s; occhio = o; s.radice.parent?.addChildNode(passo)
        if dentro { vista?.pointOfView = passo; vista?.allowsCameraControl = false }
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith altro: UIGestureRecognizer) -> Bool { true }

    // MARK: a piedi

    /// Entra in una stanza. `c`: il suo pavimento, nelle coordinate della casa mostrata.
    func entra(_ c: [Punto], piano f: UUID?) {
        guard let scena, let vista, c.count >= 3 else { return }
        let q = Geometria.puntoInterno(c), y = c[0].y, l = c.max { hypot($0.x - q.x, $0.z - q.z) < hypot($1.x - q.x, $1.z - q.z) }!
        // Si parte da un angolo, a mezzo metro dai muri, guardando verso il centro: così si vede più stanza possibile.
        let d = max(hypot(q.x - l.x, q.z - l.z), 0.01), k = min(1, 0.7 / d), via = Punto(l.x + (q.x - l.x) * k, y, l.z + (q.z - l.z) * k), verso = Punto(l.x + (q.x - l.x) * (k + 1), y, l.z + (q.z - l.z) * (k + 1))
        let a = scena.interno.convertPosition(SCNVector3(via.x, y + Self.occhi, via.z), to: nil), b = scena.interno.convertPosition(SCNVector3(verso.x, y + Self.occhi, verso.z), to: nil)
        passo.position = a; giro = Double(atan2(a.x - b.x, a.z - b.z)); inclina = -0.2; gira()
        if !dentro { fuori = vista.pointOfView?.transform }
        piano = f; dentro = true; vista.allowsCameraControl = false; vista.pointOfView = passo; trascina?.isEnabled = true; scopri()
    }
    func esci() {
        guard dentro else { return }
        dentro = false; trascina?.isEnabled = false; if let occhio { if let fuori { occhio.transform = fuori }; vista?.pointOfView = occhio }; fuori = nil; vista?.allowsCameraControl = true; scopri()
    }
    /// Da fuori i segni si vedono sempre; dentro casa, solo se non c'è un muro in mezzo.
    func scopri() {
        // Anche quelli degli altri piani: il pavimento li copre.
        for n in scena?.segni ?? [] { n.isHidden = dentro && (self.piano(n) != piano || coperto(n.worldPosition, da: passo.position)) }
    }
    /// La faccia del muro su cui sta il segno non conta, quella opposta sì.
    private func coperto(_ w: SCNVector3, da o: SCNVector3) -> Bool { colpi(o, w).contains { nome($0.node) == "muro" && distanza($0.worldCoordinates, w) > 0.07 } }
    /// Un passo avanti o indietro. Davanti a un muro ci si ferma; le porte sono aperte.
    func cammina(_ metri: Double) {
        let d = (x: -sin(giro) * (metri < 0 ? -1 : 1), z: -cos(giro) * (metri < 0 ? -1 : 1)), p = passo.position, largo = abs(metri) + 0.3
        // All'altezza della vita: così ferma anche un muretto, ma non un tappeto.
        let a = SCNVector3(Double(p.x), Double(p.y) - 0.6, Double(p.z)), b = SCNVector3(Double(a.x) + d.x * largo, Double(a.y), Double(a.z) + d.z * largo)
        if colpi(a, b).contains(where: { ["muro", "finestra"].contains(nome($0.node)) }) { return }
        vai(SCNVector3(Double(p.x) + d.x * abs(metri), Double(p.y), Double(p.z) + d.z * abs(metri)), 0.2)
    }
    private func vai(_ p: SCNVector3, _ s: Double) { SCNTransaction.begin(); SCNTransaction.animationDuration = s; passo.position = p; SCNTransaction.commit(); scopri() }
    private func gira() { passo.eulerAngles = SCNVector3(inclina, giro, 0) }
    private func colpi(_ a: SCNVector3, _ b: SCNVector3) -> [SCNHitTestResult] { vista?.scene?.rootNode.hitTestWithSegment(from: a, to: b, options: [SCNHitTestOption.searchMode.rawValue: SCNHitTestSearchMode.all.rawValue, SCNHitTestOption.backFaceCulling.rawValue: false, SCNHitTestOption.ignoreHiddenNodes.rawValue: true]) ?? [] }
    @objc private func guarda(_ g: UIPanGestureRecognizer) {
        guard dentro, let v = vista else { return }
        let t = g.translation(in: v); g.setTranslation(.zero, in: v)
        giro += Double(t.x) * 0.0045; inclina = min(1.3, max(-1.3, inclina + Double(t.y) * 0.0045)); gira()
    }

    // MARK: da fuori

    /// Come una pianta: dall'alto, con il nord in alto.
    func dallAlto() {
        guard let scena, let vista, let occhio else { return }
        esci()
        let largo = Double(vista.bounds.width / max(vista.bounds.height, 1)), k = scena.larga / tan(27.5 * .pi / 180) * max(1, largo) + scena.alta * 0.5
        occhio.position = SCNVector3(0, k, k * 0.02); occhio.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 0, -1), localFront: SCNVector3(0, 0, -1)); vista.pointOfView = occhio; vista.defaultCameraController.target = SCNVector3(0, 0, 0)
    }

    // MARK: tocchi

    private func nome(_ n: SCNNode) -> String { var k: SCNNode? = n; while let x = k { if let m = x.name { return m }; k = x.parent }; return "" }
    private func piano(_ n: SCNNode) -> UUID? { var k: SCNNode? = n; while let x = k { if let f = scena?.piani.first(where: { $0.nodo === x }) { return f.id }; k = x.parent }; return nil }
    private func locale(_ p: SCNVector3) -> Punto { let q = scena!.interno.convertPosition(p, from: nil); return Punto(Double(q.x), Double(q.y), Double(q.z)) }

    /// Il segno più vicino al dito, purché si veda.
    private func segno(_ p: CGPoint, _ v: SCNView) -> UUID? {
        guard let scena else { return nil }
        var m: (UUID, Double)?
        for f in scena.piani where !f.nodo.isHidden {
            guard let g = f.nodo.childNode(withName: "strumenti", recursively: false), !g.isHidden else { continue }
            for n in g.childNodes where !n.isHidden {
                let w = n.worldPosition, s = v.projectPoint(w); guard s.z > 0, s.z < 1, let id = n.name.flatMap(UUID.init) else { continue }
                // Il cartellino è largo quanto il suo nome.
                let mezzo = ((n.childNodes.first?.geometry as? SCNPlane)?.width ?? 1) * 13
                let d = hypot(max(0, abs(Double(s.x) - p.x) - mezzo), Double(s.y) - p.y); guard d < 24, d < (m?.1 ?? .infinity) else { continue }
                m = (id, d)
            }
        }
        return m?.0
    }
    private func distanza(_ a: SCNVector3, _ b: SCNVector3) -> Double { Double(hypot(hypot(a.x - b.x, a.y - b.y), a.z - b.z)) }

    @objc private func tocca(_ g: UITapGestureRecognizer) {
        guard let v = vista, let scena, let o = v.pointOfView?.presentation.worldPosition else { return }
        let p = g.location(in: v)
        if !mette, let id = segno(p, v) { alTocco?(.strumento(id)); return }
        guard mette || dentro else { return }
        let c = v.hitTest(p, options: [.searchMode: SCNHitTestSearchMode.all.rawValue, .backFaceCulling: false, .ignoreHiddenNodes: true]).sorted { distanza($0.worldCoordinates, o) < distanza($1.worldCoordinates, o) }
        // Camminando si passa con lo sguardo attraverso vetri e rampe; mettendo un oggetto no, perché può stare proprio lì.
        let utili = c.filter { (["muro", "pavimento", "porta", "mobile", "prato", "foto", "giardino"] + (mette ? ["finestra", "scala", "falda"] : [])).contains(nome($0.node)) }
        // Vicino alla casa il terreno è trasparente: conta ciò che si vede sotto.
        let mirato = utili.first { h in !trasparente || piano(h.node) != nil || hypot(Double(h.worldCoordinates.x), Double(h.worldCoordinates.z)) > scena.larga + 1.5 } ?? utili.first
        guard let h = mirato else { return }
        if let f = piano(h.node) {
            if !mette { if nome(h.node) == "pavimento" { vai(SCNVector3(h.worldCoordinates.x, h.worldCoordinates.y + Float(Self.occhi), h.worldCoordinates.z), 0.45) }; return }
            let q = locale(h.worldCoordinates), io = locale(o), l = max(hypot(io.x - q.x, io.z - q.z), 0.01), verso = 0.25 / l
            // La normale dice da che lato del muro si è toccato; se guarda dall'altra parte si gira.
            let n = scena.interno.convertVector(h.worldNormal, from: nil), segno = Double(n.x) * (io.x - q.x) + Double(n.z) * (io.z - q.z) < 0 ? -1.0 : 1.0
            let orizzontale = hypot(Double(n.x), Double(n.z)) > 0.5
            alTocco?(.superficie(q, visto: orizzontale ? Punto(q.x + Double(n.x) * 0.25 * segno, q.y, q.z + Double(n.z) * 0.25 * segno) : Punto(q.x + (io.x - q.x) * verso * 0.2, q.y, q.z + (io.z - q.z) * verso * 0.2), piano: f))
        } else if mette { var q = locale(h.worldCoordinates); q.y = scena.quotaTerra; alTocco?(.terreno(q)) }
    }
}
