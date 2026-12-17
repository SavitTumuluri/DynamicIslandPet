import SwiftUI

enum ImportSource: String, CaseIterable, Identifiable {
    case photos = "Photos", files = "Files"
    var id: Self { self }
    var icon: String { self == .photos ? "photo.on.rectangle" : "folder" }
}

struct ImportSheet: View {
    let theme: AppTheme
    let pick: (ImportSource) -> Void

    var body: some View {
        StudioSheet(title: "Import sprite", height: 274) {
            ForEach(ImportSource.allCases) { source in
                Button { pick(source) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: source.icon).frame(width: 28).foregroundStyle(theme.accent)
                        Text(source.rawValue).font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 17).frame(minHeight: 60)
                    .background(Color(hex: 0x2C2A3C), in: RoundedRectangle(cornerRadius: 17))
                }
            }
        }
    }
}

struct SpeedSheet: View {
    let theme: AppTheme
    let duration: Double?
    @Binding var speed: PoseSpeed
    @Environment(\.dismiss) private var dismiss
    @State private var previous: PoseSpeed?
    @State private var confirmed = false

    var body: some View {
        StudioSheet(title: "Playback speed", height: 454) {
            Text("Tap a speed to preview the new timing.")
                .font(.subheadline).foregroundStyle(.secondary)
            let gifModes = PoseSpeed.supported.filter { $0 != .regular && $0 != .slow }
            if !gifModes.isEmpty { options("GIF playback", gifModes) }
            options("5-pose playback", [.regular, .slow])
            Button {
                confirmed = true
                dismiss()
            } label: {
                Label("Done", systemImage: "checkmark").primaryAction(theme)
            }
        }
        .onAppear { previous = speed }
        .onDisappear {
            if !confirmed, let previous { speed = previous }
        }
    }

    private func options(_ title: String, _ modes: [PoseSpeed]) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title.uppercased())
                Spacer()
                Text("LOOP TIME")
            }
            .font(.caption2.bold()).tracking(0.55).foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.bottom, 5)
            ForEach(modes) { option in
                let selected = speed == option
                Button { speed = option } label: {
                    HStack(spacing: 10) {
                        Image(systemName: option.symbol).frame(width: 24)
                        Text(option.title).fontWeight(selected ? .semibold : .medium)
                        Spacer(minLength: 4)
                        if selected { Image(systemName: "checkmark").font(.subheadline.bold()) }
                        Text(IslandPlayback(speed: option, gifDuration: duration).durationText)
                            .monospacedDigit().frame(minWidth: 52, alignment: .trailing)
                    }
                    .font(.callout)
                    .padding(.horizontal, 10).frame(minHeight: 44)
                    .foregroundStyle(selected ? theme.accent : .white)
                    .background(selected ? theme.selection : .clear, in: RoundedRectangle(cornerRadius: 13))
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

private struct StudioSheet<Content: View>: View {
    let title: String
    let height: CGFloat
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.footnote.bold())
                            .frame(width: 34, height: 34).background(.white.opacity(0.1), in: Circle())
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel("Cancel")
                }
                content()
            }
            .padding(.horizontal, 20).padding(.top, 21).padding(.bottom, 10)
        }
        .scrollBounceBehavior(.basedOnSize)
        .buttonStyle(.plain)
        .presentationDetents(typeSize > .large ? [.large] : [.height(height), .large])
        .presentationBackground(Color.panel)
        .presentationDragIndicator(.visible)
    }
}

extension IslandPlayback {
    var durationText: String {
        "\(loop.formatted(.number.precision(.fractionLength(0...1)))) s"
    }
}

private extension PoseSpeed {
    var symbol: String {
        switch self {
        case .smooth: "waveform"
        case .half: "tortoise"
        case .quick: "hare"
        case .regular, .slow: "square.stack.3d.forward.dottedline"
        }
    }
}
