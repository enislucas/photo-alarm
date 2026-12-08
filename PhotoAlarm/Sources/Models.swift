import Foundation
import SwiftUI

/// One alarm the user sets up.
struct AlarmEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var label = "Wake up"
    var hour = 6
    var minute = 50
    /// 1 = Sunday … 7 = Saturday. Empty = rings once.
    var weekdays: [Int] = []
    /// The object you must photograph to stop it.
    var objectID: UUID?
    var enabled = true

    var timeText: String { String(format: "%02d:%02d", hour, minute) }
    var daysText: String {
        if weekdays.isEmpty { return "Once" }
        if weekdays.count == 7 { return "Every day" }
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return weekdays.sorted().map { names[$0 - 1] }.joined(separator: " ")
    }
}

enum ObjectKind: String, Codable, CaseIterable, Identifiable {
    case photo   // a fixed thing in the house, matched against setup photos
    case cat     // any cat, found with Apple's animal detector
    var id: String { rawValue }
}

/// Something in the house that stops the alarm when photographed.
struct TargetObject: Identifiable, Codable, Hashable {
    var id = UUID()
    var name = ""
    var kind: ObjectKind = .photo
    /// Archived Vision feature prints of the setup photos.
    var prints: [Data] = []
    /// Small JPEGs of the setup photos.
    var thumbs: [Data] = []
    /// A morning photo matches when its distance to the closest setup photo is at most this.
    var threshold: Double = 0.7
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var alarms: [AlarmEntry] = [] { didSet { save() } }
    @Published var objects: [TargetObject] = [] { didSet { save() } }

    private struct Saved: Codable { var alarms: [AlarmEntry]; var objects: [TargetObject] }
    private let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("photo-alarm.json")

    init() {
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            alarms = saved.alarms
            objects = saved.objects
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(Saved(alarms: alarms, objects: objects)) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func object(_ id: UUID?) -> TargetObject? { objects.first { $0.id == id } }
    func entry(_ id: UUID?) -> AlarmEntry? { alarms.first { $0.id == id } }
}

/// Small flags shared between the app and its alarm intents (which may run in the background).
enum Flags {
    private static let d = UserDefaults.standard

    /// Set when a photo mission succeeded, so the Stop button does not re-ring.
    static var missionDoneAt: Date? {
        get { d.object(forKey: "missionDoneAt") as? Date }
        set { d.set(newValue, forKey: "missionDoneAt") }
    }

    /// The alarm the user opened the app from (via the "Photo" button).
    static var pendingMission: String? {
        get { d.string(forKey: "pendingMission") }
        set { d.set(newValue, forKey: "pendingMission") }
    }

    /// One-off "ring again" alarms that are still waiting. Cancelled when the photo is taken.
    static var reRings: [String] {
        get { d.stringArray(forKey: "reRings") ?? [] }
        set { d.set(newValue, forKey: "reRings") }
    }

    /// Which alarm entry a (re-)ringing system alarm belongs to.
    static func setOrigin(_ alarm: UUID, entry: UUID) {
        var map = d.dictionary(forKey: "origins") as? [String: String] ?? [:]
        map[alarm.uuidString] = entry.uuidString
        d.set(map, forKey: "origins")
    }

    static func origin(of alarm: UUID) -> UUID? {
        guard let s = (d.dictionary(forKey: "origins") as? [String: String])?[alarm.uuidString] else { return nil }
        return UUID(uuidString: s)
    }
}

enum Theme {
    static let bronze = Color(red: 0.54, green: 0.45, blue: 0.34)
    static let sand = Color(red: 0.93, green: 0.89, blue: 0.82)
    static let ink = Color(red: 0.15, green: 0.15, blue: 0.16)
}

struct BigButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.bold())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(Theme.bronze.opacity(configuration.isPressed ? 0.7 : 1))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
