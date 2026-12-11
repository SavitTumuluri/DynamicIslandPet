import ActivityKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private let mint = Color(red: 0.53, green: 0.96, blue: 0.78)
private let surface = Color(red: 0.10, green: 0.12, blue: 0.13)

private struct PreviewSchedule: TimelineSchedule {
    let epoch: Date
    let islandInterval: TimeInterval
    let original: GIFPreview?
    let paused: Bool

    func entries(from startDate: Date, mode: Mode) -> UnfoldFirstSequence<Date> {
        sequence(first: startDate) { date in
            guard !paused else { return nil }
            // Move just beyond this boundary to avoid rounding back onto the same frame.
            let elapsed = max(0, date.timeIntervalSince(epoch)) + 0.00001
            let islandWait = islandInterval - elapsed.truncatingRemainder(dividingBy: islandInterval)
            let wait = min(islandWait, original?.timeToNextFrame(at: elapsed) ?? islandWait)
            return epoch.addingTimeInterval(elapsed + wait + 0.00001)
        }
    }
}

struct StudioView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("poseSpeed") private var speed: PoseSpeed = PoseSpeed.supported.first ?? .regular
    @AppStorage("spriteZoom") private var zoom = 1.0
    @State private var sprite: Sprite?
    @State private var poses: [CGImage] = []
    @State private var original: GIFPreview?
    @State private var epoch = Date()
    @State private var activity: Activity<SpriteActivity>?
    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var busy = false
    @State private var message: String?

    private var needsUpdate: Bool {
        guard let state = activity?.content.state else { return true }
        return state.sprite != sprite || zoom != (state.zoom ?? 1) || (poses.count > 1 && state.speed != speed)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("Sprite Island").font(.system(size: 36, weight: .bold, design: .rounded))
                    Spacer()
                    if activity != nil {
                        Label("Live", systemImage: "circle.fill").font(.caption.bold()).foregroundStyle(mint)
                    }
                }
                preview
                HStack(spacing: 12) {
                    PhotosPicker(selection: $photo, matching: .images, preferredItemEncoding: .current) {
                        Label("Photos", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    Button { showFiles = true } label: {
                        Label("Files", systemImage: "folder").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                if sprite != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Sprite zoom").font(.headline)
                            Spacer()
                            Text(zoomLabel).monospacedDigit().foregroundStyle(.secondary)
                        }
                        Slider(value: $zoom, in: 1...4, step: 0.25)
                            .accessibilityLabel("Sprite zoom").accessibilityValue(zoomLabel)
                    }
                }
                if poses.count > 1 {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Island motion").font(.headline)
                        Picker("Island motion", selection: $speed) {
                            ForEach(PoseSpeed.supported) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Text(original == nil ? "Choose your GIF again for full-speed playback in the large preview." :
                                "The large preview plays the original GIF. iOS controls how often the Island moves.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 12) {
                    if activity == nil || needsUpdate {
                        Button {
                            Task { await apply() }
                        } label: {
                            Label(activity == nil ? "Show on Dynamic Island" : "Apply changes",
                                  systemImage: "capsule.portrait.fill")
                                .font(.headline).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).foregroundStyle(.black)
                        .disabled(sprite == nil)
                    }
                    if let activity {
                        Button("Stop showing sprite") {
                            Task {
                                busy = true
                                await activity.end(nil, dismissalPolicy: .immediate)
                                reconnect()
                                busy = false
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .controlSize(.large)
            }
            .padding(22)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.045, green: 0.055, blue: 0.06).ignoresSafeArea())
        .tint(mint)
        .preferredColorScheme(.dark)
        .disabled(busy)
        .overlay { if busy { ProgressView().padding().background(.regularMaterial, in: Capsule()) } }
        .task {
            reconnect()
            guard sprite == nil else { return }
            if let active = activity?.content.state {
                select(active.sprite)
                speed = PoseSpeed.supported.contains(active.speed) ? active.speed : .regular
                zoom = active.zoom ?? 1
            } else if let saved = UserDefaults.standard.data(forKey: "lastSprite"),
                      let restored = try? JSONDecoder().decode(Sprite.self, from: saved),
                      !restored.images.isEmpty {
                select(restored)
            } else if let url = Bundle.main.url(forResource: "Example", withExtension: "gif") {
                await load { try Data(contentsOf: url) }
            }
            if original == nil, let current = sprite, current.count > 1 {
                let restored = await Task.detached { Importer.restorePreview(for: current) }.value
                if sprite == current { original = restored }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { reconnect() } }
        .task(id: activity?.id) {
            guard let activity else { return }
            for await state in activity.activityStateUpdates {
                if state == .dismissed || state == .ended { reconnect(); return }
            }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                await load {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw SpriteImportError.unreadable
                    }
                    return data
                }
                photo = nil
            }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
            Task {
                await load {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size <= 32 * 1024 * 1024 else { throw SpriteImportError.tooLarge }
                    return try Data(contentsOf: url, options: .mappedIfSafe)
                }
            }
        }
        .alert("Sprite Island", isPresented: Binding(get: { message != nil },
                                                      set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
    }

    private var zoomLabel: String {
        "\(zoom.formatted(.number.precision(.fractionLength(0...2))))×"
    }

    private var preview: some View {
        let paused = poses.count < 2 || reduceMotion || scenePhase != .active
        let islandInterval = speed == .smooth ? 0.1 : Double(speed.rawValue)
        let schedule = PreviewSchedule(epoch: epoch, islandInterval: islandInterval, original: original, paused: paused)
        return TimelineView(schedule) { tick in
            let elapsed = reduceMotion ? 0 : max(0, tick.date.timeIntervalSince(epoch))
            let digit = Int(elapsed * (speed == .smooth ? 10 : 1)) % 10
            let index = speed.pose(at: digit, count: poses.count)
            let pose = poses.indices.contains(index) ? poses[index] : nil
            VStack(spacing: 18) {
                HStack {
                    Text("Island preview").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    HStack {
                        if let pose {
                            SpriteImage(image: pose, zoom: zoom).frame(width: 20, height: 20)
                        }
                        Spacer()
                    }
                    .padding(.leading, 8)
                    .frame(width: 110, height: 31)
                    .background(.black, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                    .accessibilityHidden(true)
                }
                ZStack {
                    Canvas { context, size in
                        for x in stride(from: 0.0, to: size.width, by: 12) {
                            for y in stride(from: 0.0, to: size.height, by: 12) {
                                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)),
                                             with: .color(.white.opacity(0.14)))
                            }
                        }
                    }
                    if let frame = original?.image(at: elapsed) ?? pose {
                        SpriteImage(image: frame, zoom: zoom).frame(width: 156, height: 156)
                    }
                }
                .frame(height: 182)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Selected sprite preview")
            }
            .padding(18)
            .background(surface, in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private func reconnect() {
        activity = Activity<SpriteActivity>.activities.first { [.active, .stale].contains($0.activityState) }
    }

    private func select(_ imported: Sprite) {
        sprite = imported
        poses = imported.images
        epoch = Date()
    }

    @MainActor private func load(_ source: () async throws -> Data) async {
        busy = true
        defer { busy = false }
        do {
            let data = try await source()
            let imported = try await Task.detached(priority: .userInitiated) {
                let result = try Importer.read(data)
                try Importer.savePreview(data: result.preview == nil ? nil : data, for: result.sprite)
                return result
            }.value
            select(imported.sprite)
            original = imported.preview
            UserDefaults.standard.set(try JSONEncoder().encode(imported.sprite), forKey: "lastSprite")
        } catch {
            if (error as NSError).code != NSUserCancelledError { message = error.localizedDescription }
        }
    }

    @MainActor private func apply() async {
        guard let sprite else { return }
        reconnect()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            message = "Enable Live Activities for Sprite Island in Settings, then try again."
            return
        }
        busy = true
        defer { busy = false }
        let state = SpriteActivity.ContentState(sprite: sprite, speed: speed, started: Date(), zoom: zoom)
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            await activity.update(content)
        } else {
            do {
                activity = try Activity.request(attributes: SpriteActivity(), content: content, pushType: nil)
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
