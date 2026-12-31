import AVFoundation

/// Plays the last recording back. `onFinish` reports when playback ran to its end so the
/// controller can return to `ready`.
@MainActor
final class EchoPlayer: NSObject, AVAudioPlayerDelegate {
    enum PlayerError: Error {
        case loadFailed
        case playbackFailed
    }

    private var player: AVAudioPlayer?
    private(set) var duration: TimeInterval = 0
    var onFinish: ((Bool) -> Void)?

    var isPlaying: Bool { player?.isPlaying ?? false }
    var isLoaded: Bool { player != nil }
    var currentTime: TimeInterval {
        get { player?.currentTime ?? 0 }
        set { player?.currentTime = max(0, min(newValue, duration)) }
    }

    /// True once the playhead has reached (or nearly reached) the end, so a replay starts over.
    var isAtEnd: Bool {
        duration > 0 && currentTime >= max(0.05, duration - 0.05)
    }

    func load(url: URL) throws {
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            self.player = player
            duration = player.duration
        } catch {
            throw PlayerError.loadFailed
        }
    }

    func play() throws {
        try AudioSessionController.shared.activate()
        guard let player, player.play() else { throw PlayerError.playbackFailed }
    }

    func pause() {
        player?.pause()
    }

    func reset() {
        player?.pause()
        player?.currentTime = 0
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.onFinish?(flag)
        }
    }
}
