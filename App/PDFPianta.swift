import PiantaCore
import UIKit

/// PDF A4 di un piano: pianta in scala, tabella delle misure, note autorizzate.
/// Riceve solo la copia condivisibile: le note private non arrivano mai qui.
@MainActor
struct PDFPianta {
    private static let pagina = CGRect(x: 0, y: 0, width: 595.28, height: 841.89), margine = 40.0
    private static let puntiPerMetro = 72 / 0.0254
    private static let grigio = UIColor.darkGray

    static func crea(_ p: Proprieta, piano: Piano) -> Data {
        let f = UIGraphicsPDFRendererFormat()
        f.documentInfo = [kCGPDFContextTitle as String: "\(p.nome), \(piano.nome)", kCGPDFContextCreator as String: "Pianta"]
        return UIGraphicsPDFRenderer(bounds: pagina, format: f).pdfData { c in
            var s = Scrittore(c)
            s.nuovaPagina()
            s.testo(p.nome, .boldSystemFont(ofSize: 20))
            s.testo("\(piano.nome) · aggiornato il \(p.modificata.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "it_IT"))))", .systemFont(ofSize: 11), grigio)
            if p.dimostrativa { s.testo("DATI DIMOSTRATIVI, NON MISURATI", .boldSystemFont(ofSize: 11), .systemRed) }
            if let o = piano.orientamento { s.testo("Nord in alto: \(o.descrizione)", .systemFont(ofSize: 11), grigio) }
            let d = Disegno(piano)
            pianta(piano, d, p.segniScale(su: piano.id), in: CGRect(x: margine, y: s.y + 8, width: pagina.width - 2 * margine, height: pagina.height - margine - s.y - 40), c.cgContext)

            s.nuovaPagina()
            for st in piano.stanze {
                s.spazio(per: 90)
                s.testo(st.nome, .boldSystemFont(ofSize: 14))
                let pavimenti = st.superfici.filter { $0.tipo == .pavimento }
                let origine = pavimenti.contains { $0.aMano != nil } ? "con misure a mano" : pavimenti.contains { $0.scansione == nil } ? "non misurata" : "dalla scansione"
                let area = Geometria.areaPavimento(st).map { Disegno.metri($0) + " m² " + origine } ?? "non rilevato"
                s.testo("Pavimento: \(area) · Pareti al netto delle aperture: \(Disegno.metri(Geometria.areaParetiNetta(st))) m²", .systemFont(ofSize: 10), grigio)
                s.riga(["Sigla", "Elemento", "Larghezza", "Altezza", "Scansione (L × A)"], grassetto: true)
                let suoi = Set(st.superfici.map(\.id))
                for e in d.elementi where suoi.contains(e.id) {
                    let x = e.superficie
                    let scan = x.scansione.map { "\($0.larghezza.map(Disegno.metri) ?? "–") × \($0.altezza.map(Disegno.metri) ?? "–")" } ?? "assente"
                    s.riga([e.sigla, x.tipo.rawValue.capitalized, e.quota, e.quotaAltezza, scan])
                }
                s.y += 14
            }
            for x in p.scale ?? [] where x.bassoID == piano.id || x.altoID == piano.id {
                let segno = x.bassoID == piano.id ? "Scala che sale" : "Scala che scende"
                let dati = [x.gradini.map { "\($0) gradini" }, x.alzata.map { "alti \(Disegno.metri($0 * 100)) cm*" }, x.dislivello.map { "dislivello \(Disegno.metri($0)) m" }].compactMap { $0 }
                s.testo(([segno] + dati).joined(separator: ", ") + ".", .systemFont(ofSize: 10))
            }
            for m in piano.muriMaestri where m.ruolo == .portante {
                s.testo("Muro indicato come portante: lungo \(Disegno.metri(m.lunghezza)) m" + (piano.descrizioneSpessore(m).map { ", spessore: \($0)" } ?? "") + ". Indicazione di chi ha fatto il rilievo, non una verifica strutturale.", .systemFont(ofSize: 10))
            }
            if let q = Disegno.confronto(piano.stanze.flatMap(\.superfici)) {
                s.testo("Scansione e misure a mano: confronti \(q.misure), differenza media \(Disegno.metri(q.medio * 100)) cm, massima \(Disegno.metri(q.massimo * 100)) cm.", .systemFont(ofSize: 10))
            }
            let qui = Set(piano.stanze.map(\.id))
            let note = p.note.filter { n in n.stanzaID.map(qui.contains) ?? true }
            if !note.isEmpty {
                s.spazio(per: 50); s.y += 8
                s.testo("Note", .boldSystemFont(ofSize: 14))
                for n in note {
                    let dove = [piano.stanze.first { $0.id == n.stanzaID }?.nome, d.elementi.first { $0.id == n.superficieID }?.sigla].compactMap { $0 }.joined(separator: ", ")
                    s.testo((dove.isEmpty ? "" : dove + ": ") + n.testo, .systemFont(ofSize: 10))
                }
            }
            s.y += 10
            s.testo("Misure in metri. \(Disegno.legenda). Le misure a mano dei muri non cambiano le aree dei pavimenti. Nessun valore catastale: verifica sul posto prima di ordinare, tagliare o forare.", .systemFont(ofSize: 9), grigio)
        }
    }

    private static func pianta(_ piano: Piano, _ d: Disegno, _ scale: [Scala.Segno], in r: CGRect, _ g: CGContext) {
        // Con il nord noto la pianta gira sul foglio; le coordinate del rilievo no.
        let nord = piano.orientamento, giro = (nord?.gradi ?? 0) * .pi / 180
        func gira(_ p: Punto) -> Punto { nord?.gira(p) ?? p }
        let punti = (piano.stanze.flatMap(\.superfici).flatMap(Geometria.contorno) + scale.flatMap(\.punti)).map(gira)
        guard let x0 = punti.map(\.x).min(), let x1 = punti.map(\.x).max(), let z0 = punti.map(\.z).min(), let z1 = punti.map(\.z).max() else { return }
        let rapporti = [20.0, 50, 100, 200, 500, 1000, 2000, 5000]
        let entra = { (n: Double) in (x1 - x0) * puntiPerMetro / n <= r.width - 20 && (z1 - z0) * puntiPerMetro / n <= r.height - 50 }
        let scala = rapporti.first(where: entra) ?? 10000, k = puntiPerMetro / scala
        let dx = r.midX - (x0 + x1) / 2 * k, dz = r.midY - 15 - (z0 + z1) / 2 * k
        func q(_ p: Punto) -> CGPoint { let p = gira(p); return CGPoint(x: p.x * k + dx, y: p.z * k + dz) }
        func poligono(_ p: [Punto]) -> CGPath { let t = CGMutablePath(); t.addLines(between: p.map(q)); t.closeSubpath(); return t }

        for st in piano.stanze {
            g.setFillColor(UIColor(white: 0.95, alpha: 1).cgColor)
            for s in st.superfici where s.tipo == .pavimento { g.addPath(poligono(Geometria.contorno(s))); g.fillPath() }
            // Il limite fra due ambienti senza muro in mezzo.
            if !st.allAperto {
                g.setStrokeColor(UIColor.lightGray.cgColor); g.setLineWidth(0.5)
                for s in st.superfici where s.tipo == .pavimento { g.addPath(poligono(Geometria.contorno(s))); g.strokePath() }
            }
            // All'aperto non ci sono muri: il bordo è tratteggiato.
            if st.allAperto {
                g.setStrokeColor(UIColor.systemGreen.cgColor); g.setLineWidth(1.5); g.setLineDash(phase: 0, lengths: [6, 4])
                for s in st.superfici where s.tipo == .pavimento { g.addPath(poligono(Geometria.contorno(s))); g.strokePath() }
                g.setLineDash(phase: 0, lengths: [])
            }
            g.setStrokeColor(UIColor.lightGray.cgColor); g.setLineWidth(0.5)
            for o in st.oggetti {
                let x = o.dimensioni.x / 2, z = o.dimensioni.z / 2
                g.addPath(poligono([Punto(-x, 0, -z), Punto(x, 0, -z), Punto(x, 0, z), Punto(-x, 0, z)].map(o.trasformata.applica))); g.strokePath()
            }
        }
        // I muri prima: porte e finestre restano visibili sopra.
        for e in d.elementi.filter({ $0.superficie.tipo == .muro }) + d.elementi.filter({ $0.superficie.tipo != .muro }) {
            let (colore, spessore): (UIColor, Double) = switch e.superficie.tipo {
            case .muro: (.black, e.superficie.ruolo == .portante ? 5 : e.superficie.ruolo == .perimetrale ? 3.5 : 2); case .porta: (.systemOrange, 4); case .finestra: (.systemBlue, 4); default: (.lightGray, 4)
            }
            g.setStrokeColor(colore.cgColor); g.setLineWidth(spessore)
            g.move(to: q(e.a)); g.addLine(to: q(e.b)); g.strokePath()
        }
        for e in d.elementi {
            let lungo = e.superficie.larghezza * k
            func scritta(_ t: String) -> NSAttributedString { NSAttributedString(string: t, attributes: [.font: UIFont.systemFont(ofSize: 7), .foregroundColor: UIColor.black]) }
            var t = scritta("\(e.sigla)  \(e.quota)")
            // Se la quota non entra resta la sigla: il valore è nella tabella.
            if t.size().width > max(lungo, 14) { t = scritta(e.sigla) }
            let passo = e.superficie.tipo == .muro ? 8.0 : 18.0, m = q(e.medio), z = t.size(), v = gira(e.interno)
            // Sempre leggibile da sotto o da destra, anche dopo il giro.
            var g0 = atan2(sin(e.angolo + giro), cos(e.angolo + giro)); if g0 > .pi / 2 + 1e-6 { g0 -= .pi } else if g0 <= -.pi / 2 + 1e-6 { g0 += .pi }
            g.saveGState()
            g.translateBy(x: m.x + v.x * passo, y: m.y + v.z * passo); g.rotate(by: g0)
            t.draw(at: CGPoint(x: -z.width / 2, y: -z.height / 2))
            g.restoreGState()
        }
        for st in piano.stanze {
            guard let p = st.superfici.first(where: { $0.tipo == .pavimento }).map(Geometria.contorno) else { continue }
            let c = q(Geometria.puntoInterno(p))
            let t = NSAttributedString(string: st.nome, attributes: [.font: UIFont.boldSystemFont(ofSize: 10)]), z = t.size()
            t.draw(at: CGPoint(x: c.x - z.width / 2, y: c.y - z.height / 2))
        }
        g.setStrokeColor(UIColor.systemPurple.cgColor)
        for s in scale {
            g.setLineWidth(0.7); if !s.completa { g.setLineDash(phase: 0, lengths: [3, 2]) }
            for l in s.linee { g.addLines(between: l.map(q)) }; g.strokePath(); g.setLineDash(phase: 0, lengths: [])
            g.setLineWidth(1.2); g.addLines(between: s.freccia.map(q)); g.addLines(between: s.punta.map(q)); g.strokePath()
            if let a = s.freccia.first.map(q) { NSAttributedString(string: s.scritta, attributes: [.font: UIFont.systemFont(ofSize: 7), .foregroundColor: UIColor.systemPurple]).draw(at: CGPoint(x: a.x + 3, y: a.y + 3)) }
        }
        if nord != nil {
            let c = CGPoint(x: r.maxX - 12, y: r.minY - 56) // Accanto al titolo: non copre mai la pianta.
            g.setStrokeColor(UIColor.systemRed.cgColor); g.setLineWidth(1.5)
            g.addLines(between: [CGPoint(x: c.x, y: c.y + 26), c]); g.addLines(between: [CGPoint(x: c.x - 5, y: c.y + 8), c, CGPoint(x: c.x + 5, y: c.y + 8)]); g.strokePath()
            let t = NSAttributedString(string: "N", attributes: [.font: UIFont.boldSystemFont(ofSize: 11)]); t.draw(at: CGPoint(x: c.x - t.size().width / 2, y: c.y + 28))
        }
        // La barra resta valida anche se la stampante adatta la pagina.
        let metri = [1.0, 2, 5, 10, 20, 50, 100, 200].first { $0 * k >= 50 } ?? 500, y = r.maxY - 6
        g.setStrokeColor(UIColor.black.cgColor); g.setLineWidth(1)
        g.addLines(between: [CGPoint(x: r.minX, y: y - 4), CGPoint(x: r.minX, y: y), CGPoint(x: r.minX + metri * k, y: y), CGPoint(x: r.minX + metri * k, y: y - 4)]); g.strokePath()
        NSAttributedString(string: "\(Int(metri)) m · scala 1:\(Int(scala)) stampando al 100%", attributes: [.font: UIFont.systemFont(ofSize: 9)])
            .draw(at: CGPoint(x: r.minX + metri * k + 8, y: y - 10))
    }

    @MainActor private struct Scrittore {
        let c: UIGraphicsPDFRendererContext
        var y = 0.0, numero = 0
        init(_ c: UIGraphicsPDFRendererContext) { self.c = c }

        mutating func nuovaPagina() {
            c.beginPage(); numero += 1; y = margine
            let t = NSAttributedString(string: "\(numero)", attributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: grigio])
            t.draw(at: CGPoint(x: pagina.width - margine - t.size().width, y: pagina.height - 28))
        }
        mutating func spazio(per h: Double) { if y + h > pagina.height - margine { nuovaPagina() } }

        /// Testo a capo automatico; se è più lungo della pagina continua su quella dopo.
        mutating func testo(_ s: String, _ font: UIFont, _ colore: UIColor = .black) {
            let deposito = NSTextStorage(string: s, attributes: [.font: font, .foregroundColor: colore]), gestore = NSLayoutManager()
            deposito.addLayoutManager(gestore)
            var fatti = 0
            repeat {
                spazio(per: font.lineHeight + 2)
                let area = NSTextContainer(size: CGSize(width: pagina.width - 2 * margine, height: pagina.height - margine - y))
                area.lineFragmentPadding = 0
                gestore.addTextContainer(area)
                let g = gestore.glyphRange(for: area)
                gestore.drawGlyphs(forGlyphRange: g, at: CGPoint(x: margine, y: y))
                y += gestore.usedRect(for: area).height + 3
                fatti = NSMaxRange(g)
                if g.length == 0 { break }
                if fatti < gestore.numberOfGlyphs { nuovaPagina() }
            } while fatti < gestore.numberOfGlyphs
        }

        mutating func riga(_ celle: [String], grassetto: Bool = false) {
            spazio(per: 15)
            let f: UIFont = grassetto ? .boldSystemFont(ofSize: 10) : .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
            for (t, x) in zip(celle, [0.0, 60, 170, 260, 350]) { NSAttributedString(string: t, attributes: [.font: f]).draw(at: CGPoint(x: margine + x, y: y)) }
            y += 15
        }
    }
}
