import UIKit

/// The playback progress bar: the design's 8pt pill track with a lime fill, made scrubbable.
///
/// At rest it looks exactly like the prototype. Touching it reveals a lime knob at the
/// playhead that follows the finger; releasing leaves the clip at that position. Once an
/// A→B range exists, starting a drag on one of its markers moves that marker instead.
/// Voice Over exposes it as an adjustable element (swipe up / down to skip forwards / backwards).
final class SeekableProgressView: UIControl {
    /// Fires with a 0…1 position while dragging and once per accessibility step.
    var onSeek: ((Double) -> Void)?

    /// Fires with the new 0…1 bounds while a repeat marker is dragged.
    var onRepeatRangeChange: ((Double, Double) -> Void)?

    /// How far from a marker (in points) a touch still counts as grabbing it.
    static let markerGrabDistance: CGFloat = 16

    /// How far one Voice Over increment moves, as a fraction of the clip. Set by the owner.
    var accessibilityStep: Double = 0.1

    /// Extra room above and below the 8pt track that still counts as a touch on it.
    static let hitAreaInset: CGFloat = 8

    private let track = UIView()
    private let fill = UIView()
    private let knob = UIView()
    private let repeatSpan = UIView()
    private let repeatMarkerStart = UIView()
    private let repeatMarkerEnd = UIView()
    private var fillWidth: NSLayoutConstraint!
    private var spanLeading: NSLayoutConstraint!
    private var spanWidth: NSLayoutConstraint!
    private var markerStartLeading: NSLayoutConstraint!
    private var markerEndLeading: NSLayoutConstraint!
    private var knobAnimator: UIViewPropertyAnimator?

    private(set) var progress: Double = 0
    private(set) var isScrubbing = false
    private var repeatStart: Double?
    private var repeatEnd: Double?

    private enum DragTarget {
        case playhead
        case repeatStart
        case repeatEnd
    }
    private var dragTarget: DragTarget = .playhead
    /// Keeps the two markers a visible sliver apart so a drag never collapses the range.
    private static let minimumMarkerGap: Double = 0.01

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

        // A→B repeat range: a lighter band between the two points plus thin markers.
        repeatSpan.backgroundColor = Design.Palette.paper.withAlphaComponent(0.35)
        repeatSpan.isHidden = true
        for marker in [repeatMarkerStart, repeatMarkerEnd] {
            marker.backgroundColor = Design.Palette.paperStrong
            marker.layer.cornerRadius = 1
            marker.isHidden = true
            marker.isAccessibilityElement = false
        }

        for view in [track, fill, knob, repeatSpan, repeatMarkerStart, repeatMarkerEnd] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        addSubview(track)
        track.addSubview(fill)
        track.insertSubview(repeatSpan, belowSubview: fill)
        track.addSubview(repeatMarkerStart)
        track.addSubview(repeatMarkerEnd)
        addSubview(knob)

        fillWidth = fill.widthAnchor.constraint(equalToConstant: 0)
        spanLeading = repeatSpan.leadingAnchor.constraint(equalTo: track.leadingAnchor)
        spanWidth = repeatSpan.widthAnchor.constraint(equalToConstant: 0)
        markerStartLeading = repeatMarkerStart.leadingAnchor.constraint(equalTo: track.leadingAnchor)
        markerEndLeading = repeatMarkerEnd.leadingAnchor.constraint(equalTo: track.leadingAnchor)
        NSLayoutConstraint.activate([
            track.topAnchor.constraint(equalTo: topAnchor),
            track.bottomAnchor.constraint(equalTo: bottomAnchor),
            track.leadingAnchor.constraint(equalTo: leadingAnchor),
            track.trailingAnchor.constraint(equalTo: trailingAnchor),
            repeatSpan.topAnchor.constraint(equalTo: track.topAnchor),
            repeatSpan.bottomAnchor.constraint(equalTo: track.bottomAnchor),
            spanLeading,
            spanWidth,
            fill.topAnchor.constraint(equalTo: track.topAnchor),
            fill.bottomAnchor.constraint(equalTo: track.bottomAnchor),
            fill.leadingAnchor.constraint(equalTo: track.leadingAnchor),
            fillWidth,
            repeatMarkerStart.topAnchor.constraint(equalTo: track.topAnchor),
            repeatMarkerStart.bottomAnchor.constraint(equalTo: track.bottomAnchor),
            repeatMarkerStart.widthAnchor.constraint(equalToConstant: 2),
            markerStartLeading,
            repeatMarkerEnd.topAnchor.constraint(equalTo: track.topAnchor),
            repeatMarkerEnd.bottomAnchor.constraint(equalTo: track.bottomAnchor),
            repeatMarkerEnd.widthAnchor.constraint(equalToConstant: 2),
            markerEndLeading,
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

    /// Shows the A→B repeat range as a band between the two points; `nil` clears it.
    func setRepeatRange(start: Double?, end: Double?) {
        repeatStart = start
        repeatEnd = end
        let visible = start != nil && end != nil
        repeatSpan.isHidden = !visible
        repeatMarkerStart.isHidden = start == nil
        repeatMarkerEnd.isHidden = end == nil
        applyRepeatRange()
    }

    func isPointInExpandedHitArea(_ point: CGPoint) -> Bool {
        bounds.insetBy(dx: 0, dy: -Self.hitAreaInset).contains(point)
    }

    // MARK: Tracking

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        isScrubbing = true
        dragTarget = dragTarget(for: touch)
        switch dragTarget {
        case .playhead:
            setKnobVisible(true)
            seek(to: touch)
        case .repeatStart, .repeatEnd:
            setMarkerHighlight(dragTarget)
            dragMarker(to: touch)
        }
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        switch dragTarget {
        case .playhead: seek(to: touch)
        case .repeatStart, .repeatEnd: dragMarker(to: touch)
        }
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if let touch { _ = continueTracking(touch, with: event) }
        finishScrubbing()
    }

    override func cancelTracking(with event: UIEvent?) {
        finishScrubbing()
    }

    private func finishScrubbing() {
        isScrubbing = false
        setKnobVisible(false)
        setMarkerHighlight(nil)
    }

    /// A touch on a marker grabs it; otherwise the drag scrubs the playhead.
    private func dragTarget(for touch: UITouch) -> DragTarget {
        let x = touch.location(in: track).x
        let width = bounds.width
        guard width > 0 else { return .playhead }
        func distance(_ ratio: Double?) -> CGFloat {
            guard let ratio else { return .greatestFiniteMagnitude }
            return abs(CGFloat(ratio) * width - x)
        }
        let toStart = distance(repeatStart)
        let toEnd = distance(repeatEnd)
        let reach = Self.markerGrabDistance
        if toStart <= reach, toStart <= toEnd { return .repeatStart }
        if toEnd <= reach { return .repeatEnd }
        return .playhead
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

    /// Moves the grabbed marker, never past the other one.
    private func dragMarker(to touch: UITouch) {
        let x = touch.location(in: track).x
        let width = bounds.width
        guard width > 0, let start = repeatStart, let end = repeatEnd else { return }
        let ratio = min(1, max(0, Double(x / width)))
        switch dragTarget {
        case .repeatStart:
            repeatStart = min(ratio, end - Self.minimumMarkerGap)
        case .repeatEnd:
            repeatEnd = max(ratio, start + Self.minimumMarkerGap)
        case .playhead:
            return
        }
        applyRepeatRange()
        if let start = repeatStart, let end = repeatEnd {
            onRepeatRangeChange?(start, end)
        }
    }

    private func setMarkerHighlight(_ target: DragTarget?) {
        let highlight = { (marker: UIView, on: Bool) in
            marker.backgroundColor = on ? Design.Palette.lime : Design.Palette.paperStrong
        }
        highlight(repeatMarkerStart, target == .repeatStart)
        highlight(repeatMarkerEnd, target == .repeatEnd)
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
        // The track spans the control, so a resize (rotation, Dynamic Type) rescales
        // everything. Only constants are touched here — no nested layout pass.
        fillWidth.constant = bounds.width * CGFloat(progress)
        applyRepeatRange()
    }

    private func applyProgress() {
        fillWidth.constant = bounds.width * CGFloat(progress)
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func applyRepeatRange() {
        let width = bounds.width
        if let start = repeatStart {
            markerStartLeading.constant = width * CGFloat(start) - 1
        }
        if let end = repeatEnd {
            markerEndLeading.constant = width * CGFloat(end) - 1
        }
        if let start = repeatStart, let end = repeatEnd {
            spanLeading.constant = width * CGFloat(start)
            spanWidth.constant = width * CGFloat(end - start)
        }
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
