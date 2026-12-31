import UIKit

/// The 30-bar level meter inside the stage (`.wave`).
///
/// Three data sources, mirroring the prototype plus the real audio the app now has:
/// - **Static envelope**: the deterministic hash-based shape shown while idle, arming or in error.
/// - **Live levels**: a scrolling history of real microphone levels while recording.
/// - **Recording envelope**: the whole clip reduced to 30 RMS bins once saved; during
///   playback a playhead dims the bars the playback has already passed.
final class WaveformView: UIView {
    /// Deterministic bar geometry ported from the prototype's `hash01()` envelope.
    struct StaticProfile {
        let base: [CGFloat]
        let live: [CGFloat]
        let durations: [CFTimeInterval]
        let delays: [CFTimeInterval]
    }

    /// Shortest bar the design ever shows (idle floor, `0.08 × 48pt`).
    static let minimumLevel: CGFloat = 0.08

    static func staticProfile(ready: Bool) -> StaticProfile {
        func hash01(_ n: Double) -> Double {
            let value = sin(n * 12.9898 + 3.7) * 43758.5453
            return value - value.rounded(.down)
        }
        let last = Double(Design.Metric.waveBarCount - 1)
        var base: [CGFloat] = []
        var live: [CGFloat] = []
        var durations: [CFTimeInterval] = []
        var delays: [CFTimeInterval] = []
        for index in 0..<Design.Metric.waveBarCount {
            let t = last > 0 ? Double(index) / last : 0
            let envelope = 0.35 + 0.65 * sin(.pi * t)
            let noise = hash01(Double(index) + 1)
            let noise2 = hash01(Double(index) + 91)
            let level = ready
                ? 0.2 + (0.36 + 0.4 * noise) * envelope
                : 0.08 + (0.2 + 0.2 * noise) * envelope
            base.append(CGFloat(level))
            live.append(CGFloat(min(1, 0.34 + (0.3 + 0.36 * noise2) * envelope)))
            durations.append(0.58 + noise2 * 0.34)
            delays.append(-(noise * 0.7))
        }
        return StaticProfile(base: base, live: live, durations: durations, delays: delays)
    }

    private let barCount = Design.Metric.waveBarCount
    private var bars: [CALayer] = []
    private var levels: [CGFloat]
    private var history: [CGFloat]
    private var tint: UIColor = Design.Palette.lime
    private var breathingProfile: StaticProfile?

    override init(frame: CGRect) {
        levels = Array(repeating: Self.minimumLevel, count: Design.Metric.waveBarCount)
        history = levels
        super.init(frame: frame)
        isAccessibilityElement = false
        for _ in 0..<barCount {
            let bar = CALayer()
            bar.backgroundColor = tint.cgColor
            bar.cornerRadius = Design.Metric.waveBarWidth / 2
            bar.minificationFilter = .linear
            bar.magnificationFilter = .linear
            layer.addSublayer(bar)
            bars.append(bar)
        }
        applyLevels(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let slot = bounds.width / CGFloat(barCount)
        let barWidth = Design.Metric.waveBarWidth
        // Set position + bounds rather than frame: the bars carry a scale transform,
        // and `frame` is undefined on a transformed layer.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: bounds.height)
            bar.position = CGPoint(x: (CGFloat(index) + 0.5) * slot, y: bounds.midY)
        }
        CATransaction.commit()
    }

    // MARK: Styling

    func setTint(_ color: UIColor, opacity: Float) {
        animateLayer(Design.Motion.base) {
            for bar in bars { bar.backgroundColor = color.cgColor }
        }
        UIViewPropertyAnimator.easeOut(duration: Design.Motion.base) {
            self.alpha = CGFloat(opacity)
        }.startAnimation()
        tint = color
    }

    // MARK: Data

    /// Shows the hash-based envelope from the design (`ready` is the taller variant).
    func showStaticProfile(ready: Bool, animated: Bool) {
        let profile = Self.staticProfile(ready: ready)
        breathingProfile = profile
        setLevels(profile.base, animated: animated)
    }

    /// Shows a precomputed envelope (e.g. the RMS bins of a finished recording).
    func setEnvelope(_ envelope: [CGFloat], animated: Bool) {
        guard envelope.count == barCount else {
            showStaticProfile(ready: true, animated: animated)
            return
        }
        let reference = Self.staticProfile(ready: true)
        breathingProfile = StaticProfile(
            base: envelope,
            live: envelope.map { min(1, $0 * 1.4 + 0.08) },
            durations: reference.durations,
            delays: reference.delays
        )
        setLevels(envelope, animated: animated)
    }

    func setLevels(_ newLevels: [CGFloat], animated: Bool) {
        levels = newLevels.map { min(1, max(Self.minimumLevel, $0)) }
        applyLevels(animated: animated)
    }

    /// Scrolls in one live microphone sample (right-most bar is "now").
    func resetLive() {
        history = Array(repeating: Self.minimumLevel, count: barCount)
        setLevels(history, animated: false)
    }

    func pushLevel(_ normalized: CGFloat) {
        history.removeFirst()
        history.append(normalized)
        setLevels(history, animated: true)
    }

    // MARK: Playback

    /// Bars after `progress` (0…1) are dimmed; `nil` (or 0, nothing played yet) lights the whole wave.
    /// Hot path during playback, so only bars whose state actually changes are touched.
    func setPlayhead(_ progress: Double?) {
        let last = CGFloat(barCount - 1)
        let position = (progress ?? 0) > 0 ? progress : nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            let passed = position.map { CGFloat(index) / last <= $0 } ?? true
            let target: Float = passed ? 1 : 0.35
            if bar.opacity != target { bar.opacity = target }
        }
        CATransaction.commit()
    }

    /// The breathing loop of the `playing` state (`@keyframes wave-live`).
    func setBreathing(_ enabled: Bool) {
        guard enabled else {
            stopBreathing()
            return
        }
        let profile = breathingProfile ?? Self.staticProfile(ready: true)
        if UIAccessibility.isReduceMotionEnabled {
            // Reduced-motion fallback from the CSS: hold the bars at their live height.
            setLevels(profile.live, animated: true)
            return
        }
        setLevels(profile.base, animated: true)
        for (index, bar) in bars.enumerated() {
            let breathe = CABasicAnimation(keyPath: "transform.scale.y")
            breathe.fromValue = profile.base[index]
            breathe.toValue = profile.live[index]
            breathe.duration = profile.durations.isEmpty ? 0.75 : profile.durations[index]
            breathe.timeOffset = profile.delays.isEmpty ? -Double(index) * 0.03 : profile.delays[index]
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            bar.add(breathe, forKey: "breathe")
        }
    }

    func stopBreathing() {
        for bar in bars { bar.removeAnimation(forKey: "breathe") }
    }

    // MARK: Private

    private func applyLevels(animated: Bool) {
        let changes = {
            for (bar, level) in zip(self.bars, self.levels) {
                bar.transform = CATransform3DMakeScale(1, level, 1)
            }
        }
        if animated {
            animateLayer(0.12, timing: CAMediaTimingFunction(name: .linear), changes)
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            changes()
            CATransaction.commit()
        }
    }
}
