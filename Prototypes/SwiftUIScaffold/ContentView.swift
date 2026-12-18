import SwiftUI

struct ContentView: View {
    @State private var player = PlayerViewModel()

    var body: some View {
        TabView {
            NavigationStack {
                HomeView(player: player)
            }
            .tabItem {
                Label("Listen", systemImage: "waveform")
            }

            NavigationStack {
                LibraryView(player: player)
            }
            .tabItem {
                Label("Library", systemImage: "square.stack")
            }

            NavigationStack {
                SoundView()
            }
            .tabItem {
                Label("Sound", systemImage: "slider.horizontal.3")
            }
        }
        .tint(.white)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MiniPlayerView(player: player)
        }
    }
}

private struct HomeView: View {
    @Bindable var player: PlayerViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("YOUR MUSIC")
                        .font(.caption.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(.secondary)
                    Text("Listen now")
                        .font(.largeTitle.bold())
                }

                Button {
                    player.select(player.tracks[0])
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        RoundedRectangle(cornerRadius: 28)
                            .fill(
                                LinearGradient(
                                    colors: [.indigo, .purple, .pink.opacity(0.8)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        VStack(alignment: .leading, spacing: 8) {
                            Text("PICK UP WHERE YOU LEFT OFF")
                                .font(.caption.weight(.bold))
                                .tracking(1.3)
                                .foregroundStyle(.white.opacity(0.75))
                            Text("Your soundtrack.")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                            Text("Tap to start listening")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .foregroundStyle(.white)
                        .padding(24)
                    }
                    .frame(height: 190)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Recently played")
                            .font(.title2.bold())
                        Spacer()
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(player.tracks) { track in
                        Button {
                            player.select(track)
                        } label: {
                            TrackRow(track: track, isCurrent: track == player.currentTrack)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct LibraryView: View {
    @Bindable var player: PlayerViewModel

    var body: some View {
        List {
            Section("Your collection") {
                Label("Songs", systemImage: "music.note")
                Label("Albums", systemImage: "square.stack")
                Label("Artists", systemImage: "person.2")
                Label("Playlists", systemImage: "music.note.list")
            }

            Section("Tracks") {
                ForEach(player.tracks) { track in
                    Button {
                        player.select(track)
                    } label: {
                        TrackRow(track: track, isCurrent: track == player.currentTrack)
                    }
                    .listRowBackground(Color.clear)
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Library")
    }
}

private struct SoundView: View {
    @State private var gains = Array(repeating: 0.0, count: 10)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Sound")
                    .font(.largeTitle.bold())

                Text("EQUALIZER")
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(.secondary)

                HStack(alignment: .center, spacing: 0) {
                    ForEach(gains.indices, id: \.self) { index in
                        VStack(spacing: 10) {
                            Slider(value: $gains[index], in: -12...12)
                                .rotationEffect(.degrees(-90))
                                .frame(width: 110, height: 28)
                            Text(["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"][index])
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 150)

                Text("Equalizer controls are currently a visual prototype. Audio processing comes in a later milestone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .navigationTitle("Sound")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct TrackRow: View {
    let track: Track
    let isCurrent: Bool

    var body: some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 10)
                .fill(
                    LinearGradient(
                        colors: [.blue.opacity(0.8), .purple.opacity(0.8)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 52, height: 52)
                .overlay {
                    Image(systemName: "music.note")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.9))
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isCurrent ? .cyan : .primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(track.durationLabel)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

private struct MiniPlayerView: View {
    @Bindable var player: PlayerViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [.indigo, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 42, height: 42)
                    .overlay {
                        Image(systemName: "waveform")
                            .foregroundStyle(.white)
                    }

                VStack(alignment: .leading, spacing: 3) {
                    Text(player.currentTrack.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(player.currentTrack.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    player.togglePlayback()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)

                Button {
                    player.skipForward()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.title3)
                        .frame(width: 30, height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.secondary.opacity(0.2))
                    Rectangle().fill(.white.opacity(0.8)).frame(width: proxy.size.width * player.progress)
                }
            }
            .frame(height: 2)
        }
        .background(.ultraThinMaterial)
    }
}
