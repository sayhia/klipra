#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Klipra"
RAW_VERSION="${APP_VERSION:-1.0.0}"
APP_VERSION="${RAW_VERSION#v}"
DEFAULT_BUILD="$(git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || echo 2)"
APP_BUILD="${APP_BUILD:-$DEFAULT_BUILD}"
# TARGET_ARCH: all (default: builds arm64 + x86_64 separately), arm64, x86_64, universal, or native
TARGET_ARCH="${TARGET_ARCH:-all}"
SKIP_TESTS="${SKIP_TESTS:-0}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:--}"
NOTARIZE="${NOTARIZE:-0}"
STYLE_DMG="${STYLE_DMG:-1}"

BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DIST_DIR="$ROOT_DIR/dist"
STAGE_DIR="$ROOT_DIR/dmg_stage"

# Resolve target platform list
PLATFORMS=()
case "$TARGET_ARCH" in
  all)
    # Build x86_64 first so build/Klipra.app remains native arm64 on Apple Silicon machines
    PLATFORMS=("x86_64" "arm64")
    ;;
  arm64|x86_64|universal)
    PLATFORMS=("$TARGET_ARCH")
    ;;
  native|"")
    PLATFORMS=("$(uname -m)")
    ;;
  *)
    echo "Error: Unsupported TARGET_ARCH='$TARGET_ARCH' (use: all, arm64, x86_64, universal, native)"
    exit 1
    ;;
esac

echo "==> Packaging ${APP_NAME} v${APP_VERSION} (build ${APP_BUILD}) for platforms: ${PLATFORMS[*]}"

# 1. Run unit tests once before packaging
if [[ "$SKIP_TESTS" != "1" ]]; then
  echo "==> Running Swift unit test suite..."
  TEST_FLAGS=()
  if [[ -n "${SWIFT_BUILD_FLAGS:-}" ]]; then
    read -r -a TEST_FLAGS <<< "$SWIFT_BUILD_FLAGS"
  fi
  swift test --package-path "$ROOT_DIR" ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"}
fi

rm -rf "$DIST_DIR" "$STAGE_DIR"
mkdir -p "$DIST_DIR"

# Generate shared DMG background once if styling is enabled
DMG_BG_PATH="$DIST_DIR/.dmg_bg_tmp.png"
if [[ "$STYLE_DMG" == "1" ]]; then
  swift - "$DMG_BG_PATH" << 'SWIFT_EOF'
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments[1]
let width = 1280
let height = 800

let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil, width: width, height: height,
    bitsPerComponent: 8, bytesPerRow: 0, space: cs,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { exit(1) }

let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = nsCtx

let rect = NSRect(x: 0, y: 0, width: width, height: height)
let bgGrad = NSGradient(colors: [
    NSColor(srgbRed: 0.97, green: 0.975, blue: 0.99, alpha: 1.0),
    NSColor(srgbRed: 0.93, green: 0.94, blue: 0.98, alpha: 1.0)
])!
bgGrad.draw(in: rect, angle: -90)

let glowPath = NSBezierPath(ovalIn: NSRect(x: 340, y: 180, width: 600, height: 440))
NSColor(srgbRed: 0.39, green: 0.40, blue: 0.95, alpha: 0.06).setFill()
glowPath.fill()

let arrowY: CGFloat = 420
let line = NSBezierPath()
line.lineWidth = 7
line.lineCapStyle = .round
line.lineJoinStyle = .round
line.move(to: NSPoint(x: 560, y: arrowY))
line.line(to: NSPoint(x: 716, y: arrowY))
line.move(to: NSPoint(x: 688, y: arrowY + 26))
line.line(to: NSPoint(x: 718, y: arrowY))
line.move(to: NSPoint(x: 688, y: arrowY - 26))
NSColor(srgbRed: 0.39, green: 0.40, blue: 0.95, alpha: 0.72).setStroke()
line.stroke()

let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 30, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0.16, green: 0.18, blue: 0.28, alpha: 0.88)
]
let hintAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 22, weight: .regular),
    .foregroundColor: NSColor(srgbRed: 0.34, green: 0.37, blue: 0.48, alpha: 0.78)
]
let titleStr = NSAttributedString(string: "Klipra", attributes: titleAttrs)
let hintStr = NSAttributedString(string: "Drag Klipra into Applications to install", attributes: hintAttrs)
let tSize = titleStr.size()
let hSize = hintStr.size()
titleStr.draw(at: NSPoint(x: (CGFloat(width) - tSize.width) / 2, y: 122))
hintStr.draw(at: NSPoint(x: (CGFloat(width) - hSize.width) / 2, y: 80))

NSGraphicsContext.restoreGraphicsState()

if let cg = ctx.makeImage(),
   let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
    try png.write(to: URL(fileURLWithPath: outPath))
}
SWIFT_EOF
fi

NOTARY_ARGS=()
if [[ "$NOTARIZE" == "1" ]]; then
  if [[ -n "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
    NOTARY_ARGS=(--keychain-profile "$NOTARY_KEYCHAIN_PROFILE")
  elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]]; then
    NOTARY_ARGS=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD")
  else
    echo "Error: NOTARIZE=1 requires NOTARY_KEYCHAIN_PROFILE or APPLE_ID/APPLE_TEAM_ID/APPLE_APP_SPECIFIC_PASSWORD"
    exit 1
  fi
fi

BUILT_ARTIFACTS=()

package_single_arch() {
  local arch="$1"
  local arch_label="$arch"
  if [[ "$arch" == "universal" ]]; then
    arch_label="Universal"
  fi

  local zip_name="${APP_NAME}-${APP_VERSION}-macOS-${arch_label}.zip"
  local dmg_name="${APP_NAME}-${APP_VERSION}-macOS-${arch_label}.dmg"
  local raw_dmg="$DIST_DIR/${APP_NAME}-${arch_label}-rw.dmg"
  local final_dmg="$DIST_DIR/$dmg_name"
  local final_zip="$DIST_DIR/$zip_name"

  echo ""
  echo "==> [Platform: ${arch_label}] Building Release .app bundle..."
  APP_VERSION="$APP_VERSION" \
  APP_BUILD="$APP_BUILD" \
  TARGET_ARCH="$arch" \
  SIGNING_IDENTITY="$SIGNING_IDENTITY" \
    "$ROOT_DIR/scripts/build_app.sh"

  echo "==> [Platform: ${arch_label}] Verifying binary architecture:"
  lipo -info "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

  echo "==> [Platform: ${arch_label}] Creating ZIP: ${zip_name}"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$final_zip"

  echo "==> [Platform: ${arch_label}] Creating styled DMG: ${dmg_name}"
  rm -rf "$STAGE_DIR"
  mkdir -p "$STAGE_DIR"
  cp -R "$APP_BUNDLE" "$STAGE_DIR/"
  ln -s /Applications "$STAGE_DIR/Applications"

  if [[ -f "$APP_BUNDLE/Contents/Resources/AppIcon.icns" ]]; then
    cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$STAGE_DIR/.VolumeIcon.icns"
  fi
  if [[ "$STYLE_DMG" == "1" && -f "$DMG_BG_PATH" ]]; then
    mkdir -p "$STAGE_DIR/.background"
    cp "$DMG_BG_PATH" "$STAGE_DIR/.background/dmg_bg.png"
  fi

  local vol_name="${APP_NAME} ${APP_VERSION} (${arch_label})"
  hdiutil create \
    -volname "$vol_name" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDRW \
    "$raw_dmg" >/dev/null

  if [[ "$STYLE_DMG" == "1" ]]; then
    local attach_out mount_dir
    attach_out="$(hdiutil attach -readwrite -noverify -noautoopen "$raw_dmg" 2>/dev/null || true)"
    mount_dir="$(echo "$attach_out" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
    if [[ -n "$mount_dir" && -d "$mount_dir" ]]; then
      if command -v SetFile >/dev/null 2>&1 && [[ -f "$mount_dir/.VolumeIcon.icns" ]]; then
        SetFile -a C "$mount_dir" 2>/dev/null || true
      fi
      if [[ -z "${CI:-}" ]]; then
        osascript << EOF >/dev/null 2>&1 || true
tell application "Finder"
  tell disk "$vol_name"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {240, 180, 880, 580}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 108
    set background picture of viewOptions to file ".background:dmg_bg.png"
    set position of item "${APP_NAME}.app" of container window to {180, 190}
    set position of item "Applications" of container window to {460, 190}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF
      fi
      sync
      hdiutil detach "$mount_dir" -quiet >/dev/null 2>&1 || hdiutil detach "$mount_dir" -force -quiet >/dev/null 2>&1 || true
    fi
  fi

  hdiutil convert "$raw_dmg" -format UDZO -imagekey zlib-level=9 -o "$final_dmg" >/dev/null
  rm -f "$raw_dmg"

  if [[ "$SIGNING_IDENTITY" != "-" ]]; then
    echo "==> [Platform: ${arch_label}] Signing DMG..."
    codesign --force --timestamp --sign "$SIGNING_IDENTITY" "$final_dmg"
  fi

  if [[ "$NOTARIZE" == "1" ]]; then
    echo "==> [Platform: ${arch_label}] Submitting to Apple Notary Service..."
    xcrun notarytool submit "$final_dmg" ${NOTARY_ARGS[@]+"${NOTARY_ARGS[@]}"} --wait
    xcrun stapler staple "$final_dmg"
    xcrun stapler validate "$final_dmg"

    xcrun notarytool submit "$final_zip" ${NOTARY_ARGS[@]+"${NOTARY_ARGS[@]}"} --wait
    xcrun stapler staple "$APP_BUNDLE"
    rm -f "$final_zip"
    ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$final_zip"
  fi

  BUILT_ARTIFACTS+=("$dmg_name" "$zip_name")
}

for arch in "${PLATFORMS[@]}"; do
  package_single_arch "$arch"
done

rm -rf "$STAGE_DIR" "$DMG_BG_PATH"

# Generate combined SHA256SUMS.txt
(cd "$DIST_DIR" && shasum -a 256 "${BUILT_ARTIFACTS[@]}" > SHA256SUMS.txt)

ARM64_DMG="${APP_NAME}-${APP_VERSION}-macOS-arm64.dmg"
X86_DMG="${APP_NAME}-${APP_VERSION}-macOS-x86_64.dmg"
UNIV_DMG="${APP_NAME}-${APP_VERSION}-macOS-Universal.dmg"

ARM64_SHA="$(awk -v f="$ARM64_DMG" '$2 == f {print $1}' "$DIST_DIR/SHA256SUMS.txt" || true)"
X86_SHA="$(awk -v f="$X86_DMG" '$2 == f {print $1}' "$DIST_DIR/SHA256SUMS.txt" || true)"
UNIV_SHA="$(awk -v f="$UNIV_DMG" '$2 == f {print $1}' "$DIST_DIR/SHA256SUMS.txt" || true)"

# Generate architecture-aware Homebrew Cask
if [[ -n "$ARM64_SHA" && -n "$X86_SHA" ]]; then
  cat > "$DIST_DIR/klipra.rb" << EOF
cask "klipra" do
  arch arm: "arm64", intel: "x86_64"

  version "${APP_VERSION}"
  sha256 arm:   "${ARM64_SHA}",
         intel: "${X86_SHA}"

  url "https://github.com/sayhia/klipra/releases/download/v#{version}/Klipra-#{version}-macOS-#{arch}.dmg"
  name "Klipra"
  desc "Native local-first macOS visual clipboard, Dynamic Island Notch Shelf & FIFO paste queue"
  homepage "https://github.com/sayhia/klipra"

  depends_on macos: ">= :sonoma"

  app "Klipra.app"

  zap trash: [
    "~/Library/Application Support/Klipra",
    "~/Library/Preferences/com.local.klipra.plist",
  ]

  caveats <<~EOS
    If macOS Gatekeeper warns that Klipra is from an unidentified developer, run:
      xattr -cr /Applications/Klipra.app
  EOS
end
EOF
else
  SINGLE_DMG="$(printf '%s\n' "${BUILT_ARTIFACTS[@]}" | grep '\.dmg$' | head -n 1)"
  SINGLE_SHA="$(awk -v f="$SINGLE_DMG" '$2 == f {print $1}' "$DIST_DIR/SHA256SUMS.txt")"
  cat > "$DIST_DIR/klipra.rb" << EOF
cask "klipra" do
  version "${APP_VERSION}"
  sha256 "${SINGLE_SHA}"

  url "https://github.com/sayhia/klipra/releases/download/v#{version}/${SINGLE_DMG}"
  name "Klipra"
  desc "Native local-first macOS visual clipboard, Dynamic Island Notch Shelf & FIFO paste queue"
  homepage "https://github.com/sayhia/klipra"

  depends_on macos: ">= :sonoma"

  app "Klipra.app"

  zap trash: [
    "~/Library/Application Support/Klipra",
    "~/Library/Preferences/com.local.klipra.plist",
  ]

  caveats <<~EOS
    If macOS Gatekeeper warns that Klipra is from an unidentified developer, run:
      xattr -cr /Applications/Klipra.app
  EOS
end
EOF
fi

SIGN_STATUS="Ad-hoc signed (open-source community build)"
GATEKEEPER_NOTE="> **First Launch Tip (Unsigned / Ad-hoc Build)**: If macOS Gatekeeper warns that the app is from an unidentified developer, run once in Terminal:
> \`\`\`bash
> xattr -cr /Applications/Klipra.app && open /Applications/Klipra.app
> \`\`\`"
if [[ "$SIGNING_IDENTITY" != "-" && "$NOTARIZE" == "1" ]]; then
  SIGN_STATUS="Developer ID Signed & Apple Notarized"
  GATEKEEPER_NOTE=""
elif [[ "$SIGNING_IDENTITY" != "-" ]]; then
  SIGN_STATUS="Developer ID Signed"
fi

CHECKSUM_ROWS=""
while read -r sha file; do
  CHECKSUM_ROWS="${CHECKSUM_ROWS}| \`${file}\` | \`${sha}\` |
"
done < "$DIST_DIR/SHA256SUMS.txt"

cat > "$DIST_DIR/RELEASE_NOTES.md" << EOF
## Klipra v${APP_VERSION}

- **Platform**: macOS 14.0+ (Sonoma / Sequoia)
- **Packages**: Separate native builds for **Apple Silicon (\`arm64\`)** and **Intel (\`x86_64\`)**
- **Signing**: ${SIGN_STATUS}

### Choose Your Download
- **Apple Silicon Mac (M1 / M2 / M3 / M4)**: \`Klipra-${APP_VERSION}-macOS-arm64.dmg\` *(or \`.zip\`)*
- **Intel Mac**: \`Klipra-${APP_VERSION}-macOS-x86_64.dmg\` *(or \`.zip\`)*

### Installation
1. Open the downloaded \`.dmg\` and drag **Klipra.app** into **Applications**.
2. Grant **Accessibility** permission when prompted to enable direct \`⌘V\` paste and the FIFO Paste Queue.

${GATEKEEPER_NOTE}

### SHA-256 Checksums
| Artifact | SHA-256 |
| --- | --- |
${CHECKSUM_ROWS}
EOF

echo ""
echo "==> All platform packages built successfully!"
ls -lh "$DIST_DIR"
cat "$DIST_DIR/SHA256SUMS.txt"
