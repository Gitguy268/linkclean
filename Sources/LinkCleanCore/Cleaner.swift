import Foundation

public struct Param: Sendable, Hashable {
    public let key: String
    public let value: String
    public let score: Double
}

public struct Cleaned: Sendable, Hashable {
    public let original: String
    public let url: String
    public let removed: [Param]
}

public enum Link {
    /// The clipboard text as a link worth cleaning: one http(s) URL with a host and a query, nothing else.
    public static func candidate(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = t.prefix(8).lowercased()
        guard t.utf8.count <= 16_384, lower.hasPrefix("http://") || lower.hasPrefix("https://"),
              !t.contains(where: \.isWhitespace), URL(string: t)?.host?.isEmpty == false,
              let parts = split(t), !parts.query.isEmpty else { return nil }
        return t
    }

    /// The URL in three raw pieces: everything before "?", the query, and "#fragment" (or "").
    static func split(_ url: String) -> (head: Substring, query: Substring, tail: Substring)? {
        guard let q = url.firstIndex(of: "?") else { return nil }
        let hash = url.firstIndex(of: "#") ?? url.endIndex
        guard q < hash else { return nil } // a "?" inside the fragment is not a query
        return (url[..<q], url[url.index(after: q)..<hash], url[hash...])
    }

    /// Raw "k=v" pairs, as written: no decoding, so what is kept is kept byte for byte.
    static func pairs(_ query: Substring) -> [(raw: Substring, key: String, value: String)] {
        query.split(separator: "&").map { p in
            let eq = p.firstIndex(of: "=")
            return (p, String(p[..<(eq ?? p.endIndex)]), eq.map { String(p[p.index(after: $0)...]) } ?? "")
        }
    }

    /// The URL without the parameters the model calls tracking, or nil when nothing changes.
    public static func clean(_ url: String, model: URLModel) throws -> Cleaned? {
        guard let (head, query, tail) = split(url) else { return nil }
        let pairs = pairs(query)
        guard !pairs.isEmpty else { return nil }
        let scores = try model.scores(url: url, params: pairs.map { ($0.key, $0.value) })
        var kept: [Substring] = [], removed: [Param] = []
        for (p, score) in zip(pairs, scores) {
            if score >= model.threshold && !KeepList.protects(p.key) {
                removed.append(Param(key: p.key, value: p.value, score: score))
            } else {
                kept.append(p.raw)
            }
        }
        guard !removed.isEmpty else { return nil }
        return Cleaned(original: url, url: head + (kept.isEmpty ? "" : "?" + kept.joined(separator: "&")) + tail, removed: removed)
    }
}

/// Keys that carry sign-in or download secrets. The model never strips these: a broken sign-in or
/// download link costs more than a tracker that stays. It only blocks strips, so a wide match is cheap.
public enum KeepList {
    static let parts = ["token", "nonce", "sig", "secret", "auth", "session", "passw", "credential", "key"]
    static let exact: Set = ["code", "state", "expires", "hmac", "otp", "ticket"]
    static let prefixes = ["x-amz-", "x-goog-"]

    public static func protects(_ key: String) -> Bool {
        let k = (key.removingPercentEncoding ?? key).lowercased()
        return exact.contains(k) || parts.contains { k.contains($0) } || prefixes.contains { k.hasPrefix($0) }
    }
}
