import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let playing: Bool
    var artwork: Data? = nil
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, title: "Auralis", artist: "Your music", playing: false) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(read()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .never))
    }
    private func read() -> Entry {
        let defaults = UserDefaults(suiteName: "group.com.aerfaaa.voxtrona")
        return Entry(date: .now, title: defaults?.string(forKey: "widgetTitle") ?? "Auralis",
                     artist: defaults?.string(forKey: "widgetArtist") ?? "Open the player",
                     playing: defaults?.bool(forKey: "widgetPlaying") ?? false,
                     artwork: defaults?.data(forKey: "widgetArtwork"))
    }
}
struct WidgetContent: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if family != .accessoryRectangular {
                if let data = entry.artwork, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().frame(height: 36).clipShape(RoundedRectangle(cornerRadius: 5))
                } else { Image(systemName: "waveform").foregroundStyle(.mint) }
            }
            Text(entry.title).font(.headline).lineLimit(1)
            Text(entry.artist).font(.caption).lineLimit(1)
            if family == .systemMedium {
                HStack {
                    Link(destination: URL(string: "auralis://toggle")!) {
                        Image(systemName: entry.playing ? "pause.fill" : "play.fill")
                    }.accessibilityLabel("Toggle playback")
                    Spacer()
                    Link(destination: URL(string: "auralis://next")!) { Image(systemName: "forward.end.fill") }
                }.font(.title2)
            }
        }
        .containerBackground(for: .widget) { LinearGradient(colors: [.indigo, .black], startPoint: .topLeading, endPoint: .bottomTrailing) }
        .widgetURL(URL(string: "auralis://toggle"))
    }
}
@main struct AuralisWidget: Widget {
    let kind = "AuralisWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { WidgetContent(entry: $0) }
            .configurationDisplayName("Auralis player")
            .description("Shows the current track. Controls open Auralis.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
