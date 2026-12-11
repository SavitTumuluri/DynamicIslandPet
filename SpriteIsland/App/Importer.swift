import Foundation
import ImageIO
import CoreGraphics

enum SpriteImportError: LocalizedError {
    case unreadable, tooLarge
    var errorDescription: String? {
        switch self {
        case .unreadable: "Choose a readable image or GIF."
        case .tooLarge: "Choose an image smaller than 32 MB with fewer than 2,001 frames."
        }
    }
}

// Keep the original timing and decode preview-sized frames on demand. The
// Live Activity receives its own small sample and never needs this file.
final class GIFPreview {
    private let source: CGImageSource
    private let endTimes: [TimeInterval]
    let duration: TimeInterval
    private let cache = NSCache<NSNumber, CGImage>()

    init(source: CGImageSource, count: Int) {
        self.source = source
        var elapsed = 0.0
        endTimes = (0..<count).map { index in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
                ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
            elapsed += delay > 0 ? delay : 0.1
            return elapsed
        }
        duration = elapsed
        cache.totalCostLimit = 12 * 1024 * 1024
    }

    func frameIndex(at elapsed: TimeInterval) -> Int {
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: duration)
        var low = 0
        var high = endTimes.count - 1
        while low < high {
            let mid = (low + high) / 2
            if phase < endTimes[mid] { high = mid } else { low = mid + 1 }
        }
        return low
    }

    func image(at elapsed: TimeInterval) -> CGImage? {
        let index = frameIndex(at: elapsed)
        let key = NSNumber(value: index)
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = Importer.thumbnail(source, index: index, side: 256) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func timeToNextFrame(at elapsed: TimeInterval) -> TimeInterval {
        endTimes[frameIndex(at: elapsed)] - elapsed.truncatingRemainder(dividingBy: duration)
    }
}

enum Importer {
    private struct SavedGIF: Codable {
        let sprite: Sprite
        let data: Data
    }

    private static func previewURL() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true).appendingPathComponent("LastGIF.plist")
    }

    static func savePreview(data: Data?, for sprite: Sprite) throws {
        let url = try previewURL()
        if let data {
            let archive = try PropertyListEncoder().encode(SavedGIF(sprite: sprite, data: data))
            try archive.write(to: url, options: .atomic)
        } else if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    static func restorePreview(for sprite: Sprite) -> GIFPreview? {
        guard sprite.count > 1,
              let file = try? Data(contentsOf: previewURL(), options: .mappedIfSafe),
              let saved = try? PropertyListDecoder().decode(SavedGIF.self, from: file), saved.sprite == sprite,
              let source = CGImageSourceCreateWithData(saved.data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard (2...2000).contains(count) else { return nil }
        return GIFPreview(source: source, count: count)
    }

    static func thumbnail(_ source: CGImageSource, index: Int, side: Int) -> CGImage? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceCreateThumbnailWithTransform: true,
                                         kCGImageSourceThumbnailMaxPixelSize: side]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    static func read(_ data: Data) throws -> (sprite: Sprite, preview: GIFPreview?) {
        guard data.count <= 32 * 1024 * 1024 else { throw SpriteImportError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw SpriteImportError.unreadable
        }
        let total = CGImageSourceGetCount(source)
        guard total > 0 else { throw SpriteImportError.unreadable }
        guard total <= 2000 else { throw SpriteImportError.tooLarge }
        let preview = total > 1 ? GIFPreview(source: source, count: total) : nil
        let indices = preview.map { animation in
            (0..<10).map { slot in
                let phase = slot == 0 ? 0 : (Double(slot) + 0.5) / 10
                return animation.frameIndex(at: animation.duration * phase)
            }
        } ?? [0]
        let thumbnails = try indices.map { index in
            guard let frame = thumbnail(source, index: index, side: 96)
            else { throw SpriteImportError.unreadable }
            return frame
        }
        // Leave room for JSON's base64 encoding and activity metadata under 4 KB.
        for side in [48, 40, 32, 28, 24, 20, 16, 12, 10] {
            var packed = Data()
            for image in thumbnails {
                packed.append(try pixels(of: image, side: side))
            }
            let data = try (packed as NSData).compressed(using: .zlib) as Data
            if data.count <= 2820 {
                return (Sprite(side: side, count: indices.count, pixels: data), preview)
            }
        }
        throw SpriteImportError.unreadable
    }

    private static func pixels(of image: CGImage, side: Int) throws -> Data {
        var rgba = [UInt8](repeating: 0, count: side * side * 4)
        try rgba.withUnsafeMutableBytes { buffer in
            guard let canvas = CGContext(data: buffer.baseAddress, width: side, height: side,
                                         bitsPerComponent: 8, bytesPerRow: side * 4,
                                         space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw SpriteImportError.unreadable }
            let scale = CGFloat(side) / CGFloat(max(image.width, image.height))
            let width = (CGFloat(image.width) * scale).rounded()
            let height = (CGFloat(image.height) * scale).rounded()
            canvas.interpolationQuality = .medium
            canvas.draw(image, in: CGRect(x: ((CGFloat(side) - width) / 2).rounded(),
                                           y: ((CGFloat(side) - height) / 2).rounded(),
                                           width: max(1, width), height: max(1, height)))
        }
        var result = Data()
        for i in stride(from: 0, to: rgba.count, by: 4) {
            result.append((rgba[i] & 0xf0) | (rgba[i + 1] >> 4))
            result.append((rgba[i + 2] & 0xf0) | (rgba[i + 3] >> 4))
        }
        return result
    }
}
