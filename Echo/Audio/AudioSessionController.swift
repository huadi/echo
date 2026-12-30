import AVFoundation

/// Owns the shared `AVAudioSession` and the microphone permission flow.
@MainActor
final class AudioSessionController {
    static let shared = AudioSessionController()

    enum SessionError: Error {
        case permissionDenied
        case activationFailed
    }

    private let session = AVAudioSession.sharedInstance()
    private var isConfigured = false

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
    /// themselves without headphones; Bluetooth headsets stay available.
    func activate() throws {
        do {
            if !isConfigured {
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
                isConfigured = true
            }
            try session.setActive(true, options: [])
        } catch {
            throw SessionError.activationFailed
        }
    }
}
