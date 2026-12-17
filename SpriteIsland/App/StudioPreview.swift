import SwiftUI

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



struct StudioPreview: View {
    let sprite: Sprite
    let original: GIFPreview?
    let timing: IslandPlayback
    @Binding var settings: SpriteSettings
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var poses: [CGImage] = []
    @State private var epoch = Date()
    @State private var pausedAt: Date?
    @GestureState private var drag = CGSize.zero
    @GestureState private var magnification = 1.0
    private let side = 162.0

    private var zoom: Double { min(4, max(1, settings.zoom * magnification)) }
    private var position: SpritePosition {
        settings.position.moved(by: drag, side: side, zoom: zoom)
    }

    var body: some View {
        let rate = (original?.duration ?? timing.loop) / timing.loop
        let paused = poses.count < 2 || pausedAt != nil || reduceMotion || phase != .active
        let schedule = PreviewSchedule(epoch: epoch, islandInterval: timing.tick, original: original,
                                       previewRate: rate, paused: paused)
        TimelineView(schedule) { tick in
            let elapsed = reduceMotion ? 0 : max(0, (pausedAt ?? tick.date).timeIntervalSince(epoch))
            let index = timing.pose(atTick: Int(elapsed / timing.tick), count: poses.count)
            let pose = poses.indices.contains(index) ? poses[index] : nil
            VStack(spacing: 0) {
                canvas(original?.image(at: elapsed * rate) ?? pose)
                Text("Drag to move  ·  Pinch to zoom")
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.58), in: Capsule())
                    .padding(.top, 8)
                island(pose).padding(.top, 12)
            }
        }
        .onChange(of: sprite, initial: true) { _, value in
            poses = value.images
            epoch = Date()
            pausedAt = nil
        }
        .onChange(of: settings.speed) { _, _ in
            epoch = Date()
            if pausedAt != nil { pausedAt = epoch }
        }
    }

    private func canvas(_ frame: CGImage?) -> some View {
        ZStack(alignment: .top) {
            ZStack {
                if let frame {
                    SpriteImage(image: frame, zoom: zoom, position: position, side: side)
                        .shadow(color: .black.opacity(0.4), radius: 5, y: 4)
                }
                CropCorners().stroke(.white.opacity(0.72), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { move($0.translation) }
                .simultaneously(with: MagnifyGesture()
                    .updating($magnification) { value, state, _ in state = value.magnification }
                    .onEnded { settings.zoom = min(4, max(1, settings.zoom * $0.magnification)) }))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Selected sprite preview")
            .accessibilityAction(named: "Move left") { move(CGSize(width: -12, height: 0)) }
            .accessibilityAction(named: "Move right") { move(CGSize(width: 12, height: 0)) }
            .accessibilityAction(named: "Move up") { move(CGSize(width: 0, height: -12)) }
            .accessibilityAction(named: "Move down") { move(CGSize(width: 0, height: 12)) }
            HStack {
                if poses.count > 1 && !reduceMotion {
                    Button {
                        if let pausedAt {
                            epoch = epoch.addingTimeInterval(Date().timeIntervalSince(pausedAt))
                            self.pausedAt = nil
                        } else {
                            pausedAt = Date()
                        }
                    } label: {
                        Image(systemName: pausedAt == nil ? "pause.fill" : "play.fill")
                            .font(.subheadline.bold()).roundTool()
                    }.accessibilityLabel(pausedAt == nil ? "Pause preview" : "Play preview")
                }
                Spacer()
                Button {
                    settings.position = SpritePosition(trailing: settings.position.trailing)
                } label: {
                    Image(systemName: "scope").font(.title3.weight(.semibold)).roundTool()
                }.accessibilityLabel("Recenter sprite")
            }
        }
    }

    private func island(_ pose: CGImage?) -> some View {
        HStack {
            Text("Island preview").font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                if position.trailing { Spacer() }
                if let pose { SpriteImage(image: pose, zoom: zoom, position: position, side: 26) }
                if !position.trailing { Spacer() }
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: 172, minHeight: 40)
            .background(.black, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.75))
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 17).padding(.vertical, 13)
        .studioPanel()
    }

    private func move(_ offset: CGSize) {
        settings.position = settings.position.moved(by: offset, side: side, zoom: zoom)
    }
}

private struct CropCorners: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in [rect.minX, rect.maxX] {
            for y in [rect.minY, rect.maxY] {
                let dx: CGFloat = x == rect.minX ? 1 : -1
                let dy: CGFloat = y == rect.minY ? 1 : -1
                path.move(to: CGPoint(x: x + 17 * dx, y: y))
                path.addLine(to: CGPoint(x: x + 7 * dx, y: y))
                path.addQuadCurve(to: CGPoint(x: x, y: y + 7 * dy), control: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x, y: y + 17 * dy))
            }
        }
        return path
    }
}
