import CoreGraphics
import Foundation

enum PoseSpeed: Int, Codable, CaseIterable, Identifiable {
    case smooth = 0
    case regular = 1
    case slow = 2
    var id: Self { self }
    static var supported: [Self] {
        if #available(iOS 18, *) { return allCases }
        return [.regular, .slow]
    }

    var title: String {
        switch self {
        case .smooth: "Smooth"
        case .regular: "1 second"
        case .slow: "2 seconds"
        }
    }

    // The mask exposes the last clock digit. In Smooth mode this is the tenth
    // of a second when iOS allows it, or the second when iOS drops precision.
    func pose(at digit: Int, count: Int) -> Int {
        let slot = max(0, digit) % 10
        switch self {
        case .smooth: return slot * count / 10
        case .regular: return slot % 5 * count / 5
        case .slow: return slot / 2 * count / 5
        }
    }
}

// Small RGBA4444 frames travel with the activity. This also works on a
// personal signing team without a shared App Group or access to the photo library.
struct Sprite: Codable, Hashable {
    let side: Int
    let count: Int
    let pixels: Data

    var images: [CGImage] {
        guard (1...48).contains(side), [1, 5, 10].contains(count),
              let unpacked = try? (pixels as NSData).decompressed(using: .zlib) as Data,
              unpacked.count == count * side * side * 2 else { return [] }
        return (0..<count).compactMap { frame in
            let start = frame * side * side * 2
            var rgba = [UInt8]()
            rgba.reserveCapacity(side * side * 4)
            for offset in stride(from: start, to: start + side * side * 2, by: 2) {
                let rg = unpacked[offset]
                let ba = unpacked[offset + 1]
                rgba.append((rg >> 4) * 17)
                rgba.append((rg & 15) * 17)
                rgba.append((ba >> 4) * 17)
                rgba.append((ba & 15) * 17)
            }
            guard let provider = CGDataProvider(data: Data(rgba) as CFData),
                  let cg = CGImage(width: side, height: side, bitsPerComponent: 8,
                                   bitsPerPixel: 32, bytesPerRow: side * 4,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                   provider: provider, decode: nil, shouldInterpolate: false,
                                   intent: .defaultIntent) else { return nil }
            return cg
        }
    }
}
