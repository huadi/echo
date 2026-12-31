import UIKit

/// Haptic feedback. As in the prototype, suppressed when Reduce Motion is on.
///
/// Generators are kept around and prepared ahead of time: the Taptic Engine takes a
/// moment to start, and an unprepared generator fires its first impact late.
@MainActor
enum Haptics {
    private static let recordingImpact = UIImpactFeedbackGenerator(style: .light)
    private static let readyImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()

    private static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled }

    /// Warm up the generator when the finger lands so the recording impact is on time.
    static func prepareForRecording() {
        guard !isReduced else { return }
        recordingImpact.prepare()
    }

    /// The hold delay elapsed and the microphone is opening.
    static func recordingStarted() {
        guard !isReduced else { return }
        recordingImpact.impactOccurred()
    }

    /// A clip was saved and is ready to play.
    static func recordingReady() {
        guard !isReduced else { return }
        readyImpact.impactOccurred()
    }

    /// Playback started or stopped by a tap.
    static func playbackToggled() {
        guard !isReduced else { return }
        selection.selectionChanged()
    }
}
