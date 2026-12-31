import AVFoundation

/// Owns the shared `AVAudioSession` and the microphone permission flow.
///
/// Session activation is a `nonisolated` static function: it blocks for a noticeable
/// time the first time (route configuration through `mediaserverd`) and must run off
/// the main thread. `AVAudioSession` itself is thread-safe.
@MainActor
final class AudioSessionController {
    static let shared = AudioSessionController()

    enum SessionError: Error {
        case permissionDenied
        case activationFailed
    }

    private init() {}

    /// Prompts the first time the microphone is needed; throws `.permissionDenied` once refused.
    func ensureRecordPermission() async throws {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return
        case .denied:
            throw SessionError.permissionDenied
        case .undetermined:
            let granted = await AVAudioApplication.requestRecordPermission()
            if !granted { throw SessionError.permissionDenied }
        @unknown default:
            throw SessionError.permissionDenied
        }
    }

    /// Record and play back through the speaker by default, so the learner can hear
    /// themselves without headphones; Bluetooth headsets stay available. Calling this
    /// on every start is fine — after the first time it is a cheap no-op.
    nonisolated static func activate() throws {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true, options: [])
        } catch {
            throw SessionError.activationFailed
        }
    }
}
