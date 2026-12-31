import UIKit

/// The playback progress bar: the design's 8pt pill track with a lime fill, made scrubbable.
///
/// At rest it looks exactly like the prototype. Touching it reveals a lime knob at the
/// playhead that follows the finger; releasing leaves the clip at that position. Voice Over
/// exposes it as an adjustable element (swipe up / down to skip forwards / backwards).
final class SeekableProgressView: UIControl {
    /// Fires with a 0…1 position while dragging and once per accessibility step.
    var onSeek: ((Double) -> Void)?

    /// How far one Voice Over increment moves, as a fraction of the clip. Set by the owner.
    var accessibilityStep: Double = 0.1

    /// Extra room above and below the 8pt track that still counts as a touch on it.
    static let hitAreaInset: CGFloat = 8

    private let track = UIView()
    private let fill = UIView()
    private let knob = UIView()
    private var fillWidth: NSLayoutConstraint!
    private var knobAnimator: UIViewPropertyAnimator?

    private(set) var progress: Double = 0
    private(set) var isScrubbing = false

    init() {
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityTraits = [.adjustable]
        accessibilityLabel = "播放进度"
        backgroundColor = .clear

        track.backgroundColor = Design.Palette.paper.withAlphaComponent(0.14)
        track.layer.cornerRadius = 4
        track.clipsToBounds = true

        fill.backgroundColor = Design.Palette.lime
        fill.layer.cornerRadius = 4

        knob.backgroundColor = Design.Palette.lime
        knob.layer.cornerRadius = 7
        knob.alpha = 0
        knob.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
        knob.isAccessibilityElement = false

        for view in [track, fill, knob] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        addSubview(track)
        track.addSubview(fill)
        addSubview(knob)

        fillWidth = fill.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            track.topAnchor.constraint(equalTo: topAnchor),
            track.bottomAnchor.constraint(equalTo: bottomAnchor),
            track.leadingAnchor.constraint(equalTo: leadingAnchor),
            track.trailingAnchor.constraint(equalTo: trailingAnchor),
            fill.topAnchor.constraint(equalTo: track.topAnchor),
            fill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
            fill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
            fillWidth,
            knob.centerXAnchor.constraint(equalTo: fill.trailingAnchor),
            knob.centerYAnchor.constraint(equalTo: track.centerYAnchor),
            knob.widthAnchor.constraint(equalToConstant: 14),
            knob.heightAnchor.constraint(equalToConstant: 14),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Model

    /// Repositions the playhead from the playback clock.
    func setProgress(_ progress: Double) {
        self.progress = min(1, max(0, progress))
        applyProgress()
    }

    func isPointInExpandedHitArea(_ point: CGPoint) -> Bool {
        bounds.insetBy(dx: 0, dy: -Self.hitAreaInset).contains(point)
    }

    // MARK: Tracking

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        isScrubbing = true
        setKnobVisible(true)
        seek(to: touch)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        seek(to: touch)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if let touch { seek(to: touch) }
        finishScrubbing()
    }

    override func cancelTracking(with event: UIEvent?) {
        finishScrubbing()
    }

    private func finishScrubbing() {
        isScrubbing = false
        setKnobVisible(false)
    }

    private func seek(to touch: UITouch) {
        let x = touch.location(in: track).x
        let width = bounds.width
        guard width > 0 else { return }
        let ratio = min(1, max(0, Double(x / width)))
        progress = ratio
        applyProgress()
        onSeek?(ratio)
    }

    // MARK: Accessibility

    override func accessibilityIncrement() {
        step(by: accessibilityStep)
    }

    override func accessibilityDecrement() {
        step(by: -accessibilityStep)
    }

    private func step(by delta: Double) {
        let ratio = min(1, max(0, progress + delta))
        progress = ratio
        applyProgress()
        setKnobVisible(true)
        onSeek?(ratio)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.setKnobVisible(false)
        }
    }

    // MARK: Private

    override func layoutSubviews() {
        super.layoutSubviews()
        // The track spans the control, so a resize (rotation, Dynamic Type) rescales the fill.
        fillWidth.constant = bounds.width * CGFloat(progress)
    }

    private func applyProgress() {
        fillWidth.constant = bounds.width * CGFloat(progress)
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func setKnobVisible(_ visible: Bool) {
        knobAnimator?.stopAnimation(true)
        let animator = UIViewPropertyAnimator.easeOut(duration: Design.Motion.fast) {
            self.knob.alpha = visible ? 1 : 0
            self.knob.transform = visible ? .identity : CGAffineTransform(scaleX: 0.5, y: 0.5)
        }
        animator.startAnimation()
        knobAnimator = animator
    }
}
