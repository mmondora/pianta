import Foundation
import Testing
@testable import PiantaCore

/// Le entità di un DXF: tipo e valori per codice.
private func entita(_ t: String) -> [(tipo: String, v: [Int: String])] {
    let r = t.components(separatedBy: "\r\n"); var e: [(tipo: String, v: [Int: String])] = [], dentro = false
    for i in stride(from: 0, to: r.count - 1, by: 2) {
        let k = Int(r[i])!, v = r[i + 1]
        if k == 2, v == "ENTITIES" { dentro = true; continue }
        guard dentro else { continue }
        if k == 0 { e.append((v, [:])) } else if !e.isEmpty { e[e.count - 1].v[k] = v }
    }
    return e.filter { $0.tipo != "ENDSEC" && $0.tipo != "EOF" }
}
private func tavola(_ t: String) -> [String] {
    let r = t.components(separatedBy: "\r\n")
    return r.indices.dropFirst().filter { r[$0] == "LAYER" && r[$0 - 1] == "0" }.map { r[$0 + 2] }
}

@Test func R53_ilDxfInteroHaOgniPianoAllaSuaQuotaEIlTetto() throws {
    let p = Dimostrativa.conTetto(), c = Scambio.copiaCondivisibile(p), t = try #require(c.tettoInCasa)
    let dxf = DXF.scrivi(c, tetto: t), e = entita(dxf)
    #expect(!dxf.isEmpty && dxf.allSatisfy(\.isASCII))
    // Ogni piano ha gli stessi segni del suo file, alla sua quota.
    for (nome, f) in DXF.piani(c) {
        let mie = e.filter { $0.v[8]!.hasPrefix(nome + "_") }, sole = entita(DXF.scrivi(f, scale: c.segniScale(su: f.id)))
        #expect(mie.count == sole.count && !mie.isEmpty)
        #expect(mie.allSatisfy { Double($0.v[30]!)! == f.quota * 1000 })
        #expect(sole.allSatisfy { Double($0.v[30]!)! == 0 })
        #expect(zip(mie, sole).allSatisfy { $0.v[10] == $1.v[10] && $0.v[20] == $1.v[20] && $0.v[1] == $1.v[1] })
    }
    // Il tetto sta dov'è misurato: il colmo a 2,60 m dal pavimento dell'attico, che è a 3 m.
    let falde = e.filter { $0.tipo == "3DFACE" }; #expect(falde.count == t.falde.count)
    let cime = falde.flatMap { f in [30, 31, 32, 33].map { Double(f.v[$0]!)! } }
    #expect(abs(cime.max()! - 5600) < 20 && abs(cime.min()! - (3 + t.gronda) * 1000) < 1)
    #expect(dxf.contains("indicativa, non misurata"))
    // Ogni livello usato è dichiarato, e nessuno è vuoto.
    #expect(Set(e.map { $0.v[8]! }) == Set(tavola(dxf)) && tavola(dxf).count == Set(tavola(dxf)).count)
}

@Test func R53_ilTettoHaUnDxfSuoESenzaMisureNonSiInventa() throws {
    let c = Scambio.copiaCondivisibile(Dimostrativa.conTetto()), t = try #require(c.tettoInCasa), e = entita(DXF.scrivi(t))
    #expect(e.filter { $0.tipo == "3DFACE" }.count == 2 && e.allSatisfy { $0.v[8]!.hasPrefix("TETTO_") })
    let senza = Scambio.copiaCondivisibile(Dimostrativa.dueStanze()), dxf = DXF.scrivi(senza, tetto: senza.tettoInCasa)
    #expect(!entita(dxf).contains { $0.v[8]!.hasPrefix("TETTO") } && dxf.contains("non \\U+00E8 misurato"))
}

@Test func R53_iLivelliRestanoDistintiEAmmessiDalFormato() {
    var p = Dimostrativa.conTetto()
    for i in 0..<2 { p.edifici[0].piani[i].nome = "Città alta, scala dei perimetrali" }
    p.edifici[0].piani.append(Piano(nome: "Vuoto", indice: 7, quota: 0))
    let n = tavola(DXF.scrivi(p, tetto: p.tettoInCasa)), ammessi = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
    #expect(DXF.piani(p).map(\.nome) == ["1_CITTA_ALTA__", "2_CITTA_ALTA__"])
    let validi = n.filter { $0.count <= 31 && Set($0).isSubset(of: ammessi) }
    #expect(Set(n).count == n.count && validi == n)
    #expect(DXF.livelli.allSatisfy { 14 + 1 + $0.0.count <= 31 })
}

@Test func R53_ilNordNelDxfInteroSiPuoTogliere() throws {
    var p = Dimostrativa.conTetto(); p.nord = [nordInAlto(p.edifici[0].piani[1])]
    let a = try #require(DXF.fogli(p, nord: true)), b = try #require(DXF.fogli(p, nord: false))
    #expect(a.intero.contains("_NORD\r\n") && a.intero.contains("Falda est") && a.intero.contains("Falda ovest"))
    for t in [b.intero, try #require(b.tetto)] + b.piani.map(\.testo) { 
        // Resta al più il nome del livello, vuoto.
        let r = t.components(separatedBy: "\r\n").filter { $0 != "NORD" && $0.lowercased().contains("nord") || $0.contains("Falda est") }
        #expect(r.isEmpty && !entita(t).contains { $0.v[8]!.hasSuffix("NORD") })
    }
    #expect(b.intero.contains("Falda 1") && facce(a.intero) == facce(b.intero))
}

private func nordInAlto(_ f: Piano) -> LetturaNord { LetturaNord(stanzaID: f.stanze[0].id, verso: Punto(0, 0, -1), azimut: 0, errore: 5, creata: Date(timeIntervalSince1970: 0), modo: .aMano) }
private func facce(_ t: String) -> [[Int: String]] { entita(t).filter { $0.tipo == "3DFACE" }.map(\.v) }

/// I piani ripresi in giorni diversi possono essere girati fra loro: il file intero è quello della Vista 3D, e lo dice.
@Test func R53_ilDxfInteroHaIPianiAllineatiELoDice() throws {
    var p = Dimostrativa.conTetto(); p.nord = p.edifici[0].piani.map(nordInAlto)
    #expect(try #require(DXF.fogli(p, nord: true)).daAllineare == false)
    p.muoviPiano(p.edifici[0].piani[1], Trasformata(rotazioneY: .pi / 2, x: 4, z: 1), come: nil)
    let casa = try #require(p.conPianiAllineati(confermando: false)).proprieta, tetto = try #require(casa.tettoInCasa)
    for nord in [true, false] {
        let d = try #require(DXF.fogli(p, nord: nord)), f = facce(d.intero)
        #expect(d.daAllineare && d.intero.contains("nel rilievo non ancora") && d.tetto != nil && f.count == tetto.falde.count)
        let x = f.flatMap { v in (10...13).map { Double(v[$0]!)! / 1000 } }, vere = tetto.falde.flatMap(\.angoli).map(\.x)
        #expect(abs(x.min()! - vere.min()!) < 0.001 && abs(x.max()! - vere.max()!) < 0.001)
        // I due piani, uguali, coincidono in pianta.
        func lati(_ n: String) -> [Double] { entita(d.intero).filter { $0.v[8] == n + "_PAVIMENTI" }.flatMap { [Double($0.v[10]!)!, Double($0.v[20]!)!] } }
        let sotto = lati("1_PIANO_TERRA"), sopra = lati("2_ATTICO")
        #expect(!sotto.isEmpty && abs(sotto.min()! - sopra.min()!) < 60 && abs(sotto.max()! - sopra.max()!) < 60)
    }
}

/// La quota salvata è della prima stanza ripresa: se è un vano scala o un terrazzo il piano non è lì.
@Test func R53_laQuotaDelPianoÈDelPavimentoPrincipale() throws {
    var p = Dimostrativa.conTetto(); p.edifici[0].piani[1].quota = 2.85
    let d = try #require(DXF.fogli(p, nord: true))
    #expect(entita(d.intero).filter { $0.v[8]!.hasPrefix("2_ATTICO") }.allSatisfy { Double($0.v[30]!)! == 3000 } && d.intero.contains("quota 3,00 m"))
}
