import FocusCore
import Foundation
import OpenIslandCore
import Testing
@testable import OpenIslandApp

@MainActor
struct FocusCoordinatorAutoFocusTests {
    let t0 = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 11, hour: 9))!

    final class Box {
        var sounds: [String] = []
    }

    func make() throws -> (FocusCoordinator, Box) {
        let store = try FocusStore.inMemory()
        let defaults = UserDefaults.focusTest("focus-autofocus")
        let coordinator = FocusCoordinator(store: store, defaults: defaults, launcher: RecordingLauncher(), promptSender: RecordingPromptSender(result: .unsupported), gitDiff: StubGitDiff(files: []), clipboard: { _ in }, runBackfill: false)
        coordinator.settings.autoBindNewSessions = false
        coordinator.settings.dayStartEnabled = false
        coordinator.settings.nextActionEnabled = false
        coordinator.settings.pomodoroFocusMinutes = 5
        coordinator.settings.pomodoroBreakMinutes = 5
        let box = Box()
        coordinator.presentCard = {}
        coordinator.playSound = { box.sounds.append($0) }
        coordinator.start(initialSessions: [], now: t0)
        return (coordinator, box)
    }

    func task(_ c: FocusCoordinator, _ title: String) throws -> String {
        c.createTask(title: title, column: .inProgress, projectPath: "/tmp/proj")
        return try #require(c.board.tasks.first { $0.title == title }?.id)
    }

    func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    func runFocusIntoBreak(_ c: FocusCoordinator, from start: TimeInterval) -> TimeInterval {
        c.tick(now: at(start + 300))
        c.tick(now: at(start + 300 + FocusCoordinator.breakCountdownSeconds))
        return start + 300 + FocusCoordinator.breakCountdownSeconds + 300
    }

    @Test
    func breakEndStartsNextFocusInsideCycle() throws {
        let (c, box) = try make()
        let a = try task(c, "A")
        c.startPomodoro(taskID: a, minutes: 5, now: at(0))
        let breakEnd = runFocusIntoBreak(c, from: 0)
        #expect(c.pomodoro?.phase == .break)
        box.sounds = []
        c.tick(now: at(breakEnd))
        #expect(c.pomodoro?.phase == .focus)
        #expect(c.pomodoro?.taskID == a)
        #expect(c.pomodoro?.plannedSeconds == 300)
        #expect(c.pomodoro?.cycleIndex == 2)
        #expect(c.card == nil)
        #expect(box.sounds == [FocusCoordinator.breakSoundName])
    }

    @Test
    func lastBreakOfCycleWaitsForUser() throws {
        let (c, _) = try make()
        c.settings.pomodoroCycle = 2
        let a = try task(c, "A")
        c.startPomodoro(taskID: a, minutes: 5, now: at(0))
        let firstBreakEnd = runFocusIntoBreak(c, from: 0)
        c.tick(now: at(firstBreakEnd))
        #expect(c.pomodoro?.phase == .focus)
        let secondBreakEnd = runFocusIntoBreak(c, from: firstBreakEnd)
        #expect(c.pomodoro?.phase == .break)
        c.tick(now: at(secondBreakEnd))
        #expect(c.pomodoro == nil)
        guard case .breakEnd = c.card else {
            Issue.record("expected breakEnd, got \(String(describing: c.card))")
            return
        }
    }

    @Test
    func doneTaskDoesNotRestartFocus() throws {
        let (c, _) = try make()
        let a = try task(c, "A")
        c.startPomodoro(taskID: a, minutes: 5, now: at(0))
        let breakEnd = runFocusIntoBreak(c, from: 0)
        c.markDone(taskID: a, now: at(breakEnd - 60))
        c.tick(now: at(breakEnd))
        #expect(c.pomodoro?.phase != .focus)
    }

    @Test
    func settingOffKeepsBreakEndCard() throws {
        let (c, _) = try make()
        c.settings.autoFocusEnabled = false
        let a = try task(c, "A")
        c.startPomodoro(taskID: a, minutes: 5, now: at(0))
        let breakEnd = runFocusIntoBreak(c, from: 0)
        c.tick(now: at(breakEnd))
        #expect(c.pomodoro == nil)
        guard case .breakEnd = c.card else {
            Issue.record("expected breakEnd, got \(String(describing: c.card))")
            return
        }
    }

    @Test
    func wakingLongAfterBreakDoesNotStartFocus() throws {
        let (c, _) = try make()
        let a = try task(c, "A")
        c.startPomodoro(taskID: a, minutes: 5, now: at(0))
        let breakEnd = runFocusIntoBreak(c, from: 0)
        c.tick(now: at(breakEnd + 3600))
        #expect(c.pomodoro == nil)
    }

    @Test
    func stoppedBreakDoesNotStartFocus() throws {
        let (c, _) = try make()
        let a = try task(c, "A")
        c.startPomodoro(taskID: a, minutes: 5, now: at(0))
        let breakEnd = runFocusIntoBreak(c, from: 0)
        c.stopPomodoro(now: at(breakEnd - 60))
        c.tick(now: at(breakEnd))
        #expect(c.pomodoro == nil)
    }
}
