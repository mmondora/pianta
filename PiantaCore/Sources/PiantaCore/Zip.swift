import Foundation

/// Archivi ZIP non compressi, scritti e letti solo da Pianta. La lettura accetta esattamente la forma che scriviamo: un file ricevuto non è fidato.
enum Zip {
    struct Rovinato: Error {}
    static let massimoFile = 5000, massimoByte = 256 << 20, massimoNome = 200

    private static let tavola: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { v, _ in v & 1 == 1 ? v >> 1 ^ 0xEDB88320 : v >> 1 } }
    static func crc32(_ d: UnsafeRawBufferPointer) -> UInt32 {
        tavola.withUnsafeBufferPointer { t in var c: UInt32 = ~0; for x in d { c = t[Int((c ^ UInt32(x)) & 0xFF)] ^ c >> 8 }; return ~c }
    }
    static func crc32(_ d: Data) -> UInt32 { d.withUnsafeBytes { crc32($0) } }

    private static func b(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }

    /// La data è fissa, la prima che il formato ammette: stesso contenuto, stesso file.
    static func scrivi(_ voci: [(nome: String, dati: Data)]) -> Data {
        var r = Data(), centrale = Data()
        for (nome, dati) in voci {
            let n = Array(nome.utf8), inizio = r.count
            // Versione 2.0, nome UTF-8, metodo 0, ora 0, 1 gennaio 1980, CRC, due lunghezze, nome, nessun campo in più.
            let campi = b(20, 2) + b(0x0800, 2) + b(0, 2) + b(0, 2) + b(0x21, 2) + b(Int(crc32(dati)), 4) + b(dati.count, 4) + b(dati.count, 4) + b(n.count, 2) + b(0, 2)
            r.append(contentsOf: b(0x04034B50, 4) + campi + n); r.append(dati)
            centrale.append(contentsOf: b(0x02014B50, 4) + b(20, 2) + campi + b(0, 2 + 2 + 2) + b(0, 4) + b(inizio, 4) + n)
        }
        let dove = r.count
        r.append(centrale); r.append(contentsOf: b(0x06054B50, 4) + b(0, 2) + b(0, 2) + b(voci.count, 2) + b(voci.count, 2) + b(centrale.count, 4) + b(dove, 4) + b(0, 2))
        return r
    }

    /// I file devono seguirsi senza spazi vuoti, e l'elenco finale deve ripetere le loro intestazioni.
    static func leggi(_ dati: Data) throws -> [String: Data] {
        guard dati.count >= 22, dati.count <= massimoByte else { throw Rovinato() }
        return try dati.withUnsafeBytes { p in
            func n(_ i: Int, _ k: Int) throws -> Int {
                guard i >= 0, i + k <= p.count else { throw Rovinato() }
                return (0..<k).reduce(0) { $0 | Int(p[i + $1]) << (8 * $1) }
            }
            let f = p.count - 22
            guard try n(f, 4) == 0x06054B50, try n(f + 4, 4) == 0, try n(f + 20, 2) == 0 else { throw Rovinato() }
            let quanti = try n(f + 8, 2), inizioCentrale = try n(f + 16, 4)
            guard quanti == (try n(f + 10, 2)), quanti <= massimoFile, inizioCentrale + (try n(f + 12, 4)) == f else { throw Rovinato() }
            var r: [String: Data] = [:], c = inizioCentrale, l = 0
            for _ in 0..<quanti {
                guard try n(c, 4) == 0x02014B50, try n(l, 4) == 0x04034B50, try n(c + 42, 4) == l, try n(l + 8, 2) == 0 else { throw Rovinato() }
                let lungo = try n(l + 18, 4), nome = try n(l + 26, 2)
                guard lungo == (try n(l + 22, 4)), try n(l + 28, 2) == 0, nome > 0, nome <= massimoNome, try n(c + 30, 4) == 0 else { throw Rovinato() }
                let a = l + 30 + nome, z = a + lungo
                guard z <= inizioCentrale, c + 46 + nome <= f, (0..<26).allSatisfy({ p[c + 6 + $0] == p[l + 4 + $0] }), (0..<nome).allSatisfy({ p[c + 46 + $0] == p[l + 30 + $0] }) else { throw Rovinato() }
                guard let testo = String(bytes: p[(l + 30)..<(l + 30 + nome)], encoding: .utf8), r[testo] == nil else { throw Rovinato() }
                let fetta = UnsafeRawBufferPointer(rebasing: p[a..<z])
                guard Int(crc32(fetta)) == (try n(l + 14, 4)) else { throw Rovinato() }
                r[testo] = Data(fetta); l = z; c += 46 + nome
            }
            guard l == inizioCentrale, c == f else { throw Rovinato() }
            return r
        }
    }
}
