import UIKit

/// Haptic feedback. As in the prototype, suppressed when Reduce Motion is on.
@MainActor
enum Haptics {
    private static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled }

    /// The hold delay elapsed and the microphone is opening.
    static func recordingStarted() {
        guard !isReduced else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// A clip was saved and is ready to play.
    static func recordingReady() {
        guard !isReduced else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Playback started or stopped by a tap.
    static func playbackToggled() {
        guard !isReduced else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
