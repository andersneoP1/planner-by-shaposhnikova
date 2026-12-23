import Foundation

enum Phase: String, Codable, CaseIterable, Sendable { case work, short, long }

struct FocusSession: Entity {
    var id = UUID()
    var phase: Phase
    var taskID: UUID?
    var start: Date
    var finish: Date
    var seconds: Int
    var full: Bool
}

struct FocusClock: Codable, Equatable, Sendable {
    var taskID: UUID?
    var phase = Phase.work
    var count = 0
    var started: Date?
    var end: Date?
    var paused: Int?
    var total = 0

    var active: Bool { started != nil }

    func remaining(at now: Date) -> Int {
        if let end { return min(total, max(0, Int(ceil(end.timeIntervalSince(now))))) }
        return paused ?? 0
    }

    mutating func start(at now: Date, settings: FocusSettings) {
        guard !active else { return }
        total = settings.duration(phase) * 60
        started = now
        end = now.addingTimeInterval(TimeInterval(total))
    }

    mutating func pause(at now: Date) {
        guard end != nil, remaining(at: now) > 0 else { return }
        paused = remaining(at: now)
        end = nil
    }

    mutating func resume(at now: Date) {
        guard let paused else { return }
        end = now.addingTimeInterval(TimeInterval(paused))
        self.paused = nil
    }

    mutating func finish(at now: Date, settings: FocusSettings, stop: Bool = false) -> FocusSession? {
        guard let started else { return nil }
        let left = remaining(at: now)
        guard left == 0 || stop else { return nil }
        let result = FocusSession(
            phase: phase, taskID: taskID, start: started,
            finish: left == 0 ? end ?? now : now, seconds: total - left, full: left == 0)
        if left == 0 {
            if phase == .work {
                count += 1
                phase = count >= settings.cycles ? .long : .short
            } else {
                if phase == .long { count = 0 }
                phase = .work
            }
        }
        self.started = nil
        end = nil
        paused = nil
        total = 0
        return result.seconds > 0 ? result : nil
    }
}
