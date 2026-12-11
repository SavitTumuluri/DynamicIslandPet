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
                // The system clock can keep rendering after the app is suspended.
                // Each font paints only its own digit. Cropping to the ones digit
                // makes exactly one layer reveal its imported image on each tick.
                ForEach(0..<10) { digit in
                    SpriteImage(image: poses[state.speed.pose(at: digit, count: poses.count)], zoom: state.zoom ?? 1)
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
            } else if let first = poses.first {
                SpriteImage(image: first, zoom: state.zoom ?? 1)
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Island sprite")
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
