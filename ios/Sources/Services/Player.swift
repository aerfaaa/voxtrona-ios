import Foundation
import SwiftUI
import AVFoundation
import MediaPlayer
import SwiftData
import Combine
import WidgetKit
import UIKit

@MainActor final class Player: ObservableObject {
    static weak var active: Player?
    @Published private(set) var current: Song?
    @Published private(set) var playing = false
    @Published private(set) var position: Double = 0
    @Published private(set) var queue = QueueOrder()
    @Published private(set) var shuffle = false
    @Published var repeatMode: RepeatMode = .off { didSet { invalidatePrepared(); savePosition() } }
    @Published var sound: SoundSettings {
        didSet {
            if oldValue.crossfade != sound.crossfade { invalidatePrepared() }
            if let data = try? JSONEncoder().encode(sound) { UserDefaults.standard.set(data, forKey: "sound") }
            audio.configure(sound)
            if oldValue.spatial != sound.spatial {
                invalidatePrepared()
                let wasPlaying = playing
                let savedPosition = position
                audio.setSpatialRoute(sound.spatial)
                if let current {
                    do { try audio.load(current.url, at: savedPosition, autoplay: wasPlaying) }
                    catch { playing = false; self.error = error.localizedDescription }
                }
            }
        }
    }
    @Published var error: String?
    @Published var sleepDeadline: Date?
    let context: ModelContext
    private let audio = AudioEngine()
    private var timer: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var listen: Listen?
    private var lastSave = 0.0
    private var resumeAfterInterruption = false
    private var originalOrder: [UUID] = []
    private var prepared: (id: UUID, order: QueueOrder)?
    private var deferredTransition: UUID?

    init(context: ModelContext) {
        self.context = context
        if let data = UserDefaults.standard.data(forKey: "sound"),
           let saved = try? JSONDecoder().decode(SoundSettings.self, from: data) { sound = saved }
        else { sound = SoundSettings() }
        shuffle = UserDefaults.standard.bool(forKey: "playbackShuffle")
        if let mode = UserDefaults.standard.string(forKey: "playbackRepeat").flatMap(RepeatMode.init(rawValue:)) {
            repeatMode = mode
        }
        Self.active = self
        audio.configure(sound)
        audio.setSpatialRoute(sound.spatial)
        setupSystem()
        if let data = UserDefaults.standard.data(forKey: "playbackSnapshot"),
           let saved = try? JSONDecoder().decode(PlaybackSnapshot.self, from: data),
           let songs = try? context.fetch(FetchDescriptor<Song>()),
           let restored = saved.restored(available: Set(songs.map(\.id)), duration: { id in songs.first { $0.id == id }?.duration }),
           let id = restored.queue.current?.songID, let song = find(id) {
            queue = restored.queue
            shuffle = restored.shuffle
            repeatMode = restored.repeatMode
            originalOrder = restored.originalOrder
            load(song, at: restored.position, autoplay: false)
        } else if UserDefaults.standard.data(forKey: "playbackSnapshot") == nil,
                  let id = UserDefaults.standard.string(forKey: "lastSong").flatMap(UUID.init(uuidString:)),
           let song = find(id) {
            let saved = (UserDefaults.standard.stringArray(forKey: "lastQueue") ?? []).compactMap(UUID.init(uuidString:)).filter { find($0) != nil }
            queue.replace(saved.contains(id) ? saved : [id], startingAt: id)
            originalOrder = queue.ids
            load(song, at: UserDefaults.standard.double(forKey: "lastPosition"), autoplay: false)
        }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self else { return }
                self.tick()
            }
        }
    }
    func find(_ id: UUID) -> Song? {
        let descriptor = FetchDescriptor<Song>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }
    func start(_ song: Song, from songs: [Song]) {
        var ids = songs.map(\.id)
        let original = ids
        if shuffle {
            if let index = ids.firstIndex(of: song.id) { ids.remove(at: index) }
            ids.shuffle()
            ids.insert(song.id, at: 0)
        }
        if !ids.contains(song.id) { ids.insert(song.id, at: 0) }
        var order = QueueOrder()
        order.replace(ids, startingAt: song.id)
        load(song, order: order, original: original, autoplay: true)
    }
    private func load(_ song: Song, at seconds: Double = 0, order: QueueOrder? = nil,
                      original: [UUID]? = nil, autoplay: Bool) {
        prepared = nil
        deferredTransition = nil
        do {
            try audio.load(song.url, at: seconds, autoplay: autoplay)
            finishListen()
            if let order { queue = order }
            if let original { originalOrder = original }
            current = song
            position = min(max(0, seconds), audio.duration)
            playing = autoplay
            lastTick = ProcessInfo.processInfo.systemUptime
            savePosition()
            publish()
        } catch {
            audio.stop()
            playing = false
            if let current { try? audio.load(current.url, at: position, autoplay: false) }
            publish()
            self.error = "Unable to play \(song.title). The file may be missing or unsupported. \(error.localizedDescription)"
        }
    }
    func toggle() {
        guard current != nil else { return }
        if playing { pause() }
        else {
            do {
                if position >= audio.duration - 0.1 { try audio.seek(0) }
                try audio.play()
                playing = true
                lastTick = ProcessInfo.processInfo.systemUptime
                publish()
            } catch { self.error = error.localizedDescription }
        }
    }
    func pause() {
        audio.pause()
        playing = false
        savePosition()
        publish()
    }
    func seek(_ seconds: Double) {
        do {
            prepared = nil
            try audio.seek(seconds)
            position = min(max(0, seconds), audio.duration)
            lastTick = ProcessInfo.processInfo.systemUptime
            savePosition()
            publish()
        } catch { self.error = error.localizedDescription }
    }
    func next() {
        var order = queue
        guard let id = order.next(repeatAll: repeatMode == .all), let song = find(id) else {
            pause()
            return
        }
        load(song, order: order, autoplay: true)
    }
    func previous() {
        if position > 3 { seek(0); return }
        var order = queue
        if let id = order.previous(), let song = find(id) {
            load(song, order: order, autoplay: true)
        } else { seek(0) }
    }
    func enqueue(_ song: Song, next: Bool) {
        invalidatePrepared()
        if queue.ids.isEmpty { start(song, from: [song]); return }
        queue.enqueue(song.id, next: next)
        savePosition()
    }
    func moveQueue(snapshot: [UUID], from: IndexSet, to: Int) {
        invalidatePrepared()
        queue.moveUpcoming(snapshot: snapshot, from: from, to: to)
        savePosition()
    }
    func removeQueue(_ entryIDs: Set<UUID>) {
        invalidatePrepared()
        queue.removeUpcoming(entryIDs)
        savePosition()
    }
    func clearUpcoming() {
        invalidatePrepared()
        queue.clearUpcoming()
        savePosition()
    }
    func setShuffle(_ enabled: Bool) {
        guard enabled != shuffle else { return }
        invalidatePrepared()
        shuffle = enabled
        queue.reorderUpcoming { tail in
            if enabled { return tail.shuffled() }
            return tail.enumerated().sorted {
                let a = originalOrder.firstIndex(of: $0.element.songID) ?? Int.max
                let b = originalOrder.firstIndex(of: $1.element.songID) ?? Int.max
                return a == b ? $0.offset < $1.offset : a < b
            }.map(\.element)
        }
        savePosition()
    }
    func willDelete(_ song: Song) {
        invalidatePrepared()
        if current?.id == song.id {
            audio.stop()
            playing = false
            finishListen()
            current = nil
            position = 0
            queue = QueueOrder()
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            UserDefaults.standard.removeObject(forKey: "lastSong")
            UserDefaults.standard.removeObject(forKey: "playbackSnapshot")
            UserDefaults.standard.removeObject(forKey: "lastQueue")
        } else {
            queue.removeSong(song.id)
            savePosition()
        }
    }
    func clearHistory() { listen = nil }
    private func invalidatePrepared() {
        deferredTransition = nil
        guard prepared != nil, let current else { return }
        prepared = nil
        do { try audio.load(current.url, at: position, autoplay: playing) }
        catch { playing = false; self.error = error.localizedDescription }
    }
    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = ListenPolicy.increment(elapsed: now - lastTick)
        lastTick = now
        guard playing, let song = current else { return }
        if let deadline = sleepDeadline, Date() >= deadline {
            sleepDeadline = nil
            pause()
            return
        }
        audio.updateFade()
        position = audio.position
        if listen == nil {
            let entry = Listen(song: song)
            context.insert(entry)
            listen = entry
        }
        if let listen {
            listen.seconds += elapsed
            if listen.seconds >= ListenPolicy.threshold(duration: song.duration) { listen.counted = true }
        }
        lastSave += elapsed
        if lastSave >= 5 {
            try? context.save()
            savePosition()
            publish()
            lastSave = 0
        }
        let remaining = max(0, audio.duration - position)
        var order = queue
        let candidate = repeatMode == .one ? song.id : order.next(repeatAll: repeatMode == .all)
        let fade = sound.crossfade
        let action = TransitionPolicy.endAction(ended: audio.ended, prepared: prepared != nil,
                                                repeatOne: repeatMode == .one, hasNext: candidate != nil)
        if action == .commitPrepared, let pending = prepared {
            prepared = nil
            guard let nextSong = find(pending.id) else {
                load(song, at: song.duration, autoplay: false)
                return
            }
            audio.commitPrepared()
            finishListen()
            queue = pending.order
            current = nextSong
            position = audio.position
            savePosition()
            publish()
            return
        }
        if fade == 0, prepared == nil, remaining < 2, remaining > 0,
           let id = candidate, let nextSong = find(id), audio.prepareNext(nextSong.url) {
            prepared = (id, order)
        }
        if prepared != nil { return }
        if action != .wait {
            if action == .repeatCurrent { load(song, autoplay: true) }
            else if action == .advance, let id = candidate, let nextSong = find(id) {
                load(nextSong, order: order, autoplay: true)
            } else {
                position = audio.duration
                pause()
            }
        } else if fade > 0, remaining <= fade * Double(sound.speed), repeatMode != .one, let id = candidate,
                  id != deferredTransition, let nextSong = find(id) {
            do {
                guard let seconds = TransitionPolicy.fadeDuration(requested: fade, remaining: remaining,
                    currentDuration: song.duration, nextDuration: nextSong.duration, speed: Double(sound.speed)) else { return }
                guard try audio.transition(to: nextSong.url, seconds: seconds) else {
                    deferredTransition = id
                    return
                }
                finishListen()
                queue = order
                current = nextSong
                position = 0
                savePosition()
                publish()
            } catch {
                // Keep the current track playing. The normal end-of-track load reports errors.
                deferredTransition = id
            }
        }
    }
    private func finishListen() {
        if let listen {
            if listen.seconds < 0.25 { context.delete(listen) }
            try? context.save()
        }
        listen = nil
    }
    private func savePosition() {
        UserDefaults.standard.set(shuffle, forKey: "playbackShuffle")
        UserDefaults.standard.set(repeatMode.rawValue, forKey: "playbackRepeat")
        if let current, let entry = queue.current, entry.songID == current.id {
            let snapshot = PlaybackSnapshot(queue: queue, currentEntry: entry.id, position: position,
                                            shuffle: shuffle, repeatMode: repeatMode, originalOrder: originalOrder)
            if let data = try? JSONEncoder().encode(snapshot) { UserDefaults.standard.set(data, forKey: "playbackSnapshot") }
            UserDefaults.standard.set(current.id.uuidString, forKey: "lastSong")
            UserDefaults.standard.set(position, forKey: "lastPosition")
            UserDefaults.standard.set(queue.ids.map(\.uuidString), forKey: "lastQueue")
        }
    }
    private func publish() {
        guard let current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: current.title,
            MPMediaItemPropertyArtist: current.artist,
            MPMediaItemPropertyAlbumTitle: current.album,
            MPMediaItemPropertyPlaybackDuration: current.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? Double(sound.speed) : 0
        ]
        if let data = current.artwork, let image = UIImage(data: data) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        WidgetSnapshot.write(song: current, playing: playing)
    }
    private func setupSystem() {
        for name in [UIApplication.willResignActiveNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.publisher(for: name)
                .sink { [weak self] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        if self.playing { self.position = self.audio.position }
                        self.savePosition()
                    }
                }.store(in: &observers)
        }
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in if self?.playing == false { self?.toggle() } }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(event.positionTime) }
            return .success
        }
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                Task { @MainActor in
                    guard let self else { return }
                    if type == AVAudioSession.InterruptionType.began.rawValue {
                        self.resumeAfterInterruption = self.playing
                        self.pause()
                    } else if self.resumeAfterInterruption && options & AVAudioSession.InterruptionOptions.shouldResume.rawValue != 0 {
                        self.resumeAfterInterruption = false
                        self.toggle()
                    }
                }
            }.store(in: &observers)
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .sink { [weak self] note in
                if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    Task { @MainActor in self?.pause() }
                }
            }.store(in: &observers)
    }
}

enum WidgetSnapshot {
    static let suite = "group.com.aerfaaa.voxtrona"
    static func write(song: Song, playing: Bool) {
        guard let defaults = UserDefaults(suiteName: suite) else { return }
        let changed = defaults.string(forKey: "widgetTitle") != song.title ||
            defaults.string(forKey: "widgetArtist") != song.artist ||
            defaults.bool(forKey: "widgetPlaying") != playing
        guard changed else { return }
        defaults.set(song.title, forKey: "widgetTitle")
        defaults.set(song.artist, forKey: "widgetArtist")
        defaults.set(playing, forKey: "widgetPlaying")
        if let data = song.artwork, let image = UIImage(data: data) {
            let size = CGSize(width: 120, height: 120)
            let thumbnail = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            defaults.set(thumbnail.jpegData(compressionQuality: 0.7), forKey: "widgetArtwork")
        } else { defaults.removeObject(forKey: "widgetArtwork") }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
