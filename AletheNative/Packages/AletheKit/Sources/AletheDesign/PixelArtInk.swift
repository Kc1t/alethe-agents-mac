import AppKit
import SwiftUI

public enum PixelArtInk {
    public static let outlineOnLight = color("#4B4470") ?? .labelColor

    public static func color(_ hex: String) -> NSColor? {
        ThemeColor(hex: hex).map { NSColor($0.color) }
    }
}
