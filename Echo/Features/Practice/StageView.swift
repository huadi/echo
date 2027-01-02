import UIKit

/// `.stage` — the status card: status chip + timer on top, the wave, and the playback
/// panel (progress bar) underneath.
///
/// The card keeps the same height in every state: the playback panel always occupies its
/// space and only dims when there is nothing to play, and the timer stays top-right as the
/// single time readout. Switching between recording and playback therefore never moves the
/// layout.
final class StageView: UIView {
    struct Model {
        let state: PracticeState
        let statusText: String
        let timerText: String
        /// A clip exists and the playback panel is live.
        let playbackActive: Bool
    }

    let waveform = WaveformView()

    private let statusDot = StatusDotView()
    private var pulseDuration: CFTimeInterval?
    private let statusLabel = UILabel()
    private let timerLabel = UILabel()

    private let playbackPanel = UIView()
    private let playbackLabel = UILabel()
    private let repeatRangeLabel = UILabel()
    let progressBar = SeekableProgressView()
    private var panelIsActive = false

    /// Dimmed panel when there is nothing to play.
    private static let inactivePanelAlpha: CGFloat = 0.45

    init() {
        super.init(frame: .zero)
        isAccessibilityElement = false
        backgroundColor = Design.Palette.ink850
        layer.cornerRadius = Design.Metric.stageCornerRadius
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = Design.Palette.line.cgColor

        buildPlaybackPanel()

        let stack = UIStackView(arrangedSubviews: [statusHeadView, waveform, playbackPanel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Metric.stagePaddingVertical),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Metric.stagePaddingVertical),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Metric.stagePaddingHorizontal),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Metric.stagePaddingHorizontal),
            waveform.heightAnchor.constraint(equalToConstant: Design.Metric.waveHeight),
        ])
        setPlaybackPanelActive(false, animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private lazy var statusHeadView: UIView = {
        let head = UIView()
        head.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([head.heightAnchor.constraint(equalToConstant: Design.Metric.stageHeadHeight)])

        statusDot.backgroundColor = Design.Palette.paperMuted

        statusLabel.style(PracticeState.idle.statusText, font: Typography.status, color: Design.Palette.paperDim, kernInEm: 0.02)
        timerLabel.style("00:00.000", font: Typography.timer, color: Design.Palette.paperDim)
        timerLabel.textAlignment = .right
        timerLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        timerLabel.translatesAutoresizingMaskIntoConstraints = false

        let chip = UIStackView(arrangedSubviews: [statusDot, statusLabel])
        chip.axis = .horizontal
        chip.spacing = 8
        chip.alignment = .center
        chip.translatesAutoresizingMaskIntoConstraints = false
        head.addSubview(chip)
        head.addSubview(timerLabel)
        NSLayoutConstraint.activate([
            chip.leadingAnchor.constraint(equalTo: head.leadingAnchor),
            chip.centerYAnchor.constraint(equalTo: head.centerYAnchor),
            statusDot.widthAnchor.constraint(equalToConstant: 8),
            statusDot.heightAnchor.constraint(equalToConstant: 8),
            timerLabel.trailingAnchor.constraint(equalTo: head.trailingAnchor),
            timerLabel.centerYAnchor.constraint(equalTo: head.centerYAnchor),
            timerLabel.leadingAnchor.constraint(greaterThanOrEqualTo: chip.trailingAnchor, constant: 12),
        ])
        return head
    }()

    private func buildPlaybackPanel() {
        playbackLabel.style("播放进度", font: Typography.playbackLabel, color: Design.Palette.paperMuted, kernInEm: 0.02)
        repeatRangeLabel.textAlignment = .right
        repeatRangeLabel.setContentHuggingPriority(.required, for: .horizontal)
        repeatRangeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        repeatRangeLabel.translatesAutoresizingMaskIntoConstraints = false

        let meta = UIStackView(arrangedSubviews: [playbackLabel, repeatRangeLabel])
        meta.axis = .horizontal
        meta.alignment = .lastBaseline
        meta.distribution = .equalSpacing
        meta.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([meta.heightAnchor.constraint(equalToConstant: 20)])

        let panelStack = UIStackView(arrangedSubviews: [meta, progressBar])
        panelStack.axis = .vertical
        panelStack.spacing = 8
        panelStack.translatesAutoresizingMaskIntoConstraints = false
        playbackPanel.addSubview(panelStack)
        NSLayoutConstraint.activate([
            panelStack.topAnchor.constraint(equalTo: playbackPanel.topAnchor),
            panelStack.bottomAnchor.constraint(equalTo: playbackPanel.bottomAnchor),
            panelStack.leadingAnchor.constraint(equalTo: playbackPanel.leadingAnchor),
            panelStack.trailingAnchor.constraint(equalTo: playbackPanel.trailingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 8),
        ])
    }

    /// The 8pt bar is thin; treat the 8pt of empty space above and below it as part of the
    /// scrubber so it is an easy target without changing the design's spacing.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        if hit !== progressBar, panelIsActive {
            let local = progressBar.convert(point, from: self)
            if progressBar.isPointInExpandedHitArea(local) {
                return progressBar
            }
        }
        return hit
    }

    // MARK: Updates

    /// Forwards scrubbing to the owner.
    var onSeek: ((Double) -> Void)? {
        get { progressBar.onSeek }
        set { progressBar.onSeek = newValue }
    }

    var isScrubbing: Bool { progressBar.isScrubbing }

    /// A or B dragged on the bar.
    var onRepeatRangeChange: ((Double, Double) -> Void)? {
        get { progressBar.onRepeatRangeChange }
        set { progressBar.onRepeatRangeChange = newValue }
    }

    /// Applies everything derived from the state. Called on every state change.
    func configure(_ model: Model) {
        statusLabel.style(model.statusText, font: Typography.status, color: Design.Palette.paperDim, kernInEm: 0.02)
        UIViewPropertyAnimator.easeOut(duration: Design.Motion.base) {
            self.statusDot.backgroundColor = model.state.statusDotColor
        }.startAnimation()
        animateLayer(Design.Motion.base) {
            layer.borderColor = model.state.stageBorderColor.cgColor
            statusDot.pulseRing.strokeColor = model.state.statusDotColor.cgColor
        }
        updatePulse(duration: model.state.statusDotPulseDuration)
        setTimerText(model.timerText)
        waveform.setTint(model.state.waveTint, opacity: model.state.waveOpacity)
        waveform.setBreathing(model.state.waveBreathes)
        setPlaybackPanelActive(model.playbackActive, animated: true)
    }

    /// Timer readout top-right — the single place time is shown.
    func setTimerText(_ text: String) {
        guard timerLabel.attributedText?.string != text else { return }
        timerLabel.style(text, font: Typography.timer, color: Design.Palette.paperDim)
    }

    /// Hot path while playing.
    func setPlayback(current: TimeInterval, total: TimeInterval, progress: Double) {
        progressBar.setProgress(progress)
        progressBar.accessibilityValue = "\(DurationFormat.string(from: current)) / \(DurationFormat.string(from: total))"
        progressBar.accessibilityStep = total > 0 ? min(1, 5 / total) : 0.1
    }

    /// Rewinds the progress display to the start while keeping the clip's length.
    func resetPlayback(total: TimeInterval) {
        setPlayback(current: 0, total: total, progress: 0)
    }

    /// Shows the A→B range next to the caption and marks it on the bar; `nil` clears it.
    func setRepeatRange(start: TimeInterval?, end: TimeInterval?, total: TimeInterval, active: Bool) {
        let length = max(total, 0.001)
        progressBar.setRepeatRange(
            start: start.map { $0 / length },
            end: end.map { $0 / length }
        )
        var text = ""
        switch (start, end) {
        case let (start?, end?):
            text = "A \(DurationFormat.short(from: start)) → B \(DurationFormat.short(from: end))"
        case let (start?, nil):
            text = "A \(DurationFormat.short(from: start)) → B …"
        default:
            text = ""
        }
        repeatRangeLabel.style(text, font: Typography.playbackTotal,
                               color: active ? Design.Palette.lime : Design.Palette.paperMuted)
    }

    // MARK: Private

    private func setPlaybackPanelActive(_ active: Bool, animated: Bool) {
        guard active != panelIsActive || !animated else { return }
        panelIsActive = active
        playbackPanel.isUserInteractionEnabled = active
        let changes = {
            self.playbackPanel.alpha = active ? 1 : Self.inactivePanelAlpha
        }
        if animated {
            UIViewPropertyAnimator.easeOut(duration: Design.Motion.base, animations: changes).startAnimation()
        } else {
            changes()
        }
    }

    private func updatePulse(duration: CFTimeInterval?) {
        if let previous = pulseDuration, previous == duration,
           statusDot.pulseRing.animation(forKey: "pulse.scale") != nil || UIAccessibility.isReduceMotionEnabled {
            return
        }
        pulseDuration = duration
        statusDot.pulseRing.removeAnimation(forKey: "pulse.scale")
        statusDot.pulseRing.removeAnimation(forKey: "pulse.opacity")

        guard let duration, !UIAccessibility.isReduceMotionEnabled else {
            // Reduced-motion fallback from the CSS: a steady, slightly enlarged ring.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            statusDot.pulseRing.opacity = duration == nil ? 0 : 0.55
            statusDot.pulseRing.transform = duration == nil ? CATransform3DMakeScale(0.7, 0.7, 1) : CATransform3DMakeScale(1.25, 1.25, 1)
            CATransaction.commit()
            return
        }

        // `@keyframes dot-pulse`
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.8
        scale.toValue = 1.9
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.75
        opacity.toValue = 0
        for animation in [scale, opacity] {
            animation.duration = duration
            animation.timingFunction = Design.Motion.easeOut
            animation.repeatCount = .infinity
            statusDot.pulseRing.add(animation, forKey: "pulse.\(animation.keyPath == "transform.scale" ? "scale" : "opacity")")
        }
    }
}

/// The 8pt status dot together with its pulse ring. The ring's geometry is derived from the
/// dot's own final bounds here — a parent's `layoutSubviews` can run before the dot (nested in
/// stack views) has a size, which used to leave the ring centred on the dot's corner.
private final class StatusDotView: UIView {
    let pulseRing = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        layer.cornerRadius = 4
        pulseRing.lineWidth = 1
        pulseRing.fillColor = nil
        pulseRing.strokeColor = Design.Palette.paperMuted.cgColor
        pulseRing.opacity = 0
        layer.addSublayer(pulseRing)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pulseRing.frame = bounds.insetBy(dx: -4, dy: -4)
        pulseRing.path = UIBezierPath(ovalIn: pulseRing.bounds).cgPath
        CATransaction.commit()
    }
}
