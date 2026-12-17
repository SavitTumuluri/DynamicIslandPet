import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(Color.Resolved(hex: hex))
    }
}

private extension Color.Resolved {
    init(hex: UInt32) {
        self.init(red: Float((hex >> 16) & 255) / 255,
                  green: Float((hex >> 8) & 255) / 255,
                  blue: Float(hex & 255) / 255)
    }

    var hexString: String {
        // A Display P3 color from the picker can fall outside the sRGB gamut.
        func channel(_ value: Float) -> Int { min(255, max(0, Int((value * 255).rounded()))) }
        return String(format: "#%02X%02X%02X", channel(red), channel(green), channel(blue))
    }

    var luminance: Float {
        0.2126 * linearRed + 0.7152 * linearGreen + 0.0722 * linearBlue
    }

    func mixed(with other: Self, amount: Float) -> Self {
        Self(red: red + (other.red - red) * amount,
             green: green + (other.green - green) * amount,
             blue: blue + (other.blue - blue) * amount)
    }
}

struct AppTheme {
    static let lavender = AppTheme("lavender", "Lavender", 0xC4ADFF, selected: 0x3A2D59)
    fileprivate static let presets = [
        lavender,
        AppTheme("skyToViolet", "Sky to violet", 0x9ECFFF, selected: 0x293754),
        AppTheme("skyBlue", "Sky blue", 0x8DD9FF),
        AppTheme("rose", "Rose", 0xFFA8CD),
        AppTheme("peach", "Peach", 0xFFBB93),
        AppTheme("mint", "Mint", 0x8EF3CF)
    ]

    fileprivate let rawValue: String
    fileprivate let title: String
    fileprivate var isCustom: Bool { rawValue.hasPrefix("#") }

    let swatch: Color
    let accent: Color
    let ink: Color
    let selection: Color
    var edge: Color { isCustom ? accent.opacity(0.78) : .clear }
    var fill: AnyShapeStyle {
        if rawValue == "skyToViolet" {
            return AnyShapeStyle(LinearGradient(
                colors: [Color(hex: 0x83D4FF), Color(hex: 0xA8AEFF), Color(hex: 0xC68AFF)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
        }
        return AnyShapeStyle(swatch)
    }

    init(rawValue: String) {
        if rawValue.count == 7, rawValue.first == "#", rawValue.dropFirst().allSatisfy(\.isHexDigit),
           let rgb = UInt32(rawValue.dropFirst(), radix: 16) {
            self.init(rawValue.uppercased(), "Custom color", rgb)
        } else {
            self = Self.presets.first { $0.rawValue == rawValue } ?? Self.lavender
        }
    }

    private init(_ id: String, _ name: String, _ hex: UInt32, selected: UInt32? = nil) {
        rawValue = id
        title = name
        let rgb = Color.Resolved(hex: hex)
        let background = selected.map(Color.Resolved.init(hex:))
            ?? Color.Resolved(hex: 0x1C1B2C).mixed(with: rgb, amount: 0.13)
        swatch = Color(rgb)
        selection = Color(background)

        // Keep the exact fill. Only lift the accent if text on a tinted surface needs more contrast.
        let surface = max(background.luminance, Color.Resolved(hex: 0x2C2A3C).luminance)
        var label = rgb
        for step in 1...50 {
            if (label.luminance + 0.05) / (surface + 0.05) >= 4.5 { break }
            label = rgb.mixed(with: Color.Resolved(hex: 0xFFFFFF), amount: Float(step) / 50)
        }
        accent = Color(label)
        if id.hasPrefix("#") {
            ink = 1.05 / (rgb.luminance + 0.05) >= 4.5 ? .white : Color(hex: 0x030209)
        } else {
            ink = Color(hex: 0x201334)
        }
    }
}

struct ColorSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 25
    @ScaledMetric(relativeTo: .subheadline) private var labelSize: CGFloat = 14
    @Binding private var appColor: String
    @State private var draft: AppTheme
    @State private var pickingColor = false
    @State private var showingGuide = false

    private static let supportURL = URL(string: "https://savittumuluri.github.io/DynamicIslandPet/")!
    private static let privacyURL = supportURL.appending(path: "privacy.html")
    private let sheetBackground = Color(hex: 0x1B1A2A)
    private let secondaryText = Color(hex: 0xBDBBCD)
    private let customBackground = Color(hex: 0x2C2A3C)

    init(appColor: Binding<String>) {
        _appColor = appColor
        _draft = State(initialValue: AppTheme(rawValue: appColor.wrappedValue))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                swatches.padding(.top, 15)
                customButton.padding(.top, 25)
                resources.padding(.top, 22)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .frame(maxWidth: 540)
            .padding(.horizontal, 20)
            .padding(.top, 26)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                appColor = draft.rawValue
                dismiss()
            } label: {
                Label("Done", systemImage: "checkmark").primaryAction(draft)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 540)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(sheetBackground)
        }
        .presentationDetents(typeSize > .large ? [.large] : [.height(706), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(32)
        .presentationBackground(sheetBackground)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $pickingColor) {
            CustomColorPicker(theme: $draft)
        }
        .fullScreenCover(isPresented: $showingGuide) {
            WelcomeView(theme: draft, actionTitle: "Done") { showingGuide = false }
        }
    }

    private var header: some View {
        let isDefault = draft.rawValue == AppTheme.lavender.rawValue
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Settings")
                    .font(.system(size: titleSize, weight: .bold, design: .rounded))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Color(hex: 0x343442), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Cancel changes")
            }
            HStack {
                Text("App color").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { draft = .lavender } label: {
                    Text("Reset")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isDefault ? secondaryText : draft.accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .disabled(isDefault)
                .accessibilityLabel("Reset to lavender")
            }
            .padding(.top, 5)
            Text("Applies to buttons, sliders and selections.")
                .font(.subheadline)
                .foregroundStyle(secondaryText)
        }
        .padding(.horizontal, 2)
    }

    private var swatches: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : (typeSize > .xLarge ? 2 : 3)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 17) {
            ForEach(AppTheme.presets, id: \.rawValue) { theme in
                let selected = draft.rawValue == theme.rawValue
                Button { draft = theme } label: {
                    VStack(spacing: 3) {
                        Circle()
                            .fill(theme.fill)
                            .frame(width: 46, height: 46)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundStyle(theme.ink)
                                }
                            }
                            .frame(width: 56, height: 56)
                            .overlay(Circle().strokeBorder(selected ? theme.accent : .clear, lineWidth: 2.5))
                        Text(theme.title)
                            .font(.system(size: labelSize, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? theme.accent : secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(theme.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var customButton: some View {
        Button { pickingColor = true } label: {
            HStack(spacing: 13) {
                Group {
                    if draft.isCustom {
                        Circle().fill(draft.swatch)
                            .overlay(Circle().strokeBorder(draft.accent, lineWidth: 1.5))
                            .overlay(Image(systemName: "checkmark").foregroundStyle(draft.ink))
                    } else {
                        Circle().fill(AngularGradient(
                            colors: [.red, .yellow, .green, .cyan, .purple, .pink, .red], center: .center
                        ))
                        .overlay {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                                .frame(width: 20, height: 20)
                                .background(customBackground, in: Circle())
                        }
                    }
                }
                .font(.system(size: 15, weight: .bold))
                .frame(width: 31, height: 31)
                Text("Custom color").font(.callout.weight(.semibold))
                Spacer(minLength: 0)
                if draft.isCustom && typeSize <= .xLarge {
                    Text(draft.rawValue).font(.footnote.monospaced()).foregroundStyle(draft.accent)
                }
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(secondaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 59)
            .background(customBackground, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.06)))
        }
        .accessibilityLabel("Custom color")
        .accessibilityValue(draft.isCustom ? draft.rawValue : "")
        .accessibilityAddTraits(draft.isCustom ? .isSelected : [])
    }

    private var resources: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Help & privacy").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Button { showingGuide = true } label: {
                    resourceRow("Quick start guide", icon: "book")
                }
                Divider()
                Link(destination: Self.privacyURL) {
                    resourceRow("Privacy Policy", icon: "hand.raised", external: true)
                }
                Divider()
                Link(destination: Self.supportURL) {
                    resourceRow("Get Support", icon: "questionmark.circle", external: true)
                }
            }
            .padding(.horizontal, 16)
            .background(customBackground, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.06)))
        }
    }

    private func resourceRow(_ title: LocalizedStringKey, icon: String, external: Bool = false) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .foregroundStyle(draft.accent)
                .frame(width: 31)
                .accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 0)
            Image(systemName: external ? "arrow.up.right" : "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(secondaryText)
                .accessibilityHidden(true)
        }
        .font(.callout.weight(.semibold))
        .padding(.vertical, 8)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }
}

private struct CustomColorPicker: UIViewControllerRepresentable {
    @Binding var theme: AppTheme

    func makeCoordinator() -> Coordinator { Coordinator(theme: $theme) }

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(theme.swatch)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIColorPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        let theme: Binding<AppTheme>

        init(theme: Binding<AppTheme>) { self.theme = theme }

        func colorPickerViewController(_ viewController: UIColorPickerViewController,
                                       didSelect color: UIColor, continuously: Bool) {
            let value = Color(uiColor: color).resolve(in: EnvironmentValues()).hexString
            theme.wrappedValue = AppTheme(rawValue: value)
        }
    }
}
