import AVFoundation

/// Maps decibel readings onto the 0…1 bar height used by the waveform.
///
/// Both the live microphone meter (`AVAudioRecorder.averagePower`) and the RMS bins of a
/// finished file go through the same curve, so a recording looks the same live and afterwards.
enum Meter {
    /// Silence floor and full-scale ceiling, in dBFS. Conversational speech on the built-in
    /// microphone lands comfortably between the two.
    static let floorDecibels: Float = -55
    static let ceilingDecibels: Float = -6

    static func level(fromDecibels decibels: Float) -> CGFloat {
        guard decibels.isFinite else { return 0 }
        let linear = (decibels - floorDecibels) / (ceilingDecibels - floorDecibels)
        let clamped = min(1, max(0, linear))
        // Perceptual lift so quiet syllables still read as movement.
        return CGFloat(clamped.squareRoot())
    }
}
