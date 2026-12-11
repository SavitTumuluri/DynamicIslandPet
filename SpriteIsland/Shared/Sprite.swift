import CoreGraphics
import Foundation

enum PoseSpeed: Int, Codable, CaseIterable, Identifiable {
    case smooth = 0
    case regular = 1
    case slow = 2
    case half = 3
    case quick = 4
    var id: Self { self }
    static var supported: [Self] {
        if #available(iOS 18, *) { return [.smooth, .half, .quick, .regular, .slow] }
        return [.regular, .slow]
    }

    var title: String {
        switch self {
        case .smooth: "GIF timing"
        case .half: "Half speed"
        case .quick: "1-second loop"
        case .regular: "1 second per pose"
        case .slow: "2 seconds per pose"
        }
    }
}

struct IslandPlayback {
    enum Grid: String { case tenths = "T", seconds = "S", tensOfSeconds = "M" }

    let tick: TimeInterval
    let grid: Grid
    let loop: TimeInterval
    let previewLoop: TimeInterval
    private let slots: Int
    private let repeats: Int
    private let legacy: PoseSpeed?

    init(speed: PoseSpeed, gifDuration: TimeInterval?) {
        if speed == .regular || speed == .slow {
            legacy = speed
            tick = 1
            grid = .seconds
            slots = 10
            repeats = speed == .regular ? 2 : 1
            loop = 10 / Double(repeats)
            previewLoop = loop
            return
        }
        legacy = nil
        let source = gifDuration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 5
        let target = speed == .quick ? 1 : source * (speed == .half ? 2 : 1)
        previewLoop = target
        // A system clock repeats its tenths/seconds digits every ten seconds,
        // its seconds every minute, and its minute digit every ten minutes.
        // Fit complete loops into that window so no pose jumps at rollover.
        let fine = Self.bestRepeat(window: 10, limit: 20, target: target)
        let whole = Self.bestRepeat(window: 60, limit: 12, target: target)
        let best: Int
        if target > 60 {
            (grid, tick, slots) = (.tensOfSeconds, 10, 60)
            best = Self.bestRepeat(window: 600, limit: 12, target: target)
        } else if target > 5 && abs(60 / Double(whole) - target) + 0.00001 < abs(10 / Double(fine) - target) {
            (grid, tick, slots, best) = (.seconds, 1, 60, whole)
        } else {
            (grid, tick, slots, best) = (.tenths, 0.1, 100, fine)
        }
        let window = tick * Double(slots)
        repeats = best
        loop = window / Double(best)
    }

    func pose(atTick index: Int, count: Int) -> Int {
        let slot = max(0, index) % slots
        if let legacy {
            return ((slot / legacy.rawValue) % 5) * count / 5
        }
        return (slot * repeats % slots) * count / slots
    }

    private static func bestRepeat(window: Double, limit: Int, target: Double) -> Int {
        (1...limit).min { abs(window / Double($0) - target) < abs(window / Double($1) - target) } ?? 1
    }

    func pose(forMask mask: Int, count: Int) -> Int {
        legacy == nil ? mask * count / 10 : pose(atTick: mask, count: count)
    }

    func font(forMask mask: Int) -> String {
        legacy == nil ? "IslandLoop\(grid.rawValue)\(repeats)" : "SecondMask\(mask)"
    }

    func trailingCells(forMask mask: Int) -> Int { legacy == nil ? 9 - mask : 0 }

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
