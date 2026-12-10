import AppKit
import SwiftUI
import WebKit

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

/// Renders SVG markup cleanly inside a non-interactive transparent WKWebView.
struct SVGPreviewView: NSViewRepresentable {
    let svgMarkup: String

    func makeNSView(context: Context) -> NonInteractiveWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = NonInteractiveWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        loadSVG(in: webView)
        return webView
    }

    func updateNSView(_ nsView: NonInteractiveWebView, context: Context) {
        if nsView.lastLoadedSVG != svgMarkup {
            loadSVG(in: nsView)
        }
    }

    private func loadSVG(in webView: NonInteractiveWebView) {
        webView.lastLoadedSVG = svgMarkup
        let html = """
        <!doctype html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>
          html, body {
            margin: 0; padding: 0; width: 100%; height: 100%;
            background: transparent;
            display: flex; align-items: center; justify-content: center;
            overflow: hidden;
          }
          svg {
            max-width: 90%;
            max-height: 90%;
            width: auto;
            height: auto;
          }
        </style>
        </head>
        <body>\(svgMarkup)</body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    final class NonInteractiveWebView: WKWebView {
        var lastLoadedSVG: String = ""
        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }
    }
}

/// Subtle checkerboard pattern for transparent PNG / SVG previews.
struct CheckerboardBackground: View {
    var squareSize: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            let cols = Int(ceil(size.width / squareSize))
            let rows = Int(ceil(size.height / squareSize))
            var path = Path()
            for r in 0..<rows {
                for c in 0..<cols where (r + c).isMultiple(of: 2) {
                    path.addRect(CGRect(
                        x: CGFloat(c) * squareSize,
                        y: CGFloat(r) * squareSize,
                        width: squareSize,
                        height: squareSize
                    ))
                }
            }
            context.fill(path, with: .color(Color.primary.opacity(0.055)))
        }
        .allowsHitTesting(false)
    }
}

/// Plain AppKit container view that isolates an embedded `NSHostingView` from being a window's
/// direct `contentView`. On macOS 27+, setting `NSHostingView` directly as a borderless `NSPanel`'s
/// `contentView` causes SwiftUI's `NSHostingView.windowDidLayout()` -> `updateAnimatedWindowSize(_:)`
/// to resize the window inside AppKit's display-cycle `layoutIfNeeded()`, triggering a fatal
/// `_postWindowNeedsUpdateConstraints` / `_postWindowNeedsLayout` NSInternalInconsistencyException.
@MainActor
final class IsolatedHostingContainerView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
func makeIsolatedHostingContainer<Content: View>(
    rootView: Content,
    frame: NSRect
) -> NSView {
    let container = IsolatedHostingContainerView(frame: frame)
    container.autoresizingMask = [.width, .height]

    let hosting = NSHostingView(rootView: rootView)
    hosting.sizingOptions = []
    hosting.safeAreaRegions = []
    hosting.translatesAutoresizingMaskIntoConstraints = true
    hosting.autoresizingMask = [.width, .height]
    hosting.frame = container.bounds
    container.addSubview(hosting)
    return container
}
