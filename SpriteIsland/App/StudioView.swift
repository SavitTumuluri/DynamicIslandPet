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
    let previewRate: Double
    let paused: Bool

    func entries(from startDate: Date, mode: Mode) -> UnfoldFirstSequence<Date> {
        sequence(first: startDate) { date in
            guard !paused else { return nil }
            // Move just beyond this boundary to avoid rounding back onto the same frame.
            let elapsed = max(0, date.timeIntervalSince(epoch)) + 0.00001
            let islandWait = islandInterval - elapsed.truncatingRemainder(dividingBy: islandInterval)
            let wait = min(islandWait, original.map { $0.timeToNextFrame(at: elapsed * previewRate) / previewRate } ?? islandWait)
            return epoch.addingTimeInterval(elapsed + wait + 0.00001)
        }
    }
}

struct StudioView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("poseSpeed") private var speed: PoseSpeed = PoseSpeed.supported.first ?? .regular
    @AppStorage("spriteZoom") private var zoom = 1.0
    @AppStorage("spriteX") private var spriteX = 0.0
    @AppStorage("spriteY") private var spriteY = 0.0
    @AppStorage("trailingSprite") private var trailing = false
    @GestureState private var drag = CGSize.zero
    @State private var restoredDuration: TimeInterval?
    @State private var sprite: Sprite?
    @State private var poses: [CGImage] = []
    @State private var original: GIFPreview?
    @State private var epoch = Date()
    @State private var activity: Activity<SpriteActivity>?
    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var busy = false
    @State private var message: String?

    private var position: SpritePosition { SpritePosition(x: spriteX, y: spriteY, trailing: trailing) }
    private var draftPosition: SpritePosition { position.moved(by: drag, side: 156, zoom: zoom) }
    private var duration: TimeInterval? { original?.duration ?? restoredDuration }
    private var playback: IslandPlayback { IslandPlayback(speed: speed, gifDuration: duration) }

    private var needsUpdate: Bool {
        guard let state = activity?.content.state else { return true }
        return state.sprite != sprite || zoom != (state.zoom ?? 1)
            || position != (state.position ?? SpritePosition())
            || (poses.count > 1 && (state.speed != speed || state.gifDuration != duration))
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
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Sprite position").font(.headline)
                            Spacer()
                            Button("Recenter") { spriteX = 0; spriteY = 0 }
                                .disabled(spriteX == 0 && spriteY == 0)
                        }
                        Picker("Island side", selection: $trailing) {
                            Text("Left").tag(false)
                            Text("Right").tag(true)
                        }
                        .pickerStyle(.segmented)
                        Text("Drag the sprite in the large preview to fine-tune its position.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if poses.count > 1 {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Island speed").font(.headline)
                            Spacer()
                            Picker("Island speed", selection: $speed) {
                                ForEach(PoseSpeed.supported) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.menu)
                        }
                        Text(duration == nil ? "Choose the original GIF again to match its timing." :
                                "One Island loop takes about \(playback.loop.formatted(.number.precision(.fractionLength(0...1)))) s.")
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
                let savedPosition = active.position ?? SpritePosition()
                spriteX = savedPosition.x
                spriteY = savedPosition.y
                trailing = savedPosition.trailing
                restoredDuration = active.gifDuration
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
        let timing = playback
        let previewRate = (original?.duration ?? timing.previewLoop) / timing.previewLoop
        let schedule = PreviewSchedule(epoch: epoch, islandInterval: timing.tick, original: original,
                                       previewRate: previewRate, paused: paused)
        return TimelineView(schedule) { tick in
            let elapsed = reduceMotion ? 0 : max(0, tick.date.timeIntervalSince(epoch))
            let index = timing.pose(atTick: Int(elapsed / timing.tick), count: poses.count)
            let pose = poses.indices.contains(index) ? poses[index] : nil
            VStack(spacing: 18) {
                HStack {
                    Text("Island preview").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    HStack {
                        if trailing { Spacer() }
                        if let pose {
                            SpriteImage(image: pose, zoom: zoom, position: draftPosition, side: 20)
                        }
                        if !trailing { Spacer() }
                    }
                    .padding(.horizontal, 8)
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
                    if let frame = original?.image(at: elapsed * previewRate) ?? pose {
                        SpriteImage(image: frame, zoom: zoom, position: draftPosition, side: 156)
                    }
                }
                .frame(height: 182)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 3)
                    .updating($drag) { value, translation, _ in translation = value.translation }
                    .onEnded { moveSprite(by: $0.translation) })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Selected sprite preview")
                .accessibilityAction(named: "Move left") { moveSprite(by: CGSize(width: -12, height: 0)) }
                .accessibilityAction(named: "Move right") { moveSprite(by: CGSize(width: 12, height: 0)) }
                .accessibilityAction(named: "Move up") { moveSprite(by: CGSize(width: 0, height: -12)) }
                .accessibilityAction(named: "Move down") { moveSprite(by: CGSize(width: 0, height: 12)) }
            }
            .padding(18)
            .background(surface, in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private func moveSprite(by translation: CGSize) {
        let moved = position.moved(by: translation, side: 156, zoom: zoom)
        spriteX = moved.x
        spriteY = moved.y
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
            restoredDuration = nil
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
        let state = SpriteActivity.ContentState(sprite: sprite, speed: speed, started: Date(), zoom: zoom,
                                                position: position, gifDuration: duration)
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
