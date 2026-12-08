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
        // Safety net: if you open the app and then leave without the photo, it rings again in 2 minutes.
        let id = UUID(uuidString: alarmID)
        let origin = id.flatMap { Flags.origin(of: $0) } ?? id
        await AlarmFactory.reRing(after: 120, origin: origin)
        await MainActor.run { AlarmService.shared.refresh() }
        return .result()
    }
}
