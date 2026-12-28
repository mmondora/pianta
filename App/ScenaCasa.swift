import MapKit
import PiantaCore
import SceneKit
import SwiftUI

/// La casa in 3D: metri, est a destra, sud verso chi guarda (Z), quota zero al piano terra. L'origine è il centro del piano di riferimento.
@MainActor
struct ScenaCasa {
    let radice = SCNNode()
    /// Le coordinate della casa mostrata: metri, come nel rilievo con i piani allineati.
    let interno = SCNNode()
    /// Quanto è ingrandito il disegno sulla mappa (R36): qui la casa resta vera e si rimpicciolisce il terreno.
    let scala: Double
    /// Un nodo per piano, dal più basso.
    private(set) var piani: [(id: UUID, quota: Double, nodo: SCNNode)] = []
    let terreno = SCNNode()
    let alta: Double, larga: Double, quotaTerra: Double
    let centro: Punto, gradi: Double
    /// I piani sotto il terreno, che lì attorno è trasparente per farli vedere (R34), e quanto scendono, m.
    let interrati: [String], fondo: Double
    /// Da che parte della casa stanno gli interrati, est e sud positivi: la vista parte da quel lato, altrimenti la casa li coprirebbe.
    let latoInterrati: (est: Double, sud: Double)

    /// Il tetto, se è misurato, è l'ultimo dei piani (R47). `tetto`: nelle coordinate della casa mostrata.
    init?(_ p: Proprieta, tetto: TettoInCasa? = nil) {
        guard let e = p.edificioPrincipale, let terra = p.pianoTerra, let rif = p.pianoDelSito ?? p.pianoTerra, let c = Allineamento.centro(rif.interne) else { return nil }
        let geo = p.georeferenza
        centro = c; gradi = geo?.gradi ?? p.nord(su: rif.id)?.gradi ?? 0; quotaTerra = terra.quota
        let casa = SCNNode(); scala = p.sito?.scala ?? 1
        casa.eulerAngles.y = Float(-gradi * .pi / 180); interno.position = SCNVector3(-c.x, -quotaTerra, -c.z)
        casa.addChildNode(interno); radice.addChildNode(casa); radice.addChildNode(terreno)
        var cima = 0.0, raggio = 4.0
        for f in e.piani.sorted(by: { $0.quota < $1.quota }) where !f.stanze.isEmpty {
            let n = SCNNode(); n.name = f.nome
            for s in f.stanze { Self.disegna(s, in: n, ordine: f.quota < quotaTerra - 0.5 ? 0 : 4) }
            let m = SCNNode(); m.name = "mobili"; for o in f.stanze.flatMap(\.oggetti) where o.categoria != "scala" { let k = Arredo.nodo(o); k.transform = Self.matrice(o.trasformata); m.addChildNode(k) }; n.addChildNode(m)
            interno.addChildNode(n); piani.append((f.id, f.quota, n))
            cima = max(cima, f.quota - quotaTerra + (f.stanze.flatMap(\.superfici).filter { $0.tipo == .muro }.map(\.altezza).max() ?? 0))
            for q in f.stanze.flatMap(\.superfici).filter({ $0.tipo == .pavimento }).flatMap(Geometria.contorno) { raggio = max(raggio, hypot(q.x - c.x, q.z - c.z)) }
        }
        guard !piani.isEmpty else { return nil }
        if let tetto, let sotto = piani.first(where: { $0.id == tetto.copre }) {
            let n = SCNNode(); n.name = TettoInCasa.nome
            n.position.y = Float(Self.rialzo)
            for f in tetto.falde { n.addChildNode(Self.falda(f)); for q in f.angoli { cima = max(cima, q.y - quotaTerra); raggio = max(raggio, hypot(q.x - c.x, q.z - c.z)) } }
            interno.addChildNode(n); piani.append((TettoInCasa.id, sotto.quota + 1, n))
        }
        alta = max(cima, 2.5); larga = raggio
        let sotto = p.pianiInterrati; interrati = sotto.map(\.nome); fondo = sotto.first.map { $0.quota - terra.quota } ?? 0
        let m = Allineamento.centro(sotto.flatMap(\.interne)) ?? c, k = cos(gradi * .pi / 180), h = sin(gradi * .pi / 180); latoInterrati = ((m.x - c.x) * k - (m.z - c.z) * h, (m.x - c.x) * h + (m.z - c.z) * k)
        prato(p, geo); scavo()
    }

    /// Il punto della Terra su cui sta l'origine.
    static func origine(_ p: Proprieta) -> (latitudine: Double, longitudine: Double)? {
        guard let g = p.georeferenzaDisegnata, let f = p.pianoDelSito ?? p.pianoTerra, let c = Allineamento.centro(f.interne) else { return nil }
        return g.coordinate(c)
    }

    // MARK: Casa

    static func materiale(_ c: UIColor, _ opaco: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial(); m.diffuse.contents = c; m.lightingModel = .lambert; m.isDoubleSided = true; m.transparency = opaco; return m
    }
    private static func matrice(_ t: Trasformata) -> SCNMatrix4 {
        let m = t.m.map(Float.init)
        return SCNMatrix4(m11: m[0], m12: m[1], m13: m[2], m14: m[3], m21: m[4], m22: m[5], m23: m[6], m24: m[7], m31: m[8], m32: m[9], m33: m[10], m34: m[11], m41: m[12], m42: m[13], m43: m[14], m44: m[15])
    }
    private static func tracciato(_ p: [Punto]) -> UIBezierPath {
        let b = UIBezierPath(); b.move(to: CGPoint(x: p[0].x, y: p[0].y)); for q in p.dropFirst() { b.addLine(to: CGPoint(x: q.x, y: q.y)) }; b.close(); return b
    }

    /// I muri sono disegnati spessi 10 cm e misurati a pochi centimetri: perché la cima non affiori il tetto è disegnato appena sopra.
    static let rialzo = 0.12
    /// Una falda è un foglio: lo spessore del tetto non è misurato.
    private static func falda(_ f: TettoInCasa.Falda) -> SCNNode {
        let p = f.angoli.map { SCNVector3($0.x, $0.y, $0.z) }, u = simd_float3(p[1]) - simd_float3(p[0]), w = simd_float3(p[2]) - simd_float3(p[0]), k = simd_normalize(simd_cross(u, w)), n = SCNVector3(k.y < 0 ? -k : k)
        // I triangoli si girano perché la faccia guardi in alto come la sua normale.
        let giro: [Int32] = k.y < 0 ? [0, 2, 1, 0, 3, 2] : [0, 1, 2, 0, 2, 3]
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: p), SCNGeometrySource(normals: p.map { _ in n })], elements: [SCNGeometryElement(indices: giro, primitiveType: .triangles)])
        g.materials = [materiale(UIColor(red: 0.69, green: 0.36, blue: 0.26, alpha: 1))]
        let nodo = SCNNode(geometry: g); nodo.name = "falda"; return nodo
    }

    /// `ordine`: vetri e ingombri trasparenti sopra il terreno si disegnano dopo di lui, quelli interrati prima. Al contrario bucherebbero il terreno o sparirebbero.
    private static func disegna(_ s: Stanza, in n: SCNNode, ordine: Int) {
        // Una stanza provvisoria si riconosce: la sua posizione non è confermata.
        let muro: UIColor = s.posata ? UIColor(red: 0.95, green: 0.92, blue: 0.86, alpha: 1) : UIColor(red: 0.98, green: 0.78, blue: 0.5, alpha: 1)
        let suolo: UIColor = s.allAperto ? UIColor(red: 0.72, green: 0.66, blue: 0.58, alpha: 1) : s.posata ? UIColor(red: 0.74, green: 0.55, blue: 0.38, alpha: 1) : .systemOrange
        for q in s.superfici {
            let nodo = SCNNode(); nodo.transform = matrice(q.trasformata); nodo.name = q.tipo.rawValue
            switch q.tipo {
            case .pavimento:
                let r = q.contorno.count >= 3 ? q.contorno : [Punto(-q.larghezza / 2, -q.altezza / 2, 0), Punto(q.larghezza / 2, -q.altezza / 2, 0), Punto(q.larghezza / 2, q.altezza / 2, 0), Punto(-q.larghezza / 2, q.altezza / 2, 0)]
                let g = SCNShape(path: tracciato(r), extrusionDepth: 0.05); g.materials = [materiale(suolo)]; nodo.geometry = g
            case .muro:
                let w = q.larghezza / 2, h = q.altezza / 2, fori = CGMutablePath()
                for o in s.superfici where o.genitoreID == q.id && o.tipo != .muro && o.tipo != .pavimento {
                    let c = q.trasformata.inversa.applica(o.trasformata.origine), e = 0.02
                    // I fori non toccano il bordo del muro, altrimenti la forma non si chiude.
                    let x0 = max(c.x - o.larghezza / 2, -w + e), x1 = min(c.x + o.larghezza / 2, w - e), y0 = max(c.y - o.altezza / 2, -h + e), y1 = min(c.y + o.altezza / 2, h - e)
                    if x1 - x0 > 0.05, y1 - y0 > 0.05 { fori.addRect(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)) }
                }
                // Sotto un tetto la cima è inclinata: conta la forma misurata, non il rettangolo che la contiene.
                let intero = q.contorno.count >= 3 ? tracciato(q.contorno).cgPath : CGPath(rect: CGRect(x: -w, y: -h, width: 2 * w, height: 2 * h), transform: nil)
                // Prima si uniscono le aperture che si toccano, poi si tolgono dal muro.
                let b = UIBezierPath(cgPath: intero.subtracting(fori.normalized(using: .winding), using: .evenOdd)); b.usesEvenOddFillRule = true
                let g = SCNShape(path: b, extrusionDepth: 0.1); g.materials = [materiale(muro)]; nodo.geometry = g
            case .finestra: nodo.geometry = SCNBox(width: q.larghezza, height: q.altezza, length: 0.03, chamferRadius: 0); nodo.geometry!.materials = [materiale(UIColor(red: 0.55, green: 0.78, blue: 0.95, alpha: 1), 0.45)]; nodo.renderingOrder = ordine
            case .porta: nodo.geometry = SCNBox(width: q.larghezza, height: q.altezza, length: 0.05, chamferRadius: 0); nodo.geometry!.materials = [materiale(UIColor(red: 0.5, green: 0.34, blue: 0.22, alpha: 1))]
            case .apertura: continue
            }
            n.addChildNode(nodo)
        }
        // La salita di una rampa non è nota da sola: si mostra l'ingombro visto dalla scansione.
        for o in s.oggetti where o.categoria == "scala" {
            let nodo = SCNNode(geometry: SCNBox(width: o.dimensioni.x, height: o.dimensioni.y, length: o.dimensioni.z, chamferRadius: 0)); nodo.transform = matrice(o.trasformata)
            nodo.geometry!.materials = [materiale(UIColor(red: 0.55, green: 0.42, blue: 0.32, alpha: 1), 0.55)]; nodo.renderingOrder = ordine; nodo.name = "scala"; n.addChildNode(nodo)
        }
    }

    /// Mostra i piani fino a quello indicato. Se è sotto il prato, il prato si toglie.
    func mostra(finoA id: UUID?, conTerreno: Bool = true) {
        let limite = id.flatMap { i in piani.first { $0.id == i }?.quota }
        for f in piani { f.nodo.isHidden = limite.map { f.quota > $0 + 0.01 } ?? false }
        terreno.isHidden = !conTerreno || limite.map { $0 < quotaTerra - 0.5 } ?? false
    }

    // MARK: Mobili e strumenti

    func mostra(mobili: Bool, strumenti: Bool, porte: Bool) {
        for f in piani { for n in f.nodo.childNodes { switch n.name { case "mobili": n.isHidden = !mobili; case "strumenti": n.isHidden = !strumenti; case TipoSuperficie.porta.rawValue: n.isHidden = !porte; default: break } } }
    }
    /// Dal terreno disegnato, rimpicciolito, a quello vero, o al contrario.
    func terreno(_ q: Punto, vero: Bool) -> Punto { let k = vero ? scala : 1 / scala; return Punto(centro.x + (q.x - centro.x) * k, q.y, centro.z + (q.z - centro.z) * k) }
    /// Rimette i segni al loro posto: già nelle coordinate della casa mostrata.
    func segna(_ v: [(Impianto, Punto)]) {
        // Ciò che sta sul tetto si toglie con lui.
        let haTetto = piani.contains { $0.id == TettoInCasa.id }
        for f in piani {
            f.nodo.childNode(withName: "strumenti", recursively: false)?.removeFromParentNode()
            let sue = v.filter { (haTetto && $0.0.sulTetto == true ? TettoInCasa.id : $0.0.pianoID) == f.id }; if sue.isEmpty { continue }
            let gruppo = SCNNode(); gruppo.name = "strumenti"
            for (i, q) in sue {
                let n = SCNNode(); n.name = i.id.uuidString; n.position = SCNVector3(q.x, q.y, q.z)
                let u = Self.etichetta(i), g = SCNPlane(width: u.size.width / u.size.height, height: 1), m = SCNMaterial(); m.diffuse.contents = u; m.lightingModel = .constant; m.isDoubleSided = true; m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false; g.materials = [m]
                let k = SCNNode(geometry: g); k.name = "cartello"; k.constraints = [SCNBillboardConstraint()]; k.renderingOrder = 20; n.addChildNode(k); gruppo.addChildNode(n)
            }
            f.nodo.addChildNode(gruppo)
        }
    }
    /// Un nodo per ogni segno, dei piani visibili o no.
    var segni: [SCNNode] { piani.flatMap { $0.nodo.childNode(withName: "strumenti", recursively: false)?.childNodes ?? [] } }
    private static func etichetta(_ i: Impianto) -> UIImage {
        let testo = i.casa.map { NSAttributedString(string: $0.nome.count > 22 ? $0.nome.prefix(21) + "…" : $0.nome, attributes: [.font: UIFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: UIColor.white]) }
        let h = 60.0, w = h + (testo.map { $0.size().width + 18 } ?? 0), tinta = i.tipo == .puntoLuce ? UIColor(red: 0.72, green: 0.52, blue: 0, alpha: 1) : UIColor(i.tipo.colore).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { _ in
            let r = CGRect(x: 2, y: 2, width: w - 4, height: h - 4), b = UIBezierPath(roundedRect: r, cornerRadius: r.height / 2); tinta.setFill(); b.fill(); UIColor.white.setStroke(); b.lineWidth = 3; b.stroke()
            if let s = UIImage(systemName: i.tipo.icona, withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .bold))?.withTintColor(.white, renderingMode: .alwaysOriginal) { s.draw(in: CGRect(x: h / 2 - s.size.width / 2, y: h / 2 - s.size.height / 2, width: s.size.width, height: s.size.height)) }
            testo?.draw(at: CGPoint(x: h - 4, y: h / 2 - testo!.size().height / 2))
        }
    }

    // MARK: Terreno

    /// Prato, foto e giardino sono fogli uno sull'altro: conta l'ordine, e non nascondono ciò che si disegna dopo.
    private static func steso(_ n: SCNNode, _ ordine: Int) { n.renderingOrder = ordine; for m in n.geometry?.materials ?? [] { m.writesToDepthBuffer = false } }
    private var raggioVetro: Double { larga + 1.5 }
    /// Vicino alla casa il terreno si vede attraverso, più lontano è pieno.
    private func vetro(_ m: SCNMaterial, _ velo: Float = 0.25) {
        m.shaderModifiers = [.fragment: """
        #pragma transparent
        #pragma arguments
        float raggio;
        float velo;
        #pragma body
        float4 dove = scn_frame.inverseViewTransform * float4(_surface.position, 1.0);
        _output.color *= mix(velo, 1.0, smoothstep(raggio, raggio + 2.0, length(dove.xz)));
        """]
        m.setValue(Float(raggioVetro), forKey: "raggio"); m.setValue(velo, forKey: "velo")
    }
    /// Sotto il vetro c'è lo scavo che contiene i piani interrati, altrimenti si vedrebbe il cielo.
    private func scavo() {
        guard !interrati.isEmpty else { return }
        let r = raggioVetro + 2.5, h = -fondo + 0.15, terra = UIColor(red: 0.47, green: 0.38, blue: 0.29, alpha: 1), n = SCNNode(); n.name = "scavo"
        let suolo = SCNCylinder(radius: r, height: 0.02); suolo.radialSegmentCount = 72; suolo.materials = [Self.materiale(terra)]
        let g = SCNNode(geometry: suolo); g.position.y = Float(-h - 0.1); n.addChildNode(g)
        // Della parete si vede solo il lato interno più lontano: quello vicino coprirebbe la casa.
        let m = Self.materiale(terra), vuoto = Self.materiale(.clear, 0); m.isDoubleSided = false; m.cullMode = .front; vuoto.writesToDepthBuffer = false; vuoto.colorBufferWriteMask = []
        let parete = SCNCylinder(radius: r, height: h - 0.115); parete.radialSegmentCount = 72; parete.materials = [m, vuoto, vuoto]
        let k = SCNNode(geometry: parete); k.position.y = Float(-0.215 - (h - 0.115) / 2); n.addChildNode(k); terreno.addChildNode(n)
    }
    /// Il terreno pieno, come da fuori, oppure trasparente vicino alla casa.
    func mostra(interrati visibili: Bool) {
        guard !interrati.isEmpty else { return }
        let foto = terreno.childNode(withName: "foto", recursively: false)
        for (n, velo) in [(terreno.childNode(withName: "prato", recursively: false), foto == nil ? 0.25 : 0), (foto, 0.25)] as [(SCNNode?, Float)] { n?.geometry?.firstMaterial?.setValue(visibili ? velo : 1, forKey: "velo") }
        for n in terreno.childNodes where n.name == "giardino" { n.geometry?.firstMaterial?.setValue(Float(visibili ? 0 : 1), forKey: "velo") }
        terreno.childNode(withName: "scavo", recursively: false)?.isHidden = !visibili
    }

    private func prato(_ p: Proprieta, _ geo: Georeferenza?) {
        let d = SCNCylinder(radius: 90, height: 0.02); d.radialSegmentCount = 96
        d.materials = [Self.materiale(UIColor(red: 0.42, green: 0.55, blue: 0.32, alpha: 1))]
        if !interrati.isEmpty { vetro(d.materials[0]) }
        let n = SCNNode(geometry: d); n.position.y = -0.22; n.name = "prato"; Self.steso(n, 1); terreno.addChildNode(n)
        guard let o = Self.origine(p) else { return }
        let r = Reticolo(latitudine: o.latitudine, longitudine: o.longitudine)
        for c in p.confini ?? [] {
            let v = c.contorno(r).map { Punto($0.x / scala, 0, $0.z / scala) }, giardino = c.tipo == .giardino, tinta: UIColor = giardino ? .systemGreen : .systemYellow
            if c.chiuso, giardino {
                let g = SCNShape(path: Self.tracciato(v.map { Punto($0.x, -$0.z, 0) }), extrusionDepth: 0.02); g.materials = [Self.materiale(tinta, 0.45)]
                let k = SCNNode(geometry: g); k.eulerAngles.x = -.pi / 2; k.position.y = -0.13; k.name = "giardino"; Self.steso(k, 3); if !interrati.isEmpty { vetro(g.materials[0], 0) }; terreno.addChildNode(k)
            }
            for i in v.indices where i + 1 < v.count || c.chiuso {
                let a = v[i], b = v[(i + 1) % v.count], l = hypot(b.x - a.x, b.z - a.z); guard l > 0.05 else { continue }
                let g = SCNBox(width: l, height: giardino ? 0.12 : 0.3, length: 0.16, chamferRadius: 0); g.materials = [Self.materiale(tinta)]
                let k = SCNNode(geometry: g); k.position = SCNVector3((a.x + b.x) / 2, -0.05, (a.z + b.z) / 2); k.eulerAngles.y = Float(-atan2(b.z - a.z, b.x - a.x)); terreno.addChildNode(k)
            }
        }
    }

    /// Metri di terreno da fotografare: la casa e i confini, con un po' di margine.
    static func latoTerreno(_ p: Proprieta) -> Double {
        guard let o = origine(p) else { return 160 }
        let r = Reticolo(latitudine: o.latitudine, longitudine: o.longitudine)
        return min(600, max(160, 2.4 * ((p.confini ?? []).flatMap { $0.contorno(r) }.map { max(abs($0.x), abs($0.z)) }.max() ?? 0)))
    }

    /// La fotografia dall'alto di Mappe di Apple, stesa sotto la casa e raddrizzata sulle sue stesse coordinate. Non si conserva.
    static func foto(lat: Double, lon: Double, lato: Double) async throws -> (immagine: UIImage, larga: Double, alta: Double, est: Double, sud: Double) {
        let c = CLLocationCoordinate2D(latitude: lat, longitude: lon), o = MKMapSnapshotter.Options()
        o.region = MKCoordinateRegion(center: c, latitudinalMeters: lato, longitudinalMeters: lato); o.size = CGSize(width: 1000, height: 1000)
        o.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat); o.traitCollection = UITraitCollection(displayScale: 2)
        let s = try await MKMapSnapshotter(options: o).start()
        let g = Reticolo(latitudine: lat, longitudine: lon).gradi(est: 20, nord: 20), a = s.point(for: c), b = s.point(for: .init(latitude: g.latitudine, longitude: g.longitudine))
        // Metri per punto, misurati sull'immagine: MapKit può allargare la zona chiesta.
        let mx = 20 / Double(b.x - a.x), my = 20 / Double(a.y - b.y), w = Double(s.image.size.width), h = Double(s.image.size.height)
        return (s.image, w * mx, h * my, (w / 2 - Double(a.x)) * mx, (h / 2 - Double(a.y)) * my)
    }
    func stendi(_ f: (immagine: UIImage, larga: Double, alta: Double, est: Double, sud: Double)) {
        let g = SCNPlane(width: f.larga / scala, height: f.alta / scala), m = SCNMaterial(); m.diffuse.contents = f.immagine; m.lightingModel = .constant; m.isDoubleSided = true; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 8; g.materials = [m]; if !interrati.isEmpty { vetro(m) }
        let n = SCNNode(geometry: g); n.eulerAngles.x = -.pi / 2; n.position = SCNVector3(f.est / scala, -0.16, f.sud / scala); n.name = "foto"; Self.steso(n, 2); terreno.addChildNode(n)
    }
}

/// I cartellini restano leggibili da ogni distanza: a ogni fotogramma si adattano a quanto sono lontani.
final class Cartellini: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
    /// Altezza sullo schermo rispetto alla distanza: circa 26 punti.
    static let alto: Float = 0.066
    private let chiave = NSLock()
    private var nodi: [SCNNode] = []
    func prendi(_ v: [SCNNode]) { chiave.withLock { nodi = v } }
    func renderer(_ r: any SCNSceneRenderer, updateAtTime t: TimeInterval) {
        guard let o = r.pointOfView?.presentation.simdWorldPosition else { return }
        for n in chiave.withLock({ nodi }) { let d = simd_distance(o, n.simdWorldPosition) * Self.alto; for k in n.childNodes where abs(k.simdScale.x - d) > d * 0.01 { k.simdScale = simd_float3(repeating: d) } }
    }
}

/// Un dito gira attorno, due spostano, due dita che si allargano avvicinano.
struct ScenaView: UIViewRepresentable {
    let scena: ScenaCasa
    let finoA: UUID?
    var paesaggio: URL?
    /// Senza terreno si vedono anche i piani interrati.
    var terreno = true
    /// Con il terreno si vedono attraverso.
    var interrati = true
    var mobili = true
    var strumenti = true
    /// Gli strumenti segnati: cambiano senza rifare la scena.
    var segni: [Impianto] = []
    /// Dove si disegnano, nelle coordinate della casa mostrata.
    var posti: [UUID: Punto] = [:]
    /// Chi muove la vista e riceve i tocchi. Assente dove si guarda soltanto.
    var guida: Sguardo?

    private static let cielo = UIColor(red: 0.80, green: 0.87, blue: 0.94, alpha: 1)
    @MainActor final class Stato { var radice: SCNNode?; var paesaggio: URL?; var segni: [Impianto]?; var posti: [UUID: Punto] = [:]; let cartellini = Cartellini() }
    func makeCoordinator() -> Stato { Stato() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(); v.antialiasingMode = .multisampling4X; v.allowsCameraControl = true
        v.isAccessibilityElement = true; v.accessibilityIdentifier = "scena-casa"
        v.delegate = context.coordinator.cartellini; guida?.prendi(v)
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {
        if context.coordinator.radice !== scena.radice {
            let s = SCNScene(), sguardo = v.scene == nil ? nil : guida?.fuori ?? v.pointOfView?.transform; s.rootNode.addChildNode(scena.radice)
            let cielo = SCNNode(); cielo.light = SCNLight(); cielo.light!.type = .ambient; cielo.light!.intensity = 520; s.rootNode.addChildNode(cielo)
            // Sole da sud-sud-ovest, solo per dare rilievo: non è un calcolo delle ombre.
            let sole = SCNNode(); sole.light = SCNLight(); sole.light!.type = .directional; sole.light!.intensity = 780; sole.eulerAngles = SCNVector3(-0.9, 0.5, 0); s.rootNode.addChildNode(sole)
            let occhio = SCNNode(); occhio.camera = SCNCamera(); occhio.camera!.zNear = 0.1; occhio.camera!.zFar = 2000; occhio.camera!.fieldOfView = 55; occhio.camera!.projectionDirection = .horizontal
            // Da sud-est, abbastanza in basso da vedere l'orizzonte a nord; se gli interrati stanno dall'altra parte, da lì.
            let est: Double = scena.latoInterrati.est < -1 ? -1 : 1, sud: Double = scena.latoInterrati.sud < -1.5 ? -1 : 1
            let mezzo = scena.alta * 0.35 + scena.fondo * 0.65, k = max(scena.larga, (scena.alta - scena.fondo) * 0.8) * 2.5; occhio.position = SCNVector3(est * k * 0.4, mezzo + k * 0.42, sud * k * 0.85); occhio.look(at: SCNVector3(0, mezzo, 0)); s.rootNode.addChildNode(occhio)
            if let sguardo { occhio.transform = sguardo }
            s.background.contents = Self.cielo
            v.scene = s; v.pointOfView = occhio
            v.defaultCameraController.interactionMode = .orbitTurntable; v.defaultCameraController.target = SCNVector3(0, mezzo, 0)
            v.defaultCameraController.minimumVerticalAngle = 2; v.defaultCameraController.maximumVerticalAngle = 88
            context.coordinator.radice = scena.radice; context.coordinator.paesaggio = nil; context.coordinator.segni = nil
            guida?.nuova(scena, occhio: occhio)
        }
        if context.coordinator.paesaggio != paesaggio {
            context.coordinator.paesaggio = paesaggio
            v.scene?.background.contents = paesaggio.flatMap { UIImage(contentsOfFile: $0.path) } ?? Self.cielo
        }
        if context.coordinator.segni != segni || context.coordinator.posti != posti { context.coordinator.segni = segni; context.coordinator.posti = posti; scena.segna(segni.map { ($0, posti[$0.id] ?? $0.posizione) }); context.coordinator.cartellini.prendi(scena.segni) }
        let dentro = guida?.dentro == true
        scena.mostra(finoA: finoA, conTerreno: terreno); scena.mostra(interrati: interrati); scena.mostra(mobili: mobili, strumenti: strumenti, porte: !dentro); guida?.trasparente = interrati && !scena.interrati.isEmpty; guida?.scopri()
        v.accessibilityLabel = "Casa in 3D"; v.accessibilityValue = [paesaggio == nil ? "senza paesaggio" : "con paesaggio", scena.terreno.childNode(withName: "foto", recursively: false) == nil ? "su prato disegnato" : "su foto dall'alto", scena.interrati.isEmpty || !interrati || scena.terreno.isHidden ? nil : "interrati visibili: " + scena.interrati.joined(separator: ", "), scena.piani.contains { $0.id == TettoInCasa.id && !$0.nodo.isHidden } ? "con tetto" : nil, mobili ? "con mobili" : "senza mobili", dentro ? "dentro casa" : nil, strumenti && !segni.isEmpty ? "strumenti: " + segni.map(\.titolo).joined(separator: ", ") : nil].compactMap { $0 }.joined(separator: ", ")
    }
}
