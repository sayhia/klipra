<div align="center">

<br/>

<img src="assets/klipra-mark.svg" width="78" height="78" alt="Klipra"/>

<h1>Klipra</h1>

<p><strong>为 macOS 精炼重塑的剪贴板工作台。</strong></p>

<p>
  <sub>纯原生 SwiftUI 打造 · 视觉时间线 · 多形态灵动岛刘海架 · 原生 <code>⌘V</code> 连续粘贴队列</sub>
</p>

<br/>

<p>
  <a href="README.md">English</a> · <strong>简体中文</strong>
</p>

<p>
  <a href="https://github.com/sayhia/klipra/releases/latest"><img src="https://img.shields.io/github/v/release/sayhia/klipra?style=for-the-badge&label=最新版本&color=111827" alt="Latest Release"/></a>
  <a href="https://github.com/sayhia/klipra/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/sayhia/klipra/ci.yml?branch=main&style=for-the-badge&label=CI&color=4F46E5" alt="CI Status"/></a>
  <img src="https://img.shields.io/badge/macOS%2014%2B-Apple%20Silicon%20%7C%20Intel-6366F1?style=for-the-badge" alt="macOS 14+ Apple Silicon and Intel"/>
  <a href="LICENSE"><img src="https://img.shields.io/badge/开源协议-Apache--2.0-0F172A?style=for-the-badge" alt="Apache-2.0 License"/></a>
</p>

<br/>

<img src="assets/hero-showcase.svg" width="920" alt="Klipra 刘海架与连续粘贴队列"/>

<br/>

</div>

---

### 一、所见即所得

- **多形态灵动岛刘海架** — 三种差异化旗舰形态，自适应 MacBook 刘海与外接副屏（不遮挡顶部菜单栏）：
  - **双栏主从** — Raycast 风格左栏极简索引 + 右栏实时高保真预览。
  - **胶片暂存台** — 左侧拖拽暂存槽 + 横向视觉媒体胶片带。
  - **双翼灵动耳** — 超薄零遮挡单行灵动条，支持滚轮表冠瞬切。
  - **拖入唤醒三槽抽屉** — 拖放文件、图片或文本至屏幕顶部，即可一键*暂存历史*、*加入粘贴队列*或*提取 OCR 文字*，并支持 `⌘1…9` 一键秒贴。
- **视觉时间线与菜单栏弹窗** — 底部毛玻璃抽屉随选中卡片色调呼吸变色，支持卡片密度调节、结构化检索（`"精确短语"`、`-排除词`、`type:`、`app:`、`is:today`、`has:ocr`、`#标签`）及明暗自适应菜单栏速览弹窗。

### 二、丝滑工作流

- **原生 `⌘V` 连续粘贴队列** — 全局按 `⌃⌘E` 随时启停队列，录制复制或 `⌥点击` / 拖入编排顺序后，在任意应用中直接按日常习惯的 `⌘V`，即可按 `#1 → #2 → #3` 自动依次粘贴，内置进度百分比、暂停、跳过、倒序与粘贴后自动 `Tab` / `Enter`。
- **统一快速预览工坊** — 在视觉时间线或刘海架中按 `Space` 弹出同一套居中无遮挡预览大窗：图片缩放/旋转/翻转/灰度/1×/JPG 复制、主色调提取、二维码工坊、Base64 Data URI、OKLCH / CMYK / WCAG 色彩对比度分析、Cron / JWT / 算术 / cURL 智能解析与 **24 种开发者文本变换**。
- **全量快捷键自由定制** — 在偏好设置中自由录制全部 **5 项全局快捷键** 与 **11 项应用内快捷键**，内置冲突检测与一键恢复默认。

### 三、克制与安全

- **全端侧智能引擎** — 原生 Apple Vision OCR（简中 / 繁中 / 日 / 英）、macOS 截图目录自动实时收录与屏幕像素取色器（`NSColorSampler`）100% 本地运行。
- **隐私优先、自愈存储与自动更新** — 零云端上传、零遥测，自动忽略密码管理器隐秘内容，智能脱敏 API Key / JWT / PEM 私钥 / 数据库连接串，以 `.bak` 自动轮转备份守护本地数据，并内置基于 GitHub Releases 的检查更新机制。

---

## 安装使用

### Homebrew 安装 *（推荐）*

```bash
# 首次安装
brew install --cask sayhia/tap/klipra

# 升级到最新版
brew update && brew upgrade --cask sayhia/tap/klipra
```

### 手动下载安装包

也可以前往 [**GitHub Releases**](https://github.com/sayhia/klipra/releases/latest) 按芯片架构下载对应安装包：

| Mac 芯片架构 | DMG 安装包（推荐） | ZIP 压缩包 |
| :--- | :--- | :--- |
| **Apple Silicon** *(M1 – M4)* | `Klipra-<version>-macOS-arm64.dmg` | `Klipra-<version>-macOS-arm64.zip` |
| **Intel** *(x86_64)* | `Klipra-<version>-macOS-x86_64.dmg` | `Klipra-<version>-macOS-x86_64.zip` |

打开 DMG 将 **Klipra.app** 拖入 **应用程序（Applications）**，首次启动按提示授予「辅助功能」权限即可启用直接粘贴与 `⌘V` 队列。

<details>
<summary>首次打开提示「无法验证开发者」处理方式（社区未签名构建）</summary>

```bash
xattr -cr /Applications/Klipra.app && open /Applications/Klipra.app
```

</details>

---

## 核心快捷键

| | | | |
| :--- | :---: | :--- | :---: |
| 呼出视觉时间线 | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>V</kbd> | 呼出灵动岛刘海架 | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>N</kbd> |
| 开启 / 关闭粘贴队列 | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>E</kbd> | 粘贴队列下一项 | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>P</kbd> |
| 粘贴 / 纯文本粘贴 | <kbd>↩</kbd> / <kbd>⇧</kbd> <kbd>↩</kbd> | 仅复制 / 仅复制纯文本 | <kbd>⌘</kbd> <kbd>C</kbd> / <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>C</kbd> |
| 快速预览 / 保存导出 | <kbd>Space</kbd> / <kbd>⌘</kbd> <kbd>S</kbd> | 前 9 项一键秒贴 | <kbd>⌘</kbd> <kbd>1</kbd> … <kbd>9</kbd> |
| 加入队列 / 置顶 | <kbd>⌘</kbd> <kbd>E</kbd> / <kbd>⌘</kbd> <kbd>P</kbd> | 切换刘海架形态 | <kbd>⌘</kbd> <kbd>M</kbd> |

> 以上所有快捷键均可在 **偏好设置 → 快捷键** 中自由录制修改；应用内随时按 <kbd>⌘</kbd> <kbd>/</kbd> 可唤出实时快捷键速查表。

---

## 本地构建与按平台打包

环境要求：**macOS 14+** 与 **Xcode 16+ / Swift 6**。

```bash
# 运行全部 63 项单元与性能测试
swift test

# 本地编译并启动 Klipra.app
./scripts/build_app.sh && open build/Klipra.app

# 一键按平台打包 arm64 + x86_64 双架构 DMG / ZIP / SHA256 / Homebrew Cask
APP_VERSION=2.2.0 TARGET_ARCH=all ./scripts/package_release.sh

# 将已发布的 GitHub Release 同步到 Homebrew Tap
./scripts/sync_homebrew_tap.sh v2.2.0
```

推送版本标签（`git tag v2.2.0 && git push origin v2.2.0`）将由 [release.yml](.github/workflows/release.yml) 自动完成全量测试、双平台打包并发布 GitHub Release。

---

<div align="center">
  <br/>
  <sub>原生 Swift 匠心打造 · English · 简体中文 · 繁體中文 · 日本語 · <a href="LICENSE">Apache-2.0 开源协议</a></sub>
  <br/><br/>
</div>
