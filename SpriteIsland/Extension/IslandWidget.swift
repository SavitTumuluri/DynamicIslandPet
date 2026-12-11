import ActivityKit
import SwiftUI
import WidgetKit

private struct IslandSprite: View {
    let state: SpriteActivity.ContentState
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    private var playback: IslandPlayback { IslandPlayback(speed: state.speed, gifDuration: state.gifDuration) }
    private var position: SpritePosition { state.position ?? SpritePosition() }

    var body: some View {
        let poses = state.sprite.images
        ZStack {
            if poses.count > 1 && !reduceMotion && !dimmed {
                let timing = playback
                let fallback = poses.firstIndex(where: isVisibleAtCurrentZoom) ?? 0
                sprite(poses[fallback])
                ForEach(0..<10) { slot in
                    let index = timing.pose(forMask: slot, count: poses.count)
                    if index != fallback {
                        sprite(poses[index])
                            .background(.black)
                            .mask { clockMask(timing, slot: slot) }
                    }
                }
            } else if let first = poses.first {
                sprite(first)
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Island sprite")
    }

    private func sprite(_ image: CGImage) -> some View {
        SpriteImage(image: image, zoom: state.zoom ?? 1, position: position, side: side)
    }

    private func clockMask(_ timing: IslandPlayback, slot: Int) -> some View {
        // The font shapes the clock digits into a strip with one solid pose cell.
        // Keeping the fallback below it also covers a late system clock update.
        clock(timing.grid)
            .font(.custom(timing.font(forMask: slot), fixedSize: side))
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .frame(width: side * 28, height: side, alignment: .trailing)
            .offset(x: side * CGFloat(timing.trailingCells(forMask: slot)))
            .frame(width: side, height: side, alignment: .trailing)
            .clipped()
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.layoutDirection, .leftToRight)
    }

    private func isVisibleAtCurrentZoom(_ image: CGImage) -> Bool {
        // Sprite.images supplies square, premultiplied RGBA8 images. A GIF's
        // opening pose may be transparent or outside the positioned zoom crop.
        guard let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return false }
        let crop = position.visiblePixels(side: image.width, zoom: state.zoom ?? 1)
        guard !crop.isEmpty else { return false }
        for y in Int(crop.minY)..<Int(crop.maxY) {
            for x in Int(crop.minX)..<Int(crop.maxX) {
                let offset = y * image.bytesPerRow + x * 4
                if bytes[offset] | bytes[offset + 1] | bytes[offset + 2] != 0 { return true }
            }
        }
        return false
    }

    private func clock(_ field: IslandPlayback.Grid) -> Text {
        if #available(iOS 18.0, *), field == .tenths {
            return Text(.currentDate, format: .stopwatch(startingAt: state.started, maxPrecision: .milliseconds(100)))
        }
        return Text(timerInterval: state.started...state.started.addingTimeInterval(8 * 3600),
                    countsDown: false, showsHours: false)
    }
}

@main
struct IslandWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SpriteActivity.self) { context in
            HStack(spacing: 14) {
                IslandSprite(state: context.state, side: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Sprite Island").font(.headline)
                    Text(context.state.sprite.count == 1 ? "Still image" :
                            context.state.speed.title)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
            .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    IslandSprite(state: context.state, side: 48)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Sprite Island").font(.caption).foregroundStyle(.secondary)
                }
            } compactLeading: {
                if context.state.position?.trailing != true { IslandSprite(state: context.state, side: 21) }
            } compactTrailing: {
                if context.state.position?.trailing == true { IslandSprite(state: context.state, side: 21) }
            } minimal: {
                IslandSprite(state: context.state, side: 20)
            }
        }
    }
}
