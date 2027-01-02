import XCTest

/// Drives echo's one-button flow end to end on the simulator:
/// tap with nothing recorded → hold to record → tap to play → playback finishes.
final class PracticeFlowUITests: XCTestCase {
    private var app: XCUIApplication!
    private var springboard: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launch()
    }

    func testHoldRecordsThenTapPlaysBack() throws {
        let button = app.buttons["pushToTalk.button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the push-to-talk button is the app's only control")

        // Idle copy from the design.
        let talkButtonY = button.frame.minY
        XCTAssertTrue(app.staticTexts["待录"].exists)
        XCTAssertTrue(app.staticTexts["按住下方按钮开始说，录完轻点播放。"].exists)
        XCTAssertEqual(button.label, "按住说话录音，松开完成，录好后轻点播放")

        // A tap with nothing recorded explains itself instead of doing nothing.
        button.tap()
        XCTAssertTrue(app.staticTexts["还没有录音。按住按钮说一句，松开后再轻点播放。"].waitForExistence(timeout: 2))

        // Hold to record. The first attempt may be interrupted by the microphone permission
        // alert, which cancels the touch; grant it and hold again.
        for _ in 0..<3 where !app.staticTexts["已录好"].exists && !app.staticTexts["正在播放"].exists {
            button.press(forDuration: 3)
            grantMicrophonePermissionIfNeeded()
        }

        // The fresh clip plays back once on its own.
        let playingStatus = app.staticTexts["正在播放"]
        let endedHint = app.staticTexts["播放结束。轻点再听一遍，或按住重录。"]
        XCTAssertTrue(playingStatus.waitForExistence(timeout: 5) || endedHint.exists, "the new clip should play back automatically")
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 15), "auto-playback should run to the end")
        XCTAssertEqual(button.label, "按住重新录音，轻点播放已有录音")
        XCTAssertTrue(app.staticTexts["播放进度"].exists, "the playback panel appears once a clip exists")
        XCTAssertEqual(button.frame.minY, talkButtonY, accuracy: 0.5, "the stage keeps its height across states, so nothing jumps")
        XCTAssertTrue(endedHint.exists)
        snapshot("ready")

        // The progress bar is scrubbable: move the playhead to the middle.
        let bar = app.otherElements["播放进度"]
        XCTAssertTrue(bar.waitForExistence(timeout: 2), "the progress bar is exposed to accessibility")
        let positionBefore = bar.value as? String ?? ""
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        let middle = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: middle)
        let positionAfter = bar.value as? String ?? ""
        XCTAssertNotEqual(positionBefore, positionAfter, "dragging the bar should move the playhead")

        // Tapping plays the clip again from that position; it ends with the bar at full.
        let total = (bar.value as? String ?? "").components(separatedBy: " / ").last ?? ""
        button.tap()
        XCTAssertTrue(playingStatus.waitForExistence(timeout: 2) || app.staticTexts["已录好"].waitForExistence(timeout: 15), "a tap should replay the clip")
        let atEnd = NSPredicate(format: "value == %@", "\(total) / \(total)")
        let endedAtFull = XCTNSPredicateExpectation(predicate: atEnd, object: bar)
        XCTAssertEqual(XCTWaiter().wait(for: [endedAtFull], timeout: 15), .completed, "the replay should run to the end")
        XCTAssertTrue(app.staticTexts["已录好"].exists)

        // A→B: mark a start and an end at the playhead, then loop between them.
        let repeatButton = app.buttons["repeat.button"]
        XCTAssertTrue(repeatButton.waitForExistence(timeout: 2))
        scrub(bar, to: 0.1)
        repeatButton.tap()
        XCTAssertTrue(hintStarting(with: "已标记起点 A").waitForExistence(timeout: 2))
        scrub(bar, to: 0.6)
        repeatButton.tap()
        XCTAssertTrue(hintStarting(with: "复读区间已就绪").waitForExistence(timeout: 2))
        repeatButton.tap()
        XCTAssertTrue(app.staticTexts["正在复读 A→B，轻点 A→B 或说话按钮停止。"].waitForExistence(timeout: 2), "tapping with both points set starts the loop")
        XCTAssertTrue(app.staticTexts["正在播放"].exists)
        sleep(2)
        XCTAssertTrue(app.staticTexts["正在复读 A→B，轻点 A→B 或说话按钮停止。"].exists, "the loop keeps playing past B")
        repeatButton.tap()
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 3), "tapping the button again stops the loop")
        XCTAssertTrue(hintStarting(with: "已停止复读").waitForExistence(timeout: 2))

        // Once set, the markers themselves can be dragged to a new position.
        let rangeBefore = hintStarting(with: "A 00:").label
        let markerB = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        let furtherRight = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        markerB.press(forDuration: 0.05, thenDragTo: furtherRight)
        XCTAssertNotEqual(hintStarting(with: "A 00:").label, rangeBefore, "dragging a marker moves the repeat point")

        // Holding the button down clears the range.
        repeatButton.press(forDuration: 1)
        XCTAssertEqual(repeatButton.label, "在当前位置标记复读起点", "a long press clears the range")

        // Stopping a loop with the talk button and restarting it with A→B begins at A,
        // not at the start of the clip: A is placed at 60 % so the position tells them apart.
        scrub(bar, to: 0.6)
        repeatButton.tap()
        scrub(bar, to: 0.9)
        repeatButton.tap()
        scrub(bar, to: 0.05)
        button.tap()
        XCTAssertTrue(app.staticTexts["正在播放"].waitForExistence(timeout: 3))
        button.tap()
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 3))
        repeatButton.tap()
        XCTAssertTrue(app.staticTexts["正在复读 A→B，轻点 A→B 或说话按钮停止。"].waitForExistence(timeout: 2))
        let readout = (bar.value as? String ?? "").components(separatedBy: " / ")
        let position = seconds(in: readout.first ?? "")
        let clipLength = seconds(in: readout.last ?? "")
        XCTAssertGreaterThanOrEqual(position, clipLength * 0.55, "the loop restarts from A (at 60 %), not from the beginning")
        button.tap()
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 3))

        // A→B also works while playing, and marking the end starts the loop right away.
        // A longer clip leaves room for the automation's latency while audio is rolling.
        button.press(forDuration: 6)
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 15))
        scrub(bar, to: 0.05)
        button.tap()
        XCTAssertTrue(app.staticTexts["正在播放"].waitForExistence(timeout: 3))
        repeatButton.tap()
        XCTAssertTrue(hintStarting(with: "A 00:").waitForExistence(timeout: 3), "the start is marked at the playhead")
        sleep(1)
        repeatButton.tap()
        XCTAssertTrue(app.staticTexts["正在复读 A→B，轻点 A→B 或说话按钮停止。"].waitForExistence(timeout: 3), "marking the end while playing starts the loop")
        button.tap()
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 3), "the talk button stops the loop")
        XCTAssertTrue(hintStarting(with: "已停止复读").waitForExistence(timeout: 2))

        // Holding again replaces the clip, plays it back once more and clears the range.
        button.press(forDuration: 1.5)
        XCTAssertTrue(app.staticTexts["已录好"].waitForExistence(timeout: 10))
        XCTAssertEqual(repeatButton.label, "在当前位置标记复读起点", "a new clip has no repeat range yet")
    }

    private func scrub(_ bar: XCUIElement, to fraction: CGFloat) {
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        let target = bar.coordinate(withNormalizedOffset: CGVector(dx: fraction, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: target)
    }

    /// Seconds in an `mm:ss.mmm` readout.
    private func seconds(in readout: String) -> Double {
        let parts = readout.split(separator: ":").compactMap { Double($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }

    private func hintStarting(with prefix: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    // MARK: Helpers

    private func grantMicrophonePermissionIfNeeded() {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 1) else { return }
        for title in ["允许", "Allow", "OK", "好"] where alert.buttons[title].exists {
            alert.buttons[title].firstMatch.tap()
            return
        }
        alert.buttons.firstMatch.tap()
    }

    private func snapshot(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
