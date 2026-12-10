<div align="center">

<br/>

<img src="assets/klipra-mark.svg" width="78" height="78" alt="Klipra"/>

<h1>Klipra</h1>

<p><strong>Clipboard, distilled for macOS.</strong></p>

<p>
  <sub>A quiet, native SwiftUI clipboard timeline, Dynamic Island Notch Shelf, and direct <code>⌘V</code> paste queue.</sub>
</p>

<br/>

<p>
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p>
  <a href="https://github.com/sayhia/klipra/releases"><img src="https://img.shields.io/badge/Download-macOS%2014%2B-111827?style=for-the-badge" alt="Download macOS 14+"/></a>
  <a href="https://github.com/sayhia/klipra/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/sayhia/klipra/ci.yml?branch=main&style=for-the-badge&label=CI&color=4F46E5" alt="CI Status"/></a>
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%7C%20Intel-Native-6366F1?style=for-the-badge" alt="Apple Silicon and Intel"/>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache--2.0-0F172A?style=for-the-badge" alt="Apache-2.0 License"/></a>
</p>

<br/>

<img src="assets/hero-showcase.svg" width="920" alt="Klipra Notch Shelf and FIFO Paste Queue"/>

<br/>

</div>

---

### I. Glance

- **Dynamic Island Notch Shelf** — A single-shell obsidian silhouette that hugs your MacBook notch, pulses softly on capture, previews real image thumbnails, accepts drag-and-drop staging, and pastes slots `⌘1…9` in a single keystroke.
- **Visual Timeline** — A frosted bottom drawer with ambient color glow, adaptive card density, and structured search (`"exact phrase"`, `-exclude`, `type:`, `app:`, `is:today`, `has:ocr`, `#tag`).

### II. Flow

- **Direct `⌘V` Paste Queue** — Record copies or `⌥Click` cards to queue them, then press your normal `⌘V` anywhere to paste `#1 → #2 → #3` sequentially — complete with live progress, pause, skip, reverse, and auto-`Tab` / `Enter`.
- **Quick Look Studio** — Press `Space` for a centered preview with image zoom, rotate/flip/grayscale/1×/JPG copy, dominant palette extraction, QR Studio, Base64 Data URI, OKLCH / CMYK / WCAG color inspector, Cron / JWT / Math / cURL intelligence, and **24 instant text transforms**.

### III. Trust

- **On-Device Intelligence** — Native Apple Vision OCR (EN / 简中 / 繁中 / 日本語) and screen eyedropper (`NSColorSampler`) run entirely on your Mac.
- **Private & Resilient** — Zero telemetry, concealed password-manager filtering, automatic secret masking (API keys, JWTs, PEM keys, DB URIs), and rotating `.bak` crash recovery in `~/Library/Application Support/Klipra`.

---

## Install

### Homebrew *(Recommended)*

```bash
brew install --cask sayhia/tap/klipra
```

### Direct Download

Or download the native package for your Mac from [**GitHub Releases**](https://github.com/sayhia/klipra/releases):

| Mac Architecture | Installer | Archive |
| :--- | :--- | :--- |
| **Apple Silicon** *(M1 – M4)* | `Klipra-<version>-macOS-arm64.dmg` | `Klipra-<version>-macOS-arm64.zip` |
| **Intel** *(x86_64)* | `Klipra-<version>-macOS-x86_64.dmg` | `Klipra-<version>-macOS-x86_64.zip` |

Drag **Klipra.app** into **Applications**, open it, and grant **Accessibility** permission to enable direct `⌘V` pasting.

<details>
<summary>First-launch Gatekeeper note (unsigned community builds)</summary>

```bash
xattr -cr /Applications/Klipra.app && open /Applications/Klipra.app
```

</details>

---

## Essential Shortcuts

| | | | |
| :--- | :---: | :--- | :---: |
| Toggle Timeline | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>V</kbd> | Toggle Notch Shelf | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>N</kbd> |
| Paste / Plain Text | <kbd>↩</kbd> / <kbd>⇧</kbd> <kbd>↩</kbd> | Copy Only / Plain | <kbd>⌘</kbd> <kbd>C</kbd> / <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>C</kbd> |
| Quick Look / Save | <kbd>Space</kbd> / <kbd>⌘</kbd> <kbd>S</kbd> | Instant Slot Paste | <kbd>⌘</kbd> <kbd>1</kbd> … <kbd>9</kbd> |
| Toggle Queue / Pin | <kbd>⌘</kbd> <kbd>E</kbd> / <kbd>⌘</kbd> <kbd>P</kbd> | Sort / Reset Filters | <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>S</kbd> / <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>R</kbd> |

> Press <kbd>⌘</kbd> <kbd>/</kbd> inside Klipra anytime for the full interactive cheat sheet.

---

## Build & Package

Requires **macOS 14+** and **Xcode 16+ / Swift 6**.

```bash
# Run all 34 unit & performance tests
swift test

# Build & launch local .app bundle
./scripts/build_app.sh && open build/Klipra.app

# Package per-platform arm64 & x86_64 DMG + ZIP + SHA256 + Homebrew Cask
APP_VERSION=1.0.0 TARGET_ARCH=all ./scripts/package_release.sh
```

Pushing a version tag (`git tag v1.0.0 && git push origin v1.0.0`) automatically tests, packages both `arm64` and `x86_64` installers, and publishes a GitHub Release via [release.yml](.github/workflows/release.yml).

---

<div align="center">
  <br/>
  <sub>Crafted natively in Swift for macOS · English · 简体中文 · 繁體中文 · 日本語 · <a href="LICENSE">Apache-2.0 License</a></sub>
  <br/><br/>
</div>
