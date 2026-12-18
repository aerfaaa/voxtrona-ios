import Foundation
import Observation

@Observable
final class PlayerViewModel {
    let tracks: [Track] = [
        Track(title: "Midnight City", artist: "M83", album: "Hurry Up, We're Dreaming", duration: 244),
        Track(title: "After Dark", artist: "Mr.Kitty", album: "Time", duration: 257),
        Track(title: "The Less I Know the Better", artist: "Tame Impala", album: "Currents", duration: 216),
        Track(title: "Sunset Lover", artist: "Petit Biscuit", album: "Presence", duration: 237)
    ]

    var currentIndex = 0
    var isPlaying = false
    var progress: Double = 0

    var currentTrack: Track {
        tracks[currentIndex]
    }

    func togglePlayback() {
        isPlaying.toggle()
    }

    func skipForward() {
        currentIndex = (currentIndex + 1) % tracks.count
        progress = 0
    }

    func skipBackward() {
        currentIndex = (currentIndex - 1 + tracks.count) % tracks.count
        progress = 0
    }

    func select(_ track: Track) {
        guard let index = tracks.firstIndex(of: track) else { return }
        currentIndex = index
        progress = 0
        isPlaying = true
    }
}
