@testable import AletheTerminal
import AppKit
import Foundation
import Testing

@Suite struct OriginalImageSearchTests {
    private func picture(_ width: Int, _ height: Int, bar: Double) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        for x in 0..<width {
            for y in 0..<height {
                let shade = Double(x) < Double(width) * bar ? 0.0 : 1.0
                bitmap.setColor(NSColor(deviceRed: shade, green: shade, blue: shade, alpha: 1), atX: x, y: y)
            }
        }
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    @Test func picksTheClosestImageOfTheSameShape() throws {
        let thumbnail = try picture(40, 20, bar: 0.5)
        let original = try picture(400, 200, bar: 0.5)
        var search = try #require(OriginalImageSearch(thumbnail: thumbnail))
        for candidate in [try picture(400, 200, bar: 0.8), try picture(400, 300, bar: 0.5),
                          try picture(400, 200, bar: 0.51), original] {
            let checked = search.shouldContinue(after: candidate)
            #expect(checked)
        }
        #expect(search.original == original)
    }

    @Test func aDifferentOrSmallerImageIsNoOriginal() throws {
        var search = try #require(OriginalImageSearch(thumbnail: try picture(40, 20, bar: 0.5)))
        let shaped = search.shouldContinue(after: try picture(400, 200, bar: 0.9))
        #expect(shaped)
        let sized = search.shouldContinue(after: try picture(20, 10, bar: 0.5))
        #expect(sized)
        let unreadable = search.shouldContinue(after: Data("not an image".utf8))
        #expect(unreadable)
        #expect(search.original == nil)
        #expect(OriginalImageSearch(thumbnail: Data("not an image".utf8)) == nil)
    }

    @Test func stopsSoonAfterAMatch() throws {
        let original = try picture(80, 40, bar: 0.5)
        let other = try picture(80, 40, bar: 0.9)
        var search = try #require(OriginalImageSearch(thumbnail: try picture(40, 20, bar: 0.5)))
        let matched = search.shouldContinue(after: original)
        #expect(matched)
        var looks = 1
        while search.shouldContinue(after: other) { looks += 1 }
        #expect(looks == OriginalImageSearch.looksAfterMatch)
        #expect(search.original == original)
    }
}
