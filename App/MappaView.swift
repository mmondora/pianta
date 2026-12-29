import MapKit
import PiantaCore
import SwiftUI

/// Casa, confini e bandierine: su una mappa di Apple solo se l'utente l'ha accesa, altrimenti su uno schema disegnato qui.
struct MappaView: View {
    let proprietaID: UUID
    let piano: Piano?
    @Environment(ModelloApp.self) private var modello
    @Environment(\.dismiss) private var chiudi
    @AppStorage(Impostazioni.mappeApple) private var mappeApple = false
    @State private var satellite = true
    @State private var impostazioni = false
    @State private var rinomina: Bandierina?
    @State private var nome = ""
    @State private var elimina: Bandierina?
    @State private var errore: String?
    @State private var colloca = false
    @State private var confine: Confine?
    @State private var confineDaTogliere: Confine?

    private var confini: [Confine] { modello.trova(proprietaID)?.confini ?? [] }
    private var bandierine: [Bandierina] { modello.trova(proprietaID)?.bandierine ?? [] }

    private var ferma: Bool { modello.soloLettura(proprietaID) }

    var body: some View {
        let geo = modello.trova(proprietaID)?.georeferenza, disegnata = modello.trova(proprietaID)?.georeferenzaDisegnata
        NavigationStack {
            VStack(spacing: 0) {
                Group {
                    if bandierine.isEmpty && confini.isEmpty && geo == nil {
                        ContentUnavailableView("La casa non è ancora sulla mappa", systemImage: "mappin.slash", description: Text(ferma ? "La posizione non è nel progetto che hai ricevuto." : "Collocala tu dall'alto, oppure metti all'aperto tre o quattro Bandierine GPS."))
                    } else if mappeApple { mappa(disegnata) } else { SchemaNord(aree: AreaMappa.di(piano, disegnata), bandierine: bandierine, confini: confini).accessibilityElement().accessibilityLabel("Schema orientato a nord").accessibilityIdentifier("schema-nord") }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                List {
                    if !bandierine.isEmpty || geo != nil { Section { Text(spiegazione(geo)).font(.footnote).accessibilityIdentifier("mappa-esito") } }
                    Section { Button(mappeApple ? "Mappe di Apple accese" : "Mappe di Apple spente", systemImage: "hand.raised") { impostazioni = true } } footer: {
                        Text(mappeApple ? "Apple sa quale zona stai guardando." : "Nessuna mappa viene richiesta ad Apple. Puoi accenderle nelle impostazioni.")
                    }
                    Section {
                        if !ferma { Button(modello.trova(proprietaID)?.sito == nil ? "Colloca la casa sulla mappa" : "Sposta la casa sulla mappa", systemImage: "house.and.flag") { colloca = true } }
                        ForEach(confini) { c in rigaConfine(c) }
                        if !ferma {
                            Button("Segna gli angoli della proprietà", systemImage: "skew") { confine = nuovo(.proprieta) }
                            Button("Segna gli angoli del giardino", systemImage: "leaf") { confine = nuovo(.giardino) }
                        }
                    } footer: { Text("Contorni indicativi, non catastali. Restano sul telefono: escono solo nei file KML, KMZ e GeoJSON, se li prepari tu da Condividi.") }
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                    ForEach(bandierine) { b in riga(b, geo) }
                }.frame(height: 300)
            }
            .navigationTitle("Mappa").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mappeApple && (!bandierine.isEmpty || !confini.isEmpty || geo != nil) { ToolbarItem(placement: .topBarLeading) { Button(satellite ? "Mostra strade" : "Mostra satellite", systemImage: satellite ? "map" : "globe.europe.africa") { satellite.toggle() } } }
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } }
            }
        }
        .fullScreenCover(isPresented: $colloca) { CollocaView(proprietaID: proprietaID) }
        .fullScreenCover(item: $confine) { ConfineView(proprietaID: proprietaID, confineID: $0.id, nuovo: $0) }
        .confirmationDialog("Eliminare il contorno?", isPresented: Binding { confineDaTogliere != nil } set: { if !$0 { confineDaTogliere = nil } }, titleVisibility: .visible, presenting: confineDaTogliere) { c in
            Button("Elimina", role: .destructive) { errore = modello.modificaConfini(proprietaID) { $0.removeAll { $0.id == c.id } } }
            Button("Annulla", role: .cancel) {}
        } message: { c in Text("\(c.nome). Potrai recuperarlo da Eliminati, nella pagina della casa.") }
        .sheet(isPresented: $impostazioni) { ImpostazioniView().presentationDetents([.medium, .large]) }
        .alert("Nome della bandierina", isPresented: Binding { rinomina != nil } set: { if !$0 { rinomina = nil } }, presenting: rinomina) { b in
            TextField("Nome", text: $nome)
            Button("Salva") {
                let n = nome.trimmingCharacters(in: .whitespacesAndNewlines)
                if !n.isEmpty { errore = modello.modificaBandierine(proprietaID) { v in if let i = v.firstIndex(where: { $0.id == b.id }) { v[i].nome = n } } }
            }
            Button("Annulla", role: .cancel) {}
        }
        .confirmationDialog("Eliminare la bandierina?", isPresented: Binding { elimina != nil } set: { if !$0 { elimina = nil } }, titleVisibility: .visible, presenting: elimina) { b in
            Button("Elimina", role: .destructive) { errore = modello.modificaBandierine(proprietaID) { $0.removeAll { $0.id == b.id } } }
            Button("Annulla", role: .cancel) {}
        } message: { b in Text("\(b.nome). Potrai recuperarla da Eliminati, nella pagina della casa.") }
    }

    private func nuovo(_ t: Confine.Tipo) -> Confine {
        let n = confini.count { $0.tipo == t }; return Confine(nome: t.nome + (n == 0 ? "" : " \(n + 1)"), tipo: t, creato: Date())
    }
    private func rigaConfine(_ c: Confine) -> some View {
        HStack {
            Button { if !ferma { confine = c } } label: {
                Label { VStack(alignment: .leading) { Text(c.nome); Text(ConfineView.riassunto(c)).font(.footnote).foregroundStyle(.secondary) } } icon: { Image(systemName: c.tipo == .giardino ? "leaf" : "skew").foregroundStyle(c.tipo == .giardino ? .green : .yellow) }
            }.buttonStyle(.borderless)
            Spacer()
            if !ferma { Button("Elimina \(c.nome)", systemImage: "trash", role: .destructive) { confineDaTogliere = c }.labelStyle(.iconOnly).buttonStyle(.borderless) }
        }
    }

    private func riga(_ b: Bandierina, _ g: Georeferenza?) -> some View {
        HStack {
            Image(systemName: "flag.fill").foregroundStyle(.orange)
            VStack(alignment: .leading) {
                Text(b.nome)
                Text("Errore stimato ± \(Int(b.errore.rounded(.up))) m" + (b.posizione == nil ? " · non legata alla pianta" : g?.scarti[b.id].map { " · scarto dalla pianta \($0.formatted(.number.precision(.fractionLength(1)))) m" } ?? "")).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if !ferma { Menu("Azioni per \(b.nome)", systemImage: "ellipsis.circle") {
                Button("Rinomina", systemImage: "pencil") { nome = b.nome; rinomina = b }
                Button("Elimina", systemImage: "trash", role: .destructive) { elimina = b }
            }.labelStyle(.iconOnly) }
        }
    }

    private func spiegazione(_ g: Georeferenza?) -> String {
        if let p = modello.trova(proprietaID), p.sito != nil, g != nil {
            var t = "Casa posizionata da te sulla mappa." + (p.sito?.scala.map { " Disegno al \(Int(($0 * 100).rounded()))%: le misure e i file restano quelli veri." } ?? "")
            if let n = p.pianoDelSito.flatMap({ p.nord(su: $0.id) }), let c = n.contrasto { t += " Attenzione: \(c.descrizione(n))." }
            if let b = p.bandierineDiscordi.max(by: { $0.metri < $1.metri }) { t += " Attenzione: \(b.nome) dista \(Int(b.metri.rounded())) m da dove dovrebbe stare. O la casa è sul tetto sbagliato o la bandierina è sbagliata." }
            return t
        }
        if let g { return "Casa posizionata con le bandierine. Orientamento incerto di circa ± \(Int((g.erroreAngolo * 180 / .pi).rounded(.up)))°. Bandierine più lontane fra loro lo migliorano." }
        let stanze = modello.trova(proprietaID)?.stanze ?? [], n = modello.trova(proprietaID)?.bandierineUtili.count ?? 0
        if n < 2, bandierine.contains(where: { b in b.posizione != nil && stanze.contains { $0.id == b.stanzaID && !$0.posata } }) { return "Prima sistema il terrazzo in Allinea stanze: la sua posizione è provvisoria, quindi non si può ancora situare la casa." }
        return n < 2 ? "Per disegnare la casa servono almeno due bandierine legate alla pianta: ora sono \(n)." : "Le bandierine legate alla pianta sono troppo vicine per capire com'è girata la casa: mettine altre più lontane."
    }

    private func mappa(_ g: Georeferenza?) -> some View {
        Map {
            contorni(confini)
            ForEach(AreaMappa.di(piano, g)) { a in MapPolygon(coordinates: a.punti).foregroundStyle((a.esterna ? Color.green : .blue).opacity(0.35)).stroke(a.esterna ? .green : .blue, lineWidth: 2) }
            ForEach(bandierine) { b in
                let c = CLLocationCoordinate2D(latitude: b.latitudine, longitude: b.longitudine)
                MapCircle(center: c, radius: b.errore).foregroundStyle(.orange.opacity(0.15)).stroke(.orange, lineWidth: 1)
                Annotation(b.nome, coordinate: c, anchor: .bottomLeading) { Image(systemName: "flag.fill").font(.title2).foregroundStyle(.orange).shadow(color: .black, radius: 1) }
            }
        }
        .mapStyle(satellite ? .hybrid : .standard).mapControls { MapCompass(); MapScaleView() }
        .accessibilityIdentifier("mappa-apple")
    }

}

/// Il pavimento di una stanza sulla mappa.
struct AreaMappa: Identifiable {
    let id: UUID; let nome: String; let esterna: Bool; let punti: [CLLocationCoordinate2D]
    static func di(_ piano: Piano?, _ g: Georeferenza?) -> [AreaMappa] {
        guard let g, let piano else { return [] }
        return piano.stanze.filter(\.posata).flatMap { s in s.superfici.filter { $0.tipo == .pavimento }.map { f in
            AreaMappa(id: f.id, nome: s.nome, esterna: s.allAperto, punti: Geometria.contorno(f).map { let q = g.coordinate($0); return .init(latitude: q.latitudine, longitude: q.longitudine) })
        } }
    }
}

@MapContentBuilder @MainActor func contorni(_ v: [Confine]) -> some MapContent {
    ForEach(v) { c in
        let p = c.angoli.map { CLLocationCoordinate2D(latitude: $0.latitudine, longitude: $0.longitudine) }, tinta: Color = c.tipo == .giardino ? .green : .yellow
        if c.chiuso { MapPolygon(coordinates: p).foregroundStyle(tinta.opacity(c.tipo == .giardino ? 0.25 : 0.08)).stroke(tinta, lineWidth: 3) } else if p.count > 1 { MapPolyline(coordinates: p).stroke(tinta, lineWidth: 3) }
        ForEach(Array(p.enumerated()), id: \.offset) { i, q in Annotation("", coordinate: q) { Text("\(i + 1)").font(.caption2.bold()).foregroundStyle(.black).frame(width: 18, height: 18).background(tinta, in: .circle).accessibilityLabel("\(c.nome), angolo \(i + 1)") } }
    }
}

/// Nord in alto, senza rete.
struct SchemaNord: View {
    let aree: [AreaMappa]
    let bandierine: [Bandierina]
    var confini: [Confine] = []
    var body: some View {
        Canvas { g, size in
            guard let o = bandierine.first.map({ ($0.latitudine, $0.longitudine) }) ?? confini.lazy.flatMap(\.angoli).first.map({ ($0.latitudine, $0.longitudine) }) ?? aree.first?.punti.first.map({ ($0.latitude, $0.longitude) }) else { return }
            let r = Reticolo(latitudine: o.0, longitudine: o.1)
            func m(_ lat: Double, _ lon: Double) -> CGPoint { let q = r.metri(lat, lon); return CGPoint(x: q.est, y: -q.nord) }
            let segni = bandierine.map { (b: $0, p: m($0.latitudine, $0.longitudine)) }, poligoni = aree.map { (a: $0, p: $0.punti.map { m($0.latitude, $0.longitude) }) }
            let bordi = confini.map { (c: $0, p: $0.angoli.map { m($0.latitudine, $0.longitudine) }) }
            let tutti = poligoni.flatMap(\.p) + segni.flatMap { [CGPoint(x: $0.p.x - $0.b.errore, y: $0.p.y - $0.b.errore), CGPoint(x: $0.p.x + $0.b.errore, y: $0.p.y + $0.b.errore)] }
                + bordi.flatMap(\.p)
            let x0 = tutti.map(\.x).min()!, x1 = tutti.map(\.x).max()!, y0 = tutti.map(\.y).min()!, y1 = tutti.map(\.y).max()!
            let k = min((size.width - 60) / max(x1 - x0, 1), (size.height - 60) / max(y1 - y0, 1))
            func s(_ p: CGPoint) -> CGPoint { CGPoint(x: size.width / 2 + (p.x - (x0 + x1) / 2) * k, y: size.height / 2 + (p.y - (y0 + y1) / 2) * k) }
            for (c, p) in bordi {
                let tinta: Color = c.tipo == .giardino ? .green : .orange
                var t = Path(); t.addLines(p.map(s)); if c.chiuso { t.closeSubpath(); g.fill(t, with: .color(tinta.opacity(0.12))) }
                g.stroke(t, with: .color(tinta), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                for (i, q) in p.enumerated() { let k = s(q); g.fill(Path(ellipseIn: CGRect(x: k.x - 9, y: k.y - 9, width: 18, height: 18)), with: .color(tinta)); g.draw(Text("\(i + 1)").font(.caption2.bold()).foregroundStyle(.black), at: k) }
            }
            for (a, p) in poligoni {
                var t = Path(); t.addLines(p.map(s)); t.closeSubpath()
                g.fill(t, with: .color((a.esterna ? Color.green : .blue).opacity(0.2))); g.stroke(t, with: .color(a.esterna ? .green : .blue), lineWidth: 2)
            }
            for (b, p) in segni {
                let q = s(p), e = b.errore * k
                let c = Path(ellipseIn: CGRect(x: q.x - e, y: q.y - e, width: 2 * e, height: 2 * e))
                g.fill(c, with: .color(.orange.opacity(0.12))); g.stroke(c, with: .color(.orange), lineWidth: 1)
                g.draw(Text(Image(systemName: "flag.fill")).font(.title3).foregroundStyle(.orange), at: q, anchor: .bottomLeading)
                g.draw(Text(b.nome).font(.caption2), at: CGPoint(x: q.x, y: q.y + 3), anchor: .top)
            }
            g.draw(Text("N ↑").font(.headline), at: CGPoint(x: size.width - 24, y: 20))
            let metri = [1.0, 2, 5, 10, 20, 50, 100, 200, 500].last { $0 * k <= size.width / 3 } ?? 1
            var barra = Path(); barra.move(to: CGPoint(x: 16, y: size.height - 14)); barra.addLine(to: CGPoint(x: 16 + metri * k, y: size.height - 14))
            g.stroke(barra, with: .color(.primary), lineWidth: 2); g.draw(Text("\(Int(metri)) m").font(.caption2), at: CGPoint(x: 16, y: size.height - 18), anchor: .bottomLeading)
        }
    }
}
