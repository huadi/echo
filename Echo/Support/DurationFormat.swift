import Foundation

/// `mm:ss.mmm`, matching the prototype's `formatDurationMs`.
enum DurationFormat {
    static func string(from seconds: TimeInterval) -> String {
        let milliseconds = max(0, Int((seconds * 1000).rounded()))
        return String(format: "%02d:%02d.%03d", milliseconds / 60_000, (milliseconds % 60_000) / 1000, milliseconds % 1000)
    }
}
