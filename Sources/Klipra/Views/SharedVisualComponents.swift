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
        if nsView.material != material { nsView.material = material }
        if nsView.blendingMode != blendingMode { nsView.blendingMode = blendingMode }
        if nsView.state != state { nsView.state = state }
    }
}

/// Renders SVG markup cleanly inside a non-interactive transparent WKWebView.
struct SVGPreviewView: NSViewRepresentable {
    let svgMarkup: String

    func makeNSView(context: Context) -> NonInteractiveWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        // Clipboard SVG is untrusted: no cookies or cache shared with anything else.
        config.websiteDataStore = .nonPersistent()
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
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; font-src data:; style-src 'unsafe-inline'">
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

// MARK: - Unified Motion Tokens & Micro-Interaction Primitives (Rounds 201-203)

enum KlipraMotion {
    static let hover: Animation = .easeOut(duration: 0.12)
    static let micro: Animation = .easeOut(duration: 0.14)
    static let contentSwitch: Animation = .easeOut(duration: 0.16)
    static let snappySpring: Animation = .spring(response: 0.24, dampingFraction: 0.84)
    static let gentleSpring: Animation = .spring(response: 0.30, dampingFraction: 0.86)
    static let detentSpring: Animation = .spring(response: 0.16, dampingFraction: 0.76)

    static func hover(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : hover
    }

    static func micro(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : micro
    }

    static func contentSwitch(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : contentSwitch
    }

    static func snappy(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.11) : snappySpring
    }

    static func gentle(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.14) : gentleSpring
    }

    static func detent(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.08) : detentSpring
    }

    static func styleSwitch(reduceMotion: Bool) -> Animation {
        reduceMotion ? micro : .easeInOut(duration: 0.22)
    }

    static let ambientGlow: Animation = .easeInOut(duration: 0.35)
    static let ambientAura: Animation = .easeInOut(duration: 0.42)
    static let equalizerPulse: Animation = .easeInOut(duration: 0.48).repeatForever(autoreverses: true)
    static let recordingBreath: Animation = .easeInOut(duration: 1.4).repeatForever(autoreverses: true)
    static let statusPulse: Animation = .easeOut(duration: 1.25).repeatForever(autoreverses: false)
    static let marchingAnts: Animation = .linear(duration: 0.80).repeatForever(autoreverses: false)

    static func shellExpandedTransition(isLinear: Bool, reduceMotion: Bool) -> AnyTransition {
        if isLinear || reduceMotion {
            return .asymmetric(
                insertion: .opacity.combined(with: .offset(y: reduceMotion ? 0 : -4)).animation(.easeOut(duration: 0.14)),
                removal: .opacity.animation(.easeIn(duration: 0.10))
            )
        }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.20).delay(0.03)),
            removal: .opacity.animation(.easeIn(duration: 0.11))
        )
    }

    static func shellCollapsedTransition(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion {
            return .opacity.animation(.easeOut(duration: 0.10))
        }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.08)),
            removal: .opacity.animation(.easeIn(duration: 0.09))
        )
    }

    static func panelTimingFunction() -> CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
    }

    static func panelDismissTimingFunction() -> CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: 0.4, 0.0, 1.0, 1.0)
    }

    static func scaleFade(scale: CGFloat = 0.88, anchor: UnitPoint = .center, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: scale, anchor: anchor).combined(with: .opacity)
    }

    static func slideFade(edge: Edge, reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    static func drawerTransition(reduceMotion: Bool, scaleOnRemove: Bool = true) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let insertion = AnyTransition.move(edge: .top).combined(with: .opacity)
        let removal: AnyTransition = scaleOnRemove
            ? .scale(scale: 0.96, anchor: .top).combined(with: .opacity)
            : .move(edge: .top).combined(with: .opacity)
        return .asymmetric(insertion: insertion, removal: removal)
    }

    @MainActor
    static var systemReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}

/// Restrained native macOS tactile press style honoring Reduce Motion.
struct KlipraTactilePressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.965
    var pressedOpacity: Double = 0.86
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(KlipraMotion.detent(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Low-overhead pulsing status dot (0% animation overhead when inactive or Reduce Motion is enabled).
struct KlipraStatusDot: View {
    let color: Color
    var size: CGFloat = 6.5
    var isPulsing: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseExpanded: Bool = false

    private var haloSize: CGFloat { size * 1.85 }

    var body: some View {
        ZStack {
            if isPulsing && !reduceMotion {
                Circle()
                    .fill(color.opacity(pulseExpanded ? 0.0 : 0.42))
                    .frame(width: pulseExpanded ? haloSize : size, height: pulseExpanded ? haloSize : size)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: (isPulsing && !reduceMotion) ? haloSize : size, height: (isPulsing && !reduceMotion) ? haloSize : size)
        .onAppear { syncPulse(active: isPulsing) }
        .onDisappear { pulseExpanded = false }
        .onChange(of: isPulsing) { _, active in syncPulse(active: active) }
        .onChange(of: reduceMotion) { _, _ in syncPulse(active: isPulsing) }
        .accessibilityHidden(true)
    }

    private func syncPulse(active: Bool) {
        if active && !reduceMotion {
            pulseExpanded = false
            withAnimation(KlipraMotion.statusPulse) {
                pulseExpanded = true
            }
        } else {
            withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                pulseExpanded = false
            }
        }
    }
}

/// Smooth horizontal damped shake effect for shortcut conflict or invalid input feedback.
struct KlipraShakeEffect: GeometryEffect {
    var amplitude: CGFloat = 5.5
    var shakesPerUnit: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let damping = max(0, 1 - animatableData.truncatingRemainder(dividingBy: 1))
        let offsetX = amplitude * sin(animatableData * .pi * 2 * shakesPerUnit) * (animatableData == floor(animatableData) ? 0 : damping)
        return ProjectionTransform(CGAffineTransform(translationX: offsetX, y: 0))
    }
}

/// Subtle adaptive glass rim stroke giving floating HUDs refined top-edge specular separation.
struct KlipraGlassRimOverlay: View {
    let cornerRadius: CGFloat
    var lineWidth: CGFloat = 0.9
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: isDark
                        ? [Color.white.opacity(0.22), Color.white.opacity(0.10), Color.white.opacity(0.06)]
                        : [Color.white.opacity(0.75), Color.black.opacity(0.10), Color.black.opacity(0.13)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: lineWidth
            )
            .allowsHitTesting(false)
    }
}

extension View {
    /// Soft horizontal fade mask for scrollable strips without clipping active hit regions.
    func klipraHorizontalEdgeFade(leading: CGFloat = 0, trailing: CGFloat = 14) -> some View {
        let lead = max(0, leading)
        let trail = max(0, trailing)
        return mask(
            HStack(spacing: 0) {
                if lead > 0 {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: lead)
                }
                Color.black
                if trail > 0 {
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: trail)
                }
            }
        )
    }
}

/// Lightweight hover affordance for inline tactile controls without duplicating `@State` wrapper structs.
private struct KlipraHoverEffectModifier: ViewModifier {
    let idleOpacity: Double
    let hoverOpacity: Double
    let brightness: Double
    let circleTint: Color?
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    func body(content: Content) -> some View {
        let activeHover = isHovering && isEnabled
        content
            .opacity(activeHover ? hoverOpacity : idleOpacity)
            .brightness(activeHover ? brightness : 0)
            .background {
                if let circleTint {
                    Circle()
                        .fill(activeHover ? circleTint : .clear)
                }
            }
            .animation(reduceMotion ? nil : KlipraMotion.hover, value: activeHover)
            .onHover { isHovering = $0 }
            .onChange(of: isEnabled) { _, enabled in
                if !enabled { isHovering = false }
            }
            .onDisappear { isHovering = false }
    }
}

extension View {
    func klipraHoverEffect(
        idleOpacity: Double = 1.0,
        hoverOpacity: Double = 1.0,
        brightness: Double = 0.0,
        circleTint: Color? = nil
    ) -> some View {
        modifier(
            KlipraHoverEffectModifier(
                idleOpacity: idleOpacity,
                hoverOpacity: hoverOpacity,
                brightness: brightness,
                circleTint: circleTint
            )
        )
    }
}
