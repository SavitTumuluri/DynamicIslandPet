import ActivityKit
import SwiftUI

struct SpritePosition: Codable, Hashable {
    var x = 0.0
    var y = 0.0
    var trailing = false

    static func travel(at zoom: Double) -> Double { (zoom - 1) / 2 + 0.4 }

    func moved(by translation: CGSize, side: Double, zoom: Double) -> Self {
        let distance = side * Self.travel(at: zoom)
        return Self(x: min(1, max(-1, x + translation.width / distance)),
                    y: min(1, max(-1, y + translation.height / distance)), trailing: trailing)
    }

    func offset(side: Double, zoom: Double) -> CGSize {
        let distance = side * Self.travel(at: zoom)
        return CGSize(width: x * distance, height: y * distance)
    }

    func visiblePixels(side: Int, zoom: Double) -> CGRect {
        let size = Double(side)
        let shift = offset(side: size, zoom: zoom)
        let span = size / zoom
        return CGRect(x: (size - span) / 2 - shift.width / zoom,
                      y: (size - span) / 2 - shift.height / zoom,
                      width: span, height: span).integral
            .intersection(CGRect(x: 0, y: 0, width: side, height: side))
    }
}

struct SpriteActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let sprite: Sprite
        let speed: PoseSpeed
        let started: Date
        var zoom: Double? = nil
        var position: SpritePosition? = nil
        var gifDuration: Double? = nil
    }
}

struct SpriteImage: View {
    let image: CGImage
    let zoom: Double
    let position: SpritePosition
    let side: CGFloat

    var body: some View {
        Image(decorative: image, scale: 1)
            .renderingMode(.original)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .scaleEffect(zoom)
            .offset(position.offset(side: side, zoom: zoom))
            .frame(width: side, height: side)
            .clipped()
            .accessibilityHidden(true)
    }
}
