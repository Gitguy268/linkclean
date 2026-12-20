import Foundation

/// Byte-level BPE, read from a Hugging Face tokenizer.json (the ModernBERT / Ettin tokenizer):
/// NFC, the GPT-2 split pattern, bytes mapped to printable characters, ranked merges.
/// Tests/fixtures/parity.json checks it against the Python tokenizer, token for token.
final class Tokenizer {
    let cls: Int, sep: Int, pad: Int
    private let vocab: [String: Int]
    private let ranks: [String: Int] // "left right" → merge rank; byte-level symbols never hold a plain space
    private var cache: [String: [Int]] = [:]

    private static let split = try! NSRegularExpression(
        pattern: #"'s|'t|'re|'ve|'m|'ll|'d| ?\p{L}+| ?\p{N}+| ?[^\s\p{L}\p{N}]+|\s+(?!\S)|\s+"#)

    /// GPT-2's bytes_to_unicode: printable bytes map to themselves, the rest to U+0100 and up.
    private static let byteChar: [Character] = {
        var printable = Array(33...126) + Array(161...172) + Array(174...255)
        var chars = printable
        var n = 0
        for b in 0..<256 where !printable.contains(b) {
            printable.append(b)
            chars.append(256 + n)
            n += 1
        }
        var table = [Character](repeating: " ", count: 256)
        for (b, c) in zip(printable, chars) { table[b] = Character(Unicode.Scalar(c)!) }
        return table
    }()

    init(file: URL) throws {
        struct Added: Decodable { let id: Int; let content: String }
        struct Model: Decodable { let vocab: [String: Int]; let merges: [Merge] }
        struct File: Decodable { let model: Model; let added_tokens: [Added] }
        // merges come as "a b" strings in older files and as ["a", "b"] pairs in newer ones
        struct Merge: Decodable {
            let key: String
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let s = try? c.decode(String.self) { key = s } else { key = try c.decode([String].self).joined(separator: " ") }
            }
        }
        let f = try JSONDecoder().decode(File.self, from: Data(contentsOf: file))
        vocab = f.model.vocab
        ranks = Dictionary(uniqueKeysWithValues: f.model.merges.enumerated().map { ($1.key, $0) })
        let special = Dictionary(f.added_tokens.map { ($0.content, $0.id) }, uniquingKeysWith: { a, _ in a })
        guard let cls = special["[CLS]"], let sep = special["[SEP]"], let pad = special["[PAD]"] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        (self.cls, self.sep, self.pad) = (cls, sep, pad)
    }

    /// Token ids without [CLS]/[SEP].
    // shortcut: added tokens (runs of 2+ spaces, |||EMAIL_ADDRESS||| and the like) are not split out first,
    // which only matters for text with those runs; URLs with whitespace are never cleaned. Add it if that changes.
    func encode(_ text: String) -> [Int] {
        let s = text.precomposedStringWithCanonicalMapping as NSString
        return Self.split.matches(in: s as String, range: NSRange(location: 0, length: s.length)).flatMap { m in
            word(s.substring(with: m.range))
        }
    }

    private func word(_ piece: String) -> [Int] {
        if let hit = cache[piece] { return hit }
        var parts = piece.utf8.map { String(Self.byteChar[Int($0)]) }
        while parts.count > 1 {
            var best = Int.max, at = -1
            for i in 0..<(parts.count - 1) {
                if let r = ranks[parts[i] + " " + parts[i + 1]], r < best { (best, at) = (r, i) }
            }
            if at < 0 { break }
            // merge every occurrence of the best pair, left to right, as the reference BPE does
            let (a, b) = (parts[at], parts[at + 1])
            var merged: [String] = []
            var i = 0
            while i < parts.count {
                if i < parts.count - 1, parts[i] == a, parts[i + 1] == b {
                    merged.append(a + b)
                    i += 2
                } else {
                    merged.append(parts[i])
                    i += 1
                }
            }
            parts = merged
        }
        let ids = parts.compactMap { vocab[$0] } // every single byte is in the vocab, so nothing is dropped
        cache[piece] = ids
        return ids
    }
}
