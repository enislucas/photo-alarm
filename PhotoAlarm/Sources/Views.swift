import SwiftUI
import UIKit

@main
struct PhotoAlarmApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var service = AlarmService.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
                .environmentObject(service)
                .task {
                    await service.requestAuthorization()
                    service.observe()
                }
                .onChange(of: phase) { _, newPhase in
                    if newPhase == .active { service.refresh() }
                }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var service: AlarmService
    @State private var editingAlarm: AlarmEntry?
    @State private var editingObject: TargetObject?
    @State private var testing = false

    var body: some View {
        NavigationStack {
            List {
                if !service.authorized {
                    Section {
                        Text("Allow alarms for Photo Alarm (Settings › Photo Alarm) so they ring even in silent mode.")
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Alarms") {
                    ForEach(store.alarms) { alarm in
                        Button { editingAlarm = alarm } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(alarm.timeText).font(.system(size: 34, weight: .light)).monospacedDigit()
                                    Text("\(alarm.label) · \(alarm.daysText) · \(store.object(alarm.objectID)?.name ?? "no object")")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: alarm.enabled ? "bell.fill" : "bell.slash").foregroundStyle(alarm.enabled ? Theme.bronze : .gray)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    .onDelete { offsets in
                        for i in offsets { service.cancel(store.alarms[i]) }
                        store.alarms.remove(atOffsets: offsets)
                    }
                    Button { editingAlarm = AlarmEntry(objectID: store.objects.first?.id) } label: {
                        Label("New alarm", systemImage: "plus")
                    }
                }
                Section("Things to photograph") {
                    ForEach(store.objects) { object in
                        Button { editingObject = object } label: {
                            HStack {
                                if let data = object.thumbs.first, let img = UIImage(data: data) {
                                    Image(uiImage: img).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8))
                                } else {
                                    Image(systemName: object.kind == .cat ? "cat.fill" : "camera").frame(width: 44, height: 44)
                                }
                                Text(object.name)
                                Spacer()
                                Text(object.kind == .cat ? "any cat" : "\(object.thumbs.count) photos").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    .onDelete { store.objects.remove(atOffsets: $0) }
                    Button { editingObject = TargetObject() } label: {
                        Label("New thing", systemImage: "camera")
                    }
                }
                Section {
                    Button("Test the photo mission") { testing = true }
                        .disabled(store.objects.isEmpty)
                } footer: {
                    Text("Stop on the lock screen does not end it: without the photo the alarm rings again a minute later.")
                }
            }
            .navigationTitle("Photo Alarm")
            .sheet(item: $editingAlarm) { alarm in AlarmEditView(alarm: alarm) }
            .sheet(item: $editingObject) { object in ObjectSetupView(object: object) }
            .fullScreenCover(isPresented: $testing) {
                MissionView(entry: store.alarms.first ?? AlarmEntry(objectID: store.objects.first?.id), isTest: true)
            }
            .fullScreenCover(item: $service.ringing) { ring in
                MissionView(entry: store.entry(ring.entryID) ?? AlarmEntry(objectID: store.objects.first?.id), isTest: false)
            }
        }
        .tint(Theme.bronze)
    }
}

// MARK: - Edit an alarm

struct AlarmEditView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var service: AlarmService
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmEntry
    @State private var time = Date()
    private let dayLetters = ["S", "M", "T", "W", "T", "F", "S"]

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                TextField("Label", text: $alarm.label)
                Section("Repeat") {
                    HStack {
                        ForEach(1...7, id: \.self) { day in
                            let on = alarm.weekdays.contains(day)
                            Button(dayLetters[day - 1]) {
                                if on { alarm.weekdays.removeAll { $0 == day } } else { alarm.weekdays.append(day) }
                            }
                            .buttonStyle(.plain)
                            .frame(width: 36, height: 36)
                            .background(on ? Theme.bronze : Color.gray.opacity(0.2))
                            .foregroundStyle(on ? Color.white : Color.primary)
                            .clipShape(Circle())
                        }
                    }
                    Text(alarm.weekdays.isEmpty ? "Rings once" : alarm.daysText).font(.footnote).foregroundStyle(.secondary)
                }
                Section("To stop it, photograph") {
                    Picker("Thing", selection: $alarm.objectID) {
                        Text("Nothing (not recommended)").tag(UUID?.none)
                        ForEach(store.objects) { object in Text(object.name).tag(UUID?.some(object.id)) }
                    }
                }
                Toggle("Alarm on", isOn: $alarm.enabled)
            }
            .navigationTitle("Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .onAppear {
                var c = DateComponents()
                c.hour = alarm.hour
                c.minute = alarm.minute
                time = Calendar.current.date(from: c) ?? Date()
            }
        }
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        alarm.hour = c.hour ?? 6
        alarm.minute = c.minute ?? 0
        if let i = store.alarms.firstIndex(where: { $0.id == alarm.id }) {
            store.alarms[i] = alarm
        } else {
            store.alarms.append(alarm)
        }
        let saved = alarm
        Task { await service.schedule(saved) }
        dismiss()
    }
}

// MARK: - Set up a thing to photograph

struct ObjectSetupView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var object: TargetObject
    @State private var newImages: [UIImage] = []
    @State private var showCamera = false
    @State private var saving = false

    private var isNew: Bool { !store.objects.contains { $0.id == object.id } }
    private var photoCount: Int { object.thumbs.count + newImages.count }
    private var shownImages: [UIImage] { object.thumbs.compactMap { UIImage(data: $0) } + newImages }
    private var canSave: Bool {
        !object.name.trimmingCharacters(in: .whitespaces).isEmpty && (object.kind == .cat || photoCount >= 3)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Security camera", text: $object.name)
                    Picker("What is it", selection: $object.kind) {
                        Text("A thing in my house").tag(ObjectKind.photo)
                        Text("Any cat").tag(ObjectKind.cat)
                    }
                }
                if object.kind == .photo {
                    Section {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 8) {
                            ForEach(Array(shownImages.enumerated()), id: \.offset) { _, img in
                                Image(uiImage: img).resizable().scaledToFill().frame(width: 80, height: 80).clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        Button { showCamera = true } label: {
                            Label("Take a photo (\(photoCount) of 3–5)", systemImage: "camera")
                        }
                        if photoCount > 0 {
                            Button("Start the photos over", role: .destructive) {
                                newImages = []
                                object.prints = []
                                object.thumbs = []
                            }
                        }
                    } footer: {
                        Text("Take 3 to 5 photos from where you will stand in the morning: a few angles, in daylight and in lamp light. Choose something far from your bed that never moves.")
                    }
                    if !object.prints.isEmpty {
                        Section {
                            Text(String(format: "Strictness: %.2f (lower = stricter)", object.threshold))
                            Slider(value: $object.threshold, in: 0.3...1.2)
                        } footer: {
                            Text("Set automatically from your photos. Make it higher if your correct photo is refused, lower if a wrong photo is accepted.")
                        }
                    }
                } else {
                    Section {
                        Text("No setup photos needed: the app looks for a cat in your morning photo. Any cat counts, even one on a screen, so a fixed thing is harder to cheat.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(isNew ? "New thing" : object.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving…" : "Save") { save() }.disabled(!canSave || saving)
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker { image in
                    showCamera = false
                    if let image { newImages.append(image) }
                }
                .ignoresSafeArea()
            }
        }
    }

    private func save() {
        saving = true
        let images = newImages
        let start = object
        Task.detached(priority: .userInitiated) {
            var updated = start
            var prints = updated.prints.compactMap(Matcher.unarchive)
            for image in images {
                if let fp = try? Matcher.featurePrint(image), let data = Matcher.archive(fp) {
                    updated.prints.append(data)
                    prints.append(fp)
                }
                if let thumb = Matcher.thumbnail(image) { updated.thumbs.append(thumb) }
            }
            if updated.kind == .photo, !images.isEmpty { updated.threshold = Matcher.calibrate(prints) }
            let result = updated
            await MainActor.run {
                if let i = store.objects.firstIndex(where: { $0.id == result.id }) {
                    store.objects[i] = result
                } else {
                    store.objects.append(result)
                }
                saving = false
                dismiss()
            }
        }
    }
}

// MARK: - The morning: take the photo to stop it

struct MissionView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var service: AlarmService
    @Environment(\.dismiss) private var dismiss
    let entry: AlarmEntry
    let isTest: Bool
    @StateObject private var ringer = Ringer()
    @State private var showCamera = false
    @State private var message = ""
    @State private var checking = false
    @State private var done = false

    private var target: TargetObject? { store.object(entry.objectID) ?? store.objects.first }

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Text(done ? "Good morning" : "Wake up")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(Theme.sand)
                if let target {
                    Text(done ? "The alarm is off." : (target.kind == .cat ? "Take a photo of the cat." : "Take a photo of: \(target.name)"))
                        .font(.title3)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if !done, let data = target.thumbs.first, let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 170, height: 170)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                } else {
                    Text("No thing set up yet. Add one in the app.").foregroundStyle(.white)
                }
                if !message.isEmpty {
                    Text(message).font(.callout).foregroundStyle(Theme.sand).multilineTextAlignment(.center).padding(.horizontal)
                }
                Spacer()
                if done {
                    Button("Close") { close() }.buttonStyle(BigButton())
                } else {
                    Button { showCamera = true } label: {
                        Label(checking ? "Checking…" : "Open the camera", systemImage: "camera.fill")
                    }
                    .buttonStyle(BigButton())
                    .disabled(checking || target == nil)
                    if isTest || target == nil {
                        Button(isTest ? "End the test" : "Close") { ringer.stop(); close() }
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .padding(28)
        }
        .onAppear { ringer.start() }
        .onDisappear { ringer.stop() }
        .interactiveDismissDisabled(true)
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                check(image)
            }
            .ignoresSafeArea()
        }
    }

    private func check(_ image: UIImage?) {
        guard let image, let target else { return }
        checking = true
        message = ""
        Task.detached(priority: .userInitiated) {
            var ok = false
            var info = ""
            if target.kind == .cat {
                ok = Matcher.hasCat(image)
                if !ok { info = "No cat found in the photo. Try again." }
            } else if let d = Matcher.bestDistance(image, to: target) {
                ok = d <= target.threshold
                if !ok { info = String(format: "That is not it (difference %.2f, needs %.2f or less). Try again.", d, target.threshold) }
            } else {
                info = "Could not read the photo. Try again."
            }
            let success = ok
            let text = info
            await MainActor.run {
                checking = false
                if success { succeed() } else { message = text }
            }
        }
    }

    private func succeed() {
        ringer.stop()
        Flags.missionDoneAt = Date()
        if !isTest { service.stopAll() }
        done = true
    }

    private func close() {
        service.ringing = nil
        dismiss()
    }
}

// MARK: - Camera

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        // The camera only: a photo from the library would make cheating too easy.
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onImage: (UIImage?) -> Void
        init(onImage: @escaping (UIImage?) -> Void) { self.onImage = onImage }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onImage(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onImage(nil)
        }
    }
}
