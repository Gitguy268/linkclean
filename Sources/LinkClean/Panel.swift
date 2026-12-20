import AppKit
import LinkCleanCore
import SwiftUI

struct Panel: View {
    @Environment(Cleaner.self) private var cleaner

    var body: some View {
        @Bindable var cleaner = cleaner
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(nsImage: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage).resizable().frame(width: 22, height: 22)
                Text("LinkClean").font(.system(size: 14, weight: .semibold))
                Spacer()
                Toggle("Clean links", isOn: $cleaner.enabled).toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(cleaner.removedCount, format: .number)
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(cleaner.removedCount)))
                    .animation(.snappy, value: cleaner.removedCount)
                Text(cleaner.enabled ? "trackers removed · everything stays on this Mac" : "paused · links are left as they are")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }

            if let latest = cleaner.history.first {
                LatestCard(item: latest)
            } else {
                Empty()
            }

            if cleaner.history.count > 1 {
                VStack(alignment: .leading, spacing: 2) {
                    Text("EARLIER").font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(.tertiary)
                        .padding(.leading, 8).padding(.bottom, 2)
                    ForEach(cleaner.history.dropFirst(), id: \.self) { Row(item: $0) }
                }
            }

            if let problem = cleaner.problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            if cleaner.pasteDenied {
                Text("macOS blocks LinkClean from reading the clipboard. Allow it in System Settings › Privacy & Security › Paste from Other Apps.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            HStack {
                Toggle("Open at login", isOn: $cleaner.openAtLogin).toggleStyle(.checkbox)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q").buttonStyle(.borderless).foregroundStyle(.secondary)
            }
            .font(.system(size: 12))
        }
        .padding(16)
        .frame(width: 320)
        .tint(accent)
    }
}

private struct LatestCard: View {
    @Environment(Cleaner.self) private var cleaner
    let item: Cleaned
    @ViewState private var copied = false

    var body: some View {
        let (host, rest) = split(item.url)
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(host).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !rest.isEmpty {
                    Text(rest).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            Chips(keys: item.removed.map(\.key))
            HStack(spacing: 6) {
                Spacer()
                Button("Undo") { cleaner.undo(item) }.help("Put the original link back on the clipboard")
                Button(copied ? "Copied" : "Copy") {
                    cleaner.write(item.url)
                    copied = true
                }
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .onChange(of: item) { copied = false }
    }
}

private struct Row: View {
    @Environment(Cleaner.self) private var cleaner
    let item: Cleaned
    @ViewState private var hover = false

    var body: some View {
        Button { cleaner.write(item.url) } label: {
            HStack(spacing: 8) {
                Text(split(item.url).host).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Spacer(minLength: 8)
                Text(item.removed.map(\.key).joined(separator: " · ")).strikethrough()
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.red.opacity(0.75)).lineLimit(1).truncationMode(.tail)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(hover ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Copy the clean link")
    }
}

private struct Chips: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(keys.prefix(3), id: \.self) { key in
                Text(key).strikethrough()
                    .font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(.red)
                    .lineLimit(1)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(.red.opacity(0.12), in: .capsule)
            }
            if keys.count > 3 {
                Text("+\(keys.count - 3)").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
        }
    }
}

private struct Empty: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "link").font(.system(size: 18, weight: .medium)).foregroundStyle(.secondary)
                .frame(width: 40, height: 40).background(.quaternary, in: .circle)
                .padding(.bottom, 4)
            Text("Copy a link.").font(.system(size: 13, weight: .semibold))
            Text("The trackers go, the link stays.").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .card()
    }
}

/// "www.shop.example/c/laptops?sort=asc" → ("shop.example", "/c/laptops?sort=asc"), for display only.
private func split(_ url: String) -> (host: String, rest: String) {
    let noScheme = url.firstRange(of: "://").map { String(url[$0.upperBound...]) } ?? url
    let end = noScheme.firstIndex { "/?#".contains($0) } ?? noScheme.endIndex
    var host = String(noScheme[..<end])
    if host.hasPrefix("www.") { host.removeFirst(4) }
    return (host, String(noScheme[end...]))
}

extension View {
    /// A rounded card with a quiet fill. Not glass: the menu bar panel is already glass on macOS 26+,
    /// and glass inside glass turns muddy.
    func card() -> some View {
        background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
    }
}

/// The green of the app icon.
let accent = Color(red: 0.07, green: 0.71, blue: 0.54)
