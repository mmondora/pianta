import Foundation
import Testing
@testable import PiantaCore

/// Cammino SIMULATO a 60 fotogrammi al secondo, 0,6 m/s, con l'origine azzerata al fotogramma `salto`.
private func cammina(_ r: inout Raccordo, da: Punto, salto: Int?, t0: Double, buco: Double = 0) -> (trovati: Int, origine: Punto) {
    var o = Punto(0, 0, 0), n = 0, tempo = t0
    r.inizia((t0, da))
    for i in 1...600 {
        tempo += 1.0 / 60 + (i == salto ? buco : 0)
        let v = Punto(da.x + 0.6 * (tempo - t0), da.y, da.z)
        if i == salto { o = v }
        if r.fotogramma(t: tempo, p: Punto(v.x - o.x, v.y - o.y, v.z - o.z)) != nil { n += 1 }
    }
    return (n, o)
}
private func distanza(_ a: Punto, _ b: Punto) -> Double { hypot(hypot(a.x - b.x, a.y - b.y), a.z - b.z) }

@Test func laOrigineAzzerataSiRecupera() {
    for partenza in [Punto(-1.2, -0.3, -1), Punto(3, 0.2, -2.5), Punto(0.3, 0, 0.1)] {
        var r = Raccordo(); let e = cammina(&r, da: partenza, salto: 20, t0: 100)
        #expect(e.trovati == 1 && distanza(r.totale, e.origine) < 0.02 && !r.incerto)
    }
}

@Test func senzaAzzeramentoNonSiSposta() {
    var r = Raccordo(); let e = cammina(&r, da: Punto(2, 0, 1), salto: nil, t0: 5)
    #expect(e.trovati == 0 && r.totale == Punto(0, 0, 0) && !r.inAscolto && r.incerto)
    // Una correzione di ARKit lontano dall'origine non è un azzeramento.
    r.azzera(); r.inizia((50, Punto(4, 0, 4))); #expect(r.fotogramma(t: 50.02, p: Punto(4.3, 0, 4)) == nil)
}

@Test func leStanzeFalliteSiSommanoEIlBucoSiSegnala() {
    var r = Raccordo()
    let a = cammina(&r, da: Punto(2, 0, 0), salto: 10, t0: 0), b = cammina(&r, da: Punto(1, 0, -3), salto: 10, t0: 100)
    #expect(distanza(r.totale, a.origine + b.origine) < 0.04 && !r.incerto)
    let c = cammina(&r, da: Punto(3, 0, 0), salto: 10, t0: 200, buco: 0.5)
    #expect(c.trovati == 1 && r.incerto)
    r.azzera(); #expect(r.totale == Punto(0, 0, 0) && !r.incerto)
}

@Test func unSaltoSfuggitoSiSegnala() {
    // Stanza finita mentre si ascoltava ancora.
    var r = Raccordo(); r.inizia((0, Punto(1, 0, 0))); r.termina(); #expect(r.incerto)
    // Partenza vicino all'origine: non trovare il salto non conta.
    r.azzera(); r.inizia((0, Punto(0.05, 0, 0))); r.termina(); #expect(!r.incerto)
    r.azzera(); r.inizia(nil); #expect(r.incerto)
    // Un metro in un buco di 0,7 s: si recupera, ma resta da controllare.
    r.azzera(); r.inizia((0, Punto(1, 0, 0)))
    #expect(r.fotogramma(t: 0.7, p: Punto(0, 0, 0)) != nil && r.totale == Punto(1, 0, 0) && r.incerto)
    // Origine fissata poco prima del salto visibile.
    r.azzera(); r.inizia((0, Punto(2.5, 0, 0)))
    #expect(r.fotogramma(t: 0.016, p: Punto(0.24, 0, 0)) != nil && !r.incerto)
}

@Test func laStanzaNuovaSegueQuellaPrecedenteAncheRuotata() {
    var prima = Dimostrativa.dueStanze().stanze[0]
    let c = Trasformata(x: 5, y: 1, z: -2).componi(Trasformata(rotazioneY: 0.7)); prima.collocazione = c
    var r = Raccordo(); r.inizia((0, Punto(3, 0, 1))); _ = r.fotogramma(t: 0.016, p: Punto(0, 0, 0))
    // Lo stesso punto fisico, nelle coordinate di prima e in quelle dopo l'azzeramento.
    let vecchio = Punto(4, 1.5, -2), nuovo = Punto(1, 1.5, -3), (t, _) = r.colloca(dopo: prima)
    #expect(distanza(t.applica(nuovo), c.applica(vecchio)) < 1e-9)
    func provenienza(_ p: [Provenienza]) -> Provenienza {
        var s = prima; for i in s.superfici.indices { s.superfici[i].provenienza = p[i % p.count] }; return r.colloca(dopo: s).1
    }
    #expect(provenienza([.osservato]) == .osservato && provenienza([.dichiarato]) == .dichiarato)
    #expect(provenienza([.dichiarato, .osservato]) == .osservato && provenienza([.dichiarato, .ipotizzato]) == .ipotizzato)
}
