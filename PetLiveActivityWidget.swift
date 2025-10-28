import WidgetKit
import SwiftUI
import ActivityKit

@main
struct PetLiveActivityWidgetBundle: WidgetBundle {
    var body: some Widget {
        PetLiveActivityWidget()
        PetLiveActivityLiveActivity()
    }
}

/// Placeholder “static” widget (not used for the animation itself)
struct PetLiveActivityWidget: Widget {
    let kind: String = "PetLiveActivityWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            Text("Island Pet")
                .padding()
        }
        .configurationDisplayName("Island Pet")
        .description("Shows your pet on the Dynamic Island via a Live Activity.")
        .supportedFamilies([.systemSmall])
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry { SimpleEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> ()) { completion(SimpleEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> ()) {
        completion(Timeline(entries: [SimpleEntry(date: .now)], policy: .never))
    }
}

struct SimpleEntry: TimelineEntry { let date: Date }

struct PetLiveActivityLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetAttributes.self) { context in
            // Lock Screen presentation of the Live Activity
            PetLockScreenView(context: context)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded Island regions:
                DynamicIslandExpandedRegion(.leading) {
                    PetFrameView(context: context)
                        .frame(width: 60, height: 60, alignment: .leading)
                        .accessibilityLabel("Island Pet")
                }
                DynamicIslandExpandedRegion(.center) { EmptyView() }
                DynamicIslandExpandedRegion(.trailing) { EmptyView() }
                DynamicIslandExpandedRegion(.bottom) { EmptyView() }

            } compactLeading: {
                // Compact leading “dot” area on the left when Island is compact
                PetFrameView(context: context)
                    .frame(width: 24, height: 24)
            } compactTrailing: {
                // Right dot — we’ll keep it empty so the pet reads as left-aligned
                EmptyView()
            } minimal: {
                // Minimal pill view (single small slot)
                PetFrameView(context: context)
                    .frame(width: 24, height: 24)
            }
        }
    }
}

struct PetFrameView: View {
    let context: ActivityViewContext<PetAttributes>

    @State private var frameIndex: Int = 0
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let total = max(1, context.state.totalFrames)
        let interval = max(0.4, context.state.frameInterval) // keep modest

        TimelineView(.periodic(from: .now, by: interval)) { _ in
            // Advance local frame index
            let _ = updateIndex(total: total)
            Image("pet_\(frameIndex)")
                .resizable()
                .scaledToFit()
                .drawingGroup() // helps with scaling
                .padding(2)
        }
        .onAppear {
            frameIndex = context.state.frameIndex % total
        }
        .accessibilityHidden(false)
    }

    @discardableResult
    private func updateIndex(total: Int) -> Void {
        frameIndex = (frameIndex + 1) % total
    }
}

struct PetLockScreenView: View {
    let context: ActivityViewContext<PetAttributes>

    var body: some View {
        VStack(spacing: 4) {
            Text(context.attributes.name)
                .font(.headline)
            PetFrameView(context: context)
                .frame(width: 72, height: 72)
        }
        .padding(.vertical, 8)
    }
}
