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

enum Importer {
    static func sprite(from data: Data) throws -> Sprite {
        guard data.count <= 32 * 1024 * 1024 else { throw SpriteImportError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw SpriteImportError.unreadable
        }
        let total = CGImageSourceGetCount(source)
        guard total > 0 else { throw SpriteImportError.unreadable }
        guard total <= 2000 else { throw SpriteImportError.tooLarge }
        var indices = [0]
        if total > 1 {
            var endTimes = [Double]()
            var duration = 0.0
            for index in 0..<total {
                let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let delay = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double
                    ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1
                duration += delay > 0 ? delay : 0.1
                endTimes.append(duration)
            }
            indices = (0..<5).map { position in
                endTimes.firstIndex(where: { $0 > duration * Double(position) / 5 }) ?? total - 1
            }
        }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceCreateThumbnailWithTransform: true,
                                         kCGImageSourceThumbnailMaxPixelSize: 96]
        let thumbnails = try indices.map { index in
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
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
                return Sprite(side: side, count: indices.count, pixels: data)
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
