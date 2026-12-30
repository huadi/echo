import AVFoundation

/// Reduces a finished recording to a fixed number of RMS bins — the "real" waveform shown
/// once a clip is saved and during playback.
enum RecordingEnvelope {
    enum EnvelopeError: Error {
        case emptyFile
        case bufferAllocationFailed
    }

    /// Runs the file read off the main actor (`nonisolated async` hops executors).
    /// `leadingTrim` drops the first moments of the clip, where the microphone's own
    /// start-up transient would otherwise show up as a lone spike on the waveform.
    static func compute(url: URL, count: Int, leadingTrim: TimeInterval = 0.15) async throws -> [CGFloat] {
        let levels: [Float] = try await Task.detached(priority: .userInitiated) {
            try computeSynchronously(url: url, count: count, leadingTrim: leadingTrim)
        }.value
        return levels.map(Meter.level(fromDecibels:))
    }

    static func computeSynchronously(url: URL, count: Int, leadingTrim: TimeInterval) throws -> [Float] {
        guard count > 0 else { return [] }
        let file = try AVAudioFile(forReading: url)
        let startFrame = min(Int(file.length), Int((leadingTrim * file.processingFormat.sampleRate).rounded(.up)))
        let totalFrames = Int(file.length) - startFrame
        guard totalFrames > 0 else { throw EnvelopeError.emptyFile }
        file.framePosition = AVAudioFramePosition(startFrame)

        let format = file.processingFormat
        let framesPerBin = max(1, totalFrames / count)
        var energy = [Double](repeating: 0, count: count)
        var frames = [Int](repeating: 0, count: count)

        let capacity = AVAudioFrameCount(16_384)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            throw EnvelopeError.bufferAllocationFailed
        }

        var cursor = 0
        while cursor < totalFrames {
            try file.read(into: buffer, frameCount: capacity)
            let read = Int(buffer.frameLength)
            guard read > 0, let samples = buffer.floatChannelData?[0] else { break }

            var index = 0
            while index < read {
                let bin = min(count - 1, (cursor + index) / framesPerBin)
                // The last bin absorbs the remainder frames; `max` guarantees progress.
                let binEndAbsolute = bin == count - 1 ? totalFrames : (bin + 1) * framesPerBin
                let binEnd = min(read, max(index + 1, binEndAbsolute - cursor))
                var sum: Double = 0
                for sample in index..<binEnd {
                    let value = Double(samples[sample])
                    sum += value * value
                }
                energy[bin] += sum
                frames[bin] += binEnd - index
                index = binEnd
            }
            cursor += read
        }

        return (0..<count).map { bin in
            guard frames[bin] > 0 else { return 0 }
            let rms = (energy[bin] / Double(frames[bin])).squareRoot()
            return Float(20 * log10(max(rms, 1e-9)))
        }
    }
}
