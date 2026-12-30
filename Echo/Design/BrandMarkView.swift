import UIKit

/// `.brand-mark` — the 28pt lime rounded square with the echo waveform, used in the top bar.
final class BrandMarkView: UIView {
    init() {
        super.init(frame: .zero)
        isAccessibilityElement = false
        backgroundColor = Design.Palette.lime
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        clipsToBounds = true

        let icon = VectorIconView(kind: .brandWave, strokeWidth: 1.9)
        icon.tintColor = Design.Palette.ink950
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: Design.Metric.brandIconSize),
            icon.heightAnchor.constraint(equalToConstant: Design.Metric.brandIconSize),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
