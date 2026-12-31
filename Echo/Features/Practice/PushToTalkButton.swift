import UIKit

/// `.ptt` — the single 140pt button the whole app hangs off.
///
/// It is a `UIControl` so the press behaves exactly like the prototype's pointer handling:
/// tracking begins on touch-down (button shrinks), a 200 ms hold fires `onHold`
/// (recording starts), lifting the finger fires `onRelease`, and a system interruption
/// fires `onCancelled`. Sliding a finger off the button does not cancel — the prototype
/// uses pointer capture for the same effect.
final class PushToTalkButton: UIControl {
    var onPressBegan: (() -> Void)?
    var onHold: (() -> Void)?
    var onRelease: (() -> Void)?
    var onCancelled: (() -> Void)?

    private let microphoneIcon = VectorIconView(kind: .microphone, strokeWidth: 1.8)
    private let stopIcon = VectorIconView(kind: .stop, strokeWidth: 2)
    private let titleLabel = UILabel()
    private var holdTimer: Timer?
    private var pressedTransformAnimator: UIViewPropertyAnimator?

    private(set) var isPressed = false {
        didSet { updatePressedTransform() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "pushToTalk.button"
        backgroundColor = Design.Palette.lime
        layer.cornerRadius = Design.Metric.buttonDiameter / 2
        layer.cornerCurve = .continuous
        isMultipleTouchEnabled = false
        tintColor = Design.Palette.ink950

        let iconSize = Design.Metric.buttonIconSize
        let icons: [VectorIconView] = [microphoneIcon, stopIcon]
        for icon in icons {
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.widthAnchor.constraint(equalToConstant: iconSize).isActive = true
            icon.heightAnchor.constraint(equalToConstant: iconSize).isActive = true
        }
        stopIcon.isHidden = true
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [microphoneIcon, stopIcon, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 4
        // The control itself must receive every touch inside the circle, icon and label included.
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Tracking

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        isPressed = true
        scheduleHold()
        onPressBegan?()
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        isPressed = false
        cancelHoldTimer()
        onRelease?()
    }

    override func cancelTracking(with event: UIEvent?) {
        isPressed = false
        cancelHoldTimer()
        onCancelled?()
    }

    /// Drops the pressed look without a touch, e.g. when the 45 s auto-stop kicks in.
    func resetPressed() {
        isPressed = false
        cancelHoldTimer()
    }

    /// Voice Over double-tap (and some automation) activate the control without a touch;
    /// treat that as the same tap a finger would make.
    override func accessibilityActivate() -> Bool {
        onPressBegan?()
        onRelease?()
        return true
    }

    @objc private func holdTimerFired() {
        holdTimer = nil
        onHold?()
    }

    private func scheduleHold() {
        cancelHoldTimer()
        holdTimer = Timer.scheduledTimer(
            timeInterval: Design.Metric.holdDelay,
            target: self,
            selector: #selector(holdTimerFired),
            userInfo: nil,
            repeats: false
        )
    }

    private func cancelHoldTimer() {
        holdTimer?.invalidate()
        holdTimer = nil
    }

    // MARK: Styling

    func configure(for state: PracticeState) {
        UIViewPropertyAnimator.easeOut(duration: 0.18) {
            self.backgroundColor = state.buttonColor
        }.startAnimation()

        titleLabel.style(state.buttonTitle, font: Typography.button, color: Design.Palette.ink950, kernInEm: 0.02)
        microphoneIcon.isHidden = state.showsStopIcon
        stopIcon.isHidden = !state.showsStopIcon

        accessibilityLabel = state.accessibilityLabel
        switch state {
        case .recording: accessibilityHint = "松开完成录音"
        case .playing: accessibilityHint = "轻点停止播放"
        case .idle: accessibilityHint = "按住开始录音"
        default: accessibilityHint = "轻点播放已有录音，按住重新录音"
        }
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "开始录音", target: self, selector: #selector(accessibilityStartRecording)),
            UIAccessibilityCustomAction(name: "完成录音", target: self, selector: #selector(accessibilityFinishRecording)),
        ]
    }

    @objc private func accessibilityStartRecording() -> Bool {
        guard !isPressed else { return false }
        isPressed = true
        onPressBegan?()
        onHold?()
        return true
    }

    @objc private func accessibilityFinishRecording() -> Bool {
        guard isPressed else { return false }
        isPressed = false
        cancelHoldTimer()
        onRelease?()
        return true
    }

    private func updatePressedTransform() {
        pressedTransformAnimator?.stopAnimation(true)
        let scale: CGFloat = isPressed ? 0.955 : 1
        let animator = UIViewPropertyAnimator.easeOut(duration: Design.Motion.fast) {
            self.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
        animator.startAnimation()
        pressedTransformAnimator = animator
    }
}
