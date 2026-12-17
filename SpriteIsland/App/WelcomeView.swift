import ImageIO
import SwiftUI

struct WelcomeView: View {
    let theme: AppTheme
    let actionTitle: LocalizedStringKey
    let finish: () -> Void

    // Decode only the first frame of each bundled GIF for the illustration.
    private static let starters = ["Mochi", "Clover", "Jelly", "Sunny"].compactMap { name -> CGImage? in
        guard let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "Starters"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                banner
                VStack(alignment: .leading, spacing: 24) {
                    step("Make it yours", icon: "hand.draw",
                         detail: "Pick a starter or import a photo or GIF. Drag to move it and pinch to zoom.")
                    step("Check the loop", icon: "rectangle.stack",
                         detail: "Live Activities loop a few frames from your GIF, so motion and timing can vary.")
                    step("Show your sprite", icon: "iphone",
                         detail: "Tap **Start Live Activity** to add it to your Lock Screen. If your iPhone has a Dynamic Island, your sprite appears there too.")
                    lockScreenNote
                }
                .frame(maxWidth: 500)
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: finish) {
                Text(actionTitle).primaryAction(theme)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 540)
            .background(Color.night)
        }
        .background(Color.night.ignoresSafeArea())
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }

    private var banner: some View {
        VStack(spacing: 16) {
            VStack(spacing: 2) {
                Text("Welcome to").font(.headline)
                Text("Sprite Island").font(.system(.largeTitle, design: .rounded, weight: .bold))
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(spacing: -6) {
                ForEach(Self.starters.indices, id: \.self) { index in
                    Image(decorative: Self.starters[index], scale: 1)
                        .resizable().interpolation(.none).scaledToFit()
                        .shadow(color: .black.opacity(0.45), radius: 4, y: 4)
                        .offset(y: index.isMultiple(of: 2) ? 6 : -6)
                }
            }
            .frame(maxWidth: 404)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 52)
        .frame(maxWidth: .infinity)
        .background {
            Image("Twilight")
                .resizable()
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.clear, .night], startPoint: .top, endPoint: .bottom)
                        .frame(height: 58)
                }
                .ignoresSafeArea(edges: .top)
                .accessibilityHidden(true)
        }
    }

    private func step(_ title: LocalizedStringKey, icon: String, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 15) {
            Image(systemName: icon)
                .font(.title2.weight(.medium))
                .foregroundStyle(theme.accent)
                .frame(width: 42, height: 42)
                .background(theme.selection, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(.headline, design: .rounded, weight: .bold))
                Text(detail).font(.subheadline).foregroundStyle(Color(hex: 0xCBC9DA))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var lockScreenNote: some View {
        Text("Others can see your chosen image on the Lock Screen. The activity runs for up to 8 hours and can stay visible for 4 more. Tap **Stop showing sprite** in the app to end it early.")
            .font(.footnote)
            .foregroundStyle(Color(hex: 0xCBC9DA))
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .studioPanel()
    }
}
