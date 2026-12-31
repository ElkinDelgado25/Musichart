import AVFoundation
import MediaPlayer
import Observation
import UIKit

@MainActor
@Observable
final class PlaybackCenter: NSObject, AVAudioPlayerDelegate {
    static let shared = PlaybackCenter()

    private(set) var queue = PlaybackQueue()
    private(set) var isPlaying = false
    private(set) var elapsed = 0.0
    private(set) var duration = 0.0
    private(set) var artwork: UIImage?
    var showsPlayer = false
    var problem: String?

    @ObservationIgnored private var audio: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?
    @ObservationIgnored private var resumeAfterInterruption = false

    var current: PlaybackItem? { queue.current }
    var lyricPosition: TimeInterval { isPlaying ? audio?.currentTime ?? elapsed : elapsed }

    override init() {
        super.init()
        registerRemoteCommands()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated { self?.interrupted(notification) }
        }
    }

    func play(_ items: [PlaybackItem], from id: String? = nil, opensPlayer: Bool = true) {
        guard !items.isEmpty else {
            problem = "Guarda o importa una canción para reproducirla."
            return
        }
        queue.load(items, startingAt: id)
        startCurrent()
        if opensPlayer { showsPlayer = isPlaying }
    }

    func select(_ id: String) {
        guard queue.select(id) != nil else { return }
        startCurrent()
    }

    func toggle() {
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        resumeAfterInterruption = false
        audio?.pause()
        stopTimer()
        refreshProgress()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard let audio else {
            if current != nil { startCurrent() }
            return
        }
        if elapsed >= duration, duration > 0 {
            audio.currentTime = 0
            elapsed = 0
        }
        playAudio(audio)
    }

    func seek(to seconds: Double) {
        guard let audio, seconds.isFinite else { return }
        audio.currentTime = min(duration, max(0, seconds))
        refreshProgress()
        updateNowPlaying()
    }

    func next() {
        guard queue.advance(automatic: false) != nil else { return }
        startCurrent()
    }

    func previous() {
        if elapsed > 3 {
            seek(to: 0)
        } else if queue.previous() != nil {
            startCurrent()
        }
    }

    func toggleShuffle() {
        queue.toggleShuffle()
        updateRemoteAvailability()
    }

    func cycleRepeat() {
        queue.repeatMode = queue.repeatMode.next
        updateRemoteAvailability()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let audio = self.audio, ObjectIdentifier(audio) == finished else { return }
            if flag, self.queue.advance(automatic: true) != nil {
                self.startCurrent()
            } else {
                self.pause()
                if flag {
                    self.elapsed = self.duration
                    self.updateNowPlaying()
                } else {
                    self.problem = "La pista se detuvo antes de terminar."
                }
            }
        }
    }

    private func startCurrent() {
        guard let item = current else { return }
        audio?.stop()
        audio = nil
        artworkTask?.cancel()
        artwork = nil
        stopTimer()
        isPlaying = false
        elapsed = 0
        duration = 0
        do {
            let opened = try AVAudioPlayer(contentsOf: item.url)
            opened.delegate = self
            audio = opened
            duration = opened.duration
            playAudio(opened)
            artworkTask = Task { [weak self] in
                let cover = await ImageStore.artwork(from: item.url)
                guard !Task.isCancelled, self?.current?.id == item.id else { return }
                self?.artwork = cover
                self?.updateNowPlaying()
            }
        } catch {
            problem = "No se pudo reproducir «\(item.track.title)»."
            updateNowPlaying()
        }
        updateRemoteAvailability()
    }

    private func playAudio(_ opened: AVAudioPlayer) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback)
            try session.setActive(true)
            guard opened.play() else { throw CocoaError(.fileReadCorruptFile) }
            isPlaying = true
            problem = nil
            startTimer()
        } catch {
            problem = "No se pudo iniciar la reproducción."
            isPlaying = false
            stopTimer()
        }
        updateNowPlaying()
    }

    private func startTimer() {
        stopTimer()
        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshProgress() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func refreshProgress() {
        if let audio { elapsed = audio.currentTime }
    }

    private func updateNowPlaying() {
        guard let current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: current.track.title,
            MPMediaItemPropertyArtist: current.track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let album = current.track.album { info[MPMediaItemPropertyAlbumTitle] = album }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func registerRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        bind(commands.playCommand) { $0.resume() }
        bind(commands.pauseCommand) { $0.pause() }
        bind(commands.togglePlayPauseCommand) { $0.toggle() }
        bind(commands.previousTrackCommand) { $0.previous() }
        bind(commands.nextTrackCommand) { $0.next() }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
        updateRemoteAvailability()
    }

    private func bind(_ command: MPRemoteCommand, action: @escaping @MainActor (PlaybackCenter) -> Void) {
        command.addTarget { [weak self] _ in
            Task { @MainActor in if let self { action(self) } }
            return .success
        }
    }

    private func updateRemoteAvailability() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.isEnabled = audio != nil
        commands.pauseCommand.isEnabled = audio != nil
        commands.togglePlayPauseCommand.isEnabled = audio != nil
        commands.previousTrackCommand.isEnabled = audio != nil
        commands.nextTrackCommand.isEnabled = queue.hasNext
        commands.changePlaybackPositionCommand.isEnabled = audio != nil
    }

    private func interrupted(_ notification: Notification) {
        guard let info = notification.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return }

        switch type {
        case .began:
            let shouldResume = isPlaying
            pause()
            resumeAfterInterruption = shouldResume
        case .ended:
            let options = AVAudioSession.InterruptionOptions(
                rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            )
            if resumeAfterInterruption && options.contains(.shouldResume) { resume() }
            resumeAfterInterruption = false
        @unknown default:
            break
        }
    }
}
