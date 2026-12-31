import UIKit

/// The push-to-talk state machine, ported one-to-one from the prototype in `UI/index.html`.
///
/// Flow: a press enters `arming`; once it has been held for 200 ms it becomes `starting`
/// (microphone warm-up) and then `recording`; releasing moves through `stopping` to `ready`.
/// A release before the hold delay counts as a tap, which plays the recording (`playing`)
/// or stops playback. Any failure lands in `error`, keeping the previous recording.
enum PracticeState: CaseIterable {
    case idle
    case arming
    case starting
    case recording
    case stopping
    case ready
    case playing
    case error

    // MARK: Copy (JS `STATUS`, `PTT_LABEL`, `STATE_HINT`, …)

    var statusText: String {
        switch self {
        case .idle: return "待录"
        case .arming: return "继续按住"
        case .starting: return "连接麦克风"
        case .recording: return "正在录音"
        case .stopping: return "保存中"
        case .ready: return "已录好"
        case .playing: return "正在播放"
        case .error: return "无法录音"
        }
    }

    var buttonTitle: String {
        switch self {
        case .idle: return "按住说话"
        case .arming: return "继续按住"
        case .starting: return "正在打开"
        case .recording: return "松开完成"
        case .stopping: return "正在保存"
        case .ready: return "轻点播放\n按住录音"
        case .playing: return "轻点停止"
        case .error: return "按住重试"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .idle: return "按住说话录音，松开完成，录好后轻点播放"
        case .arming: return "继续按住开始录音"
        case .starting: return "正在打开麦克风"
        case .recording: return "松开按钮完成录音"
        case .stopping: return "正在保存录音"
        case .ready: return "按住重新录音，轻点播放已有录音"
        case .playing: return "正在播放录音，轻点按钮停止"
        case .error: return "按住重试录音"
        }
    }

    /// Contextual hint shown under the stage. `nil` means "use the idle/ready default or a pending notice".
    var hint: String? {
        switch self {
        case .arming: return PracticeState.armingHint
        case .starting: return "正在连接麦克风…"
        case .recording: return "松开按钮，完成这段录音。"
        case .stopping: return "正在保存录音…"
        case .playing: return "正在播放你的录音，轻点按钮停止。"
        case .idle, .ready, .error: return nil
        }
    }

    /// Pressing down: with a clip to play, releasing right away plays it instead of recording.
    static let armingHint = "继续按住，马上开始录音…"
    static let armingHintWithRecording = "继续按住，马上开始录音；松开播放录音"

    static let idleHint = "按住下方按钮开始说，录完轻点播放。"
    static let readyHint = "录好了。轻点播放，按住按钮重新录。"

    // MARK: Visual tokens (CSS `[data-state=…]` rules)

    var statusDotColor: UIColor {
        switch self {
        case .idle: return Design.Palette.paperMuted
        case .arming, .starting, .ready, .playing: return Design.Palette.lime
        case .recording, .stopping, .error: return Design.Palette.coral
        }
    }

    /// Duration of the status dot's pulse ring; `nil` when the dot is steady.
    var statusDotPulseDuration: CFTimeInterval? {
        switch self {
        case .starting: return 1.3
        case .recording: return 1.05
        case .playing: return 1.3
        default: return nil
        }
    }

    var stageBorderColor: UIColor {
        switch self {
        case .recording: return Design.Palette.coral.withAlphaComponent(0.38)
        case .ready, .playing: return Design.Palette.lime.withAlphaComponent(0.28)
        case .error: return Design.Palette.coral.withAlphaComponent(0.32)
        case .idle, .arming, .starting, .stopping: return Design.Palette.line
        }
    }

    var waveTint: UIColor {
        switch self {
        case .recording, .stopping: return Design.Palette.coral
        case .error: return Design.Palette.paperMuted
        case .idle, .arming, .starting, .ready, .playing: return Design.Palette.lime
        }
    }

    var waveOpacity: Float {
        switch self {
        case .idle: return 0.55
        case .arming: return 0.85
        case .starting: return 0.5
        case .recording: return 1
        case .stopping: return 0.65
        case .ready, .playing: return 1
        case .error: return 0.45
        }
    }

    /// While recording the wave is driven by the live microphone level instead.
    var waveBreathes: Bool { self == .playing }

    var buttonColor: UIColor {
        switch self {
        case .recording: return Design.Palette.coral
        case .playing: return Design.Palette.paper
        case .starting, .stopping: return Design.Palette.limeStrong
        case .idle, .arming, .ready, .error: return Design.Palette.lime
        }
    }

    var showsStopIcon: Bool { self == .playing }

    var showsPlaybackPanel: Bool { self == .ready || self == .playing }

    var hidesTimer: Bool { self == .ready || self == .playing }

    var hintColor: UIColor {
        self == .error ? Design.Palette.coralStrong : Design.Palette.paperDim
    }
}
