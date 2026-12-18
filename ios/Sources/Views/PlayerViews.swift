import SwiftUI
import SwiftData
import AVFoundation
import PhotosUI
import MediaPlayer
import CoreImage
import CoreImage.CIFilterBuiltins
#if canImport(Translation)
import Translation
#endif

struct NowPlayingView: View {
    @EnvironmentObject var player: Player
    @Environment(\.dismiss) private var dismiss
    @State private var scrubbing = false
    @State private var scrub = 0.0
    @State private var panel: String?
    @AppStorage("playerStyle") private var style = "Artwork"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    if let song = player.current {
                        VStack(spacing: 18) {
                            if style != "Minimal" {
                                Artwork(data: song.artwork)
                                    .frame(width: min(geo.size.width - 40, 340), height: min(geo.size.width - 40, 340))
                                    .gesture(DragGesture(minimumDistance: 40).onEnded { value in
                                        if value.translation.width < -50 { player.next() }
                                        if value.translation.width > 50 { player.previous() }
                                    })
                                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: song.id)
                            }
                            VStack {
                                Text(song.title).font(.title.bold()).multilineTextAlignment(.center)
                                Text(song.artist).font(.title3).foregroundStyle(.secondary)
                                Text(song.album).font(.caption).foregroundStyle(.secondary)
                            }
                            Slider(value: Binding(get: { scrubbing ? scrub : player.position }, set: { scrub = $0 }),
                                   in: 0...max(1, song.duration)) { editing in
                                scrubbing = editing
                                if !editing { player.seek(scrub) }
                            }.accessibilityLabel("Playback position")
                            HStack {
                                Text(timeLabel(scrubbing ? scrub : player.position))
                                Spacer()
                                Text(timeLabel(song.duration))
                            }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            HStack(spacing: 24) {
                                Button { player.setShuffle(!player.shuffle) } label: {
                                    Image(systemName: "shuffle").foregroundStyle(player.shuffle ? Color.accentColor : .secondary)
                                }.accessibilityLabel("Shuffle")
                                Button { player.previous() } label: { Image(systemName: "backward.end.fill") }.accessibilityLabel("Previous")
                                Button { player.toggle() } label: {
                                    Image(systemName: player.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 58))
                                }.accessibilityLabel(player.playing ? "Pause" : "Play")
                                Button { player.next() } label: { Image(systemName: "forward.end.fill") }.accessibilityLabel("Next")
                                Button {
                                    let modes = RepeatMode.allCases
                                    player.repeatMode = modes[(modes.firstIndex(of: player.repeatMode)! + 1) % modes.count]
                                } label: {
                                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                                        .foregroundStyle(player.repeatMode == .off ? Color.secondary : .accentColor)
                                }.accessibilityLabel("Repeat \(player.repeatMode.rawValue)")
                            }.font(.title2).buttonStyle(.plain)
                            HStack(spacing: 24) {
                                Button { song.favourite.toggle() } label: {
                                    Image(systemName: song.favourite ? "heart.fill" : "heart")
                                }.accessibilityLabel("Favourite")
                                Button("Queue", systemImage: "list.bullet") { panel = "Queue" }.labelStyle(.iconOnly)
                                Button("Lyrics", systemImage: "text.quote") { panel = "Lyrics" }.labelStyle(.iconOnly)
                                Button("Share", systemImage: "square.and.arrow.up") { panel = "Share" }.labelStyle(.iconOnly)
                            }.font(.title3).buttonStyle(.borderless)
                            SystemVolumeControl().frame(height: 30)
                        }.padding(20).frame(maxWidth: .infinity)
                    }
                }
                .background {
                    LinearGradient(colors: [(style == "Artwork" ? ArtworkPalette.color(player.current?.artwork) : .indigo).opacity(style == "Minimal" ? 0.08 : 0.55), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .navigationTitle("Now playing").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } } }
            .sheet(item: Binding<Panel?>(
                get: { panel.flatMap { Panel(rawValue: $0) } },
                set: { panel = $0?.rawValue }
            )) { item in
                NavigationStack {
                    switch item {
                    case .Queue: QueueView()
                    case .Lyrics: if let song = player.current { LyricsView(song: song) }
                    case .Share: if let song = player.current { ShareStudio(song: song) }
                    }
                }
            }
        }
    }
    enum Panel: String, Identifiable { case Queue, Lyrics, Share; var id: String { rawValue } }
}

struct SystemVolumeControl: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView { MPVolumeView(frame: .zero) }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

enum ArtworkPalette {
    private static let cache = NSCache<NSData, UIColor>()
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])
    static func color(_ data: Data?) -> Color {
        guard let data else { return .indigo }
        let key = data as NSData
        if let cached = cache.object(forKey: key) { return Color(uiColor: cached) }
        guard let image = CIImage(data: data), let filter = CIFilter(name: "CIAreaAverage") else { return .indigo }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: image.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return .indigo }
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        let color = UIColor(red: CGFloat(pixel[0])/255, green: CGFloat(pixel[1])/255, blue: CGFloat(pixel[2])/255, alpha: 1)
        cache.setObject(color, forKey: key)
        return Color(uiColor: color)
    }
}

func timeLabel(_ seconds: Double) -> String {
    let value = seconds.isFinite ? max(0, Int(seconds)) : 0
    return String(format: "%d:%02d", value / 60, value % 60)
}

struct QueueView: View {
    @EnvironmentObject var player: Player
    var body: some View {
        let upcoming = player.queue.upcoming
        List {
            if let song = player.current { Section("Playing") { Text(song.title) } }
            Section("Up next") {
                if upcoming.isEmpty { Text("Queue is empty").foregroundStyle(.secondary) }
                ForEach(upcoming) { entry in
                    if let song = player.find(entry.songID) { Text(song.title) }
                    else { Text("Unavailable track") }
                }
                .onMove { offsets, destination in
                    player.moveQueue(snapshot: upcoming.map(\.id), from: offsets, to: destination)
                }
                .onDelete { offsets in
                    let ids = Set(offsets.compactMap { upcoming.indices.contains($0) ? upcoming[$0].id : nil })
                    player.removeQueue(ids)
                }
            }
            Button("Clear upcoming", role: .destructive) { player.clearUpcoming() }
        }.navigationTitle("Queue").toolbar { EditButton() }
    }
}

struct LyricsView: View {
    @Bindable var song: Song
    @EnvironmentObject var player: Player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing = false
    @State private var importing = false
    @State private var draft = ""
    @State private var romanized = false
    @State private var translating = false
    var lines: [LyricLine] { LRC.parse(song.lyrics) }
    var body: some View {
        VStack {
            if editing {
                TextEditor(text: $draft).padding()
                Button("Save lyrics") { song.lyrics = draft; editing = false }
            } else if song.lyrics.isEmpty {
                ContentUnavailableView("No lyrics yet", systemImage: "text.quote",
                                       description: Text("Import an LRC file or enter lyrics manually."))
            } else if lines.isEmpty {
                ScrollView { Text(song.lyrics).frame(maxWidth: .infinity, alignment: .leading).padding() }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(lines.indices, id: \.self) { i in
                                Button { player.seek(max(0, lines[i].time + song.lyricOffset)) } label: {
                                    Text(lines[i].text).font(.title3.bold())
                                        .foregroundStyle(activeIndex == i ? Color.accentColor : Color.secondary)
                                }.id(i)
                            }
                        }.padding()
                    }
                    .onChange(of: activeIndex) { _, index in
                        if let index { withAnimation(reduceMotion ? nil : .easeInOut) { proxy.scrollTo(index, anchor: .center) } }
                    }
                }
            }
            Stepper("Timing offset \(song.lyricOffset, specifier: "%.1f") s", value: $song.lyricOffset, in: -30...30, step: 0.1)
                .padding()
        }
        .navigationTitle("Lyrics")
        .toolbar {
            Menu("Actions") {
                Button("Edit lyrics") { draft = song.lyrics; editing = true }
                Button("Import LRC") { importing = true }
                if !song.lyrics.isEmpty {
                    Button("Romanize text") { romanized = true }
                    #if canImport(Translation)
                    if #available(iOS 18.0, *) { Button("Translate") { translating = true } }
                    #endif
                }
                if !song.lyrics.isEmpty { ShareLink(item: song.lyrics) { Text("Share lyrics") } }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .data]) { result in
            if let url = try? result.get() {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) { song.lyrics = text }
                else { player.error = "Unable to read lyrics as UTF-8." }
            }
        }
        .sheet(isPresented: $romanized) {
            NavigationStack {
                ScrollView {
                    Text(song.lyrics.applyingTransform(.toLatin, reverse: false) ?? song.lyrics)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                }.navigationTitle("Romanized lyrics")
                    .toolbar { Button("Done") { romanized = false } }
            }
        }
        #if canImport(Translation)
        .sheet(isPresented: $translating) {
            if #available(iOS 18.0, *) { TranslationView(text: song.lyrics) }
        }
        #endif
    }
    var activeIndex: Int? { lines.lastIndex { $0.time + song.lyricOffset <= player.position } }
}

#if canImport(Translation)
@available(iOS 18.0, *)
struct TranslationView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss
    @State private var target = "en"
    @State private var configuration: TranslationSession.Configuration?
    @State private var translated = ""
    @State private var message: String?
    private let languages = ["en", "es", "fr", "de", "hi", "ja", "ko", "zh"]
    var body: some View {
        NavigationStack {
            Form {
                Picker("Translate to", selection: $target) {
                    ForEach(languages, id: \.self) { code in
                        Text(Locale.current.localizedString(forLanguageCode: code) ?? code).tag(code)
                    }
                }
                Button("Translate using Apple Translation") {
                    configuration = .init(source: nil, target: Locale.Language(identifier: target))
                }
                if let message { Text(message).foregroundStyle(.secondary) }
                if !translated.isEmpty { Text(translated).textSelection(.enabled) }
            }
            .navigationTitle("Translation")
            .toolbar { Button("Done") { dismiss() } }
            .translationTask(configuration) { session in
                do { translated = try await session.translate(text).targetText; message = nil }
                catch { message = error.localizedDescription }
            }
        }
    }
}
#endif

struct LyricLine { let time: Double; let text: String }
enum LRC {
    static func parse(_ text: String) -> [LyricLine] {
        let pattern = try? NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{2}(?:\.\d{1,3})?)\]"#)
        var result: [LyricLine] = []
        for line in text.components(separatedBy: .newlines) {
            let ns = line as NSString
            let matches = pattern?.matches(in: line, range: NSRange(location: 0, length: ns.length)) ?? []
            let end = matches.last.map { NSMaxRange($0.range) } ?? 0
            let words = ns.substring(from: end).trimmingCharacters(in: .whitespaces)
            for match in matches {
                let minutes = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2))) ?? 0
                result.append(LyricLine(time: minutes * 60 + seconds, text: words))
            }
        }
        return result.sorted { $0.time < $1.time }
    }
}
