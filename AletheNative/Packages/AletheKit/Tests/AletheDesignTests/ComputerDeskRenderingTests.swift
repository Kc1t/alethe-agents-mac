import AletheDesign
import AppKit
import Foundation
import SwiftUI
import Testing

@Suite @MainActor struct ComputerDeskRenderingTests {
    @Test func theProductionDeskRendersEightLinkedComputersAndReopensItsPNG() throws {
        let board = ComputerDeskBoard(
            own: .init(id: "this", name: "Computer", platform: "macOS", status: .init(label: "This computer")),
            linked: (1...8).map {
                .init(id: "computer-\($0)", name: "Computer \($0)", platform: "Linux",
                      status: .init(label: "Online", tone: .online, detail: "192.0.2.\($0)"))
            },
            labels: .init(here: "This computer", empty: "No computers", remove: "Remove {name}")
        ) { _ in }
        let renderer = ImageRenderer(content: board.padding(20).frame(width: 620))
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        let folder = FileManager.default.temporaryDirectory.appending(path: "computer-desk-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "computers.png")
        try png.write(to: file)
        let reopened = try #require(NSBitmapImageRep(data: Data(contentsOf: file)))
        #expect(reopened.pixelsWide == image.width)
        #expect(reopened.pixelsHigh == image.height)
        #expect(reopened.pixelsWide > 0 && reopened.pixelsHigh > 0)
    }
}
