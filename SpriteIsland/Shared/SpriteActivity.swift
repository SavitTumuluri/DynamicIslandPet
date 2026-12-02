import ActivityKit
import SwiftUI

struct SpriteActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let sprite: Sprite
        let speed: PoseSpeed
        let started: Date
    }
}

struct SpriteImage: View {
    let image: CGImage
    var body: some View {
        Image(decorative: image, scale: 1)
            .renderingMode(.original)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
