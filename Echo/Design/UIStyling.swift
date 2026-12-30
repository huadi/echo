import UIKit

extension UIColor {
    /// `UIColor(hex: 0xRRGGBB)` for the hex tokens in the design.
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }
}

extension NSAttributedString {
    /// Builds styled text with letter tracking expressed in em — the unit the design's CSS uses.
    static func styled(_ text: String, font: UIFont, color: UIColor, kernInEm kern: CGFloat = 0) -> NSAttributedString {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .kern: font.pointSize * kern,
        ]
        return NSAttributedString(string: text, attributes: attributes)
    }
}

extension UILabel {
    /// Assigns styled text and opts the label into Dynamic Type for that font.
    func style(_ text: String, font: UIFont, color: UIColor, kernInEm kern: CGFloat = 0) {
        adjustsFontForContentSizeCategory = true
        attributedText = .styled(text, font: font, color: color, kernInEm: kern)
    }
}

extension UIViewPropertyAnimator {
    /// An animator that uses the design's `--ease-out` curve.
    static func easeOut(duration: CFTimeInterval, animations: @escaping () -> Void) -> UIViewPropertyAnimator {
        UIViewPropertyAnimator(duration: duration, controlPoint1: CGPoint(x: 0.22, y: 0.8), controlPoint2: CGPoint(x: 0.28, y: 1), animations: animations)
    }
}

/// Wraps layer mutations in an explicit transaction so implicit animations use the design's timing.
func animateLayer(_ duration: CFTimeInterval, timing: CAMediaTimingFunction = Design.Motion.easeOut, _ changes: () -> Void) {
    CATransaction.begin()
    CATransaction.setAnimationDuration(duration)
    CATransaction.setAnimationTimingFunction(timing)
    changes()
    CATransaction.commit()
}
