import ActivityKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private let mint = Color(red: 0.53, green: 0.96, blue: 0.78)
private let surface = Color(red: 0.10, green: 0.12, blue: 0.13)

struct StudioView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("poseSpeed") private var speed: PoseSpeed = .regular
    @State private var sprite: Sprite?
    @State private var poses: [CGImage] = []
    @State private var epoch = Date()
    @State private var activity: Activity<SpriteActivity>?
    @State private var photo: PhotosPickerItem?
    @State private var showFiles = false
    @State private var busy = false
    @State private var message: String?

    private var needsUpdate: Bool {
        guard let state = activity?.content.state else { return true }
        return state.sprite != sprite || (poses.count > 1 && state.speed != speed)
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
                if poses.count > 1 {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Time per pose").font(.headline)
                        Picker("Time per pose", selection: $speed) {
                            ForEach(PoseSpeed.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Text("Five poses loop on the Island’s timer. iOS can slow or pause the motion.")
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
                speed = active.speed
            } else if let saved = UserDefaults.standard.data(forKey: "lastSprite"),
                      let restored = try? JSONDecoder().decode(Sprite.self, from: saved),
                      !restored.images.isEmpty {
                select(restored)
            } else if let url = Bundle.main.url(forResource: "Example", withExtension: "gif") {
                await load { try Data(contentsOf: url) }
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

    private var preview: some View {
        TimelineView(.periodic(from: epoch, by: Double(speed.rawValue))) { tick in
            let second = Int(tick.date.timeIntervalSince(epoch).rounded())
            let index = reduceMotion ? 0 : speed.pose(at: second, count: poses.count)
            VStack(spacing: 18) {
                HStack {
                    Text("Island preview").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    HStack {
                        if poses.indices.contains(index) {
                            SpriteImage(image: poses[index]).frame(width: 20, height: 20)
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
                    if poses.indices.contains(index) {
                        SpriteImage(image: poses[index]).frame(width: 156, height: 156)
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
                try Importer.sprite(from: data)
            }.value
            select(imported)
            UserDefaults.standard.set(try JSONEncoder().encode(imported), forKey: "lastSprite")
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
        let state = SpriteActivity.ContentState(sprite: sprite, speed: speed, started: Date())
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
