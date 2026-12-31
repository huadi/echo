import AVFoundation

/// Thin wrapper over `AVAudioRecorder` that writes one AAC/M4A clip per hold.
///
/// The prototype's `MediaRecorder` is replaced by a native recorder with metering
/// enabled, which lets the waveform show the real microphone level while recording.
/// Building the recorder (`prepare(at:)`) is deliberately a static, nonisolated step
/// so it can run off the main thread; this main-actor wrapper only adopts the result.
@MainActor
final class EchoRecorder {
    enum RecorderError: Error {
        case startFailed
    }

    /// Carries a recorder from the preparing thread to the main actor. `AVAudioRecorder`
    /// only became `Sendable` in iOS 26; it is created on one thread and used on another,
    /// never concurrently, so the unchecked conformance is safe.
    struct Prepared: @unchecked Sendable {
        let recorder: AVAudioRecorder
    }

    private var recorder: AVAudioRecorder?
    private(set) var url: URL?

    init() {}

    /// Where the app keeps its clips; iOS purges `tmp` for us, and `purgeRecordings()`
    /// clears the folder on launch so nothing accumulates between sessions.
    nonisolated static var recordingsDirectory: URL {
        FileManager.default.temporaryDirectory.appending(path: "Recordings", directoryHint: .isDirectory)
    }

    nonisolated static func makeRecordingURL() -> URL {
        recordingsDirectory.appending(path: "echo-\(UUID().uuidString).m4a")
    }

    nonisolated static func purgeRecordings() {
        try? FileManager.default.removeItem(at: recordingsDirectory)
    }

    /// Activates the audio session and builds a recorder that is ready to record.
    /// The first call is slow (route configuration, encoder and audio-unit start-up),
    /// so it is meant for a background thread.
    nonisolated static func prepare(at url: URL) throws -> Prepared {
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 96_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        try FileManager.default.createDirectory(
            at: recordingsDirectory,
            withIntermediateDirectories: true
        )
        try AudioSessionController.activate()

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        guard recorder.prepareToRecord() else {
            throw RecorderError.startFailed
        }
        return Prepared(recorder: recorder)
    }

    /// Takes ownership of a prepared recorder and starts writing `url`.
    func start(with prepared: Prepared, at url: URL) throws {
        guard prepared.recorder.record() else {
            throw RecorderError.startFailed
        }
        recorder = prepared.recorder
        self.url = url
    }

    /// Current average level in dBFS, or `nil` when not recording.
    func averagePowerDecibels() -> Float? {
        guard let recorder, recorder.isRecording else { return nil }
        recorder.updateMeters()
        return recorder.averagePower(forChannel: 0)
    }

    /// Stops and hands back the finished file.
    func stop() -> URL? {
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        let finished = url
        url = nil
        return finished
    }

    /// Stops and deletes the unfinished file.
    func cancel() {
        guard let abandoned = stop() else { return }
        try? FileManager.default.removeItem(at: abandoned)
    }
}
