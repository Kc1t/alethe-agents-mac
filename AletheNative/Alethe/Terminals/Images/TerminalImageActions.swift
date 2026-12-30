import AletheModel
import AletheTerminal
import AppKit
import CryptoKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension AppEnvironment {
    func imageMenu(for terminal: TerminalPaneView, tab: PaneTab, project: Project) -> (CGPoint) -> Void {
        { [weak self, weak terminal] point in
            if let terminal { self?.showImageMenu(at: point, in: terminal, tab: tab, project: project) }
        }
    }

    private func showImageMenu(at point: CGPoint, in terminal: TerminalPaneView, tab: PaneTab, project: Project) {
        Task {
            guard let hit = await terminal.images(at: point) else {
                if metrics.isWebInterface { terminal.copyOrPaste() }
                return
            }
            let known = workspace?.document.paneHolding(tab.id)?.1.tabs.first { $0.id == tab.id } ?? tab
            let gallery = TerminalImageGallery(hit: hit, project: project.id,
                                               sessionID: known.agent == "claude" ? known.sessionID : nil)
            if metrics.isWebInterface {
                presentImageMenu(gallery, at: point, in: terminal)
            } else {
                TerminalImageNativeMenu(environment: self, gallery: gallery).show(at: point, in: terminal)
            }
        }
    }

    private func presentImageMenu(_ gallery: TerminalImageGallery, at point: CGPoint, in terminal: TerminalPaneView) {
        guard let layer = WebMenuHost.shared.layerView, layer.window === terminal.window else { return }
        let local = layer.convert(point, from: nil)
        let spot = CGPoint(x: local.x, y: layer.isFlipped ? local.y : layer.bounds.height - local.y)
        WebMenuHost.shared.present(at: spot, content: AnyView(TerminalImageMenu(environment: self, gallery: gallery)))
    }

    func openImageInBrowser(_ gallery: TerminalImageGallery) {
        Task {
            let folder = FileManager.default.temporaryDirectory.appending(path: "Alethe/Terminal Images")
            guard let file = TerminalImageFile.write(await gallery.best(), in: folder),
                  let page = URL(string: "https://example.com"),
                  let browser = NSWorkspace.shared.urlForApplication(toOpen: page) else { return NSSound.beep() }
            _ = try? await NSWorkspace.shared.open([file], withApplicationAt: browser, configuration: .init())
        }
    }

    func openImageInGrid(_ gallery: TerminalImageGallery) {
        Task {
            guard let profileID, let folder = locations?.terminalImages(profileID),
                  let file = TerminalImageFile.write(await gallery.best(), in: folder) else { return NSSound.beep() }
            open(.image(path: file.path), in: gallery.project)
        }
    }

    func copyImage(_ gallery: TerminalImageGallery) {
        Task {
            guard let image = NSImage(data: await gallery.best()) else { return NSSound.beep() }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }
    }

    func saveImage(_ gallery: TerminalImageGallery) {
        Task {
            let data = await gallery.best()
            let panel = NSSavePanel()
            panel.allowedContentTypes = [TerminalImageFile.type(of: data)]
            panel.nameFieldStringValue = String(localized: "terminal.image.fileName")
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do { try data.write(to: url, options: .atomic) } catch { NSAlert(error: error).runModal() }
        }
    }
}

enum TerminalImageFile {
    static func type(of data: Data) -> UTType {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(CGImageSourceGetType)
            .flatMap { UTType($0 as String) } ?? .png
    }

    static func decoded(_ data: Data) -> CGImage? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateWithData(data as CFData, nil)
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, options) }
    }

    static func write(_ data: Data, in folder: URL) -> URL? {
        let name = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
        let file = folder.appending(path: "image-\(name).\(type(of: data).preferredFilenameExtension ?? "png")")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }
}
