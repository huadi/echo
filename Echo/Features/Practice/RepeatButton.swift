import UIKit

/// The A→B repeat button beside the push-to-talk button.
///
/// Tapping it marks the repeat start, then the end (at wherever the playhead is — e.g.
/// after scrubbing), then starts looping that range, then stops. The letter highlights
/// show how far along that sequence the user is.
final class RepeatButton: UIButton {
    enum Mode {
        /// No clip to repeat.
        case disabled
        /// Nothing marked yet.
        case empty
        /// Start point set.
        case startSet
        /// Both points set: tapping starts the loop.
        case ready
        /// Looping A→B: tapping stops.
        case repeating

        var accessibilityLabel: String {
            switch self {
            case .disabled: return "复读功能需要先录音"
            case .empty: return "在当前位置标记复读起点"
            case .startSet: return "在当前位置标记复读终点"
            case .ready: return "开始复读"
            case .repeating: return "停止复读"
            }
        }
    }

    private enum Constants {
        static let title = "A→B"
        static let font = Typography.repeatButton
        static let size = CGSize(width: 84, height: 44)
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : 1 }
    }

    init() {
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "repeat.button"
        accessibilityHint = "点按标记起点、终点或开始复读；长按清除区间"
        layer.cornerRadius = Constants.size.height / 2
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = Design.Palette.line.cgColor
        configure(.disabled)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    static var fittingSize: CGSize { Constants.size }

    func configure(_ mode: Mode) {
        isEnabled = mode != .disabled
        accessibilityLabel = mode.accessibilityLabel

        let ink = Design.Palette.ink950
        let paper = Design.Palette.paper
        let lime = Design.Palette.lime
        let muted = Design.Palette.paperMuted
        let title = Constants.title
        var background = Design.Palette.ink800
        var border = Design.Palette.line
        var pieces: [(String, UIColor)] = []

        switch mode {
        case .disabled:
            pieces = [(title, muted.withAlphaComponent(0.6))]
        case .empty:
            pieces = [(title, paper)]
        case .startSet:
            pieces = [("A", lime), ("→B", paper)]
        case .ready:
            pieces = [(title, lime)]
            border = lime.withAlphaComponent(0.45)
        case .repeating:
            background = lime
            border = lime
            pieces = [(title, ink)]
        }

        let text = NSMutableAttributedString()
        for (piece, color) in pieces {
            text.append(.styled(piece, font: Constants.font, color: color, kernInEm: 0.02))
        }
        setAttributedTitle(text, for: .normal)

        UIViewPropertyAnimator.easeOut(duration: Design.Motion.base) {
            self.backgroundColor = background
            self.layer.borderColor = border.cgColor
            self.alpha = mode == .disabled ? 0.45 : 1
        }.startAnimation()
    }
}
