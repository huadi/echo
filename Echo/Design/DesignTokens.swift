import UIKit

/// Design tokens for echo, extracted from the CSS custom properties in `UI/index.html`.
///
/// Every color, type size, radius and motion curve in the app is read from here so the
/// implementation stays a faithful port of the design contract rather than a reinterpretation.
enum Design {
    enum Palette {
        // Ink — backgrounds and surfaces
        static let ink950 = UIColor(hex: 0x0A1416)        // --ink-950  page background
        static let ink850 = UIColor(hex: 0x101F22)        // --ink-850  stage surface
        static let ink800 = UIColor(hex: 0x14272B)        // --ink-800  secondary controls

        // Paper — foreground text
        static let paper = UIColor(hex: 0xF4F1E8)         // --paper
        static let paperStrong = UIColor(hex: 0xFFFDF5)   // --paper-strong
        static let paperDim = UIColor(hex: 0xC0CBC7)      // --paper-dim   hints, timer
        static let paperMuted = UIColor(hex: 0x91A39F)    // --paper-muted legend, muted labels
        static let line = paper.withAlphaComponent(0.12)  // --line

        // Accents
        static let lime = UIColor(hex: 0xD5F36B)          // --lime
        static let limeStrong = UIColor(hex: 0xE6FF90)    // --lime-strong
        static let coral = UIColor(hex: 0xFF846F)         // --coral
        static let coralStrong = UIColor(hex: 0xFFA08E)   // --coral-strong
    }

    enum Metric {
        // Layout rhythm (.app / .stage / .deck)
        static let appPaddingTop: CGFloat = 12
        static let appPaddingBottom: CGFloat = 10
        static let appPaddingHorizontal: CGFloat = 20
        static let topBarHeight: CGFloat = 44
        static let brandMarkSize: CGFloat = 28
        static let brandIconSize: CGFloat = 18
        static let stageCornerRadius: CGFloat = 24
        static let stagePaddingVertical: CGFloat = 12
        static let stagePaddingHorizontal: CGFloat = 16
        static let stageHeadHeight: CGFloat = 24
        static let stageWrapTopPadding: CGFloat = 16
        static let hintMinHeight: CGFloat = 20

        // Waveform (.wave)
        static let waveBarCount = 30
        static let waveBarWidth: CGFloat = 3
        static let waveHeight: CGFloat = 48

        // Push-to-talk (.ptt / .ptt-halo / .ptt-orbit)
        static let buttonDiameter: CGFloat = 140
        static let haloDiameter: CGFloat = 144
        static let haloBorderWidth: CGFloat = 2
        static let orbitWidth: CGFloat = 160
        static let orbitHeight: CGFloat = 152
        static let buttonIconSize: CGFloat = 26

        // Timing constants from the prototype's state machine
        static let holdDelay: TimeInterval = 0.2      // HOLD_MS
        static let minRecordDuration: TimeInterval = 0.3   // MIN_RECORD_MS
        static let maxRecordDuration: TimeInterval = 45    // MAX_RECORD_SECONDS
        /// Shortest A→B span worth looping.
        static let minRepeatSpan: TimeInterval = 0.3
    }

    enum Motion {
        /// `cubic-bezier(0.22, 0.8, 0.28, 1)` — --ease-out
        static let easeOut = CAMediaTimingFunction(controlPoints: 0.22, 0.8, 0.28, 1)
        static let fast: CFTimeInterval = 0.16       // --dur-fast
        static let base: CFTimeInterval = 0.22       // --dur-base
    }
}

/// Type scale. Sizes are the ones in the export; each font is wired to the matching
/// Dynamic Type text style so the app respects the user's preferred size, capped so the
/// fixed-geometry stage and button keep their proportions.
enum Typography {
    private static func display(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let name: String
        switch weight {
        case .bold: name = "AvenirNext-Bold"
        case .semibold, .medium: name = "AvenirNext-DemiBold"
        case .heavy: name = "AvenirNext-Heavy"
        default: name = "AvenirNext-Regular"
        }
        return UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: weight)
    }

    private static func scaled(_ font: UIFont, style: UIFont.TextStyle, cap: CGFloat = 1.5) -> UIFont {
        UIFontMetrics(forTextStyle: style).scaledFont(for: font, maximumPointSize: ceil(font.pointSize * cap))
    }

    /// Tabular time readouts are data, not copy; they scale gently so they never squeeze
    /// their labels at accessibility sizes.
    private static func scaledData(_ font: UIFont, style: UIFont.TextStyle) -> UIFont {
        scaled(font, style: style, cap: 1.2)
    }

    /// .brand-name — Avenir Next 700 / 22
    static var brand: UIFont { scaled(display(22, weight: .bold), style: .title2) }
    /// .status-chip — 600 / 12
    static var status: UIFont { scaled(.systemFont(ofSize: 12, weight: .semibold), style: .caption1) }
    /// .timer — SF Mono 500 / 12
    static var timer: UIFont { scaledData(.monospacedSystemFont(ofSize: 12, weight: .medium), style: .caption1) }
    /// .playback-label — 600 / 12
    static var playbackLabel: UIFont { scaled(.systemFont(ofSize: 12, weight: .semibold), style: .caption1) }
    /// .playback-total — SF Mono / 12
    static var playbackTotal: UIFont { scaledData(.monospacedSystemFont(ofSize: 12, weight: .regular), style: .caption1) }
    /// .playback-current — SF Mono 600 / 15
    static var playbackCurrent: UIFont { scaledData(.monospacedSystemFont(ofSize: 15, weight: .semibold), style: .callout) }
    /// .hint — 400 / 15
    static var hint: UIFont { scaled(.systemFont(ofSize: 15, weight: .regular), style: .subheadline) }
    /// .ptt-label — 700 / 16
    static var button: UIFont { scaled(.systemFont(ofSize: 16, weight: .bold), style: .callout) }
    /// .gesture-legend — 500 / 13
    static var legend: UIFont { scaled(.systemFont(ofSize: 13, weight: .medium), style: .footnote) }
    /// A→B button — 600 / 15
    static var repeatButton: UIFont { scaled(.systemFont(ofSize: 15, weight: .semibold), style: .subheadline, cap: 1.3) }
}
