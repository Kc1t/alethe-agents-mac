import CoreGraphics
import Foundation
import ImageIO

public struct ImageLikeness: Sendable {
    private let width: Int
    private let height: Int
    private let pixels: [UInt8]

    public init?(_ data: Data) {
        guard let image = Self.decoded(data) else { return nil }
        width = image.width
        height = image.height
        guard let pixels = Self.pixels(image, width: width, height: height) else { return nil }
        self.pixels = pixels
    }

    public func difference(from data: Data) -> Double? {
        guard let size = Self.size(data), size.width >= width, isSameShape(size),
              let image = Self.decoded(data),
              let other = Self.pixels(image, width: width, height: height) else { return nil }
        var total = 0
        for index in pixels.indices { total += abs(Int(pixels[index]) - Int(other[index])) }
        return Double(total) / Double(pixels.count * 255)
    }

    private func isSameShape(_ size: (width: Int, height: Int)) -> Bool {
        let expected = Double(size.height) * Double(width) / Double(size.width)
        return abs(expected - Double(height)) <= max(1.5, Double(height) * 0.015)
    }

    private static func size(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { return nil }
        return (width, height)
    }

    private static func decoded(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        guard image.colorSpace?.model == .rgb else { return image }
        return image.copy(colorSpace: CGColorSpaceCreateDeviceRGB()) ?? image
    }

    private static func pixels(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? pixels : nil
    }
}

public struct OriginalImageSearch: Sendable {
    static let sameImage = 0.015
    static let looksAfterMatch = 12
    private let likeness: ImageLikeness
    private var difference = Self.sameImage
    private var remaining = Self.looksAfterMatch
    public private(set) var original: Data?

    public init?(thumbnail: Data) {
        guard let likeness = ImageLikeness(thumbnail) else { return nil }
        self.likeness = likeness
    }

    public mutating func shouldContinue(after candidate: Data) -> Bool {
        if let found = likeness.difference(from: candidate), found < difference {
            difference = found
            original = candidate
        } else if original != nil {
            remaining -= 1
        }
        return remaining > 0
    }
}
