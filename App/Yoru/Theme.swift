import SwiftUI
import UIKit

enum YoruTheme {
    static var developer: Bool { UserDefaults.standard.bool(forKey: "yoru.developer.enabled") }
    static func extra(_ key: String) -> Bool { developer && (UserDefaults.standard.string(forKey: "yoru.developer.extras") ?? "").split(separator: ",").contains(Substring(key)) }
    static var ink: Color { extra("quiet") ? .black : Color(red: 0.025, green: 0.025, blue: 0.055) }
    static var violet: Color {
        guard developer else { return Color(red: 0.76, green: 0.68, blue: 1) }
        switch UserDefaults.standard.string(forKey: "yoru.developer.theme") {
        case "ocean": return .cyan
        case "rose": return .pink
        case "amber": return .orange
        default: return Color(red: 0.76, green: 0.68, blue: 1)
        }
    }
    static let mint = Color(red: 0.65, green: 0.98, blue: 0.85)
    static let muted = Color(red: 0.59, green: 0.59, blue: 0.68)
}

struct NightBackground: View {
    @AppStorage("yoru.developer.extras") private var extras = ""
    @AppStorage("yoru.developer.theme") private var theme = "default"
    var body: some View {
        ZStack {
            YoruTheme.ink
            if !YoruTheme.extra("quiet") {
            RadialGradient(colors: [Color.purple.opacity(0.20), .clear], center: .topTrailing, startRadius: 10, endRadius: 450)
            RadialGradient(colors: [Color.teal.opacity(0.10), .clear], center: .bottomLeading, startRadius: 20, endRadius: 450)
            }
            if YoruTheme.extra("stars") {
                GeometryReader { geo in
                    ForEach(0..<35, id: \.self) { i in
                        Circle().fill(.white.opacity(0.15 + Double(i % 3) * 0.1)).frame(width: 2, height: 2)
                            .position(x: CGFloat((i * 97) % 997) / 997 * geo.size.width, y: CGFloat((i * 173) % 991) / 991 * geo.size.height)
                    }
                }
            }
            if YoruTheme.extra("warm") { Color.orange.opacity(0.04) }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}

struct Eyebrow: View {
    var text: String
    var color: Color = YoruTheme.violet
    var body: some View { Text(text.uppercased()).font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(2.3).foregroundStyle(color) }
}

struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: YoruTheme.extra("badge") ? "moon.stars.fill" : "moon.fill").font(.system(size: 18)).foregroundStyle(YoruTheme.violet)
                    Text("yoru").font(.system(size: 26, weight: .semibold, design: .rounded)).tracking(-1.3)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("夜 / ANIME JOURNAL").font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(1.2).foregroundStyle(YoruTheme.muted)
                    Text("made by: v0rx").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(YoruTheme.mint)
                }
            }.padding(.bottom, 16)
            if YoruTheme.extra("clock") { TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(context.date.formatted(.dateTime.hour().minute().second())).font(.caption.monospaced()).foregroundStyle(YoruTheme.mint)
            } }
            if YoruTheme.extra("greeting") { Text("Welcome back, v0rx.").font(.subheadline).foregroundStyle(YoruTheme.mint) }
            Eyebrow(text: eyebrow)
            Text(title).font(.system(size: 42, weight: .semibold, design: YoruTheme.extra("serif") ? .serif : .rounded)).tracking(YoruTheme.extra("wide") ? 0 : -2).fixedSize(horizontal: false, vertical: true)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(YoruTheme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Poster: View {
    let anime: Anime
    var body: some View {
        GeometryReader { geometry in
            PosterArtwork(primary: anime.posterURL, fallback: anime.fallbackPosterURL)
                .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                .saturation(YoruTheme.extra("mono") ? 0 : 1)
                .clipShape(RoundedRectangle(cornerRadius: YoruTheme.extra("round") ? 24 : 0))
                .overlay { if YoruTheme.extra("borders") { RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.3), lineWidth: 1) } }
        }.accessibilityHidden(true)
    }
}

private struct PosterArtwork: View {
    let primary: URL?
    let fallback: URL?
    @State private var started = Date()
    @State private var loadTime: Double?
    var body: some View {
        AsyncImage(url: primary) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill().onAppear { loadTime = Date().timeIntervalSince(started) }
            } else if phase.error != nil, let fallback, fallback != primary {
                AsyncImage(url: fallback) { fallbackPhase in
                    if let image = fallbackPhase.image { image.resizable().scaledToFill() }
                    else { placeholder }
                }
            } else {
                placeholder
            }
        }.onChange(of: primary) { _, _ in started = Date(); loadTime = nil }
            .overlay(alignment: .topLeading) {
                if YoruTheme.developer, UserDefaults.standard.bool(forKey: "yoru.developer.performance"), let loadTime {
                    Text(String(format: "%.0f ms", loadTime * 1000)).font(.system(size: 9, design: .monospaced))
                        .padding(4).background(.black.opacity(0.8)).foregroundStyle(.green)
                }
            }
    }
    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [.indigo.opacity(0.65), .purple.opacity(0.25), YoruTheme.ink], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "moon.stars").font(.system(size: 35, weight: .ultraLight)).foregroundStyle(.white.opacity(0.35))
        }
    }
}

struct StatusPill: View {
    var title: String
    var live = false
    var body: some View {
        HStack(spacing: 6) {
            if live { Circle().fill(YoruTheme.mint).frame(width: 5, height: 5) }
            Text(title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }.padding(.horizontal, 11).padding(.vertical, 8)
            .glassEffect(YoruTheme.developer && UserDefaults.standard.object(forKey: "yoru.developer.glass") as? Bool == false ? .clear : .regular, in: .capsule)
    }
}

struct SectionHeading: View {
    var title: String
    var trailing: String = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 23, weight: .semibold, design: .rounded)).tracking(-0.7)
            Spacer()
            Text(trailing).font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundStyle(YoruTheme.muted)
        }
    }
}

struct AnimeCard: View {
    var anime: Anime
    var library: Library
    var open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ZStack(alignment: .topTrailing) {
                Button(action: open) {
                    Poster(anime: anime).frame(height: YoruTheme.extra("compact") ? 175 : 222).clipShape(RoundedRectangle(cornerRadius: 22))
                        .overlay(alignment: .bottomLeading) {
                            if let score = anime.score, score > 0 {
                                Label(score.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                                    .font(.system(size: 10, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 7)
                                    .background(.black.opacity(0.65), in: Capsule()).padding(10)
                            }
                        }
                }.buttonStyle(.plain).accessibilityLabel("Details for \(anime.displayTitle)")
                Button { withAnimation(.snappy) { library.toggle(anime) } } label: {
                    Image(systemName: library.isSaved(anime) ? "bookmark.fill" : "plus").font(.system(size: 12, weight: .semibold)).frame(width: 32, height: 32)
                }.buttonStyle(.glass).buttonBorderShape(.circle).padding(10)
                    .accessibilityLabel(library.isSaved(anime) ? "Unsave \(anime.displayTitle)" : "Save \(anime.displayTitle)")
            }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(anime.displayTitle).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(2).frame(height: 36, alignment: .top)
                    Text("\(anime.type ?? "Anime") · \(anime.episodeLabel)").font(.system(size: 10)).foregroundStyle(YoruTheme.muted).lineLimit(1)
                    if let provider = anime.safeStreaming.first {
                        Text(provider.name + (anime.safeStreaming.count > 1 ? " +\(anime.safeStreaming.count - 1)" : ""))
                            .font(.system(size: 9, weight: .medium)).foregroundStyle(YoruTheme.violet).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
        }
    }
}

struct AnimeRow: View {
    var anime: Anime
    var library: Library
    var showProgress = false
    var open: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            Button(action: open) { Poster(anime: anime).frame(width: 70, height: 100).clipShape(RoundedRectangle(cornerRadius: 14)) }.buttonStyle(.plain)
            Button(action: open) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(anime.displayTitle).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).lineLimit(2)
                    Text(showProgress ? "\(library.watched(anime)) / \(anime.episodes.map(String.init) ?? "?") episodes" : anime.statusLabel)
                        .font(.system(size: 11)).foregroundStyle(YoruTheme.muted)
                    if showProgress, let count = anime.episodes, count > 0 {
                        ProgressView(value: Double(library.watched(anime)), total: Double(count)).tint(YoruTheme.violet)
                    } else if let broadcast = anime.broadcast, anime.airing == true {
                        Text(broadcast.string ?? broadcast.shortTime).font(.system(size: 10, design: .monospaced)).foregroundStyle(YoruTheme.violet).lineLimit(1)
                    }
                    if !showProgress, !anime.safeStreaming.isEmpty {
                        Text(anime.safeStreaming.prefix(2).map(\.name).joined(separator: " · ")).font(.system(size: 10, weight: .medium)).foregroundStyle(YoruTheme.violet).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            Button {
                if showProgress { library.log(anime) } else { library.toggle(anime) }
            } label: {
                Image(systemName: showProgress ? "checkmark" : library.isSaved(anime) ? "bookmark.fill" : "plus")
                    .frame(width: 35, height: 35)
            }.buttonStyle(.glass).buttonBorderShape(.circle)
                .disabled(showProgress && anime.episodes.map { library.watched(anime) >= $0 } == true)
                .accessibilityLabel(showProgress ? "Log episode of \(anime.displayTitle)" : "Toggle saved \(anime.displayTitle)")
        }.padding(14).background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 23))
    }
}

struct CatalogStatus: View {
    var store: CatalogStore
    var retry: () async -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let error = store.error {
                Label(store.items.isEmpty ? "Couldn’t load anime" : "Some titles couldn’t load", systemImage: "wifi.exclamationmark").font(.system(size: 15, weight: .semibold))
                Text(error).font(.system(size: 12)).foregroundStyle(YoruTheme.muted)
                Button("Try again") { Task { await retry() } }.buttonStyle(.glass)
            }
            if store.isStale {
                Label("Offline · showing cached listings", systemImage: "clock.arrow.circlepath").font(.system(size: 12)).foregroundStyle(YoruTheme.violet)
            }
            if store.isLoading {
                HStack(spacing: 10) { ProgressView().controlSize(.small); Text(store.items.isEmpty ? "Finding your next story…" : "\(store.items.count) titles · fetching more…").font(.system(size: 12)).foregroundStyle(YoruTheme.muted) }.frame(maxWidth: .infinity).padding(.vertical, 20)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SourceFooter: View {
    var date: Date?
    var body: some View {
        VStack(spacing: 8) {
            Link("Catalog & streaming links · Kitsu ↗", destination: URL(string: "https://kitsu.app")!)
            if let date { Text("Retrieved \(date.formatted(date: .abbreviated, time: .shortened))") }
        }.font(.system(size: 10)).foregroundStyle(YoruTheme.muted).frame(maxWidth: .infinity).padding(.vertical, 24)
    }
}

@MainActor private final class DeveloperFrameMeter: NSObject, ObservableObject {
    @Published var fps = 0
    @Published var memory = 0
    private var link: CADisplayLink?
    private var start: CFTimeInterval = 0
    private var frames = 0
    func begin() {
        guard link == nil else { return }
        let value = CADisplayLink(target: self, selector: #selector(tick))
        value.add(to: .main, forMode: .common); link = value
    }
    func stop() { link?.invalidate(); link = nil; start = 0; frames = 0 }
    @objc private func tick(_ display: CADisplayLink) {
        if start == 0 { start = display.timestamp }
        frames += 1
        let elapsed = display.timestamp - start
        guard elapsed >= 1 else { return }
        fps = Int(Double(frames) / elapsed); frames = 0; start = display.timestamp
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        if status == KERN_SUCCESS { memory = Int(info.resident_size / 1_048_576) }
    }
}
struct DeveloperPerformanceOverlay: View {
    @AppStorage("yoru.developer.performance") private var show = false
    @AppStorage("yoru.developer.offline") private var offline = false
    @AppStorage("yoru.developer.enabled") private var enabled = false
    @Environment(\.scenePhase) private var phase
    @StateObject private var meter = DeveloperFrameMeter()
    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if enabled && offline { Text("Offline preview").font(.caption2).padding(6).background(.black.opacity(0.8), in: Capsule()).foregroundStyle(.orange) }
            if show && enabled && phase == .active {
                Text("\(meter.fps) FPS · \(meter.memory) MB").font(.system(size: 10, design: .monospaced))
                    .padding(8).background(.black.opacity(0.8), in: Capsule()).foregroundStyle(.green)
            }
        }.allowsHitTesting(false).task(id: "\(show)-\(enabled)-\(phase)") {
            meter.stop()
            if show && enabled && phase == .active { meter.begin() }
        }.onDisappear { meter.stop() }
    }
}
