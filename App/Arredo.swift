import PiantaCore
import SceneKit
import UIKit

/// Mobili ed elettrodomestici: forma semplice e ingombro vero. La scansione ne misura solo la scatola, il resto è un simbolo.
@MainActor
enum Arredo {
    nonisolated static func colore(_ categoria: String) -> UIColor {
        switch categoria {
        case "divano", "sedia": UIColor(red: 0.42, green: 0.52, blue: 0.66, alpha: 1)
        case "letto": UIColor(red: 0.62, green: 0.56, blue: 0.72, alpha: 1)
        case "tavolo", "mobile contenitore": UIColor(red: 0.66, green: 0.48, blue: 0.32, alpha: 1)
        case "televisore": UIColor(white: 0.18, alpha: 1)
        case "lavandino", "wc", "vasca": UIColor(red: 0.62, green: 0.76, blue: 0.80, alpha: 1)
        case "camino", "stufa": UIColor(red: 0.62, green: 0.30, blue: 0.22, alpha: 1)
        default: UIColor(white: 0.66, alpha: 1)
        }
    }
    static func nodo(_ o: Oggetto) -> SCNNode {
        let n = SCNNode(), w = max(o.dimensioni.x, 0.02), h = max(o.dimensioni.y, 0.02), l = max(o.dimensioni.z, 0.02), m = ScenaCasa.materiale(colore(o.categoria)); n.name = "mobile"
        func scatola(_ x: Double, _ y: Double, _ z: Double, _ a: Double, _ b: Double, _ c: Double) {
            let g = SCNBox(width: a, height: b, length: c, chamferRadius: min(a, b, c) * 0.15); g.materials = [m]
            let k = SCNNode(geometry: g); k.position = SCNVector3(x, y, z); n.addChildNode(k)
        }
        switch o.categoria {
        case "tavolo" where h > 0.3:
            let s = 0.05, g = min(0.06, w / 4, l / 4)
            scatola(0, h / 2 - s / 2, 0, w, s, l)
            for (x, z) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] { scatola(x * (w / 2 - g), -s / 2, z * (l / 2 - g), g, h - s, g) }
        default: scatola(0, 0, 0, w, h, l)
        }
        return n
    }
}
