import SwiftUI
import Photos

struct ShareStudio: View {
    let song: Song
    @State private var style = "Now playing"
    @State private var ratio = "Square"
    @State private var light = false
    @State private var image: UIImage?
    @State private var notice: String?
    private var size: CGSize { ratio == "Story" ? CGSize(width: 360, height: 640) : ratio == "Wide" ? CGSize(width: 480, height: 270) : CGSize(width: 360, height: 360) }
    var card: some View {
        ZStack {
            LinearGradient(colors: light ? [.white, .mint.opacity(0.5)] : [ArtworkPalette.color(song.artwork), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 10) {
                if style == "Lyric", !song.lyrics.isEmpty {
                    Text(song.lyrics.components(separatedBy: .newlines).first ?? "").font(.title.bold()).lineLimit(3)
                } else if style == "Vinyl" {
                    ZStack {
                        Circle().fill(.black)
                        ForEach(0..<8) { i in Circle().stroke(.white.opacity(0.1)).padding(CGFloat(i) * 5 + 4) }
                        Artwork(data: song.artwork).clipShape(Circle()).padding(34)
                    }.frame(width: 130, height: 130)
                } else {
                    Artwork(data: song.artwork).frame(width: style == "Poster" ? 150 : 115, height: style == "Poster" ? 150 : 115)
                }
                Text(song.title).font(.title.bold()).lineLimit(2)
                Text(song.artist).font(.subheadline).lineLimit(1)
                if style == "Now playing" { Text(song.album).font(.caption) }
            }.padding(16).foregroundStyle(light ? Color.black : Color.white)
        }.frame(width: size.width, height: size.height).clipped()
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                card.scaleEffect(0.65).frame(width: size.width * 0.65, height: size.height * 0.65)
                Picker("Card", selection: $style) {
                    ForEach(["Now playing", "Artwork", "Poster", "Lyric", "Vinyl"], id: \.self) { Text($0) }
                }.pickerStyle(.menu)
                Picker("Aspect ratio", selection: $ratio) {
                    ForEach(["Square", "Story", "Wide"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                Toggle("Light design", isOn: $light)
                Button("Render card") { render() }
                if let image {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview(song.title, image: Image(uiImage: image)))
                    Button("Save to Photos") { save(image) }
                }
            }.padding()
        }
        .navigationTitle("Share studio")
        .onChange(of: style) { _, _ in image = nil }
        .onChange(of: ratio) { _, _ in image = nil }
        .onChange(of: light) { _, _ in image = nil }
        .alert("Photos", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK") { notice = nil }
        } message: { Text(notice ?? "") }
    }
    @MainActor private func render() {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        image = renderer.uiImage
    }
    private func save(_ image: UIImage) {
        Task { @MainActor in
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
                notice = "Allow adding photos in Settings to save cards."
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                notice = "Card saved."
            } catch { notice = error.localizedDescription }
        }
    }
}
