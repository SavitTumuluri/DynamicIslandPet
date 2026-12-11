import ActivityKit
import SwiftUI

struct SpriteActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let sprite: Sprite
        let speed: PoseSpeed
        let started: Date
        // Older activities have no zoom value and display at original size.
        var zoom: Double? = nil
    }
}

struct SpriteImage: View {
    let image: CGImage
    let zoom: Double
    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(decorative: image, scale: 1)
                    .renderingMode(.original)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(zoom)
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
