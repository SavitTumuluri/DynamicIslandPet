import ActivityKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

extension Color {
    static let night = Color(hex: 0x100F1C)
    static let panel = Color(hex: 0x1C1B2C)
}

extension View {
    func studioPanel() -> some View {
        background(Color.panel, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.075), lineWidth: 0.75))
    }

    func roundTool() -> some View {
        frame(width: 43, height: 43)
            .background(Color.night.opacity(0.55), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.75))
    }

    func primaryAction(_ theme: AppTheme) -> some View {
        font(.headline)
            .foregroundStyle(theme.ink)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(theme.fill, in: Capsule())
            .overlay(Capsule().strokeBorder(theme.edge))
    }
}

struct Twilight: View {
    let height: CGFloat
    var body: some View {
        Image("Twilight")
            .resizable()
            .frame(height: 445)
            .offset(y: -64)
            .frame(height: height, alignment: .top)
            .clipped()
            .overlay(LinearGradient(stops: [
                .init(color: .night.opacity(0.55), location: 0),
                .init(color: .clear, location: 0.42),
                .init(color: .clear, location: 0.70),
                .init(color: .night, location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
    }
}

extension SpriteSettings {
    var zoomLabel: String {
        "\(zoom.formatted(.number.precision(.fractionLength(0...2))))×"
    }
}

struct StudioView: View {
    private enum Sheet: Int, Identifiable {
        case settings, speed, source
        var id: Int { rawValue }
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("appColor") private var appColor = "lavender"
    @State private var library = SpriteLibrary()
    @State private var activity: Activity<SpriteActivity>?
    @State private var liveState: SpriteActivity.ContentState?
    @State private var sheet: Sheet?
    @State private var showLibrary = false
    @State private var requestedSource: ImportSource?
    @State private var photo: PhotosPickerItem?
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var busy = false
    @State private var message: String?

    private var theme: AppTheme { AppTheme(rawValue: appColor) }
    private var timing: IslandPlayback {
        IslandPlayback(speed: library.settings.speed, gifDuration: library.selected?.duration)
    }

    private var needsUpdate: Bool {
        guard let state = liveState, let item = library.selected else { return false }
        return state.sprite != item.sprite || item.settings.zoom != (state.zoom ?? 1)
            || item.settings.position != (state.position ?? SpritePosition())
            || (item.sprite.count > 1 && (state.speed != item.settings.speed || state.gifDuration != item.duration))
    }

    var body: some View {
        editor
            .disabled(busy)
            .overlay { if busy { ProgressView().padding().background(.regularMaterial, in: Capsule()) } }
            .sheet(item: $sheet, onDismiss: presentPicker) { sheet in
                switch sheet {
                case .settings: ColorSettingsView(appColor: $appColor)
                case .speed:
                    SpeedSheet(theme: theme, duration: library.selected?.duration, speed: $library.settings.speed)
                case .source: ImportSheet(theme: theme, pick: requestImport)
                }
            }
            .fullScreenCover(isPresented: $showLibrary, onDismiss: presentPicker) {
                SpriteCollectionView(library: library, theme: theme, select: select, remove: remove, pick: requestImport)
            }
            .tint(theme.accent)
            .preferredColorScheme(.dark)
            .photosPicker(isPresented: $showPhotos, selection: $photo, matching: .images, preferredItemEncoding: .current)
            .onChange(of: photo) { _, item in
                guard let item else { return }
                perform {
                    defer { photo = nil }
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw SpriteImportError.unreadable
                    }
                    try await library.add(data, name: nil)
                }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
                perform {
                    let url = try result.get()
                    let data = try await Task.detached {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard size <= 32 * 1024 * 1024 else { throw SpriteImportError.tooLarge }
                        return try Data(contentsOf: url)
                    }.value
                    try await library.add(data, name: url.deletingPathExtension().lastPathComponent)
                }
            }
            .alert("Sprite Island", isPresented: Binding(get: { message != nil },
                                                      set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
            .task {
                reconnect()
                if library.items.isEmpty {
                    perform { try await library.restore(active: liveState) }
                }
            }
            .onChange(of: scenePhase) { _, phase in if phase == .active { reconnect() } }
            .task(id: activity?.id) {
                // ActivityKit can deliver the new content after update() returns.
                guard let current = activity else { return }
                for await content in current.contentUpdates {
                    guard current.id == activity?.id, !Task.isCancelled else { return }
                    liveState = content.state
                }
            }
            .task(id: activity?.id) {
                guard let activity else { return }
                for await state in activity.activityStateUpdates {
                    if state == .dismissed || state == .ended { reconnect(); return }
                }
            }
    }

    private var editor: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                if let item = library.selected {
                    StudioPreview(sprite: item.sprite, original: library.original, timing: timing, settings: $library.settings)
                        .padding(.horizontal, 18)
                }
                SpriteStrip(library: library, theme: theme, seeAll: { showLibrary = true }, select: select)
                    .padding(.top, 11)
                if let item = library.selected {
                    controls(animated: item.sprite.count > 1)
                        .padding(.horizontal, 18)
                        .padding(.top, 12)
                }
            }
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .background(alignment: .top) { Twilight(height: 373) }
        .background(Color.night.ignoresSafeArea())
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 9) {
            Text("Sprite Island").font(.system(size: 30, weight: .bold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { sheet = .source } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                    if typeSize < .xxLarge { Text("Import") }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 17).frame(minHeight: 43)
                .background(.white.opacity(0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.24), lineWidth: 0.75))
            }.accessibilityLabel("Import")
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape").font(.title3.weight(.semibold)).roundTool()
            }.accessibilityLabel("Settings")
        }
    }

    private func controls(animated: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Text("Zoom")
                Slider(value: $library.settings.zoom, in: 1...4)
                    .accessibilityLabel("Zoom").accessibilityValue(library.settings.zoomLabel)
                Text(library.settings.zoomLabel).font(.subheadline.weight(.semibold))
                    .monospacedDigit().foregroundStyle(theme.accent)
                    .frame(minWidth: 48, alignment: .trailing)
            }
            .frame(minHeight: 60)
            Divider()
            HStack {
                Text("Island side")
                Spacer(minLength: 8)
                HStack(spacing: 0) {
                    sideButton(trailing: false)
                    sideButton(trailing: true)
                }
                .padding(3).frame(maxWidth: 204)
                .background(Color.night, in: RoundedRectangle(cornerRadius: 14))
            }
            .frame(minHeight: 60)
            if animated {
                Divider()
                Button { sheet = .speed } label: {
                    HStack(spacing: 12) {
                        Text("Speed")
                        Spacer(minLength: 0)
                        Text(library.settings.speed.title).font(.subheadline.weight(.medium))
                        Text(timing.durationText + "/loop").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 60).contentShape(Rectangle())
                }
                .accessibilityLabel("Speed")
                .accessibilityValue("\(library.settings.speed.title), \(timing.durationText) per loop")
            }
        }
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 17)
        .studioPanel()
    }

    private func sideButton(trailing: Bool) -> some View {
        let selected = library.settings.position.trailing == trailing
        return Button {
            library.settings.position.trailing = trailing
        } label: {
            HStack(spacing: 6) {
                if typeSize < .xxLarge {
                    Capsule().strokeBorder(lineWidth: 1.5)
                        .frame(width: 21, height: 12)
                        .overlay(alignment: trailing ? .trailing : .leading) {
                            Circle().frame(width: 5, height: 5).padding(3.5)
                        }
                }
                Text(trailing ? "Right" : "Left").font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .foregroundStyle(selected ? theme.accent : Color(hex: 0xBDBBCD))
            .background(selected ? theme.selection : .clear, in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(trailing ? "Right" : "Left")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var actions: some View {
        VStack(spacing: 9) {
            if activity != nil {
                HStack {
                    Circle().frame(width: 7).foregroundStyle(needsUpdate ? Color.orange : theme.accent)
                    Text(needsUpdate ? "Changes pending" : "Live on your Island")
                    Spacer()
                    if needsUpdate {
                        if let live = liveState,
                           let entry = library.items.first(where: { $0.sprite == live.sprite }) {
                            Button("Discard") {
                                perform {
                                    try await library.select(entry)
                                    library.settings = SpriteSettings(zoom: live.zoom ?? 1,
                                        position: live.position ?? SpritePosition(), speed: live.speed)
                                }
                            }
                        }
                        Button("Stop", role: .destructive, action: stop).foregroundStyle(.pink)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 6)
            }
            if activity == nil || needsUpdate {
                Button { perform { try await apply() } } label: {
                    HStack(spacing: 11) {
                        Image(systemName: activity == nil ? "capsule" : "checkmark")
                        Text(activity == nil ? "Show on Dynamic Island" : "Apply changes")
                    }
                    .primaryAction(theme)
                }
                .disabled(library.selected == nil)
            } else {
                Button(action: stop) {
                    Label("Stop showing sprite", systemImage: "stop.fill")
                        .font(.headline).foregroundStyle(Color(hex: 0xFFACB5))
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Color(hex: 0x2A202D), in: Capsule())
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .frame(maxWidth: 540)
        .background(Color.night)
    }

    private func requestImport(_ source: ImportSource) {
        requestedSource = source
        showLibrary = false
        sheet = nil
    }

    private func presentPicker() {
        guard let source = requestedSource else { return }
        requestedSource = nil
        switch source {
        case .photos: showPhotos = true
        case .files: showFiles = true
        }
    }

    private func select(_ item: SpriteEntry) {
        showLibrary = false
        perform { try await library.select(item) }
    }

    private func remove(_ item: SpriteEntry) {
        showLibrary = false
        perform {
            try await library.remove(item)
            if let activity, liveState?.sprite == item.sprite {
                await activity.end(nil, dismissalPolicy: .immediate)
                reconnect()
            }
        }
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do { try await operation() }
            catch {
                if (error as NSError).code != NSUserCancelledError { message = error.localizedDescription }
            }
        }
    }

    private func reconnect() {
        activity = Activity<SpriteActivity>.activities.first { [.active, .stale].contains($0.activityState) }
        liveState = activity?.content.state
    }

    private func stop() {
        perform {
            await activity?.end(nil, dismissalPolicy: .immediate)
            reconnect()
        }
    }

    private func apply() async throws {
        guard let item = library.selected else { return }
        reconnect()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            message = "Enable Live Activities for Sprite Island in Settings, then try again."
            return
        }
        let state = SpriteActivity.ContentState(sprite: item.sprite, speed: item.settings.speed, started: Date(),
                                                zoom: item.settings.zoom, position: item.settings.position,
                                                gifDuration: item.duration)
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            await activity.update(content)
        } else {
            activity = try Activity.request(attributes: SpriteActivity(), content: content, pushType: nil)
            liveState = activity?.content.state
        }
    }
}
