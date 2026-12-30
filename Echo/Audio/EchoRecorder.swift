import AVFoundation

/// Thin wrapper over `AVAudioRecorder` that writes one AAC/M4A clip per hold.
///
/// The prototype's `MediaRecorder` is replaced by a native recorder with metering
/// enabled, which lets the waveform show the real microphone level while recording.
@MainActor
final class EchoRecorder {
    enum RecorderError: Error {
        case startFailed
    }

    private var recorder: AVAudioRecorder?
    private(set) var url: URL?

    init() {}

    /// Where the app keeps its clips; iOS purges `tmp` for us, and `purgeRecordings()`
    /// clears the folder on launch so nothing accumulates between sessions.
    static var recordingsDirectory: URL {
        FileManager.default.temporaryDirectory.appending(path: "Recordings", directoryHint: .isDirectory)
    }

    static func makeRecordingURL() -> URL {
        recordingsDirectory.appending(path: "echo-\(UUID().uuidString).m4a")
    }

    static func purgeRecordings() {
        try? FileManager.default.removeItem(at: recordingsDirectory)
    }

    var isRecording: Bool { recorder?.isRecording ?? false }

    /// Activates the audio session and starts a new recording at `url`.
    func start(at url: URL) throws {
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 96_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]

        try FileManager.default.createDirectory(
            at: Self.recordingsDirectory,
            withIntermediateDirectories: true
        )
        try AudioSessionController.shared.activate()

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        guard recorder.prepareToRecord(), recorder.record() else {
            throw RecorderError.startFailed
        }
        self.recorder = recorder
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
