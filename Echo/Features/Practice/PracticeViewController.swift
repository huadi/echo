import UIKit
import AVFoundation
import QuartzCore

/// echo's single screen: hold to record, release to finish, tap to play back.
///
/// The interaction is a direct port of the prototype's JS (`startHold`, `endHold`,
/// `beginRecording`, `finishRecording`, `finalizeRecording`, `handleTap`), plus the
/// system events iOS adds on top: audio interruptions, route changes and backgrounding.
@MainActor
final class PracticeViewController: UIViewController {
    // MARK: - Views

    private let brandMark = BrandMarkView()
    private let brandName = UILabel()
    private let stageView = StageView()
    private let hintLabel = UILabel()
    private let halo = HaloView()
    private let pushToTalkButton = PushToTalkButton()
    private let repeatButton = RepeatButton()

    // MARK: - Audio

    private let recorder = EchoRecorder()
    private let player = EchoPlayer()

    // MARK: - State (mirrors the prototype's variables)

    private var state: PracticeState = .idle
    private var notice = ""
    private var errorMessage = ""
    private var errorStatus = ""

    private var hasRecording = false
    private var recordedURL: URL?
    private var recordedDuration: TimeInterval = 0
    private var recordingEnvelope: [CGFloat]?

    private var holdActive = false
    private var wasPlayingOnPress = false
    /// A→B repeat range (seconds into the clip) and whether it is looping right now.
    private var repeatStart: TimeInterval?
    private var repeatEnd: TimeInterval?
    private var isRepeating = false
    private var repeatHint: String?
    /// Marks A or B while playing: the confirmation is shown briefly, then the playing hint returns.
    private var repeatFeedbackUntil: TimeInterval = 0
    private var repeatFeedbackTimer: Timer?
    private var attemptID = 0
    private var recordingStartedAt: TimeInterval = 0
    private var pendingDuration: TimeInterval = 0
    private var pendingNotice = ""
    /// A notice that was shown when a clip was auto-played, repeated once playback is over.
    private var pendingPlaybackNotice = ""
    private var tickTimer: Timer?
    #if DEBUG
    /// Hooks for `-echo-preview` (see the design-review extension at the bottom of this file).
    var previewLevelProvider: (() -> Double)?
    var previewPlaybackStartedAt: TimeInterval?
    #endif

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Design.Palette.ink950
        buildLayout()

        player.onFinish = { [weak self] success in
            self?.playbackFinished(successfully: success)
        }
        stageView.onSeek = { [weak self] ratio in
            self?.seek(toRatio: ratio)
        }
        stageView.onRepeatRangeChange = { [weak self] start, end in
            self?.repeatRangeDragged(startRatio: start, endRatio: end)
        }
        repeatButton.addTarget(self, action: #selector(repeatButtonTapped), for: .touchUpInside)
        // Holding the button clears the range (the recognizer cancels the tap for us).
        let clearPress = UILongPressGestureRecognizer(target: self, action: #selector(repeatButtonLongPressed(_:)))
        clearPress.minimumPressDuration = 0.6
        repeatButton.addGestureRecognizer(clearPress)
        pushToTalkButton.onPressBegan = { [weak self] in self?.pressBegan() }
        pushToTalkButton.onHold = { [weak self] in self?.holdDelayElapsed() }
        pushToTalkButton.onRelease = { [weak self] in self?.pressReleased() }
        pushToTalkButton.onCancelled = { [weak self] in self?.pressCancelled() }

        observeSystemEvents()
        setState(.idle)
        #if DEBUG
        applyPreviewIfRequested()
        #endif
    }

    deinit {
        tickTimer?.invalidate()
    }

    // MARK: - Layout

    private func buildLayout() {
        // `.app` — safe area plus the 12 / 20 / 10 padding of the design.
        let app = UIView()
        app.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(app)
        // Phone-width column: edge-to-edge with the design's 20pt gutters on phones,
        // capped at 560pt and centred on tablets (the design's responsive contract).
        let safeArea = view.safeAreaLayoutGuide
        let columnWidth = app.widthAnchor.constraint(equalTo: safeArea.widthAnchor, constant: -2 * Design.Metric.appPaddingHorizontal)
        columnWidth.priority = .init(999)
        let columnCap = app.widthAnchor.constraint(equalToConstant: 560)
        columnCap.priority = .init(998)
        NSLayoutConstraint.activate([
            app.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: Design.Metric.appPaddingTop),
            app.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -Design.Metric.appPaddingBottom),
            app.leadingAnchor.constraint(greaterThanOrEqualTo: safeArea.leadingAnchor, constant: Design.Metric.appPaddingHorizontal),
            app.trailingAnchor.constraint(lessThanOrEqualTo: safeArea.trailingAnchor, constant: -Design.Metric.appPaddingHorizontal),
            app.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            app.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            columnWidth,
            columnCap,
        ])

        // `.topbar`
        brandName.style("echo", font: Typography.brand, color: Design.Palette.paperStrong, kernInEm: -0.02)
        brandName.accessibilityLabel = "echo，英语发音练习"
        let brand = UIStackView(arrangedSubviews: [brandMark, brandName])
        brand.axis = .horizontal
        brand.spacing = 8
        brand.alignment = .center
        brand.translatesAutoresizingMaskIntoConstraints = false

        let topBar = UIView()
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(brand)
        NSLayoutConstraint.activate([
            brandMark.widthAnchor.constraint(equalToConstant: Design.Metric.brandMarkSize),
            brandMark.heightAnchor.constraint(equalToConstant: Design.Metric.brandMarkSize),
            brand.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            brand.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            topBar.heightAnchor.constraint(equalToConstant: Design.Metric.topBarHeight),
        ])

        // `.stage-wrap` — stage + hint, pinned to the bottom of the flexible practice area.
        hintLabel.numberOfLines = 0
        hintLabel.translatesAutoresizingMaskIntoConstraints = false

        let stageWrap = UIStackView(arrangedSubviews: [stageView, hintLabel])
        stageWrap.axis = .vertical
        stageWrap.spacing = 8
        stageWrap.translatesAutoresizingMaskIntoConstraints = false

        let practice = UIView()
        practice.translatesAutoresizingMaskIntoConstraints = false
        practice.addSubview(stageWrap)

        // `.deck` — the button's orbit and the gesture legend.
        let orbit = UIView()
        orbit.translatesAutoresizingMaskIntoConstraints = false
        orbit.isAccessibilityElement = false
        halo.translatesAutoresizingMaskIntoConstraints = false
        pushToTalkButton.translatesAutoresizingMaskIntoConstraints = false
        orbit.addSubview(halo)
        orbit.addSubview(pushToTalkButton)

        let legend = makeLegend()
        legend.translatesAutoresizingMaskIntoConstraints = false

        // A→B repeat button, to the right of the push-to-talk button without moving it.
        repeatButton.translatesAutoresizingMaskIntoConstraints = false
        let repeatSize = RepeatButton.fittingSize

        let deck = UIView()
        deck.translatesAutoresizingMaskIntoConstraints = false
        deck.addSubview(orbit)
        deck.addSubview(repeatButton)
        deck.addSubview(legend)

        [topBar, practice, deck].forEach(app.addSubview)

        let orbitWidth = Design.Metric.orbitWidth
        let orbitHeight = Design.Metric.orbitHeight
        let haloDiameter = Design.Metric.haloDiameter
        let buttonDiameter = Design.Metric.buttonDiameter
        NSLayoutConstraint.activate([
            // Vertical skeleton: topbar / practice (flexible) / deck, all spanning the app width.
            topBar.topAnchor.constraint(equalTo: app.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: app.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: app.trailingAnchor),
            practice.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            practice.leadingAnchor.constraint(equalTo: app.leadingAnchor),
            practice.trailingAnchor.constraint(equalTo: app.trailingAnchor),
            practice.bottomAnchor.constraint(equalTo: deck.topAnchor, constant: -12),
            deck.leadingAnchor.constraint(equalTo: app.leadingAnchor),
            deck.trailingAnchor.constraint(equalTo: app.trailingAnchor),
            deck.bottomAnchor.constraint(equalTo: app.bottomAnchor),

            // Stage wrap sits at the bottom of the practice area, never above its top edge.
            stageWrap.leadingAnchor.constraint(equalTo: practice.leadingAnchor),
            stageWrap.trailingAnchor.constraint(equalTo: practice.trailingAnchor),
            stageWrap.bottomAnchor.constraint(equalTo: practice.bottomAnchor),
            stageWrap.topAnchor.constraint(greaterThanOrEqualTo: practice.topAnchor, constant: Design.Metric.stageWrapTopPadding).withPriority(.defaultHigh - 1),
            hintLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.Metric.hintMinHeight),

            // Deck.
            orbit.topAnchor.constraint(equalTo: deck.topAnchor),
            orbit.centerXAnchor.constraint(equalTo: deck.centerXAnchor),
            orbit.widthAnchor.constraint(equalToConstant: orbitWidth),
            orbit.heightAnchor.constraint(equalToConstant: orbitHeight),
            legend.topAnchor.constraint(equalTo: orbit.bottomAnchor, constant: 8),
            legend.centerXAnchor.constraint(equalTo: deck.centerXAnchor),
            legend.bottomAnchor.constraint(equalTo: deck.bottomAnchor),
            legend.leadingAnchor.constraint(greaterThanOrEqualTo: deck.leadingAnchor),

            // Halo and button share the orbit's centre.
            halo.centerXAnchor.constraint(equalTo: orbit.centerXAnchor),
            halo.centerYAnchor.constraint(equalTo: orbit.centerYAnchor),
            halo.widthAnchor.constraint(equalToConstant: haloDiameter),
            halo.heightAnchor.constraint(equalToConstant: haloDiameter),
            pushToTalkButton.centerXAnchor.constraint(equalTo: orbit.centerXAnchor),
            pushToTalkButton.centerYAnchor.constraint(equalTo: orbit.centerYAnchor),
            pushToTalkButton.widthAnchor.constraint(equalToConstant: buttonDiameter),
            pushToTalkButton.heightAnchor.constraint(equalToConstant: buttonDiameter),

            // Narrow phones shrink the button rather than pushing the talk button aside.
            repeatButton.leadingAnchor.constraint(equalTo: orbit.trailingAnchor, constant: 6),
            repeatButton.centerYAnchor.constraint(equalTo: pushToTalkButton.centerYAnchor),
            repeatButton.widthAnchor.constraint(equalToConstant: repeatSize.width).withPriority(.init(998)),
            repeatButton.heightAnchor.constraint(equalToConstant: repeatSize.height),
            repeatButton.trailingAnchor.constraint(lessThanOrEqualTo: deck.trailingAnchor),
        ])
    }

    /// "按住录音 · 松开发音 · 轻点播放"
    private func makeLegend() -> UIView {
        let legend = UIStackView()
        legend.axis = .horizontal
        legend.spacing = 8
        legend.alignment = .center
        legend.isAccessibilityElement = true
        legend.accessibilityLabel = "按住录音，松开发音，轻点播放"

        for (index, text) in ["按住录音", "松开发音", "轻点播放"].enumerated() {
            if index > 0 {
                let dot = UIView()
                dot.backgroundColor = Design.Palette.paperMuted.withAlphaComponent(0.55)
                dot.layer.cornerRadius = 1.5
                dot.translatesAutoresizingMaskIntoConstraints = false
                legend.addArrangedSubview(dot)
                NSLayoutConstraint.activate([
                    dot.widthAnchor.constraint(equalToConstant: 3),
                    dot.heightAnchor.constraint(equalToConstant: 3),
                ])
            }
            let label = UILabel()
            label.style(text, font: Typography.legend, color: Design.Palette.paperMuted)
            legend.addArrangedSubview(label)
        }
        return legend
    }

    // MARK: - Rendering

    private func setState(_ next: PracticeState) {
        state = next
        render()
    }

    private func render() {
        let statusText = state == .error ? errorStatus : state.statusText
        stageView.configure(StageView.Model(
            state: state,
            statusText: statusText,
            timerText: currentTimerText,
            playbackActive: hasRecording && state.showsPlaybackPanel
        ))
        repeatButton.configure(repeatButtonMode)
        // While a new clip is being recorded the previous one's range is not on show.
        let clipIsOnShow = hasRecording && state != .recording && state != .stopping
        stageView.setRepeatRange(
            start: clipIsOnShow ? repeatStart : nil,
            end: clipIsOnShow ? repeatEnd : nil,
            total: recordedDuration,
            active: isRepeating
        )
        hintLabel.style(currentHint, font: Typography.hint, color: state.hintColor)
        pushToTalkButton.configure(for: state)
        halo.update(for: state)

        // The wave is live-driven while recording, frozen while saving, and the
        // envelope + playhead while playing; every other state shows the rest shape
        // with the playhead where the clip was paused.
        switch state {
        case .recording, .stopping, .playing:
            break
        case .idle, .arming, .starting, .ready, .error:
            restoreWave()
            if hasRecording {
                syncPlaybackPosition()
            } else {
                stageView.waveform.setPlayhead(nil)
            }
        }

        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: "\(statusText)。\(currentHint)")
        }
    }

    private var currentHint: String {
        if state == .error {
            return errorMessage.isEmpty ? "录音没有成功，请按住按钮再试一次。" : errorMessage
        }
        if state == .idle { return notice.isEmpty ? PracticeState.idleHint : notice }
        if state == .ready {
            if !notice.isEmpty { return notice }
            return repeatHint ?? PracticeState.readyHint
        }
        if state == .playing && isRepeating {
            return "正在复读 A→B，轻点 A→B 或说话按钮停止。"
        }
        if state == .playing, CACurrentMediaTime() < repeatFeedbackUntil, let repeatHint {
            return repeatHint
        }
        if state == .arming || state == .starting {
            return hasRecording ? PracticeState.armingHintWithRecording : PracticeState.armingHint
        }
        return state.hint ?? ""
    }

    private var currentTimerText: String {
        switch state {
        case .recording:
            return DurationFormat.string(from: min(Design.Metric.maxRecordDuration, CACurrentMediaTime() - recordingStartedAt))
        case .stopping:
            return DurationFormat.string(from: pendingDuration)
        case .ready, .playing, .error, .idle, .arming, .starting:
            return hasRecording ? playbackReadout : "00:00.000"
        }
    }

    /// `current / total` — the one time readout, shared by paused and playing states.
    private var playbackReadout: String {
        let total = recordedDuration
        let current = min(currentPlaybackPosition(), total)
        return "\(DurationFormat.string(from: current)) / \(DurationFormat.string(from: total))"
    }

    private var repeatButtonMode: RepeatButton.Mode {
        guard hasRecording else { return .disabled }
        if isRepeating { return .repeating }
        if repeatStart != nil && repeatEnd != nil { return .ready }
        if repeatStart != nil { return .startSet }
        return .empty
    }

    private func restoreWave() {
        if let envelope = recordingEnvelope, hasRecording {
            stageView.waveform.setEnvelope(envelope, animated: true)
        } else {
            stageView.waveform.showStaticProfile(ready: false, animated: true)
        }
    }

    /// Mirrors the player's current position onto the bar, the time label and the wave.
    private func syncPlaybackPosition() {
        let total = max(recordedDuration, 0.001)
        let current = min(currentPlaybackPosition(), total)
        let ratio = current / total
        stageView.setTimerText("\(DurationFormat.string(from: current)) / \(DurationFormat.string(from: total))")
        stageView.setPlayback(current: current, total: total, progress: ratio)
        stageView.waveform.setPlayhead(ratio)
    }

    /// Scrubbing: jump the clip to `ratio` of its length, whether paused or playing.
    private func seek(toRatio ratio: Double) {
        guard hasRecording, player.isLoaded else { return }
        let total = recordedDuration
        let time = min(total, max(0, ratio * total))
        player.currentTime = time
        stageView.setPlayback(current: time, total: total, progress: ratio)
        stageView.waveform.setPlayhead(ratio)
        #if DEBUG
        if previewPlaybackStartedAt != nil {
            previewPlaybackStartedAt = CACurrentMediaTime() - time
        }
        #endif
    }

    // MARK: - Press handling (JS `startHold` / `endHold`)

    private func pressBegan() {
        guard !holdActive, state != .stopping else { return }
        wasPlayingOnPress = state == .playing
        if wasPlayingOnPress { stopPlayback(rewind: true) }
        holdActive = true
        notice = ""
        errorMessage = ""
        errorStatus = ""
        Haptics.prepareForRecording()
        setState(.arming)
    }

    /// The button has been held for the hold delay: open the microphone.
    private func holdDelayElapsed() {
        guard holdActive, state == .arming else { return }
        Task { await beginRecording() }
    }

    private func pressReleased() {
        guard holdActive else { return }
        holdActive = false
        switch state {
        case .arming:
            // Released before the hold delay: this was a tap.
            handleTap()
        case .starting:
            abandonPendingStart(message: "准备好麦克风后，再按住按钮录一次。")
        case .recording:
            finishRecording(autoStopped: false, notice: "")
        case .idle, .stopping, .ready, .playing, .error:
            wasPlayingOnPress = false
        }
    }

    private func pressCancelled() {
        guard holdActive else { return }
        holdActive = false
        switch state {
        case .arming:
            settleAfterAbort(message: "已取消。")
        case .starting:
            abandonPendingStart(message: "已取消。麦克风准备好后，再按住按钮录一次。")
        case .recording:
            cancelActiveRecording()
        case .idle, .stopping, .ready, .playing, .error:
            wasPlayingOnPress = false
        }
    }

    private func settleAfterAbort(message: String) {
        wasPlayingOnPress = false
        notice = message
        setState(hasRecording ? .ready : .idle)
    }

    private func abandonPendingStart(message: String) {
        attemptID += 1
        wasPlayingOnPress = false
        notice = message
        setState(hasRecording ? .ready : .idle)
    }

    // MARK: - Tap (JS `handleTap`)

    private func handleTap() {
        if wasPlayingOnPress {
            wasPlayingOnPress = false
            // Pausing keeps the position so a scrub followed by a tap resumes there.
            stopPlayback(rewind: false)
            notice = ""
            setState(hasRecording ? .ready : .idle)
            return
        }
        if hasRecording {
            playRecording()
            return
        }
        notice = "还没有录音。按住按钮说一句，松开后再轻点播放。"
        setState(.idle)
    }

    // MARK: - Recording (JS `beginRecording` … `finalizeRecording`)

    private func beginRecording() async {
        guard holdActive, state == .arming else { return }

        attemptID += 1
        let attempt = attemptID
        wasPlayingOnPress = false
        pendingNotice = ""
        notice = ""
        errorMessage = ""
        errorStatus = ""
        setState(.starting)

        do {
            try await AudioSessionController.shared.ensureRecordPermission()
        } catch {
            // The permission prompt suspends the app and cancels the touch, so a stale
            // attempt simply falls through; the next hold starts immediately.
            guard attempt == attemptID else { return }
            setError("麦克风权限没有开启。请在「设置」中允许 echo 使用麦克风，然后再按住重试。")
            offerSettings()
            return
        }
        guard attempt == attemptID, holdActive, state == .starting else { return }

        // Session activation and recorder set-up block for a few hundred milliseconds the
        // first time (route configuration, encoder and audio-unit start-up). Keep that
        // off the main thread so the UI stays fluid while it shows "连接麦克风".
        let url = EchoRecorder.makeRecordingURL()
        let prepared: Result<EchoRecorder.Prepared, Error> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try EchoRecorder.prepare(at: url))
            } catch {
                return .failure(error)
            }
        }.value

        guard attempt == attemptID, holdActive, state == .starting else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        switch prepared {
        case .success(let ready):
            do {
                try recorder.start(with: ready, at: url)
            } catch {
                try? FileManager.default.removeItem(at: url)
                setError("录音没有启动，请检查麦克风权限后再按住按钮重试。")
                return
            }
        case .failure:
            try? FileManager.default.removeItem(at: url)
            setError("录音没有启动，请检查麦克风权限后再按住按钮重试。")
            return
        }

        recordingStartedAt = CACurrentMediaTime()
        stageView.waveform.resetLive()
        // The previous clip's progress is not on show while recording a new one.
        stageView.resetPlayback(total: 0)
        setState(.recording)
        startTick()
        Haptics.recordingStarted()
    }

    private func finishRecording(autoStopped: Bool, notice autoNotice: String) {
        guard state == .recording else { return }
        stopTick()
        holdActive = false
        wasPlayingOnPress = false
        pushToTalkButton.resetPressed()

        let elapsed = CACurrentMediaTime() - recordingStartedAt
        pendingDuration = autoStopped
            ? Design.Metric.maxRecordDuration
            : min(elapsed, Design.Metric.maxRecordDuration)
        pendingNotice = autoNotice
        setState(.stopping)

        guard let url = recorder.stop() else {
            setError("录音没有保存成功，请按住按钮再试一次。")
            return
        }
        Task {
            await finalizeRecording(url: url, duration: pendingDuration, notice: pendingNotice)
        }
    }

    private func finalizeRecording(url: URL, duration: TimeInterval, notice afterNotice: String) async {
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard duration >= Design.Metric.minRecordDuration, fileSize > 0 else {
            try? FileManager.default.removeItem(at: url)
            pendingDuration = 0
            pendingNotice = ""
            notice = hasRecording
                ? "刚才太短了，已保留上一段录音。"
                : "刚才太短了，按住多说几个词再松开。"
            setState(hasRecording ? .ready : .idle)
            return
        }

        let envelope = try? await RecordingEnvelope.compute(url: url, count: Design.Metric.waveBarCount)

        // Load the clip first; only once it decodes do we replace the previous recording.
        guard (try? player.load(url: url)) != nil else {
            try? FileManager.default.removeItem(at: url)
            pendingDuration = 0
            pendingNotice = ""
            setError("录音没有保存成功，请按住按钮再试一次。")
            return
        }

        if let previous = recordedURL, previous != url {
            try? FileManager.default.removeItem(at: previous)
        }
        clearRepeatRange()
        recordedURL = url
        recordedDuration = max(Design.Metric.minRecordDuration, duration)
        hasRecording = true
        recordingEnvelope = envelope
        errorMessage = ""
        errorStatus = ""
        notice = afterNotice
        pendingDuration = 0
        pendingNotice = ""

        player.reset()
        stageView.resetPlayback(total: recordedDuration)
        Haptics.recordingReady()

        // Hear it back right away: the fresh clip plays once on its own, going straight
        // to "playing" rather than flashing "已录好" for a frame in between.
        if UIApplication.shared.applicationState == .active {
            playRecording(userInitiated: false)
        } else {
            setState(.ready)
        }
    }

    private func cancelActiveRecording() {
        attemptID += 1
        wasPlayingOnPress = false
        stopTick()
        recorder.cancel()
        pendingDuration = 0
        pendingNotice = ""
        notice = "已取消这次录音。" + (hasRecording ? "上一段录音还在，轻点可以听。" : "")
        setState(hasRecording ? .ready : .idle)
    }

    private func discardRecording() {
        stopPlayback(rewind: true)
        if let url = recordedURL {
            try? FileManager.default.removeItem(at: url)
        }
        clearRepeatRange()
        recordedURL = nil
        hasRecording = false
        recordedDuration = 0
        recordingEnvelope = nil
        notice = ""
        stageView.resetPlayback(total: recordedDuration)
    }

    private func setError(_ message: String, status: String = "无法录音") {
        errorMessage = message + (hasRecording ? " 上一段录音还在，轻点可以听。" : "")
        errorStatus = status
        notice = ""
        setState(.error)
    }

    // MARK: - A→B repeat

    /// Mark start → mark end → start looping → stop. The playhead (e.g. after scrubbing)
    /// is wherever the next point is taken from; an end before the start is swapped.
    @objc private func repeatButtonTapped() {
        guard hasRecording else { return }
        let position = currentPlaybackPosition()

        if isRepeating {
            stopPlayback(rewind: false)
            setState(.ready)
            return
        }

        let playing = state == .playing
        guard let start = repeatStart else {
            repeatStart = position
            repeatEnd = nil
            repeatHint = playing
                ? "已标记起点 A（\(DurationFormat.short(from: position))）。播到终点时再点一次 A→B，立即开始复读。"
                : "已标记起点 A（\(DurationFormat.short(from: position))）。拖动进度条到终点位置，再点一次 A→B。"
            notice = ""
            showRepeatFeedback(playing)
            return
        }

        guard repeatEnd == nil else {
            startRepeatPlayback()
            return
        }

        let end = position
        guard abs(end - start) >= Design.Metric.minRepeatSpan else {
            repeatHint = playing
                ? "起点和终点太近了。再播一小段后点一次 A→B 设终点。"
                : "起点和终点太近了。拖动进度条到终点位置，再点一次 A→B。"
            notice = ""
            showRepeatFeedback(playing)
            return
        }
        if end < start {
            repeatStart = end
            repeatEnd = start
        } else {
            repeatEnd = end
        }
        notice = ""
        if playing {
            // The clip is already rolling: marking B starts the loop right away.
            startRepeatPlayback()
            return
        }
        let from = repeatStart ?? 0
        let to = repeatEnd ?? 0
        repeatHint = "复读区间已就绪：A \(DurationFormat.short(from: from)) → B \(DurationFormat.short(from: to))。点 A→B 开始复读。"
        render()
    }

    /// While playing, the stage hint normally describes playback; show the A→B
    /// confirmation for a moment instead, then put the playing hint back.
    private func showRepeatFeedback(_ transient: Bool) {
        guard transient else {
            render()
            return
        }
        repeatFeedbackUntil = CACurrentMediaTime() + 2.5
        render()
        repeatFeedbackTimer?.invalidate()
        let timer = Timer(timeInterval: 2.5, target: self, selector: #selector(repeatFeedbackExpired), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        repeatFeedbackTimer = timer
    }

    @objc private func repeatFeedbackExpired() {
        repeatFeedbackTimer = nil
        repeatFeedbackUntil = 0
        if state == .playing, !isRepeating {
            render()
        }
    }

    @objc private func repeatButtonLongPressed(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, hasRecording else { return }
        let wasLooping = isRepeating
        clearRepeatRange()
        if wasLooping {
            stopPlayback(rewind: false)
            setState(.ready)
        } else {
            notice = "已清除复读区间。"
            render()
        }
    }

    private func startRepeatPlayback() {
        guard let start = repeatStart else { return }
        isRepeating = true
        if state == .playing {
            player.currentTime = start
            // Already playing: nothing changes state, so refresh the hint and button here.
            repeatFeedbackUntil = 0
            render()
        } else {
            // Paused (e.g. after the talk button stopped the loop): always restart from A,
            // wherever the playhead was left.
            playRecording(from: start)
        }
    }

    /// A or B dragged on the bar: move the bound, keep the loop (if running) on the new range.
    private func repeatRangeDragged(startRatio: Double, endRatio: Double) {
        guard hasRecording else { return }
        let total = recordedDuration
        repeatStart = startRatio * total
        repeatEnd = endRatio * total
        notice = ""
        if !isRepeating {
            repeatHint = "复读区间已更新：A \(DurationFormat.short(from: repeatStart ?? 0)) → B \(DurationFormat.short(from: repeatEnd ?? 0))。点 A→B 开始复读。"
        }
        // Live feedback only; a full re-render per drag event would be wasteful.
        stageView.setRepeatRange(start: repeatStart, end: repeatEnd, total: total, active: isRepeating)
        hintLabel.style(currentHint, font: Typography.hint, color: state.hintColor)
    }

    private func clearRepeatRange() {
        repeatStart = nil
        repeatEnd = nil
        isRepeating = false
        repeatHint = nil
    }

    // MARK: - Playback

    /// Plays the clip; `from` overrides the playhead position (used to start a loop at A).
    private func playRecording(userInitiated: Bool = true, from startAt: TimeInterval? = nil) {
        guard hasRecording, let url = recordedURL else { return }
        errorMessage = ""
        errorStatus = ""
        // An auto-play keeps the notice that came with the clip (e.g. the 45 s limit)
        // and shows it again once playback is over.
        pendingPlaybackNotice = userInitiated ? "" : notice
        notice = ""
        stopPlayback(rewind: false)

        if let startAt {
            player.currentTime = startAt
        } else if player.isAtEnd {
            player.reset()
        }
        if !player.isLoaded, (try? player.load(url: url)) == nil {
            playbackFailed()
            return
        }

        // The clip's envelope is what the wave shows while playing (reached directly from
        // "stopping" after auto-play, so it may not have been applied yet).
        restoreWave()
        stageView.waveform.setPlayhead(0)
        setState(.playing)
        do {
            try player.play()
        } catch {
            if userInitiated {
                playbackFailed()
            } else {
                // Auto-play is a nicety; if the audio session is unavailable just stay ready.
                player.reset()
                stageView.resetPlayback(total: recordedDuration)
                notice = pendingPlaybackNotice
                pendingPlaybackNotice = ""
                setState(.ready)
            }
            return
        }
        startTick()
        if userInitiated {
            Haptics.playbackToggled()
        }
    }

    private func playbackFailed() {
        player.reset()
        stageView.resetPlayback(total: recordedDuration)
        notice = ""
        errorMessage = "现在无法播放这段录音，请稍后再试。"
        errorStatus = "播放失败"
        setState(.error)
    }

    private func playbackFinished(successfully: Bool) {
        guard state == .playing else { return }
        if isRepeating, let start = repeatStart {
            // The range ran to the end of the clip: loop back to A and keep going.
            player.currentTime = start
            if (try? player.play()) != nil { return }
            isRepeating = false
        }
        stopTick()
        // AVAudioPlayer rewinds to 0 on its own once finished; park it at the end so the bar
        // shows where playback stopped, and the next tap restarts (see `isAtEnd`).
        player.currentTime = recordedDuration
        stageView.setPlayback(current: recordedDuration, total: recordedDuration, progress: 1)
        stageView.waveform.setPlayhead(1)
        let ending = successfully ? "播放结束。轻点再听一遍，或按住重录。" : "播放中断了。轻点再听一遍。"
        notice = [pendingPlaybackNotice, ending].filter { !$0.isEmpty }.joined(separator: " ")
        pendingPlaybackNotice = ""
        setState(.ready)
        Haptics.playbackToggled()
    }

    /// Pauses playback. `rewind` returns to the start (re-recording, discarding);
    /// otherwise the position is kept so a tap resumes where the clip was paused.
    private func stopPlayback(rewind: Bool) {
        player.pause()
        stopTick()
        guard state == .playing else { return }
        if isRepeating {
            isRepeating = false
            repeatHint = "已停止复读。点 A→B 再听一遍，长按 A→B 清除区间，按住说话重新录。"
        }
        if rewind {
            player.reset()
            stageView.resetPlayback(total: recordedDuration)
            stageView.waveform.setPlayhead(nil)
        } else {
            syncPlaybackPosition()
        }
    }

    // MARK: - Clock (JS `startClock` / `playbackTick`)

    private func startTick() {
        guard tickTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(tickFired), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTick() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    @objc private func tickFired() {
        switch state {
        case .recording:
            let elapsed = CACurrentMediaTime() - recordingStartedAt
            stageView.setTimerText(DurationFormat.string(from: min(Design.Metric.maxRecordDuration, elapsed)))
            if let level = currentRecordingLevel() {
                stageView.waveform.pushLevel(level)
            }
            if elapsed >= Design.Metric.maxRecordDuration {
                finishRecording(autoStopped: true, notice: "已到 45 秒上限，录音自动结束。")
            }

        case .playing:
            let total = max(recordedDuration, 0.001)
            var current = currentPlaybackPosition()
            if isRepeating, let end = repeatEnd, let start = repeatStart, current >= end {
                // A→B: the moment B is reached, jump back to A.
                player.currentTime = start
                current = start
            } else if current >= total {
                playbackFinished(successfully: true)
                return
            }
            guard !stageView.isScrubbing else { return }
            let progress = current / total
            stageView.setTimerText("\(DurationFormat.string(from: current)) / \(DurationFormat.string(from: total))")
            stageView.setPlayback(current: min(current, total), total: total, progress: progress)
            stageView.waveform.setPlayhead(progress)

        case .idle, .arming, .starting, .stopping, .ready, .error:
            break
        }
    }

    // MARK: - System events

    private func currentRecordingLevel() -> CGFloat? {
        if let decibels = recorder.averagePowerDecibels() {
            return Meter.level(fromDecibels: decibels)
        }
        #if DEBUG
        if let previewTime = previewLevelProvider?() {
            // Synthetic speech-like motion for design previews.
            let slow = abs(sin(previewTime * 1.9) * sin(previewTime * 0.7))
            let fast = abs(sin(previewTime * 11.3))
            return CGFloat(0.12 + 0.55 * slow + 0.3 * fast * slow)
        }
        #endif
        return nil
    }

    private func currentPlaybackPosition() -> TimeInterval {
        #if DEBUG
        if let startedAt = previewPlaybackStartedAt {
            return CACurrentMediaTime() - startedAt
        }
        #endif
        return player.currentTime
    }

    private func observeSystemEvents() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(audioSessionInterrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(audioRouteChanged(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    /// A phone call or Siri interrupts the audio session: keep what was captured so far.
    @objc private func audioSessionInterrupted(_ notification: Notification) {
        guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: rawType) == .began else { return }
        switch state {
        case .recording:
            finishRecording(autoStopped: false, notice: "录音被打断，已保存打断前的部分。")
        case .playing:
            stopPlayback(rewind: false)
            notice = "播放被打断。"
            setState(.ready)
        case .starting:
            abandonPendingStart(message: "已取消。准备好麦克风后，再按住按钮录一次。")
        case .idle, .arming, .stopping, .ready, .error:
            break
        }
    }

    /// Headphones unplugged: pause, per Apple's audio guidelines.
    @objc private func audioRouteChanged(_ notification: Notification) {
        guard let rawReason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              AVAudioSession.RouteChangeReason(rawValue: rawReason) == .oldDeviceUnavailable,
              state == .playing else { return }
        stopPlayback(rewind: false)
        notice = ""
        setState(.ready)
    }

    /// Without the audio background mode the session would be interrupted anyway; end the
    /// recording on our terms so the clip is saved rather than lost.
    @objc private func appDidEnterBackground() {
        switch state {
        case .recording:
            finishRecording(autoStopped: false, notice: "切到后台，录音已自动结束。")
        case .playing:
            stopPlayback(rewind: false)
            setState(.ready)
        case .idle, .arming, .starting, .stopping, .ready, .error:
            break
        }
    }

    private func offerSettings() {
        let alert = UIAlertController(
            title: "需要麦克风权限",
            message: "echo 用麦克风录制你的发音。请在「设置」中打开麦克风访问。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "打开设置", style: .default) { _ in
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        })
        alert.addAction(UIAlertAction(title: "稍后", style: .cancel))
        present(alert, animated: true)
    }
}

private extension NSLayoutConstraint {
    func withPriority(_ priority: UILayoutPriority) -> NSLayoutConstraint {
        self.priority = priority
        return self
    }
}

#if DEBUG
// MARK: - Design-review previews

/// `-echo-preview <state>` — seeds the state machine so each state can be inspected or
/// captured without audio:
///
///     xcrun simctl launch <device> app.echo.ios -echo-preview recording
///
/// States: `idle` (default), `recording`, `ready`, `playing`, `repeat`, `error`.
extension PracticeViewController {
    private static let previewArgument = "-echo-preview"

    func applyPreviewIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: Self.previewArgument), index + 1 < arguments.count else { return }
        let state = arguments[index + 1]
        guard state != "idle" else { return }

        // The preview is a still-life: keep the real gesture pipeline out of it.
        pushToTalkButton.isUserInteractionEnabled = false

        switch state {
        case "recording":
            recordingStartedAt = CACurrentMediaTime() - 3.2
            stageView.waveform.resetLive()
            previewLevelProvider = { CACurrentMediaTime() }
            setState(.recording)
            startTick()

        case "ready":
            seedPreviewRecording(duration: 2.4)
            setState(.ready)

        case "repeat":
            seedPreviewRecording(duration: 6)
            repeatStart = 1.2
            repeatEnd = 3.6
            repeatHint = "复读区间已就绪：A \(DurationFormat.short(from: 1.2)) → B \(DurationFormat.short(from: 3.6))。点 A→B 开始复读。"
            setState(.ready)

        case "playing":
            seedPreviewRecording(duration: 6)
            previewPlaybackStartedAt = CACurrentMediaTime() - 2.6
            stageView.waveform.setPlayhead(0)
            setState(.playing)
            startTick()

        case "error":
            setError("麦克风权限没有开启。请在「设置」中允许 echo 使用麦克风，然后再按住重试。")

        default:
            assertionFailure("unknown preview state: \(state)")
        }
    }

    /// Fakes a clip of `duration` seconds whose envelope resembles natural speech.
    private func seedPreviewRecording(duration: TimeInterval) {
        let profile = WaveformView.staticProfile(ready: true)
        var generator = SystemRandomNumberGenerator()
        recordingEnvelope = profile.live.map { CGFloat(min(1, $0 * Double.random(in: 0.55...1, using: &generator))) }
        hasRecording = true
        recordedDuration = duration
        stageView.resetPlayback(total: duration)
    }
}
#endif
