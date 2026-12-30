#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Klipra"
APP_VERSION="${APP_VERSION:-1.0.0}"
APP_BUILD="${APP_BUILD:-2}"
UNIVERSAL_BINARY="${UNIVERSAL_BINARY:-0}"
TARGET_ARCH="${TARGET_ARCH:-}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:--}"
ENTITLEMENTS_PATH="${ENTITLEMENTS_PATH:-$ROOT_DIR/packaging/Klipra.entitlements}"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

ARCH_DESC="${TARGET_ARCH:-native}"
if [[ "$UNIVERSAL_BINARY" == "1" && -z "$TARGET_ARCH" ]]; then
  ARCH_DESC="universal"
fi
echo "Building $APP_NAME $APP_VERSION ($APP_BUILD) [release, $ARCH_DESC]..."
cd "$ROOT_DIR"
EXTRA_FLAGS=()
if [[ -n "${SWIFT_BUILD_FLAGS:-}" ]]; then
  read -r -a EXTRA_FLAGS <<< "$SWIFT_BUILD_FLAGS"
fi
if [[ "$TARGET_ARCH" == "universal" || ( -z "$TARGET_ARCH" && "$UNIVERSAL_BINARY" == "1" ) ]]; then
  EXTRA_FLAGS+=(--arch arm64 --arch x86_64)
elif [[ "$TARGET_ARCH" == "arm64" || "$TARGET_ARCH" == "x86_64" ]]; then
  EXTRA_FLAGS+=(--arch "$TARGET_ARCH")
fi
swift build -c release ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"}

BIN_PATH="$(swift build -c release ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: compiled binary not found at $BIN_PATH"
  exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Generate external dSYM bundle for crash log symbolication without bloating the distributed .app
if command -v dsymutil >/dev/null 2>&1; then
  rm -rf "$BUILD_DIR/$APP_NAME.app.dSYM"
  dsymutil "$MACOS_DIR/$APP_NAME" -o "$BUILD_DIR/$APP_NAME.app.dSYM" 2>/dev/null || true
fi

# Generate crisp native macOS AppIcon.icns directly in Swift (PNG-backed ICNS)
swift - "$RESOURCES_DIR/AppIcon.icns" << 'SWIFT_EOF'
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments[1]

func renderIconPNG(size px: Int) -> Data? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    let pad = CGFloat(px) * 0.08
    let bgRect = rect.insetBy(dx: pad, dy: pad)
    let radius = bgRect.width * 0.22
    let path = NSBezierPath(roundedRect: bgRect, xRadius: radius, yRadius: radius)

    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.39, green: 0.40, blue: 0.95, alpha: 1.0),
        NSColor(srgbRed: 0.66, green: 0.33, blue: 0.97, alpha: 1.0),
        NSColor(srgbRed: 0.93, green: 0.28, blue: 0.60, alpha: 1.0)
    ])!
    gradient.draw(in: path, angle: -45)

    let cardW = bgRect.width * 0.50
    let cardH = bgRect.height * 0.58
    let backCard = NSRect(
        x: bgRect.midX - cardW * 0.38,
        y: bgRect.midY - cardH * 0.44,
        width: cardW,
        height: cardH
    )
    NSColor.white.withAlphaComponent(0.34).setFill()
    NSBezierPath(roundedRect: backCard, xRadius: cardW * 0.16, yRadius: cardW * 0.16).fill()

    let frontCard = NSRect(
        x: bgRect.midX - cardW * 0.60,
        y: bgRect.midY - cardH * 0.54,
        width: cardW,
        height: cardH
    )
    NSColor.white.withAlphaComponent(0.96).setFill()
    NSBezierPath(roundedRect: frontCard, xRadius: cardW * 0.16, yRadius: cardW * 0.16).fill()

    let clipW = cardW * 0.42
    let clipH = cardH * 0.14
    let clipRect = NSRect(
        x: frontCard.midX - clipW / 2,
        y: frontCard.maxY - clipH * 0.65,
        width: clipW,
        height: clipH
    )
    NSColor(srgbRed: 0.31, green: 0.27, blue: 0.90, alpha: 1.0).setFill()
    NSBezierPath(roundedRect: clipRect, xRadius: clipH * 0.4, yRadius: clipH * 0.4).fill()

    NSGraphicsContext.restoreGraphicsState()

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

let chunks: [(String, Int)] = [
    ("ic11", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic13", 256),
    ("ic09", 512),
    ("ic14", 512),
    ("ic10", 1024)
]

var body = Data()
for (tag, px) in chunks {
    guard let png = renderIconPNG(size: px) else { continue }
    body.append(contentsOf: tag.utf8)
    var len = UInt32(png.count + 8).bigEndian
    withUnsafeBytes(of: &len) { body.append(contentsOf: $0) }
    body.append(png)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
var totalLen = UInt32(body.count + 8).bigEndian
withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
icns.append(body)

try icns.write(to: URL(fileURLWithPath: outPath))
SWIFT_EOF

cat > "$CONTENTS_DIR/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Klipra</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.klipra</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Klipra</string>
    <key>CFBundleDisplayName</key>
    <string>Klipra</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_BUILD}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Klipra uses Apple Events to re-activate your previous application before pasting selected clipboard items.</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Klipra. All rights reserved.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>com.local.klipra.clip-id</string>
            <key>UTTypeDescription</key>
            <string>Klipra Internal Clip Reference</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.data</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

# Strip extended attributes/quarantine before signing so codesign --strict passes cleanly
xattr -cr "$APP_BUNDLE" 2>/dev/null || true

# Sign with Developer ID + Hardened Runtime when SIGNING_IDENTITY is provided; otherwise ad-hoc sign
if [[ "$SIGNING_IDENTITY" != "-" ]]; then
  echo "Signing $APP_BUNDLE with identity: $SIGNING_IDENTITY (Hardened Runtime)..."
  SIGN_ARGS=(--force --deep --timestamp --options runtime --sign "$SIGNING_IDENTITY")
  if [[ -f "$ENTITLEMENTS_PATH" ]]; then
    SIGN_ARGS+=(--entitlements "$ENTITLEMENTS_PATH")
  fi
  codesign "${SIGN_ARGS[@]}" "$APP_BUNDLE"
else
  # Ad-hoc sign so macOS Accessibility / Privacy settings track the app cleanly
  codesign --force --deep --sign - "$APP_BUNDLE"
fi

codesign --verify --deep --strict "$APP_BUNDLE"

echo "Built macOS app bundle: $APP_BUNDLE"
echo "Run with: open \"$APP_BUNDLE\""
