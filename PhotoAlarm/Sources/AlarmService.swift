import AlarmKit
import AppIntents
import SwiftUI

/// A system alarm that is ringing right now and still needs its photo.
struct Ringing: Identifiable, Equatable {
    var id: UUID { alarmID }
    let alarmID: UUID
    let entryID: UUID
}

/// Builds AlarmKit configurations. Not tied to the main actor, so the intents can use it in the background.
enum AlarmFactory {
    static func configuration(label: String, schedule: Alarm.Schedule, alarmID: UUID) -> AlarmManager.AlarmConfiguration<PhotoAlarmMetadata> {
        let title = LocalizedStringResource(stringLiteral: label.isEmpty ? "Wake up" : label)
        let photo = AlarmButton(text: "Photo", textColor: .white, systemImageName: "camera.fill")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            // Since iOS 26.1 the system draws its own Stop slider; apps only add the second button.
            alert = AlarmPresentation.Alert(title: title, secondaryButton: photo, secondaryButtonBehavior: .custom)
        } else {
            alert = AlarmPresentation.Alert(title: title,
                                            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "xmark"),
                                            secondaryButton: photo, secondaryButtonBehavior: .custom)
        }
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: PhotoAlarmMetadata(label: label),
            tintColor: Theme.bronze)
        return AlarmManager.AlarmConfiguration(
            countdownDuration: nil,
            schedule: schedule,
            attributes: attributes,
            stopIntent: StopAlarmIntent(alarmID: alarmID.uuidString),
            secondaryIntent: OpenMissionIntent(alarmID: alarmID.uuidString),
            sound: .default)
    }

    /// Ring again after `seconds` (used when Stop is pressed without the photo).
    static func reRing(after seconds: TimeInterval, origin: UUID?) async {
        let id = UUID()
        if let origin { Flags.setOrigin(id, entry: origin) }
        let config = configuration(label: "Take the photo", schedule: .fixed(Date().addingTimeInterval(seconds)), alarmID: id)
        if (try? await AlarmManager.shared.schedule(id: id, configuration: config)) != nil {
            Flags.reRings = Flags.reRings + [id.uuidString]
        }
    }

    /// After a successful photo: cancel every waiting "ring again" alarm.
    static func cancelReRings() {
        for s in Flags.reRings {
            if let id = UUID(uuidString: s) { try? AlarmManager.shared.cancel(id: id) }
        }
        Flags.reRings = []
    }

    static func weekday(_ n: Int) -> Locale.Weekday? {
        switch n {
        case 1: return .sunday
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return nil
        }
    }
}

@MainActor
final class AlarmService: ObservableObject {
    static let shared = AlarmService()

    @Published var authorized = false
    @Published var ringing: Ringing?

    private let manager = AlarmManager.shared
    private var observing = false

    func requestAuthorization() async {
        switch manager.authorizationState {
        case .authorized:
            authorized = true
        case .notDetermined:
            let state = try? await manager.requestAuthorization()
            authorized = state == .authorized
        default:
            authorized = false
        }
    }

    func observe() {
        refresh()
        guard !observing else { return }
        observing = true
        Task {
            for await alarms in manager.alarmUpdates {
                self.update(from: alarms)
            }
        }
    }

    func refresh() {
        update(from: (try? manager.alarms) ?? [])
    }

    private func update(from alarms: [Alarm]) {
        if let a = alarms.first(where: { $0.state == .alerting }) {
            if ringing?.alarmID != a.id {
                ringing = Ringing(alarmID: a.id, entryID: Flags.origin(of: a.id) ?? a.id)
            }
        } else if let pending = Flags.pendingMission, let id = UUID(uuidString: pending), ringing == nil {
            // Opened from the "Photo" button: keep the mission on screen even if the system alarm went quiet.
            ringing = Ringing(alarmID: id, entryID: Flags.origin(of: id) ?? id)
        }
        Flags.pendingMission = nil
    }

    func schedule(_ entry: AlarmEntry) async {
        try? manager.cancel(id: entry.id)
        guard entry.enabled else { return }
        let time = Alarm.Schedule.Relative.Time(hour: entry.hour, minute: entry.minute)
        let days = entry.weekdays.compactMap(AlarmFactory.weekday)
        let relative = Alarm.Schedule.Relative(time: time, repeats: days.isEmpty ? .never : .weekly(days))
        Flags.setOrigin(entry.id, entry: entry.id)
        do {
            _ = try await manager.schedule(id: entry.id,
                                           configuration: AlarmFactory.configuration(label: entry.label, schedule: .relative(relative), alarmID: entry.id))
        } catch {
            print("Could not schedule the alarm: \(error)")
        }
    }

    func cancel(_ entry: AlarmEntry) {
        try? manager.cancel(id: entry.id)
    }

    /// Stops every ringing alarm and every waiting "ring again" (after a successful photo).
    func stopAll() {
        for alarm in (try? manager.alarms) ?? [] where alarm.state == .alerting {
            try? manager.stop(id: alarm.id)
        }
        AlarmFactory.cancelReRings()
    }
}
