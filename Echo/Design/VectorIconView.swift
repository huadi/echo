import UIKit

/// Draws the hand-authored SVG paths from the design, so the brand mark and the button
/// icons match the export exactly instead of approximating them with SF Symbols.
final class VectorIconView: UIView {
    enum Kind {
        /// Brand waveform — 20×20 viewBox, 1.9 stroke.
        case brandWave
        /// Microphone outline — 24×24 viewBox, 1.8 stroke.
        case microphone
        /// Stop square — 24×24 viewBox, 2 stroke.
        case stop

        var unit: CGFloat { self == .brandWave ? 20 : 24 }
    }

    let kind: Kind
    private let strokeWidth: CGFloat

    init(kind: Kind, strokeWidth: CGFloat) {
        self.kind = kind
        self.strokeWidth = strokeWidth
        super.init(frame: .zero)
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }
        let scale = side / kind.unit

        context.saveGState()
        context.translateBy(x: (bounds.width - side) / 2, y: (bounds.height - side) / 2)
        context.scaleBy(x: scale, y: scale)
        context.setLineWidth(strokeWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        tintColor.setStroke()
        path(for: kind).stroke()
        context.restoreGState()
    }

    private func path(for kind: Kind) -> UIBezierPath {
        switch kind {
        case .brandWave:
            // M3 10h1.4 M7 6.2v7.6 M10.5 3.6v12.8 M14 6.8v6.4 M17 9.2v1.6
            let path = UIBezierPath()
            let strokes: [(CGPoint, CGPoint)] = [
                (CGPoint(x: 3, y: 10), CGPoint(x: 4.4, y: 10)),
                (CGPoint(x: 7, y: 6.2), CGPoint(x: 7, y: 13.8)),
                (CGPoint(x: 10.5, y: 3.6), CGPoint(x: 10.5, y: 16.4)),
                (CGPoint(x: 14, y: 6.8), CGPoint(x: 14, y: 13.2)),
                (CGPoint(x: 17, y: 9.2), CGPoint(x: 17, y: 10.8)),
            ]
            for (from, to) in strokes {
                path.move(to: from)
                path.addLine(to: to)
            }
            return path

        case .microphone:
            // <rect x=9 y=3 width=6 height=11 rx=3/> M5.75 10.75v.75a6.25 6.25 0 0 0 12.5 0v-.75 M12 17.75v3 M8.75 20.75h6.5
            let path = UIBezierPath(roundedRect: CGRect(x: 9, y: 3, width: 6, height: 11), cornerRadius: 3)
            path.move(to: CGPoint(x: 5.75, y: 10.75))
            path.addLine(to: CGPoint(x: 5.75, y: 11.5))
            path.addArc(withCenter: CGPoint(x: 12, y: 11.5), radius: 6.25, startAngle: .pi, endAngle: 0, clockwise: false)
            path.addLine(to: CGPoint(x: 18.25, y: 10.75))
            path.move(to: CGPoint(x: 12, y: 17.75))
            path.addLine(to: CGPoint(x: 12, y: 20.75))
            path.move(to: CGPoint(x: 8.75, y: 20.75))
            path.addLine(to: CGPoint(x: 15.25, y: 20.75))
            return path

        case .stop:
            // <rect x=7 y=7 width=10 height=10 rx=2/>
            return UIBezierPath(roundedRect: CGRect(x: 7, y: 7, width: 10, height: 10), cornerRadius: 2)
        }
    }
}
