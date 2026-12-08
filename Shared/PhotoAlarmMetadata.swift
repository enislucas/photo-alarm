import AlarmKit

/// Metadata attached to every alarm. Shared by the app and its lock-screen widget.
struct PhotoAlarmMetadata: AlarmMetadata {
    var label: String = ""
}
