import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

/// The lock-screen / Dynamic Island view of a Photo Alarm.
/// The ringing alert itself is drawn by iOS; this extension makes sure alarms always have a Live Activity to show.
@main
struct PhotoAlarmWidgetBundle: WidgetBundle {
    var body: some Widget {
        PhotoAlarmLiveActivity()
    }
}

struct PhotoAlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<PhotoAlarmMetadata>.self) { _ in
            HStack(spacing: 12) {
                Image(systemName: "camera.fill").font(.title2)
                VStack(alignment: .leading) {
                    Text("Photo Alarm").font(.headline)
                    Text("Take the photo to stop it").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text("Take the photo to stop the alarm")
                }
            } compactLeading: {
                Image(systemName: "alarm.fill")
            } compactTrailing: {
                Image(systemName: "camera.fill")
            } minimal: {
                Image(systemName: "alarm.fill")
            }
        }
    }
}
