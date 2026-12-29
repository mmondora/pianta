import Foundation

public enum Dimostrativa {
    /// Dati SIMULATI: due stanze comunicanti, 4x3 m e 3x3 m, altezza 2,7 m.
    public static func dueStanze(adesso: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> Proprieta {
        let h = 2.7
        func muro(_ l: Double, _ x: Double, _ z: Double, _ a: Double) -> Superficie {
            Superficie(tipo: .muro, larghezza: l, altezza: h, trasformata: .init(rotazioneY: a, x: x, y: h / 2, z: z), affidabilita: .alta)
        }
        func pavimento(_ w: Double, _ d: Double, _ x: Double, _ z: Double) -> Superficie {
            // Piano locale XY ruotato sull'orizzontale.
            Superficie(tipo: .pavimento, larghezza: w, altezza: d,
                       trasformata: Trasformata([1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, x, 0, z, 1])!, affidabilita: .alta)
        }
        let nord = muro(4, 2, 0, 0), divisorio = muro(3, 4, 1.5, .pi / 2)
        let finestra = Superficie(tipo: .finestra, genitoreID: nord.id, larghezza: 1.2, altezza: 1.4,
                                  trasformata: .init(x: 2, y: 1.6, z: 0))
        let porta = Superficie(tipo: .porta, genitoreID: divisorio.id, larghezza: 0.8, altezza: 2.1,
                               trasformata: .init(rotazioneY: .pi / 2, x: 4, y: 1.05, z: 1.5))
        let soggiorno = Stanza(nome: "Soggiorno", acquisita: adesso, superfici: [
            nord, muro(4, 2, 3, 0), muro(3, 0, 1.5, .pi / 2), divisorio, finestra, porta, pavimento(4, 3, 2, 1.5),
        ], oggetti: [Oggetto(categoria: "tavolo", dimensioni: Punto(1.4, 0.75, 0.8), trasformata: .init(x: 2, y: 0.375, z: 1.8))])
        let camera = Stanza(nome: "Camera", acquisita: adesso, superfici: [
            muro(3, 5.5, 0, 0), muro(3, 5.5, 3, 0), muro(3, 7, 1.5, .pi / 2), pavimento(3, 3, 5.5, 1.5),
        ])
        return Proprieta(nome: "Casa dimostrativa", dimostrativa: true, modificata: adesso,
                         edifici: [Edificio(nome: "Casa", piani: [Piano(nome: "Piano terra", indice: 0, quota: 0, stanze: [soggiorno, camera])])],
                         note: [Nota(creata: adesso, testo: "Finestra con doppio vetro", audio: "demo.m4a", stanzaID: soggiorno.id,
                                     superficieID: finestra.id, collegamento: .confermato, condivisibile: true)])
    }

    /// Stanza SIMULATA di 4 x 3 m oltre la parete a sud del soggiorno, per provare la ripresa di una stanza nuova.
    public static func studio() -> Stanza {
        func muro(_ l: Double, _ x: Double, _ z: Double, _ a: Double) -> Superficie { Superficie(tipo: .muro, larghezza: l, altezza: 2.7, trasformata: .init(rotazioneY: a, x: x, y: 1.35, z: z), affidabilita: .alta) }
        let nord = muro(4, 2, 3.1, 0), porta = Superficie(tipo: .porta, genitoreID: nord.id, larghezza: 0.8, altezza: 2.1, trasformata: .init(x: 1, y: 1.05, z: 3.1))
        return Stanza(nome: "Studio", acquisita: Date(timeIntervalSince1970: 1_700_000_500), superfici: [nord, porta, muro(4, 2, 6.1, 0), muro(3, 0, 4.6, .pi / 2), muro(3, 4, 4.6, .pi / 2),
            .pavimento([Punto(0, 0, 3.1), Punto(4, 0, 3.1), Punto(4, 0, 6.1), Punto(0, 0, 6.1)], provenienza: .osservato)])
    }

    /// Dati SIMULATI: le due stanze, ma nella camera manca la parete di fronte alla finestra.
    public static func incompleta() -> Proprieta {
        var p = dueStanze(); p.nome = "Prova cosa manca"
        p.edifici[0].piani[0].stanze[1].superfici.removeAll { $0.tipo == .muro && abs($0.trasformata.origine.z - 3) < 0.01 }
        return p
    }

    /// Dati SIMULATI: una stanza di 8 x 5 m in cui i muri interni separano tre ambienti.
    public static func daDividere() -> Proprieta {
        func muro(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double, _ tipo: TipoSuperficie = .muro, h: Double = 2.7) -> Superficie {
            Superficie(tipo: tipo, larghezza: hypot(bx - ax, bz - az), altezza: h, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: h / 2, z: (az + bz) / 2))
        }
        let s = Stanza(nome: "Living", acquisita: Date(timeIntervalSince1970: 1_700_000_000), superfici: [
            muro(0, 0, 8, 0), muro(0, 5, 8, 5), muro(0, 0, 0, 5), muro(8, 0, 8, 5), muro(5, 0, 5, 1.5), muro(5, 1.5, 5, 3.4, .apertura, h: 2.2), muro(5, 3.4, 5, 5),
            muro(0, 3.5, 3, 3.5), muro(3, 3.5, 3, 5), muro(1, 3.5, 1.8, 3.5, .porta, h: 2.1), muro(6, 0, 7, 0, .finestra, h: 1.2),
            Superficie.pavimento([Punto(0, 0, 0), Punto(8, 0, 0), Punto(8, 0, 5), Punto(0, 0, 5)], provenienza: .osservato),
        ])
        return Proprieta(nome: "Prova stanza da dividere", dimostrativa: true, modificata: s.acquisita, edifici: [Edificio(nome: "Casa", piani: [Piano(nome: "Piano terra", indice: 0, quota: 0, stanze: [s])])])
    }

    /// Dati SIMULATI: due piani di due stanze. La porta fra le stanze si vede da tutti e due i lati; al piano terra ce n'è una verso l'esterno e un varco largo.
    public static func infissi() -> Proprieta {
        func sup(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double, _ y: Double, _ tipo: TipoSuperficie, h: Double) -> Superficie {
            Superficie(tipo: tipo, larghezza: hypot(bx - ax, bz - az), altezza: h, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: y + (tipo == .finestra ? 0.9 : 0) + h / 2, z: (az + bz) / 2))
        }
        func piano(_ nome: String, _ i: Int, _ y: Double) -> Piano {
            func stanza(_ n: String, _ x0: Double, _ x1: Double, _ aperture: [Superficie]) -> Stanza {
                let g = [(x0, 0.0), (x1, 0.0), (x1, 4.0), (x0, 4.0)], muri = g.indices.map { k in sup(g[k].0, g[k].1, g[(k + 1) % 4].0, g[(k + 1) % 4].1, y, .muro, h: 2.7) }
                return Stanza(nome: n, acquisita: Date(timeIntervalSince1970: 1_700_000_000), superfici: muri + aperture + [.pavimento(g.map { Punto($0.0, y, $0.1) }, provenienza: .osservato)])
            }
            let fuori = i == 0 ? [sup(1, 4, 1.9, 4, y, .porta, h: 2.1)] : [], varco = i == 0 ? [sup(5.5, 4, 8, 4, y, .apertura, h: 2.2)] : []
            return Piano(nome: nome, indice: i, quota: y, stanze: [stanza("Soggiorno", 0, 4, [sup(1, 0, 2.2, 0, y, .finestra, h: 1.2), sup(4, 1.5, 4, 2.3, y, .porta, h: 2.1)] + fuori),
                stanza("Studio", 4.1, 9, [sup(6, 0, 7.2, 0, y, .finestra, h: 1.2), sup(4.1, 1.5, 4.1, 2.3, y, .porta, h: 2.1)] + varco)])
        }
        return Proprieta(nome: "Prova infissi", dimostrativa: true, modificata: Date(timeIntervalSince1970: 1_700_000_000), edifici: [Edificio(nome: "Casa", piani: [piano("Piano terra", 0, 0), piano("Primo piano", 1, 3)])])
    }

    /// Dati SIMULATI: due piani con un muro centrale. Sopra è spesso 40 cm; sotto le stanze si toccano e una comprende un pezzo di un'altra.
    public static func muroCentrale() -> Proprieta {
        func muro(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double, _ tipo: TipoSuperficie = .muro, h: Double = 2.7, y: Double = 0, _ r: RuoloMuro? = nil) -> Superficie {
            var s = Superficie(tipo: tipo, larghezza: hypot(bx - ax, bz - az), altezza: h, trasformata: Trasformata(rotazioneY: -atan2(bz - az, bx - ax), x: (ax + bx) / 2, y: y + h / 2, z: (az + bz) / 2)); s.ruolo = r; return s
        }
        func stanza(_ n: String, _ s: [Superficie], _ p: [Punto]) -> Stanza { Stanza(nome: n, acquisita: Date(timeIntervalSince1970: 1_700_000_000), superfici: s + [Superficie.pavimento(p, provenienza: .osservato)]) }
        func rettangolo(_ n: String, _ x0: Double, _ z0: Double, _ x1: Double, _ z1: Double, y: Double, portante: Double) -> Stanza {
            stanza(n, [(x0, z0, x1, z0), (x0, z1, x1, z1), (x0, z0, x0, z1), (x1, z0, x1, z1)].map { a in muro(a.0, a.1, a.2, a.3, y: y, a.1 == a.3 && a.1 == portante ? .portante : .perimetrale) },
                   [Punto(x0, y, z0), Punto(x1, y, z0), Punto(x1, y, z1), Punto(x0, y, z1)])
        }
        let sala = stanza("Sala", [muro(0, 0, 8, 0), muro(0, 0, 0, 6), muro(8, 0, 8, 4), muro(3, 4, 8, 4)], [Punto(0, 0, 0), Punto(8, 0, 0), Punto(8, 0, 4), Punto(3, 0, 4), Punto(3, 0, 6), Punto(0, 0, 6)])
        let ufficio = stanza("Ufficio", [muro(0, 4, 3, 4), muro(1, 4, 1.8, 4, .porta, h: 2.1), muro(0, 4, 0, 7), muro(3, 4, 3, 7), muro(0, 7, 3, 7)], [Punto(0, 0, 4), Punto(3, 0, 4), Punto(3, 0, 7), Punto(0, 0, 7)])
        let living = stanza("Living", [muro(3, 4, 8, 4), muro(3, 4, 3, 7), muro(8, 4, 8, 7), muro(3, 7, 8, 7)], [Punto(3, 0, 4), Punto(8, 0, 4), Punto(8, 0, 7), Punto(3, 0, 7)])
        return Proprieta(nome: "Prova muro centrale", dimostrativa: true, modificata: living.acquisita, edifici: [Edificio(nome: "Casa", piani: [
            Piano(nome: "Piano terra", indice: 0, quota: 0, stanze: [sala, ufficio, living]),
            Piano(nome: "Primo piano", indice: 1, quota: 3, stanze: [rettangolo("Camera", 0, 0, 8, 4, y: 3, portante: 4), rettangolo("Studio", 0, 4.4, 8, 7.4, y: 3, portante: 4.4)]),
        ])])
    }

    /// Dati SIMULATI: le due stanze con quattro bandierine ai vertici di un cortile inventato.
    public static func sullaMappa() -> Proprieta {
        var p = dueStanze(); p.nome = "Prova sulla mappa"; let r = Reticolo(latitudine: 41.9, longitudine: 12.5), s = p.stanze[0].id
        p.bandierine = [(-10.0, -10.0), (15, -10), (15, 12), (-10, 12)].enumerated().map { i, q in
            let g = r.gradi(est: q.0, nord: -q.1); return Bandierina(nome: "Bandierina \(i + 1)", creata: Date(timeIntervalSince1970: 1_700_000_000), latitudine: g.latitudine, longitudine: g.longitudine, errore: 4, posizione: Punto(q.0, 0, q.1), stanzaID: s)
        }
        return p
    }

    /// Dati SIMULATI: quattro piani con tante stanze, pareti spezzate e una cantina interrata. Pesa quanto un rilievo vero: serve a provare che le schermate restino svelte.
    public static func casaGrande() -> Proprieta {
        func piano(_ n: String, _ i: Int, _ x: [Double], _ z: [Double], _ y: Double) -> Piano {
            var v: [Stanza] = []
            for (a, b) in zip(x, x.dropFirst()) { for (c, d) in zip(z, z.dropFirst()) {
                let p = [Punto(a, y, c), Punto(b, y, c), Punto(b, y, d), Punto(a, y, d)]
                // Come nelle riprese vere, ogni parete è in più pezzi.
                let muri = p.indices.flatMap { k -> [Superficie] in
                    let s = p[k], e = p[(k + 1) % 4], n = 5
                    func q(_ i: Int) -> Punto { let t = Double(i) / Double(n); return Punto(s.x + (e.x - s.x) * t, y, s.z + (e.z - s.z) * t) }
                    return (0..<n).map { i in let a = q(i), b = q(i + 1); return Superficie(tipo: .muro, larghezza: hypot(b.x - a.x, b.z - a.z), altezza: 2.7, trasformata: Trasformata(rotazioneY: -atan2(b.z - a.z, b.x - a.x), x: (a.x + b.x) / 2, y: y + 1.35, z: (a.z + b.z) / 2), affidabilita: .alta) }
                }
                v.append(Stanza(nome: "\(n) \(v.count + 1)", acquisita: Date(timeIntervalSince1970: 1_700_000_000), superfici: muri + [.pavimento(p, provenienza: .osservato)]))
            } }
            return Piano(nome: n, indice: i, quota: y, stanze: v)
        }
        let x = [0.0, 3.2, 6.1, 9.4, 12], z = [0.0, 3.4, 6.2, 10]
        var p = Proprieta(nome: "Prova casa grande", dimostrativa: true, modificata: Date(timeIntervalSince1970: 1_700_000_000), edifici: [Edificio(nome: "Casa", piani: [
            piano("Cantina", -1, [6.1, 9.4, 12], [3.4, 6.2, 10], -3), piano("Piano terra", 0, x, z, 0), piano("Primo piano", 1, x, z, 3), piano("Attico", 2, x, z, 6)])])
        // Un terrazzo da un lato solo: il centro delle stanze non è il centro del disegno.
        for i in 1...2 { let y = p.edifici[0].piani[i].quota; var t = Stanza(nome: "Terrazzo \(i)", acquisita: Date(timeIntervalSince1970: 1_700_000_000), superfici: [.pavimento([Punto(12, y, 0), Punto(17, y, 0), Punto(17, y, 4), Punto(12, y, 4)], provenienza: .osservato)]); t.esterna = true; p.edifici[0].piani[i].stanze.append(t) }
        // Qualche mobile al piano terra: il livello dei mobili si deve poter accendere e spegnere.
        for (n, c, d, x, z) in [(0, "divano", Punto(1.8, 0.8, 0.8), 1.4, 0.5), (0, "tavolo", Punto(1.2, 0.74, 0.8), 1.6, 2.2), (1, "letto", Punto(1.4, 0.5, 1.9), 1.2, 4.8), (4, "mobile contenitore", Punto(1.4, 0.9, 0.45), 4.8, 5.9)] {
            p.edifici[0].piani[1].stanze[n].oggetti.append(Oggetto(categoria: c, dimensioni: d, trasformata: .init(x: x, y: d.y / 2, z: z)))
        }
        p.segnaPosto(p.edifici[0].piani[0].id, su: p.edifici[0].piani[1].id); return p
    }

    /// Dati SIMULATI: due piani di 8 x 6 m; quello sopra è un sottotetto con due falde, a est e a ovest del disegno.
    public static func conTetto() -> Proprieta {
        func piano(_ nome: String, _ i: Int, _ y: Double, falde: Bool) -> Piano {
            let p = [Punto(0, y, 0), Punto(8, y, 0), Punto(8, y, 6), Punto(0, y, 6)], h = falde ? 1.4 : 2.7
            let muri = p.indices.map { k -> Superficie in
                let a = p[k], b = p[(k + 1) % 4], l = hypot(b.x - a.x, b.z - a.z), timpano = falde && k % 2 == 0, alto = timpano ? 2.6 : h
                var s = Superficie(tipo: .muro, larghezza: l, altezza: alto, trasformata: Trasformata(rotazioneY: -atan2(b.z - a.z, b.x - a.x), x: (a.x + b.x) / 2, y: y + alto / 2, z: (a.z + b.z) / 2), affidabilita: .alta)
                if timpano { s.contorno = [Punto(-l / 2, -1.3, 0), Punto(l / 2, -1.3, 0), Punto(l / 2, 0.1, 0), Punto(0, 1.3, 0), Punto(-l / 2, 0.1, 0)] }
                return s
            }
            return Piano(nome: nome, indice: i, quota: y, stanze: [Stanza(nome: falde ? "Mansarda" : "Soggiorno", acquisita: Date(timeIntervalSince1970: 1_700_000_000), superfici: muri + [.pavimento(p, provenienza: .osservato)])])
        }
        return Proprieta(nome: "Prova tetto", dimostrativa: true, modificata: Date(timeIntervalSince1970: 1_700_000_000), edifici: [Edificio(nome: "Casa", piani: [piano("Piano terra", 0, 0, falde: false), piano("Attico", 1, 3, falde: true)])])
    }

    /// Dati SIMULATI: la casa con il tetto, dove la parete bassa a ovest è stata completata a mano ed è troppo alta.
    public static func muroAlto() -> Proprieta {
        var p = conTetto(); p.nome = "Prova muro alto"; p.edifici[0].piani.removeFirst()
        guard let i = p.stanze[0].superfici.firstIndex(where: { $0.tipo == .muro && abs($0.trasformata.origine.x) < 0.01 }) else { return p }
        var m = p.stanze[0].superfici[i]; m.trasformata = m.trasformata.componi(Trasformata(y: 0.6)); m.altezza = 2.6; m.provenienza = .dichiarato; m.scansione = nil
        p.edifici[0].piani[0].stanze[0].superfici[i] = m; return p
    }

    /// Dati SIMULATI: le due stanze e, sotto, un locale uguale al soggiorno ripreso ruotato e fuori posto.
    public static func duePiani() -> Proprieta {
        var p = dueStanze(); p.nome = "Prova due piani"
        var sotto = dueStanze().stanze[0]; sotto.nome = "Cantina"
        sotto.oggetti.append(Oggetto(categoria: "scala", dimensioni: Punto(1, 1.4, 2.4), trasformata: .init(rotazioneY: .pi / 2, x: 2.2, y: 0.7, z: 0.6), affidabilita: .alta))
        Allineamento.colloca(&sotto, Trasformata(x: 1, y: -2.7, z: 1).componi(.rotazione(0.3, attorno: Punto(2, 0, 1.5))), come: .ipotizzato)
        p.edifici[0].piani.append(Piano(nome: "Interrato", indice: -1, quota: -2.7, stanze: [sotto]))
        return p
    }
}
