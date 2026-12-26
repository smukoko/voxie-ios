import AVFoundation
import MediaPlayer
import Observation
import UIKit

/// Plays one book from the gateway: its chapter files one after another as one
/// line of seconds, with the lock screen, the place kept on the server (so the
/// Kobo lands where the phone stopped), speed and a sleep timer.
@MainActor
@Observable
final class Player {
    enum SleepTimer: Equatable {
        case off
        /// Stop at this moment.
        case at(Date)
        /// Stop when the book reaches this second (the chapter's end).
        case endOfChapter(Double)
    }

    static let speeds: [Float] = [0.75, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]
    static let skipBack: Double = 15
    static let skipForward: Double = 30

    private(set) var book: AppBook?
    private(set) var cover: UIImage?
    /// Playing, or about to (the intent: the button shows Pause).
    private(set) var isPlaying = false
    /// Waiting for audio from the server.
    private(set) var isBuffering = false
    /// Seconds into the whole book.
    private(set) var time: Double = 0
    /// Why nothing plays, in plain words.
    private(set) var message: String?
    private(set) var sleepTimer: SleepTimer = .off
    /// The full player is on screen.
    var isPresented = false
    var speed: Float = Player.savedSpeed {
        didSet {
            UserDefaults.standard.set(speed, forKey: Self.speedKey)
            player.defaultRate = speed
            if isPlaying, pendingOffset == nil { player.rate = speed }
            updateNowPlaying()
        }
    }

    var duration: Double { timeline.duration }
    var chapters: [AppBook.Chapter] { book?.chapters ?? [] }
    var chapterIndex: Int? { timeline.chapterIndex(at: time) }
    var chapter: AppBook.Chapter? { timeline.chapter(at: time) }
    var canPlay: Bool { client != nil && !timeline.tracks.isEmpty }
    /// The book's text with the narrator's times.
    let transcript = TranscriptStore()
    /// Seconds into the book right now; `time` moves only twice a second.
    var preciseTime: Double {
        guard let item = player.currentItem, pendingOffset == nil, !seeking,
              let index = itemIndex[ObjectIdentifier(item)], timeline.tracks.indices.contains(index) else { return time }
        let offset = item.currentTime().seconds
        return offset.isFinite ? timeline.tracks[index].start + offset : time
    }

    @ObservationIgnored private let player = AVQueuePlayer()
    @ObservationIgnored private var timeline = Timeline(tracks: [], chapters: [])
    @ObservationIgnored private var client: VoxieClient?
    /// Which chapter file each queued item plays.
    @ObservationIgnored private var itemIndex: [ObjectIdentifier: Int] = [:]
    @ObservationIgnored private var trackIndex = 0
    /// Seconds into the first queued file to start at, once it can seek.
    @ObservationIgnored private var pendingOffset: Double?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var controlObservation: NSKeyValueObservation?
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var lastSaved: Double = -1
    @ObservationIgnored private var lastSaveDate = Date.distantPast
    @ObservationIgnored private var lastChapterIndex: Int?
    @ObservationIgnored private var observers: [Any] = []

    private static let speedKey = "player.speed"
    private static var savedSpeed: Float {
        let value = UserDefaults.standard.float(forKey: speedKey)
        return speeds.contains(value) ? value : 1.0
    }

    init() {
        player.actionAtItemEnd = .advance
        player.defaultRate = speed
        player.automaticallyWaitsToMinimizeStalling = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, policy: .longFormAudio)
        observePlayback()
        setUpRemoteCommands()
    }

    // MARK: - Opening a book

    /// Show the player for `book` and play it from its newest place.
    /// Without an account (sample data) the player opens with nothing to play.
    func open(_ book: AppBook, cover: UIImage?, account: VoxieAccount?) {
        isPresented = true
        if self.book?.libId == book.libId, canPlay {
            if !isPlaying { play() }
            return
        }
        if self.book != nil { saveNow() }
        stopQueue()
        self.book = book
        self.cover = cover
        timeline = Timeline(tracks: book.tracks ?? [], chapters: book.chapters)
        time = 0
        lastSaved = -1
        lastChapterIndex = nil
        sleepTimer = .off
        transcript.show(nil)
        guard let account else {
            client = nil
            message = "This is a sample book, so there is no audio to play."
            // Its text shows what the transcript looks like, part way into a sentence.
            transcript.show(Sample.transcript)
            time = Sample.transcriptTime
            updateNowPlaying()
            return
        }
        guard book.canPlay else {
            client = nil
            message = book.audioState == "pending"
                ? "This book is still being narrated."
                : "This book has no audio the phone can play yet."
            updateNowPlaying()
            return
        }
        message = nil
        let client = VoxieClient(account: account)
        self.client = client
        isPlaying = true
        isBuffering = true
        Task {
            var start = 0.0
            do {
                start = try await client.position(of: book).seconds
            } catch {
                // The server's newest place is unknown: the list's share is the best guess.
                start = (book.progress?.percentage ?? 0) * timeline.duration
            }
            guard self.book?.libId == book.libId else { return }
            // At the very end, start the last chapter again rather than nothing.
            if start >= timeline.duration - 1 { start = timeline.chapters.last?.start ?? 0 }
            time = start
            lastSaved = start
            queue(from: start)
            if isPlaying { play() }
        }
        updateNowPlaying()
    }

    /// Fetch the open book's text, when the transcript is on screen.
    func loadTranscript() {
        guard let client, let book, canPlay else { return }
        transcript.load(book, client: client)
    }

    // MARK: - Controls

    func play() {
        guard canPlay else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        isPlaying = true
        if player.currentItem == nil {
            // The book was heard to its end: from the last chapter's start again.
            queue(from: time >= duration - 1 ? (timeline.chapters.last?.start ?? 0) : time)
        }
        if pendingOffset == nil { player.play() }
        updateNowPlaying()
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
        saveNow()
    }

    func togglePlay() { isPlaying ? pause() : play() }

    func skip(by seconds: Double) { seek(to: time + seconds) }

    func seek(to seconds: Double) {
        guard canPlay else { return }
        let target = min(max(seconds, 0), max(duration - 0.5, 0))
        let (index, offset) = timeline.locate(target)
        time = target
        if index == trackIndex, let item = player.currentItem, item.status == .readyToPlay {
            seeking = true
            player.seek(to: CMTime(seconds: offset, preferredTimescale: 600),
                        toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor in self?.seeking = false }
            }
        } else {
            queue(from: target)
            if isPlaying { play() }
        }
        updateNowPlaying()
        saveSoon()
    }

    func previousChapter() { seek(to: timeline.previousChapterStart(from: time)) }

    func nextChapter() {
        if let start = timeline.nextChapterStart(from: time) { seek(to: start) }
    }

    func setSleep(minutes: Int?) {
        sleepTimer = minutes.map { SleepTimer.at(Date().addingTimeInterval(Double($0) * 60)) } ?? .off
    }

    func sleepAtEndOfChapter() {
        sleepTimer = chapter.map { .endOfChapter($0.end) } ?? .off
    }

    /// Store the place now (leaving the app, pausing, closing the player).
    func saveNow() {
        guard let client, let book, canPlay, abs(time - lastSaved) >= 1 else { return }
        let seconds = time
        lastSaved = seconds
        lastSaveDate = Date()
        let task = UIApplication.shared.beginBackgroundTask(withName: "Save place")
        Task {
            try? await client.save(position: seconds, of: book)
            UIApplication.shared.endBackgroundTask(task)
        }
    }

    // MARK: - The queue

    /// Rebuild the queue to start `seconds` into the book: that file, and the next ready behind it.
    private func queue(from seconds: Double) {
        stopQueue()
        let (index, offset) = timeline.locate(seconds)
        trackIndex = index
        guard let first = makeItem(index) else { return }
        pendingOffset = offset
        player.insert(first, after: nil)
        enqueue(after: index)
        statusObservation = first.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in self?.itemStatusChanged(item) }
        }
    }

    private func itemStatusChanged(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            guard let offset = pendingOffset else { return }
            statusObservation = nil
            let start = {
                self.pendingOffset = nil
                if self.isPlaying { self.player.play() }
            }
            if offset < 0.5 {
                start()
            } else {
                item.seek(to: CMTime(seconds: offset, preferredTimescale: 600),
                          toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                    Task { @MainActor in start() }
                }
            }
        case .failed:
            statusObservation = nil
            pendingOffset = nil
            isPlaying = false
            isBuffering = false
            message = "The audio did not load. Check that the phone can reach your server."
            updateNowPlaying()
        default:
            break
        }
    }

    private func enqueue(after index: Int) {
        guard let next = makeItem(index + 1) else { return }
        player.insert(next, after: player.items().last)
    }

    private func makeItem(_ index: Int) -> AVPlayerItem? {
        guard let client, timeline.tracks.indices.contains(index) else { return nil }
        let stream = client.stream(timeline.tracks[index])
        let asset = AVURLAsset(url: stream.url, options: ["AVURLAssetHTTPHeaderFieldsKey": stream.headers])
        let item = AVPlayerItem(asset: asset)
        item.audioTimePitchAlgorithm = .timeDomain
        itemIndex[ObjectIdentifier(item)] = index
        return item
    }

    private func stopQueue() {
        statusObservation = nil
        pendingOffset = nil
        player.removeAllItems()
        itemIndex = [:]
    }

    // MARK: - Watching playback

    private func observePlayback() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        observers.append(player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        })
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let item = note.object as AnyObject?
            MainActor.assumeIsolated { self?.itemEnded(item) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let info = note.userInfo
            MainActor.assumeIsolated { self?.interrupted(info) }
        })
        controlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in self?.controlChanged(status) }
        }
    }

    private func tick() {
        guard let item = player.currentItem, pendingOffset == nil, !seeking,
              let index = itemIndex[ObjectIdentifier(item)], timeline.tracks.indices.contains(index) else { return }
        if index != trackIndex {
            // The queue moved on to the next file by itself: line up the one after.
            trackIndex = index
            enqueue(after: index)
        }
        let offset = item.currentTime().seconds
        guard offset.isFinite else { return }
        time = timeline.tracks[index].start + offset
        if chapterIndex != lastChapterIndex {
            lastChapterIndex = chapterIndex
            updateNowPlaying()
        }
        checkSleepTimer()
        if isPlaying, Date().timeIntervalSince(lastSaveDate) > 20 { saveNow() }
    }

    private func itemEnded(_ object: AnyObject?) {
        guard let item = object as? AVPlayerItem, let index = itemIndex[ObjectIdentifier(item)] else { return }
        itemIndex[ObjectIdentifier(item)] = nil
        if case .endOfChapter = sleepTimer {
            // Chapters are files: this one is done.
            sleepTimer = .off
            time = timeline.tracks[index].end
            pause()
            return
        }
        if index == timeline.tracks.count - 1 {
            time = duration
            isPlaying = false
            updateNowPlaying()
            saveNow()
        }
    }

    private func controlChanged(_ status: AVPlayer.TimeControlStatus) {
        isBuffering = status == .waitingToPlayAtSpecifiedRate || (isPlaying && pendingOffset != nil)
        // Paused by the system (headphones out, another app): follow it.
        if status == .paused, isPlaying, pendingOffset == nil, !seeking, player.currentItem != nil {
            isPlaying = false
            updateNowPlaying()
            saveNow()
        }
    }

    private func interrupted(_ info: [AnyHashable: Any]?) {
        guard let raw = info?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            if isPlaying { pause() }
        case .ended:
            let options = (info?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init)
            if options?.contains(.shouldResume) == true { play() }
        @unknown default:
            break
        }
    }

    private func checkSleepTimer() {
        switch sleepTimer {
        case .off:
            return
        case .at(let date):
            guard Date() >= date else { return }
        case .endOfChapter(let end):
            guard time >= end - 0.3 else { return }
        }
        sleepTimer = .off
        pause()
    }

    private func saveSoon() {
        // A seek is saved with the next tick's save, at most 20 s later.
        lastSaveDate = Date().addingTimeInterval(-15)
    }

    // MARK: - Lock screen

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.togglePlay() }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: Self.skipBack)]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.skip(by: -Self.skipBack) }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: Self.skipForward)]
        center.skipForwardCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.skip(by: Self.skipForward) }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let seconds = event.positionTime
            MainActor.assumeIsolated { self?.seek(to: seconds) }
            return .success
        }
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
    }

    private func updateNowPlaying() {
        guard let book, canPlay else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: book.displayTitle,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying && pendingOffset == nil ? Double(speed) : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(speed),
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let author = book.author { info[MPMediaItemPropertyArtist] = author }
        if let chapter { info[MPMediaItemPropertyAlbumTitle] = chapter.title }
        if let cover { info[MPMediaItemPropertyArtwork] = Self.artwork(cover) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Outside the main actor: the system asks for the image on its own queue.
    nonisolated private static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
