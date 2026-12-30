import UIKit

/// `.stage` — the status card: status chip + timer on top, the wave, and (once there is
/// a recording) a playback panel with a progress bar.
final class StageView: UIView {
    struct Model {
        let state: PracticeState
        let statusText: String
        let timerText: String
        let showsTimer: Bool
        let showsPlayback: Bool
    }

    let waveform = WaveformView()

    private let statusDot = UIView()
    private let pulseRing = CAShapeLayer()
    private var pulseDuration: CFTimeInterval?
    private let statusLabel = UILabel()
    private let timerLabel = UILabel()

    private let playbackPanel = UIView()
    private let playbackLabel = UILabel()
    private let playbackTimeLabel = UILabel()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private var progressFillWidth: NSLayoutConstraint!
    private var progress: CGFloat = 0
    private var panelIsShown = false

    init() {
        super.init(frame: .zero)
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
            waveform.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        playbackPanel.isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private lazy var statusHeadView: UIView = {
        let head = UIView()
        head.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([head.heightAnchor.constraint(equalToConstant: Design.Metric.stageHeadHeight)])

        statusDot.layer.cornerRadius = 4
        statusDot.backgroundColor = Design.Palette.paperMuted

        pulseRing.lineWidth = 1
        pulseRing.fillColor = nil
        pulseRing.strokeColor = Design.Palette.paperMuted.cgColor
        pulseRing.opacity = 0
        statusDot.layer.addSublayer(pulseRing)

        statusLabel.style(PracticeState.idle.statusText, font: Typography.status, color: Design.Palette.paperDim, kernInEm: 0.02)
        timerLabel.style("00:00.000", font: Typography.timer, color: Design.Palette.paperDim)
        timerLabel.textAlignment = .right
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
        playbackTimeLabel.textAlignment = .right
        playbackTimeLabel.setContentHuggingPriority(.required, for: .horizontal)
        playbackTimeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let meta = UIStackView(arrangedSubviews: [playbackLabel, playbackTimeLabel])
        meta.axis = .horizontal
        meta.alignment = .lastBaseline
        meta.distribution = .equalSpacing
        meta.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([meta.heightAnchor.constraint(equalToConstant: 20)])

        progressTrack.backgroundColor = Design.Palette.paper.withAlphaComponent(0.14)
        progressTrack.layer.cornerRadius = 4
        progressTrack.clipsToBounds = true
        progressFill.backgroundColor = Design.Palette.lime
        progressFill.layer.cornerRadius = 4
        progressFill.translatesAutoresizingMaskIntoConstraints = false
        progressFillWidth = progressFill.widthAnchor.constraint(equalToConstant: 0)
        progressTrack.addSubview(progressFill)

        let panelStack = UIStackView(arrangedSubviews: [meta, progressTrack])
        panelStack.axis = .vertical
        panelStack.spacing = 8
        panelStack.translatesAutoresizingMaskIntoConstraints = false
        playbackPanel.addSubview(panelStack)
        NSLayoutConstraint.activate([
            panelStack.topAnchor.constraint(equalTo: playbackPanel.topAnchor),
            panelStack.bottomAnchor.constraint(equalTo: playbackPanel.bottomAnchor),
            panelStack.leadingAnchor.constraint(equalTo: playbackPanel.leadingAnchor),
            panelStack.trailingAnchor.constraint(equalTo: playbackPanel.trailingAnchor),
            progressTrack.heightAnchor.constraint(equalToConstant: 8),
            progressFill.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            progressFill.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor),
            progressFill.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            progressFillWidth,
        ])
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        pulseRing.frame = statusDot.bounds.insetBy(dx: -4, dy: -4)
        pulseRing.path = UIBezierPath(ovalIn: pulseRing.bounds).cgPath
        applyProgress()
    }

    // MARK: Updates

    /// Applies everything derived from the state. Called on every state change.
    func configure(_ model: Model) {
        statusLabel.style(model.statusText, font: Typography.status, color: Design.Palette.paperDim, kernInEm: 0.02)
        UIViewPropertyAnimator.easeOut(duration: Design.Motion.base) {
            self.statusDot.backgroundColor = model.state.statusDotColor
            self.timerLabel.alpha = model.showsTimer ? 1 : 0
        }.startAnimation()
        animateLayer(Design.Motion.base) {
            layer.borderColor = model.state.stageBorderColor.cgColor
            pulseRing.strokeColor = model.state.statusDotColor.cgColor
        }
        updatePulse(duration: model.state.statusDotPulseDuration)
        setTimerText(model.timerText)
        waveform.setTint(model.state.waveTint, opacity: model.state.waveOpacity)
        waveform.setBreathing(model.state.waveBreathes)
        setPlaybackPanelShown(model.showsPlayback)
    }

    /// Hot path while recording — plain text update, no state churn.
    func setTimerText(_ text: String) {
        guard timerLabel.attributedText?.string != text else { return }
        timerLabel.style(text, font: Typography.timer, color: Design.Palette.paperDim)
    }

    /// Hot path while playing.
    func setPlayback(current: TimeInterval, total: TimeInterval, progress: Double) {
        let currentText = DurationFormat.string(from: current)
        let totalText = DurationFormat.string(from: total)
        let time = NSMutableAttributedString(
            attributedString: .styled(currentText, font: Typography.playbackCurrent, color: Design.Palette.paperStrong)
        )
        time.append(.styled(" / ", font: Typography.playbackTotal, color: Design.Palette.paperMuted))
        time.append(.styled(totalText, font: Typography.playbackTotal, color: Design.Palette.paperMuted))
        playbackTimeLabel.attributedText = time
        self.progress = CGFloat(min(1, max(0, progress)))
        applyProgress()
    }

    private func applyProgress() {
        progressFillWidth.constant = progressTrack.bounds.width * progress
    }

    /// Rewinds the progress display to the start while keeping the clip's length.
    func resetPlayback(total: TimeInterval) {
        setPlayback(current: 0, total: total, progress: 0)
    }

    // MARK: Private

    private func setPlaybackPanelShown(_ shown: Bool) {
        guard shown != panelIsShown else { return }
        panelIsShown = shown
        if shown {
            // `@keyframes playback-in` — 180 ms fade + 4 pt slide.
            playbackPanel.isHidden = false
            playbackPanel.alpha = 0
            playbackPanel.transform = CGAffineTransform(translationX: 0, y: 4)
            UIViewPropertyAnimator.easeOut(duration: 0.18) {
                self.playbackPanel.alpha = 1
                self.playbackPanel.transform = .identity
            }.startAnimation()
        } else {
            playbackPanel.isHidden = true
        }
    }

    private func updatePulse(duration: CFTimeInterval?) {
        if let previous = pulseDuration, previous == duration,
           pulseRing.animation(forKey: "pulse.scale") != nil || UIAccessibility.isReduceMotionEnabled {
            return
        }
        pulseDuration = duration
        pulseRing.removeAnimation(forKey: "pulse.scale")
        pulseRing.removeAnimation(forKey: "pulse.opacity")

        guard let duration, !UIAccessibility.isReduceMotionEnabled else {
            // Reduced-motion fallback from the CSS: a steady, slightly enlarged ring.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            pulseRing.opacity = duration == nil ? 0 : 0.55
            pulseRing.transform = duration == nil ? CATransform3DMakeScale(0.7, 0.7, 1) : CATransform3DMakeScale(1.25, 1.25, 1)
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
            pulseRing.add(animation, forKey: "pulse.\(animation.keyPath == "transform.scale" ? "scale" : "opacity")")
        }
    }
}
