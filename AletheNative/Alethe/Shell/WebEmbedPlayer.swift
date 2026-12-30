import AletheDesign
import SwiftUI
import WebKit

struct WebEmbedPlayer: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        let page = "<html><body style=\"margin:0;background:#000\"><iframe src=\"\(url.absoluteString)\" "
            + "style=\"border:0;width:100%;height:100vh\" allow=\"autoplay; encrypted-media; picture-in-picture; "
            + "fullscreen\" referrerpolicy=\"strict-origin-when-cross-origin\" allowfullscreen></iframe></body></html>"
        view.loadHTMLString(page, baseURL: URL(string: AboutLinks.repository))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}
}
