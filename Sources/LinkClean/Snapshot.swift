#if DEBUG
import AppKit
import LinkCleanCore
import SwiftUI

/// Debug builds only: `LinkClean --snapshot out.png [--dark]` cleans a few sample links with the real
/// model, shows the panel in a window and renders it to PNG offscreen (no Screen Recording permission).
/// Used by scripts/screenshots.sh.
enum Snapshot {
    static let samples = [
        "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s&si=Xk9YZ7O3J6fA0PEP",
        "https://shop.example.com/c/laptops?sort=price_asc&gclid=Cj0KCQiA4ZqrBhD7ARIsAH4&utm_source=newsletter&utm_medium=email",
        "https://news.example.org/2026/12/winter-storms?utm_source=twitter&utm_campaign=share",
        "https://www.instagram.com/p/C9xYz12AbCd/?igsh=MWQ1ZGUxMzBkMA==",
    ]

    @MainActor static func startIfAsked(_ cleaner: Cleaner) {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }
        let out = URL(filePath: args[i + 1])
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { print("snapshot timed out"); exit(2) }
        Task {
            do {
                try await Task.sleep(for: .seconds(1.5)) // model load; NSApp exists by now
                NSApp.appearance = NSAppearance(named: args.contains("--dark") ? .darkAqua : .aqua)
                var items: [Cleaned] = []
                for url in samples.reversed() {
                    if let c = try await cleaner.clean(url) { items.insert(c, at: 0) } else { print("not cleaned: \(url)") }
                }
                cleaner.show(items)
                let window = makeWindow(cleaner)
                try await Task.sleep(for: .seconds(1.0))
                // render the window's own views into a bitmap: no Screen Recording permission involved
                let view = window.contentView!
                guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { print("no bitmap"); exit(1) }
                view.cacheDisplay(in: view.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])!.write(to: out)
                let image = rep
                print("wrote \(out.path) \(image.pixelsWide)x\(image.pixelsHigh)")
                exit(0)
            } catch {
                print("snapshot failed: \(error)")
                exit(1)
            }
        }
    }

    @MainActor private static func makeWindow(_ cleaner: Cleaner) -> NSWindow {
        let root = Panel().environment(cleaner)
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(.rect(cornerRadius: 16))
        let host = NSHostingView(rootView: root)
        let size = host.fittingSize
        let window = KeyWindow(contentRect: NSRect(x: 200, y: 200, width: size.width, height: size.height),
                               styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSApp.appearance
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.contentView = host
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return window
    }
}

/// Borderless windows can't become key, and controls in a window that isn't key render inactive.
private final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}
#endif
