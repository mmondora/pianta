import Foundation
import Testing
@testable import PiantaCore

private let voci: [(nome: String, dati: Data)] = [("a.json", Data("uno".utf8)), ("Allegati/è.m4a", Data((0..<300).map { UInt8($0 % 256) })), ("vuoto", Data())]

@Test func zipAndataERitorno() throws {
    let z = Zip.scrivi(voci), r = try Zip.leggi(z)
    #expect(r.count == 3); for v in voci { #expect(r[v.nome] == v.dati) }
    #expect(Zip.scrivi(voci) == z); #expect(try Zip.leggi(Zip.scrivi([])).isEmpty)
    // Vale anche per una fetta, che non comincia da zero.
    #expect(try Zip.leggi((Data([1, 2, 3]) + z).dropFirst(3)).count == 3)
}
@Test func zipTagliatoOCambiatoNonSiLegge() {
    let z = Zip.scrivi(voci)
    for n in 0..<z.count { #expect(throws: (any Error).self) { try Zip.leggi(z.prefix(n)) } }
    // Restano liberi solo i campi che non usiamo per leggere (versione, attributi); mai il contenuto o i nomi.
    for i in z.indices { var k = z; k[i] ^= 0x41; if let r = try? Zip.leggi(k) { #expect(r == Dictionary(uniqueKeysWithValues: voci.map { ($0.nome, $0.dati) })) } }
    #expect(throws: (any Error).self) { try Zip.leggi(z + Data([0])) }
    #expect(throws: (any Error).self) { try Zip.leggi(Data([0]) + z) }
    #expect(throws: (any Error).self) { try Zip.leggi(Zip.scrivi([("a", Data()), ("a", Data())])) }
    #expect(throws: (any Error).self) { try Zip.leggi(Zip.scrivi([(String(repeating: "x", count: 201), Data())])) }
}
