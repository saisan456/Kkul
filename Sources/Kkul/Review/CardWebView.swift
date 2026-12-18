import SwiftUI
import WebKit

/// One side of an Anki card, rendered from Anki's own HTML and the note type's CSS (S-041).
/// The page is see-through, so the card sits on Kkul's card surface; dark mode adds Anki's
/// night-mode classes, as Anki's own reviewer does.
struct CardWebView: NSViewRepresentable {
    let html: String
    let css: String
    @Environment(\.colorScheme) private var colorScheme

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.suppressesIncrementalRendering = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        view.underPageBackgroundColor = .clear
        view.allowsMagnification = false
        view.setAccessibilityLabel("Card")
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        let page = Self.page(html: html, css: css, dark: colorScheme == .dark)
        guard context.coordinator.loaded != page else { return }
        context.coordinator.loaded = page
        view.loadHTMLString(page, baseURL: nil)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var loaded = ""
    }

    /// The whole page: Anki's CSS, then Kkul's ground rules (see-through, readable text).
    nonisolated static func page(html: String, css: String, dark: Bool) -> String {
        let night = dark ? " nightMode night_mode" : ""
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <style>
        \(css)
        html, body, .card { background: transparent !important; }
        html { color-scheme: \(dark ? "dark" : "light"); }
        body { margin: 0; padding: 24px; font-family: -apple-system, "Apple SD Gothic Neo", sans-serif; }
        .card { color: \(dark ? "#F4E9D8" : "#3B2A1E"); }
        .nightMode.card, .night_mode .card { color: #F4E9D8; }
        img { max-width: 100%; height: auto; border-radius: 8px; }
        hr#answer { border: 0; border-top: 1px solid \(dark ? "#43362C" : "#DCC59D"); margin: 16px 0; }
        </style></head>
        <body class="card\(night)">\(html)</body></html>
        """
    }
}
