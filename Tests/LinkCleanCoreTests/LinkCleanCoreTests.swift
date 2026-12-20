import Foundation
import Testing
@testable import LinkCleanCore

// Needs Vendor/ from scripts/fetch.sh. Fixture: scripts/make_fixture.py (Python tokenizer + onnxruntime).
let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
// the tokenizer caches, so the suite runs serialized
nonisolated(unsafe) let model = try! URLModel(directory: root.appending(path: "Vendor/url_cleaner"))

struct Row: Decodable {
    let url, key, value: String
    let ids: [Int]
    let prob: Double
}

let rows = try! JSONDecoder().decode([Row].self, from: Data(contentsOf: root.appending(path: "Tests/fixtures/parity.json")))

func clean(_ url: String) throws -> Cleaned? { try Link.clean(url, model: model) }

@Suite(.serialized) struct LinkCleanTests {
    @Test func tokenIdsMatchPython() {
        #expect(rows.count > 500)
        for r in rows {
            #expect(model.input(url: r.url, key: r.key, value: r.value) == r.ids, "\(r.url) \(r.key)")
        }
    }

    @Test func probabilitiesMatchPython() throws {
        // one row per run, as the app scores them
        for r in rows {
            let p = try model.scores(url: r.url, params: [(r.key, r.value)])[0]
            #expect(abs(p - r.prob) < 1e-3, "\(r.url) \(r.key): \(p) vs \(r.prob)")
        }
    }

    @Test func keepsWhatPagesNeed() throws {
        // the same links browser-guard's guard.test.ts keeps
        for url in [
            "https://github.com/rust-lang/rust/blob/master/README.md?plain=1",
            "https://api.github.com/repos/a/b/contents/x.md?ref=main",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s",
            "https://my-bucket.s3.eu-west-1.amazonaws.com/f.pdf?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Expires=3600&X-Amz-Signature=" + String(repeating: "ab12", count: 16),
            "https://app.example.io/oauth/callback?code=Zx81kQpL0aa93nBv72Lw&state=c2VjcmV0c3RhdGU",
            "http://127.0.0.1:8888/search?q=onnx+runtime&categories=it",
        ] {
            #expect(try clean(url) == nil, "\(url)")
        }
    }

    @Test func stripsTrackersAndSplicesTheRest() throws {
        let c = try #require(try clean("https://shop.example.com/c/laptops?sort=price_asc&gclid=Cj0KCQiA4ZqrBhD7ARIsAH4&utm_source=newsletter#reviews"))
        #expect(c.url == "https://shop.example.com/c/laptops?sort=price_asc#reviews")
        #expect(c.removed.map(\.key) == ["gclid", "utm_source"])
        // kept pairs stay byte for byte (no re-encoding) and in order
        let e = try #require(try clean("https://www.example.com/zoek?q=caf%C3%A9+cr%C3%A8me&utm_source=nl&page=2"))
        #expect(e.url == "https://www.example.com/zoek?q=caf%C3%A9+cr%C3%A8me&page=2")
        // nothing left: the "?" goes too
        #expect(try clean("https://example.com/a?utm_source=x&utm_medium=email")?.url == "https://example.com/a")
    }

    @Test func noQueryNoChange() throws {
        #expect(try clean("https://example.com/a") == nil)
        #expect(try clean("https://example.com/a#x?utm_source=y") == nil)
        #expect(try clean("https://example.com/a?") == nil)
    }

    @Test func keepListBlocksSecretsOnly() throws {
        for key in ["_wpnonce", "token", "access_token", "X-Amz-Credential", "sig", "code", "state", "api_key", "authuser", "SessionId"] {
            #expect(KeepList.protects(key), "\(key)")
        }
        for key in ["utm_source", "gclid", "fbclid", "mc_eid", "mkt_tok", "_hsenc", "si", "igshid", "msclkid", "ttclid", "ref_src", "spm"] {
            #expect(!KeepList.protects(key), "\(key)")
        }
        // the model strips these two (browser-guard's dev and test mistakes); the keep-list must stop it
        #expect(try clean("https://example.com/wp-admin/post.php?post=42&action=trash&_wpnonce=a1b2c3d4e5") == nil)
        #expect(try clean("https://raw.githubusercontent.com/o/r/main/a.txt?token=GHSAT0AAAAAACXYZABCDEFGH") == nil)
    }

    @Test func onlyPlainLinksAreCandidates() {
        #expect(Link.candidate("  https://example.com/a?b=1\n") == "https://example.com/a?b=1")
        #expect(Link.candidate("HTTPS://Example.com/?utm_source=x") != nil)
        for text in ["https://example.com/a", "see https://example.com/a?b=1", "https://example.com/a?b=1 and more",
                     "ftp://example.com/a?b=1", "mailto:a@example.com?subject=x", "https:///a?b=1", "hello?world=1", ""] {
            #expect(Link.candidate(text) == nil, "\(text)")
        }
    }
}
