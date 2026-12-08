import AlarmKit
import AppIntents
import Foundation

/// The system "Stop" button. Apple always shows it, so it cannot be removed.
/// Unless the photo was taken, the alarm simply rings again one minute later.
struct StopAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop"

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init(alarmID: String) { self.alarmID = alarmID }
    init() { self.alarmID = "" }

    func perform() async throws -> some IntentResult {
        let id = UUID(uuidString: alarmID)
        if let id { try? AlarmManager.shared.stop(id: id) }
        if let done = Flags.missionDoneAt, Date().timeIntervalSince(done) < 180 {
            return .result()
        }
        let origin = id.flatMap { Flags.origin(of: $0) } ?? id
        await AlarmFactory.reRing(after: 60, origin: origin)
        return .result()
    }
}

/// The "Photo" button: opens the app on the photo mission.
struct OpenMissionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Take the photo"
    static let openAppWhenRun = true

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init(alarmID: String) { self.alarmID = alarmID }
    init() { self.alarmID = "" }

    func perform() async throws -> some IntentResult {
        Flags.pendingMission = alarmID
        return .result()
    }
}
