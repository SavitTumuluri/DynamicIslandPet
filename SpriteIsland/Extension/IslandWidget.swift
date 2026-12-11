import ActivityKit
import SwiftUI
import WidgetKit

private struct IslandSprite: View {
    let state: SpriteActivity.ContentState
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let poses = state.sprite.images
        ZStack {
            if poses.count > 1 && !reduceMotion && !dimmed {
                // WidgetKit can switch the outgoing and incoming clock masks on
                // different display frames. Keep a visible pose under that handoff.
                let fallback = poses.firstIndex(where: isVisibleAtCurrentZoom) ?? 0
                SpriteImage(image: poses[fallback], zoom: state.zoom ?? 1)
                ForEach(0..<10) { digit in
                    let index = state.speed.pose(at: digit, count: poses.count)
                    if index != fallback {
                        SpriteImage(image: poses[index], zoom: state.zoom ?? 1)
                            // Cover the previous pose even where this one is transparent.
                            .background(.black)
                            .mask {
                                clock
                                    .font(.custom("SecondMask\(digit)", fixedSize: side))
                                    .multilineTextAlignment(.trailing)
                                    .lineLimit(1)
                                    .frame(width: side * 12, height: side, alignment: .trailing)
                                    .frame(width: side, height: side, alignment: .trailing)
                                    .clipped()
                                    .environment(\.locale, Locale(identifier: "en_US"))
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                    }
                }
            } else if let first = poses.first {
                SpriteImage(image: first, zoom: state.zoom ?? 1)
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Island sprite")
    }

    private func isVisibleAtCurrentZoom(_ image: CGImage) -> Bool {
        // Sprite.images supplies square, premultiplied RGBA8 images. A GIF's
        // opening pose may be transparent or outside the centered zoom crop.
        guard let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return false }
        let side = image.width
        let inset = Int((Double(side) - Double(side) / max(1, state.zoom ?? 1)) / 2)
        for y in inset..<(side - inset) {
            for x in inset..<(side - inset) {
                let offset = y * image.bytesPerRow + x * 4
                if bytes[offset] | bytes[offset + 1] | bytes[offset + 2] != 0 { return true }
            }
        }
        return false
    }

    private var clock: Text {
        if #available(iOS 18.0, *), state.speed == .smooth {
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
                            context.state.speed == .smooth ? "Smooth motion" : "\(context.state.speed.title) per pose")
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
                IslandSprite(state: context.state, side: 21)
            } compactTrailing: {
                EmptyView()
            } minimal: {
                IslandSprite(state: context.state, side: 20)
            }
        }
    }
}
