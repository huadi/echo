import UIKit

/// `.ptt-halo` — the 144pt ring around the push-to-talk button.
///
/// States come straight from the CSS: hidden at idle, a 200 ms "charge" while arming,
/// a breathing loop while connecting / recording / playing, and a steady ring otherwise.
final class HaloView: UIView {
    private enum AnimationKey {
        static let chargeOpacity = "charge.opacity"
        static let chargeTransform = "charge.transform"
        static let chargeBorder = "charge.borderColor"
        static let breatheOpacity = "breathe.opacity"
        static let breatheTransform = "breathe.transform"
    }

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = .clear
        layer.borderWidth = Design.Metric.haloBorderWidth
        layer.cornerRadius = Design.Metric.haloDiameter / 2
        layer.cornerCurve = .continuous
        layer.borderColor = Design.Palette.lime.cgColor
        layer.opacity = 0
        layer.transform = CATransform3DMakeScale(1.06, 1.06, 1)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func update(for state: PracticeState) {
        layer.removeAnimation(forKey: AnimationKey.chargeOpacity)
        layer.removeAnimation(forKey: AnimationKey.chargeTransform)
        layer.removeAnimation(forKey: AnimationKey.chargeBorder)
        layer.removeAnimation(forKey: AnimationKey.breatheOpacity)
        layer.removeAnimation(forKey: AnimationKey.breatheTransform)

        switch state {
        case .idle:
            set(color: Design.Palette.lime, opacity: 0, scale: 1.06, animated: true)

        case .arming:
            if UIAccessibility.isReduceMotionEnabled {
                set(color: Design.Palette.coral, opacity: 1, scale: 1, animated: false)
            } else {
                charge()
            }

        case .starting:
            breathe(color: Design.Palette.coral, duration: 0.9, fullOpacity: 0.95)
        case .recording:
            breathe(color: Design.Palette.coral, duration: 1.05)
        case .playing:
            breathe(color: Design.Palette.lime, duration: 1.2)

        case .stopping:
            set(color: Design.Palette.coral, opacity: 0.85, scale: 1, animated: true)
        case .ready:
            set(color: Design.Palette.lime, opacity: 0.55, scale: 1.015, animated: true)
        case .error:
            set(color: Design.Palette.coral, opacity: 0.85, scale: 1.015, animated: true)
        }
    }

    // MARK: Private

    private func set(color: UIColor, opacity: Float, scale: CGFloat, animated: Bool) {
        let duration = animated ? 0.18 : 0
        let transform = CATransform3DMakeScale(scale, scale, 1)
        animate(keyPath: "opacity", to: opacity, duration: duration)
        animate(keyPath: "transform", to: NSValue(caTransform3D: transform), duration: duration)
        animate(keyPath: "borderColor", to: color.cgColor, duration: duration)
        // The animations only cover the transition; the model values are what remains after.
        layer.opacity = opacity
        layer.transform = transform
        layer.borderColor = color.cgColor
    }

    /// `@keyframes halo-charge` — lime at 20 % collapses into a solid coral ring in 200 ms.
    private func charge() {
        let fromOpacity: Float = 0.2
        let fromScale = CATransform3DMakeScale(1.07, 1.07, 1)
        let fromColor = Design.Palette.lime.cgColor

        layer.opacity = 1
        layer.transform = CATransform3DMakeScale(1, 1, 1)
        layer.borderColor = Design.Palette.coral.cgColor

        let timing = CAMediaTimingFunction(name: .linear)
        animate(keyPath: AnimationKey.chargeOpacity, property: "opacity", from: fromOpacity, to: Float(1), duration: 0.2, timing: timing)
        animate(keyPath: AnimationKey.chargeTransform, property: "transform", from: NSValue(caTransform3D: fromScale), to: NSValue(caTransform3D: CATransform3DIdentity), duration: 0.2, timing: timing)
        animate(keyPath: AnimationKey.chargeBorder, property: "borderColor", from: fromColor, to: Design.Palette.coral.cgColor, duration: 0.2, timing: timing)
    }

    /// `@keyframes halo-breathe` — the ring swells to 1.075 and fades to 28 %, then back.
    private func breathe(color: UIColor, duration: CFTimeInterval, fullOpacity: Float = 1) {
        layer.borderColor = color.cgColor
        layer.opacity = fullOpacity
        layer.transform = CATransform3DIdentity

        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)
        animate(
            keyPath: AnimationKey.breatheTransform, property: "transform",
            from: NSValue(caTransform3D: CATransform3DIdentity),
            to: NSValue(caTransform3D: CATransform3DMakeScale(1.075, 1.075, 1)),
            duration: duration, timing: timing, autoreverses: true, repeats: true
        )
        animate(
            keyPath: AnimationKey.breatheOpacity, property: "opacity",
            from: fullOpacity, to: Float(0.28),
            duration: duration, timing: timing, autoreverses: true, repeats: true
        )
    }

    private func animate(keyPath: String, to value: Any, duration: CFTimeInterval) {
        let from = layer.presentation()?.value(forKeyPath: keyPath) ?? layer.value(forKeyPath: keyPath)
        animate(keyPath: keyPath, property: keyPath, from: from, to: value, duration: duration)
    }

    private func animate(keyPath: String, property: String, from: Any?, to: Any, duration: CFTimeInterval,
                         timing: CAMediaTimingFunction = Design.Motion.easeOut, autoreverses: Bool = false, repeats: Bool = false) {
        guard duration > 0 else { return }
        let animation = CABasicAnimation(keyPath: property)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.timingFunction = timing
        animation.autoreverses = autoreverses
        animation.repeatCount = repeats ? .infinity : 0
        layer.add(animation, forKey: keyPath)
    }
}
