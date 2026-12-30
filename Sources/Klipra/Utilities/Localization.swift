import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en
    case ja

    var id: String { rawValue }

    /// Native display name shown in language pickers regardless of current UI locale.
    var nativeDisplayName: String {
        switch self {
        case .system: return "System / 跟随系统"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }

    /// Resolves `.system` into one of the concrete supported languages.
    var resolved: AppLanguage {
        guard self == .system else { return self }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if preferred.hasPrefix("zh-hant") || preferred.hasPrefix("zh-tw") || preferred.hasPrefix("zh-hk") || preferred.hasPrefix("zh-mo") {
            return .zhHant
        }
        if preferred.hasPrefix("zh") {
            return .zhHans
        }
        if preferred.hasPrefix("ja") {
            return .ja
        }
        return .en
    }
}

enum L10nKey: String, CaseIterable {
    // App & General
    case appName
    case all
    case pinned
    case allApps
    case filterByApp
    case sortRecent
    case sortMostUsed
    case active
    case paused
    case close
    case cancel
    case create
    case delete
    case copy
    case copied
    case paste
    case pastePlainText
    case quickPreview
    case pin
    case unpin
    case pinToTop
    case collections
    case newCollection
    case deleteCollection
    case settings
    case quit

    // Clip Types
    case typeText
    case typeLink
    case typeCode
    case typeColor
    case typeImage
    case typeScreenshot
    case typeSVG
    case typeFile

    // Relative time
    case justNow
    case secondsAgo
    case minutesAgo
    case hoursAgo
    case yesterday
    case daysAgo

    // Timeline UI
    case searchPlaceholder
    case emptyTimelineTitle
    case emptySearchTitle
    case emptyTimelineSubtitle
    case localFirstStatus
    case clipsCountFormat
    case charsCountFormat
    case moreFilesFormat
    case imageUnavailable
    case takeScreenshotTooltip
    case toggleNotchTooltip
    case pauseCaptureTooltip
    case resumeCaptureTooltip
    case languageTooltip

    // Key hints
    case hintNavigate
    case hintPaste
    case hintPlainText
    case hintPreview
    case hintPin
    case hintDelete
    case hintClose

    // Context Menu & Transforms
    case transformAndPaste
    case transformUppercase
    case transformLowercase
    case transformTrim
    case transformSingleLine
    case transformPrettyJSON
    case copyOCRText
    case rerunOCR
    case saveImageAs
    case openInBrowser
    case copyDomain
    case revealInFinder

    // Preview Overlay
    case addCustomTitlePlaceholder
    case recognizedTextOCR
    case colorFormats
    case svgRendered
    case svgSource
    case editText
    case saveChanges
    case reveal
    case fromAppFormat
    case collectionsLabel

    // New Collection Sheet
    case collectionNamePlaceholder
    case iconLabel
    case colorLabel

    // Notch Shelf
    case notchShelfTitle
    case notchTabRecent
    case notchTabVisuals
    case notchTabPinned
    case notchTimelineButton
    case notchDropAssets
    case notchReleaseToSave
    case notchEmptyTitle
    case notchEmptySubtitle

    // Menu Bar
    case quickFilterPlaceholder
    case visualTimeline
    case takeScreenshot
    case noRecentClips
    case settingsEllipsis
    case clearUnpinned

    // Settings Tabs
    case tabGeneral
    case tabNotchShelf
    case tabShortcuts
    case tabPrivacy
    case tabOCRStorage

    // Settings Content
    case sectionLanguage
    case appLanguageLabel
    case sectionHistoryBehavior
    case unpinnedHistoryLimit
    case limitUnlimited
    case clipsUnit
    case directPasteToggle
    case pastePlainByDefaultToggle
    case playSoundToggle
    case showInDockToggle
    case sectionAccessibility
    case accessibilityGrantedText
    case accessibilityMissingText
    case grantAccess
    case refresh

    case sectionMacBookNotch
    case enableNotchToggle
    case notchHoverExpandToggle
    case sectionHowItWorks
    case notchHowItWorksBody

    case sectionGlobalHotkeys
    case shortcutToggleTimeline
    case shortcutToggleNotch
    case shortcutTogglePasteQueue
    case shortcutPressKeys
    case shortcutConflictToast
    case shortcutResetSingleTooltip
    case shortcutDisabled
    case shortcutQuickPasteSlots
    case sectionInsideTimeline
    case shortcutNavigateCards
    case shortcutPasteSelected
    case shortcutPastePlainOCR
    case shortcutQuickPreview
    case shortcutFocusSearch
    case shortcutPinSelected
    case shortcutDeleteSelected

    case ignoreConcealedToggle
    case ignoredAppsTitle
    case bundleIDPlaceholder
    case add

    case sectionScreenshotsOCR
    case watchScreenshotsToggle
    case autoOCRToggle
    case watchedFolderLabel
    case sectionLocalStorage
    case storedClipsLabel
    case diskUsageLabel
    case revealDataFolder
    case exportBackup
    case importBackup
    case clearAll

    // Toasts
    case toastPaused
    case toastResumed
    case toastCopiedFallback
    case toastClearedUnpinned
    case toastClearedAll
    case toastOCRDone
    case toastOCRNoText
    case toastSavedImage
    case toastExportSuccess
    case toastImportSuccess
    case toastInvalidJSON

    // New Polish Features
    case newSnippet
    case newSnippetTitlePlaceholder
    case newSnippetContentPlaceholder
    case pinImmediately
    case saveSnippet
    case resetFilters
    case copyAsDataURI
    case showQRCode
    case scanWithPhone
    case launchAtLoginToggle
    case shortcutNewSnippet
    case shortcutJumpEdge
    case toastSnippetCreated

    // QR Code & Base64 Data URI Studio
    case copyQRImage
    case saveQRImage
    case qrCopiedToast
    case qrSavedToast
    case dataURITitle
    case dataURIFormatDataURI
    case dataURIFormatHTML
    case dataURIFormatCSS
    case dataURIFormatMarkdown
    case dataURIFormatRawBase64
    case copySelectedFormat
    case toastDataURICopied

    // Fine-Grained Craftsmanship
    case wcagContrast
    case shadePalette
    case fitToWindow
    case formatJSON
    case linesCountFormat
    case ocrMatchPrefix

    // Paste Queue, Undo Delete & Secret Masking
    case addToQueue
    case removeFromQueue
    case pasteQueueLabel
    case pasteNextQueue
    case queueRecordTooltip
    case clearQueue
    case undoDelete
    case secretBadge
    case revealSecret
    case hideSecret
    case maskSensitiveToggle
    case shortcutPasteQueue
    case shortcutUndoDelete
    case toastClipDeletedUndoHint
    case toastUndoRestored
    case toastAddedToQueue
    case toastRemovedFromQueue
    case toastQueueRecordingOn
    case toastQueueRecordingOff
    case toastQueueCleared
    case toastQueuePastedRemaining
    case toastQueueCompleted
    case toastQueueCopiedRemaining
    case toastQueueCopiedCompleted
    case toastQueueEmpty
    case queueRecordingBadge
    case queueCommandVHint
    case queueNeedAccessibilityHint

    // Floating Queue Widget
    case queueUpNext
    case queueReadyCommandV
    case queueSkipNext
    case queuePromoteFirst
    case queueReverseOrder
    case queueStartRecording
    case queueStopRecording
    case queueWidgetEmptyHint
    case queueOptionClickHint

    // Appearance, Density, Eyedropper, Edit Collection, Orphan Cleanup
    case appearanceLabel
    case appearanceSystem
    case appearanceLight
    case appearanceDark
    case cardDensityLabel
    case densityCompact
    case densityComfortable
    case densitySpacious
    case eyedropperTooltip
    case eyedropperSourceName
    case toastColorPicked
    case editCollection
    case toastAddedToCollection
    case pruneOrphanedCache
    case toastPrunedMedia
    case collectionsCountLabel
    case mediaClipsCountLabel
    case shortcutCycleTabs

    // Multi-Select Batch Actions & Smart Inspectors
    case selectedCountFormat
    case mergeAndPaste
    case addAllToQueue
    case pinAll
    case deleteSelected
    case toastMergedPasted
    case toastMergedCopied
    case toastBatchAddedToQueue
    case toastBatchPinned
    case toastBatchDeleted
    case copyCleanURL
    case queryParamsLabel
    case trackingParamTag
    case unixTimestampLabel
    case localTimeLabel
    case utcTimeLabel
    case shortcutSelectAll

    // Rounds 1-4: Transforms, JWT, Base64 Decode, Templates
    case transformTitleCase
    case transformCamelCase
    case transformSnakeCase
    case transformKebabCase
    case transformSortLines
    case transformDeduplicateLines
    case transformMinifyJSON
    case transformURLEncode
    case transformURLDecode
    case transformBase64Encode
    case transformBase64Decode
    case jwtInspectorTitle
    case jwtExpiredBadge
    case jwtValidBadge
    case jwtHeaderLabel
    case jwtPayloadLabel
    case base64DecodedTitle
    case templateBadge
    case templatePreviewTitle
    case insertVariableLabel
    case toastTransformFailed

    // Rounds 5-8: Secret Expiry, Image 1x/JPEG, Palette, Tags, Pin-First, Duplicate
    case secretExpireLabel
    case secretExpireNever
    case secretExpireMinutesFormat
    case pinToTopFirstToggle
    case copyRetina1x
    case copyJPEG
    case toastCopied1xImage
    case toastCopiedJPEGImage
    case dominantPaletteLabel
    case colorHarmonyLabel
    case tailwindApproxLabel
    case addTagPlaceholder
    case duplicateClip
    case toastClipDuplicated

    // Rounds 9-11: Search History, MenuBar Stats, Notch Search
    case recentSearchesLabel
    case clearSearchHistory
    case todayStatsFormat
    case notchSearchPlaceholder

    // Rounds 12-14: Queue Pause/AutoKey, Preview Markdown/Stats/Export, Cheat Sheet
    case queuePauseToggle
    case queueResumeToggle
    case queuePausedBadge
    case queueAfterPasteLabel
    case markdownRendered
    case markdownRaw
    case textStatsFormat
    case exportClipFile
    case toastClipExported
    case cheatSheetTitle
    case shortcutCheatSheet
    case shortcutCopyOnly
    case shortcutDuplicate
    case shortcutPageJump

    // Rounds 15-17: Insights Dashboard & Backup Errors
    case tabInsights
    case insightsTotalClips
    case insightsTotalReuses
    case insightsPinnedCount
    case insightsOCRIndexed
    case insightsTypeBreakdown
    case insightsTopApps
    case toastBackupFailed

    // Notch Shelf Enhanced Visuals & Animations
    case notchDroppedSaved
    case notchCopiedBadge
    case notchPastedBadge
    case notchFooterSwitch
    case notchFooterPaste
    case notchFooterPreview
    case notchFooterTab
    case notchDropHint
    case notchKeepOpenTooltip
    case notchKeepOpenActive
    case notchSearchAllTypes

    // Phase 2: 20-Round Deep Craftsmanship
    case searchSyntaxHintTooltip
    case extractEntitiesTitle
    case extractURLsFormat
    case extractEmailsFormat
    case extractColorsFormat
    case filterByThisAppFormat
    case queueCopyAllMerged
    case toastQueueMergedCopied
    case storageDiskUsageLabel
    case cleanOrphanCache
    case toastCacheCleanedFormat
    case toastCacheAlreadyClean
    case insightsLast7Days
    case contrastPreviewLabel
    case secureHTTPSBadge
    case insecureHTTPBadge
    case copyMarkdownImage
    case notchResetFilters

    // Phase 3: Deep Craftsmanship
    case transformStripMarkdown
    case transformEscapeJSON
    case transformUnescapeJSON
    case transformSlugify
    case cronScheduleTitle
    case ipAddressBadge
    case uuidBadge
    case rotateImage90
    case copyGrayscaleImage
    case toastCopiedRotatedImage
    case toastCopiedGrayscaleImage
    case exportMarkdownReport
    case toastMarkdownExported
    case resetDefaultShortcuts
    case toastShortcutsReset
    case imageMoreTools
    case transformReverseLines
    case transformNumberLines
    case transformRemoveEmptyLines
    case transformSHA256
    case mathResultTitle
    case curlRequestTitle
    case curlHeadersCountFormat
    case flipImageHorizontal
    case flipImageVertical
    case toastCopiedFlippedImage
    case removeDuplicateClips
    case toastDuplicatesMergedFormat
    case toastNoDuplicatesFound
    case svgDimensionsLabel
    case qrCorrectionLevelLabel
    case readingTimeFormat
    case shortcutCopyPlainOnly
    case shortcutResetFilters
    case shortcutPreviewSave
    case toastFiltersReset
    case notchVisualStyleLabel
    case notchStyleObsidian
    case notchStyleFrosted
    case notchStyleAurora
    case notchStyleMinimal
    case notchExternalDisplayLabel
    case notchExternalAutoHide
    case notchExternalBelowMenuBar
    case notchExternalBuiltInOnly
    case notchExternalTopEdge
    case notchTriggerModeLabel
    case notchTriggerHoverClick
    case notchTriggerHoverFast
    case notchTriggerClickOnly
    case notchDoubleClickPasteToggle
    case notchSwitchStyleMenu
    case notchPasteLatestAction
    case notchStyleTitanium
    case notchStyleCyberNeon
    case notchShelfSizeLabel
    case notchSizeCompact
    case notchSizeStandard
    case notchSizeSpacious
    case notchCollapseDelayLabel
    case notchDelayFast
    case notchDelayBalanced
    case notchDelayRelaxed
    case notchShowCapturePulseToggle
    case notchHideInFullScreenToggle
    case notchExternalAutoHideDesc
    case notchExternalBelowMenuBarDesc
    case notchExternalBuiltInOnlyDesc
    case notchExternalTopEdgeDesc
    case notchTestExpandButton
    case notchSwitchDisplayModeMenu
    case notchSwitchTriggerMenu
    case notchSwitchSizeMenu
    case notchPasteLatestPlainAction
    case notchClickToStashHint
    case notchQueueBarTitle
    case notchQueuePasteNext
    case notchPeekHint
    case notchStyleSwitchedFormat
    case notchCycleStyleTooltip
    case notchPausedIndicator
    case notchDropPanelPrompt
    case notchStyleSunsetGlow
    case notchStyleEmeraldGlass
    case notchAccentTintLabel
    case notchAccentDynamic
    case notchAccentIndigo
    case notchAccentRose
    case notchAccentEmerald
    case notchAccentAmber
    case notchAccentCyan
    case notchAccentMonochrome
    case notchCardStyleLabel
    case notchCardRichVisual
    case notchCardGlassMinimal
    case notchCardCompactList
    case notchAnimationStyleLabel
    case notchAnimSilky
    case notchAnimSnappy
    case notchAnimBouncy
    case notchAnimMinimal
    case notchWhisperStyleLabel
    case notchWhisperSubtleGlow
    case notchWhisperMinimalLine
    case notchWhisperPillDot
    case notchStyleDrawerTooltip
    case notchInlineInspectTitle
    case notchOpenInTimelineAction
    case notchSmartOpenURL
    case notchSmartCopyOCR
    case notchSmartCopyRGB
    case notchSmartRevealFinder
    case notchSmartPrettyJSON
    case notchSmartPlainPaste
    case notchEmptyTakeScreenshot
    case notchEmptyPickColor
    case notchEmptyPinLatest
    case notchModifierClickHint
    case notchModeSectionLabel
    case notchModeCarousel
    case notchModeCarouselDesc
    case notchModeCommandList
    case notchModeCommandListDesc
    case notchModeWingTabs
    case notchModeWingTabsDesc
    case notchDropStash
    case notchDropQueue
    case notchDropOCR
    case notchCopyOCR
    case notchWingScrollHint
    case tabAbout
    case aboutTagline
    case sectionSoftwareUpdate
    case autoCheckUpdatesToggle
    case checkForUpdatesButton
    case updateCheckingStatus
    case updateUpToDateStatus
    case updateAvailableFormat
    case updateInstallNowButton
    case updateViewOnGitHub
    case updateDownloadingFormat
    case updateInstallingStatus
    case updateHomebrewHint
    case aboutGitHubRepo
    case aboutReportIssue
    case aboutLicenseLabel
    case notchSwitchModeMenu
    case notchCycleModeTooltip
    case notchModeSwitchedFormat
    case notchAdvancedOptionsLabel
    case notchCommandSearchPlaceholder
    case notchGridDropHint
    case notchGridFooterNav
    case queueCollapseToPill
    case menuFile
    case menuEdit
    case menuWindow
    case menuHideAppFormat
    case menuHideOthers
    case menuShowAll
    case menuUndo
    case menuRedo
    case menuCut
    case menuSelectAll
    case menuMinimize
    case menuZoom
    case menuBringAllToFront
    case shortcutMultiSelect
}

enum L10n {
    static func string(_ key: L10nKey, language: AppLanguage) -> String {
        let resolved = language.resolved
        switch resolved {
        case .zhHans:
            return zhHans[key] ?? en[key] ?? key.rawValue
        case .zhHant:
            return zhHant[key] ?? zhHans[key] ?? en[key] ?? key.rawValue
        case .ja:
            return ja[key] ?? en[key] ?? key.rawValue
        case .en, .system:
            return en[key] ?? key.rawValue
        }
    }

    static func format(_ key: L10nKey, language: AppLanguage, _ args: CVarArg...) -> String {
        let template = string(key, language: language)
        return String(format: template, arguments: args)
    }

    // MARK: - English

    private static let en: [L10nKey: String] = [
        .appName: "Klipra",
        .all: "All",
        .pinned: "Pinned",
        .allApps: "All Apps",
        .filterByApp: "Filter by Source App",
        .sortRecent: "Most Recent",
        .sortMostUsed: "Most Used",
        .active: "Active",
        .paused: "Paused",
        .close: "Close",
        .cancel: "Cancel",
        .create: "Create",
        .delete: "Delete",
        .copy: "Copy",
        .copied: "Copied",
        .paste: "Paste",
        .pastePlainText: "Paste as Plain Text",
        .quickPreview: "Quick Preview",
        .pin: "Pin",
        .unpin: "Unpin",
        .pinToTop: "Pin to Top",
        .collections: "Collections",
        .newCollection: "New Collection",
        .deleteCollection: "Delete Collection",
        .settings: "Settings",
        .quit: "Quit",

        .typeText: "Text",
        .typeLink: "Links",
        .typeCode: "Code",
        .typeColor: "Colors",
        .typeImage: "Images",
        .typeScreenshot: "Screenshots",
        .typeSVG: "SVG",
        .typeFile: "Files",

        .justNow: "Just now",
        .secondsAgo: "%ds ago",
        .minutesAgo: "%dm ago",
        .hoursAgo: "%dh ago",
        .yesterday: "Yesterday",
        .daysAgo: "%dd ago",

        .searchPlaceholder: "Search clips, apps, colors, OCR...",
        .emptyTimelineTitle: "No clips in this view yet",
        .emptySearchTitle: "No matching clips for \"%@\"",
        .emptyTimelineSubtitle: "Copy text, links, colors, code, SVGs, files, or take a screenshot — Klipra captures it automatically.",
        .localFirstStatus: "Local-First • %d clips",
        .clipsCountFormat: "%d items",
        .charsCountFormat: "%d chars",
        .moreFilesFormat: "+%d more files",
        .imageUnavailable: "Image unavailable",
        .takeScreenshotTooltip: "Take Area Screenshot to Klipra",
        .toggleNotchTooltip: "Toggle Notch Shelf (⌃⌘N)",
        .pauseCaptureTooltip: "Pause Capture",
        .resumeCaptureTooltip: "Resume Capture",
        .languageTooltip: "Switch Language",

        .hintNavigate: "Navigate",
        .hintPaste: "Paste",
        .hintPlainText: "Plain Text",
        .hintPreview: "Preview",
        .hintPin: "Pin",
        .hintDelete: "Delete",
        .hintClose: "Close",

        .transformAndPaste: "Transform & Paste",
        .transformUppercase: "UPPERCASE",
        .transformLowercase: "lowercase",
        .transformTrim: "Trim Whitespace",
        .transformSingleLine: "Single Line (Remove Breaks)",
        .transformPrettyJSON: "Pretty Print JSON",
        .copyOCRText: "Copy OCR Text",
        .rerunOCR: "Re-run OCR",
        .saveImageAs: "Save Image As...",
        .openInBrowser: "Open in Browser",
        .copyDomain: "Copy Domain",
        .revealInFinder: "Reveal in Finder",

        .addCustomTitlePlaceholder: "Add custom title...",
        .recognizedTextOCR: "Recognized Text (OCR)",
        .colorFormats: "Color Formats",
        .svgRendered: "Rendered",
        .svgSource: "SVG Source",
        .editText: "Edit Text",
        .saveChanges: "Save Changes",
        .reveal: "Reveal",
        .fromAppFormat: "From %@",
        .collectionsLabel: "Collections:",

        .collectionNamePlaceholder: "Collection name (e.g. Brand Assets)",
        .iconLabel: "Icon",
        .colorLabel: "Color",

        .notchShelfTitle: "Klipra Shelf",
        .notchTabRecent: "Recent",
        .notchTabVisuals: "Visuals",
        .notchTabPinned: "Pinned",
        .notchTimelineButton: "Timeline",
        .notchDropAssets: "Drop Assets",
        .notchReleaseToSave: "Release to Save",
        .notchEmptyTitle: "No items in %@",
        .notchEmptySubtitle: "Copy anything or drop files into the notch",

        .quickFilterPlaceholder: "Quick filter...",
        .visualTimeline: "Visual Timeline",
        .takeScreenshot: "Capture Screenshot",
        .noRecentClips: "No recent clips",
        .settingsEllipsis: "Settings...",
        .clearUnpinned: "Clear Unpinned",

        .tabGeneral: "General",
        .tabNotchShelf: "Notch Shelf",
        .tabShortcuts: "Shortcuts",
        .tabPrivacy: "Privacy",
        .tabOCRStorage: "OCR & Storage",

        .sectionLanguage: "Language",
        .appLanguageLabel: "Interface Language",
        .sectionHistoryBehavior: "History & Behavior",
        .unpinnedHistoryLimit: "Unpinned History Limit",
        .limitUnlimited: "Unlimited",
        .clipsUnit: "%d clips",
        .directPasteToggle: "Direct Paste into Active App",
        .pastePlainByDefaultToggle: "Paste as Plain Text by Default",
        .playSoundToggle: "Play Subtle Sound on Capture",
        .showInDockToggle: "Show Icon in Dock",
        .sectionAccessibility: "Accessibility Permission (for Direct Paste)",
        .accessibilityGrantedText: "Direct paste permission granted",
        .accessibilityMissingText: "Grant Accessibility permission to auto-paste (⌘V)",
        .grantAccess: "Grant Access",
        .refresh: "Refresh",

        .sectionMacBookNotch: "MacBook Notch Shelf",
        .enableNotchToggle: "Enable Notch Shelf at Top Edge",
        .notchHoverExpandToggle: "Expand Shelf Automatically on Hover",
        .sectionHowItWorks: "How It Works",
        .notchHowItWorksBody: "Klipra's Notch Shelf anchors discreetly to the top-center display notch. Hover over the notch (or press ⌃⌘N) to inspect recent screenshots, colors, and clips, drag assets straight into other apps, or drop files into the notch to save them.",

        .sectionGlobalHotkeys: "Global Hotkeys",
        .shortcutToggleTimeline: "Open / Close Visual Timeline",
        .shortcutToggleNotch: "Expand / Collapse Notch Shelf",
        .shortcutTogglePasteQueue: "Toggle Paste Queue",
        .shortcutPressKeys: "Press shortcut…",
        .shortcutConflictToast: "Shortcut already used by another global action",
        .shortcutResetSingleTooltip: "Reset to default",
        .shortcutDisabled: "Disabled",
        .shortcutQuickPasteSlots: "Instant Paste 1st – 9th Recent Clip",
        .sectionInsideTimeline: "Inside Timeline",
        .shortcutNavigateCards: "Navigate Cards",
        .shortcutPasteSelected: "Paste Selected Clip",
        .shortcutPastePlainOCR: "Paste as Plain Text / OCR Text",
        .shortcutQuickPreview: "Quick Preview Inspector",
        .shortcutFocusSearch: "Focus Search Field",
        .shortcutPinSelected: "Pin / Unpin Selected Clip",
        .shortcutDeleteSelected: "Delete Selected Clip",

        .ignoreConcealedToggle: "Automatically Ignore Concealed Passwords & Transient Clips",
        .ignoredAppsTitle: "Ignored Applications (Bundle Identifiers)",
        .bundleIDPlaceholder: "e.g. com.apple.keychainaccess",
        .add: "Add",

        .sectionScreenshotsOCR: "Screenshots & Vision OCR",
        .watchScreenshotsToggle: "Watch macOS Screenshot Folder Automatically",
        .autoOCRToggle: "Extract Searchable Text from Images & Screenshots (On-Device OCR)",
        .watchedFolderLabel: "Watched Folder",
        .sectionLocalStorage: "Local-First Storage",
        .storedClipsLabel: "Stored Clips",
        .diskUsageLabel: "Disk Usage",
        .revealDataFolder: "Reveal Data Folder",
        .exportBackup: "Export JSON...",
        .importBackup: "Import JSON...",
        .clearAll: "Clear All",

        .toastPaused: "Clipboard monitoring paused",
        .toastResumed: "Clipboard monitoring resumed",
        .toastCopiedFallback: "Copied to clipboard (⌘V to paste)",
        .toastClearedUnpinned: "Cleared unpinned history",
        .toastClearedAll: "Cleared all clipboard history",
        .toastOCRDone: "OCR text updated",
        .toastOCRNoText: "No text detected in image",
        .toastSavedImage: "Image saved",
        .toastExportSuccess: "Exported %d clips",
        .toastImportSuccess: "Imported %d clips",
        .toastInvalidJSON: "Content is not valid JSON",

        .newSnippet: "New Snippet",
        .newSnippetTitlePlaceholder: "Title (optional)",
        .newSnippetContentPlaceholder: "Type or paste text, code, URL, #color, or SVG...",
        .pinImmediately: "Pin immediately",
        .saveSnippet: "Save",
        .resetFilters: "Reset Filters",
        .copyAsDataURI: "Copy as Base64 Data URI",
        .showQRCode: "QR Code",
        .scanWithPhone: "Scan with your phone",
        .launchAtLoginToggle: "Launch Klipra at Login",
        .shortcutNewSnippet: "Create New Snippet",
        .shortcutJumpEdge: "Jump to First / Last Card",
        .toastSnippetCreated: "Snippet saved",

        .copyQRImage: "Copy QR Image",
        .saveQRImage: "Save PNG",
        .qrCopiedToast: "QR code image copied",
        .qrSavedToast: "QR code PNG saved",
        .dataURITitle: "Base64 / Data URI",
        .dataURIFormatDataURI: "Data URI",
        .dataURIFormatHTML: "HTML <img> Tag",
        .dataURIFormatCSS: "CSS background-image",
        .dataURIFormatMarkdown: "Markdown Image",
        .dataURIFormatRawBase64: "Raw Base64",
        .copySelectedFormat: "Copy %@",
        .toastDataURICopied: "Copied %@ (%@)",

        .wcagContrast: "WCAG Contrast",
        .shadePalette: "Tints & Shades (Click to copy)",
        .fitToWindow: "Fit",
        .formatJSON: "Format JSON",
        .linesCountFormat: "%d lines",
        .ocrMatchPrefix: "OCR Match",

        .addToQueue: "Add to Paste Queue",
        .removeFromQueue: "Remove from Queue",
        .pasteQueueLabel: "Queue: %d",
        .pasteNextQueue: "Paste Next",
        .queueRecordTooltip: "Queue Recording Mode (Auto-append new copies)",
        .clearQueue: "Clear Queue",
        .undoDelete: "Undo Delete",
        .secretBadge: "Secret",
        .revealSecret: "Reveal",
        .hideSecret: "Hide",
        .maskSensitiveToggle: "Mask API Keys, JWTs & Private Keys on Cards",
        .shortcutPasteQueue: "Paste Next from Paste Queue",
        .shortcutUndoDelete: "Undo Last Delete",
        .toastClipDeletedUndoHint: "Deleted (⌘Z to undo)",
        .toastUndoRestored: "Restored deleted clip",
        .toastAddedToQueue: "Added to paste queue (#%d)",
        .toastRemovedFromQueue: "Removed from paste queue",
        .toastQueueRecordingOn: "Queue recording ON — copy items, then press ⌘V in order",
        .toastQueueRecordingOff: "Queue recording OFF",
        .toastQueueCleared: "Paste queue cleared",
        .toastQueuePastedRemaining: "Pasted from queue — next ready for ⌘V (%d left)",
        .toastQueueCompleted: "Paste queue completed!",
        .toastQueueCopiedRemaining: "Copied next in queue — press ⌘V (%d remaining)",
        .toastQueueCopiedCompleted: "Copied last item in queue — press ⌘V",
        .toastQueueEmpty: "Paste queue is empty",
        .queueRecordingBadge: "Recording",
        .queueCommandVHint: "Press ⌘V anywhere to paste items in order",
        .queueNeedAccessibilityHint: "Grant Accessibility permission to auto-advance on ⌘V",

        .queueUpNext: "UP NEXT",
        .queueReadyCommandV: "Ready for ⌘V",
        .queueSkipNext: "Skip",
        .queuePromoteFirst: "Move to Top",
        .queueReverseOrder: "Reverse Order",
        .queueStartRecording: "Start Queue",
        .queueStopRecording: "Pause Rec",
        .queueWidgetEmptyHint: "Copy items in any app — they will queue here in order.",
        .queueOptionClickHint: "⌥Click cards to add/remove",

        .appearanceLabel: "Appearance",
        .appearanceSystem: "System",
        .appearanceLight: "Light",
        .appearanceDark: "Dark",
        .cardDensityLabel: "Card Size",
        .densityCompact: "Compact",
        .densityComfortable: "Comfortable",
        .densitySpacious: "Spacious",
        .eyedropperTooltip: "Pick Color from Screen",
        .eyedropperSourceName: "Color Picker",
        .toastColorPicked: "Picked color %@ (copied)",
        .editCollection: "Edit Collection",
        .toastAddedToCollection: "Added to \"%@\"",
        .pruneOrphanedCache: "Clean Unused Cache",
        .toastPrunedMedia: "Cleaned %d unused cache files",
        .collectionsCountLabel: "Collections",
        .mediaClipsCountLabel: "Images & Screenshots",
        .shortcutCycleTabs: "Switch Filter Tabs",

        .selectedCountFormat: "%d selected",
        .mergeAndPaste: "Merge & Paste",
        .addAllToQueue: "Queue All",
        .pinAll: "Pin All",
        .deleteSelected: "Delete",
        .toastMergedPasted: "Merged & pasted %d clips",
        .toastMergedCopied: "Merged & copied %d clips (⌘V to paste)",
        .toastBatchAddedToQueue: "Added %d clips to paste queue",
        .toastBatchPinned: "Pinned %d clips",
        .toastBatchDeleted: "Deleted %d clips (⌘Z to undo)",
        .copyCleanURL: "Copy Clean URL",
        .queryParamsLabel: "Query Parameters",
        .trackingParamTag: "Tracking",
        .unixTimestampLabel: "Unix Timestamp",
        .localTimeLabel: "Local",
        .utcTimeLabel: "UTC",
        .shortcutSelectAll: "Select All Cards (Batch Mode)",

        .transformTitleCase: "Title Case",
        .transformCamelCase: "camelCase",
        .transformSnakeCase: "snake_case",
        .transformKebabCase: "kebab-case",
        .transformSortLines: "Sort Lines (A→Z)",
        .transformDeduplicateLines: "Remove Duplicate Lines",
        .transformMinifyJSON: "Minify JSON",
        .transformURLEncode: "URL Encode",
        .transformURLDecode: "URL Decode",
        .transformBase64Encode: "Base64 Encode",
        .transformBase64Decode: "Base64 Decode",
        .jwtInspectorTitle: "JWT Token Decoded",
        .jwtExpiredBadge: "Expired",
        .jwtValidBadge: "Valid",
        .jwtHeaderLabel: "Header",
        .jwtPayloadLabel: "Payload",
        .base64DecodedTitle: "Base64 Decoded",
        .templateBadge: "Template",
        .templatePreviewTitle: "Dynamic Template Output",
        .insertVariableLabel: "Variables:",
        .toastTransformFailed: "Cannot apply this transform to current content",

        .secretExpireLabel: "Auto-Expire Unpinned Secrets",
        .secretExpireNever: "Never",
        .secretExpireMinutesFormat: "%d min",
        .pinToTopFirstToggle: "Keep Pinned Clips First in Timeline",
        .copyRetina1x: "Copy 1× (50%)",
        .copyJPEG: "Copy JPEG",
        .toastCopied1xImage: "Copied 1× scaled image (%d×%d)",
        .toastCopiedJPEGImage: "Copied compressed JPEG (%@)",
        .dominantPaletteLabel: "Extracted Palette",
        .colorHarmonyLabel: "Color Harmony",
        .tailwindApproxLabel: "Tailwind",
        .addTagPlaceholder: "+ #tag",
        .duplicateClip: "Duplicate Clip",
        .toastClipDuplicated: "Clip duplicated",

        .recentSearchesLabel: "Recent Searches",
        .clearSearchHistory: "Clear History",
        .todayStatsFormat: "Today: %d clips",
        .notchSearchPlaceholder: "Filter shelf...",

        .queuePauseToggle: "Pause ⌘V",
        .queueResumeToggle: "Resume ⌘V",
        .queuePausedBadge: "Paused",
        .queueAfterPasteLabel: "After Paste:",
        .markdownRendered: "Markdown",
        .markdownRaw: "Raw",
        .textStatsFormat: "%d chars • %d words • %d lines • %@",
        .exportClipFile: "Export File...",
        .toastClipExported: "File exported",
        .cheatSheetTitle: "Keyboard Shortcuts",
        .shortcutCheatSheet: "Shortcut Cheat Sheet",
        .shortcutCopyOnly: "Copy Without Closing",
        .shortcutDuplicate: "Duplicate Selected Clip",
        .shortcutPageJump: "Jump 4 Cards Left / Right",

        .tabInsights: "Insights",
        .insightsTotalClips: "Total Clips",
        .insightsTotalReuses: "Total Copies",
        .insightsPinnedCount: "Pinned",
        .insightsOCRIndexed: "OCR Indexed",
        .insightsTypeBreakdown: "Content Breakdown",
        .insightsTopApps: "Top Source Apps",
        .toastBackupFailed: "Backup operation failed",

        .notchDroppedSaved: "Saved!",
        .notchCopiedBadge: "Captured",
        .notchPastedBadge: "Pasted",
        .notchFooterSwitch: "Switch",
        .notchFooterPaste: "Paste",
        .notchFooterPreview: "Preview",
        .notchFooterTab: "Tab",
        .notchDropHint: "Files, images, text",
        .notchKeepOpenTooltip: "Keep Shelf Open (L)",
        .notchKeepOpenActive: "Pinned Open",
        .notchSearchAllTypes: "All",

        .searchSyntaxHintTooltip: "Search Syntax",
        .extractEntitiesTitle: "Extract",
        .extractURLsFormat: "Copy %d URLs",
        .extractEmailsFormat: "Copy %d Emails",
        .extractColorsFormat: "Copy %d Colors",
        .filterByThisAppFormat: "Filter by %@",
        .queueCopyAllMerged: "Merge & Copy Remaining",
        .toastQueueMergedCopied: "Copied %d queued items",
        .storageDiskUsageLabel: "Disk Usage",
        .cleanOrphanCache: "Clean Cache",
        .toastCacheCleanedFormat: "Cleaned %d orphaned files",
        .toastCacheAlreadyClean: "Storage cache is already clean",
        .insightsLast7Days: "Last 7 Days Activity",
        .contrastPreviewLabel: "Contrast Preview",
        .secureHTTPSBadge: "HTTPS Secure",
        .insecureHTTPBadge: "HTTP",
        .copyMarkdownImage: "Copy Markdown",
        .notchResetFilters: "Reset Filters",

        .transformStripMarkdown: "Strip Markdown",
        .transformEscapeJSON: "JSON Escape",
        .transformUnescapeJSON: "JSON Unescape",
        .transformSlugify: "URL Slug (slugify)",
        .cronScheduleTitle: "Cron Schedule",
        .ipAddressBadge: "IP Address",
        .uuidBadge: "UUID",
        .rotateImage90: "Copy Rotated 90°",
        .copyGrayscaleImage: "Copy Grayscale",
        .toastCopiedRotatedImage: "Copied 90° rotated image",
        .toastCopiedGrayscaleImage: "Copied grayscale image",
        .exportMarkdownReport: "Export Markdown...",
        .toastMarkdownExported: "Exported %d clips to Markdown",
        .resetDefaultShortcuts: "Reset to Defaults",
        .toastShortcutsReset: "Shortcuts reset to defaults",
        .imageMoreTools: "Image Tools",
        .transformReverseLines: "Reverse Lines",
        .transformNumberLines: "Number Lines",
        .transformRemoveEmptyLines: "Remove Empty Lines",
        .transformSHA256: "SHA-256 Hash",
        .mathResultTitle: "Calculated Result",
        .curlRequestTitle: "cURL Request",
        .curlHeadersCountFormat: "%d headers",
        .flipImageHorizontal: "Flip Horizontal",
        .flipImageVertical: "Flip Vertical",
        .toastCopiedFlippedImage: "Copied flipped image",
        .removeDuplicateClips: "Merge Duplicate Clips",
        .toastDuplicatesMergedFormat: "Merged %d duplicate clips",
        .toastNoDuplicatesFound: "No duplicate clips found",
        .svgDimensionsLabel: "Vector Size",
        .qrCorrectionLevelLabel: "ECC",
        .readingTimeFormat: "~%d min read",
        .shortcutCopyPlainOnly: "Copy as Plain Text / OCR",
        .shortcutResetFilters: "Reset All Filters",
        .shortcutPreviewSave: "Save / Export Preview",
        .toastFiltersReset: "All filters cleared",
        .notchVisualStyleLabel: "Visual Style",
        .notchStyleObsidian: "Obsidian",
        .notchStyleFrosted: "Frosted Glass",
        .notchStyleAurora: "Aurora Neon",
        .notchStyleMinimal: "Minimal Matte",
        .notchExternalDisplayLabel: "External Display",
        .notchExternalAutoHide: "Auto-Hide Top Edge (Non-Blocking)",
        .notchExternalBelowMenuBar: "Float Below Menu Bar",
        .notchExternalBuiltInOnly: "Built-In Notch Screen Only",
        .notchExternalTopEdge: "Flush Top Pill (All Screens)",
        .notchTriggerModeLabel: "Trigger Mode",
        .notchTriggerHoverClick: "Hover + Click",
        .notchTriggerHoverFast: "Instant Hover",
        .notchTriggerClickOnly: "Click / Hotkey Only",
        .notchDoubleClickPasteToggle: "Double-click collapsed pill to paste latest clip",
        .notchSwitchStyleMenu: "Notch Style",
        .notchPasteLatestAction: "Paste Latest Clip",
        .notchStyleTitanium: "Titanium",
        .notchStyleCyberNeon: "Cyber Neon",
        .notchShelfSizeLabel: "Shelf Size",
        .notchSizeCompact: "Compact",
        .notchSizeStandard: "Standard",
        .notchSizeSpacious: "Spacious",
        .notchCollapseDelayLabel: "Auto-Collapse Speed",
        .notchDelayFast: "Fast (0.28s)",
        .notchDelayBalanced: "Balanced (0.45s)",
        .notchDelayRelaxed: "Relaxed (0.85s)",
        .notchShowCapturePulseToggle: "Show live capture pulse in Notch",
        .notchHideInFullScreenToggle: "Auto-hide in full-screen apps & videos",
        .notchExternalAutoHideDesc: "Ultra-slim 3.5pt top-edge glow bar; menu bar clicks pass through 100%.",
        .notchExternalBelowMenuBarDesc: "Floats cleanly beneath the menu bar as a full-rounded Dynamic Island.",
        .notchExternalBuiltInOnlyDesc: "Stays exclusively on MacBook screens with a physical camera notch.",
        .notchExternalTopEdgeDesc: "Shows the classic top-centered pill across every connected display.",
        .notchTestExpandButton: "Test Expand Notch",
        .notchSwitchDisplayModeMenu: "External Display Mode",
        .notchSwitchTriggerMenu: "Trigger Mode",
        .notchSwitchSizeMenu: "Shelf Size",
        .notchPasteLatestPlainAction: "Paste Latest as Plain Text",
        .notchClickToStashHint: "Drop or click to stash",
        .notchQueueBarTitle: "Paste Queue",
        .notchQueuePasteNext: "Paste Next",
        .notchPeekHint: "Click to paste",
        .notchStyleSwitchedFormat: "Notch Style: %@",
        .notchCycleStyleTooltip: "Switch Notch Style (⌘S)",
        .notchPausedIndicator: "Paused",
        .notchDropPanelPrompt: "Add to Klipra Shelf",
        .notchStyleSunsetGlow: "Sunset Glow",
        .notchStyleEmeraldGlass: "Emerald Glass",
        .notchAccentTintLabel: "Accent Glow",
        .notchAccentDynamic: "Dynamic",
        .notchAccentIndigo: "Indigo",
        .notchAccentRose: "Rose",
        .notchAccentEmerald: "Emerald",
        .notchAccentAmber: "Amber",
        .notchAccentCyan: "Cyan",
        .notchAccentMonochrome: "Mono",
        .notchCardStyleLabel: "Card Style",
        .notchCardRichVisual: "Rich Visual",
        .notchCardGlassMinimal: "Glass Minimal",
        .notchCardCompactList: "Compact Deck",
        .notchAnimationStyleLabel: "Motion Physics",
        .notchAnimSilky: "Liquid Native",
        .notchAnimSnappy: "Snappy",
        .notchAnimBouncy: "Bouncy",
        .notchAnimMinimal: "Crisp Linear",
        .notchWhisperStyleLabel: "External Handle Style",
        .notchWhisperSubtleGlow: "Glow Bar",
        .notchWhisperMinimalLine: "Hairline",
        .notchWhisperPillDot: "Constellation",
        .notchStyleDrawerTooltip: "Customize Notch Style (⌘S cycle)",
        .notchInlineInspectTitle: "Quick Inspect",
        .notchOpenInTimelineAction: "Full Preview",
        .notchSmartOpenURL: "Open URL",
        .notchSmartCopyOCR: "Copy OCR",
        .notchSmartCopyRGB: "Copy RGB",
        .notchSmartRevealFinder: "Reveal",
        .notchSmartPrettyJSON: "Pretty JSON",
        .notchSmartPlainPaste: "Plain Paste",
        .notchEmptyTakeScreenshot: "Screenshot",
        .notchEmptyPickColor: "Pick Color",
        .notchEmptyPinLatest: "Pin Latest",
        .notchModifierClickHint: "⇧Click Plain · ⌘Click Copy · ⌥Click Queue",
        .notchModeSectionLabel: "Form & Interaction Mode",
        .notchModeCarousel: "Filmstrip Tray",
        .notchModeCarouselDesc: "Drop & stash slot with horizontal visual media strip",
        .notchModeCommandList: "Split Inspector",
        .notchModeCommandListDesc: "Left search list + right live preview (Raycast style)",
        .notchModeWingTabs: "Wing Tabs",
        .notchModeWingTabsDesc: "Ultra-slim zero-occlusion strip with crown scroll",
        .notchDropStash: "Stash",
        .notchDropQueue: "Add to Queue",
        .notchDropOCR: "Extract OCR",
        .notchCopyOCR: "Copy OCR",
        .notchWingScrollHint: "Scroll / ←→",
        .tabAbout: "About",
        .aboutTagline: "Native local-first macOS visual clipboard, Dynamic Island Notch Shelf & paste queue",
        .sectionSoftwareUpdate: "Software Update",
        .autoCheckUpdatesToggle: "Automatically check for updates",
        .checkForUpdatesButton: "Check for Updates",
        .updateCheckingStatus: "Checking for updates…",
        .updateUpToDateStatus: "You’re up to date",
        .updateAvailableFormat: "New version v%@ is available",
        .updateInstallNowButton: "Download & Install",
        .updateViewOnGitHub: "View Release",
        .updateDownloadingFormat: "Downloading update… %d%%",
        .updateInstallingStatus: "Installing update & relaunching…",
        .updateHomebrewHint: "Homebrew Upgrade",
        .aboutGitHubRepo: "GitHub",
        .aboutReportIssue: "Issues",
        .aboutLicenseLabel: "Apache-2.0 License",
        .notchSwitchModeMenu: "Notch Form Mode",
        .notchCycleModeTooltip: "Switch Notch Form Mode",
        .notchModeSwitchedFormat: "Mode: %@",
        .notchAdvancedOptionsLabel: "Advanced Options",
        .notchCommandSearchPlaceholder: "Type to filter clips...",
        .notchGridDropHint: "Drop files or click to stash",
        .notchGridFooterNav: "2D Navigate",
        .queueCollapseToPill: "Collapse to Pill",
        .menuFile: "File",
        .menuEdit: "Edit",
        .menuWindow: "Window",
        .menuHideAppFormat: "Hide %@",
        .menuHideOthers: "Hide Others",
        .menuShowAll: "Show All",
        .menuUndo: "Undo",
        .menuRedo: "Redo",
        .menuCut: "Cut",
        .menuSelectAll: "Select All",
        .menuMinimize: "Minimize",
        .menuZoom: "Zoom",
        .menuBringAllToFront: "Bring All to Front",
        .shortcutMultiSelect: "Multi-Select Cards"
    ]

    // MARK: - Simplified Chinese (简体中文)

    private static let zhHans: [L10nKey: String] = [
        .appName: "Klipra",
        .all: "全部",
        .pinned: "已置顶",
        .allApps: "全部应用",
        .filterByApp: "按来源应用筛选",
        .sortRecent: "最近复制",
        .sortMostUsed: "最常使用",
        .active: "监听中",
        .paused: "已暂停",
        .close: "关闭",
        .cancel: "取消",
        .create: "创建",
        .delete: "删除",
        .copy: "复制",
        .copied: "已复制",
        .paste: "粘贴",
        .pastePlainText: "粘贴为纯文本",
        .quickPreview: "快速预览",
        .pin: "置顶",
        .unpin: "取消置顶",
        .pinToTop: "置顶条目",
        .collections: "合集",
        .newCollection: "新建合集",
        .deleteCollection: "删除合集",
        .settings: "偏好设置",
        .quit: "退出",

        .typeText: "文本",
        .typeLink: "链接",
        .typeCode: "代码",
        .typeColor: "颜色",
        .typeImage: "图片",
        .typeScreenshot: "截图",
        .typeSVG: "SVG",
        .typeFile: "文件",

        .justNow: "刚刚",
        .secondsAgo: "%d秒前",
        .minutesAgo: "%d分钟前",
        .hoursAgo: "%d小时前",
        .yesterday: "昨天",
        .daysAgo: "%d天前",

        .searchPlaceholder: "搜索内容、应用、颜色、截图 OCR...",
        .emptyTimelineTitle: "当前分类下暂无剪贴板记录",
        .emptySearchTitle: "未找到与 “%@” 匹配的记录",
        .emptyTimelineSubtitle: "复制文本、链接、色值、代码、SVG、文件或截屏，Klipra 会自动为你收录。",
        .localFirstStatus: "本地优先 • 共 %d 条记录",
        .clipsCountFormat: "%d 条记录",
        .charsCountFormat: "%d 字符",
        .moreFilesFormat: "等共 %d 个额外文件",
        .imageUnavailable: "图片不可用",
        .takeScreenshotTooltip: "框选截屏并收入 Klipra",
        .toggleNotchTooltip: "展开/收起刘海架 (⌃⌘N)",
        .pauseCaptureTooltip: "暂停剪贴板监听",
        .resumeCaptureTooltip: "恢复剪贴板监听",
        .languageTooltip: "切换界面语言",

        .hintNavigate: "切换",
        .hintPaste: "粘贴",
        .hintPlainText: "纯文本",
        .hintPreview: "预览",
        .hintPin: "置顶",
        .hintDelete: "删除",
        .hintClose: "关闭",

        .transformAndPaste: "文本转换并粘贴",
        .transformUppercase: "全部大写 (UPPERCASE)",
        .transformLowercase: "全部小写 (lowercase)",
        .transformTrim: "去除首尾空白",
        .transformSingleLine: "合并为单行",
        .transformPrettyJSON: "格式化 JSON",
        .copyOCRText: "复制 OCR 识别文字",
        .rerunOCR: "重新识别 OCR",
        .saveImageAs: "另存图片为...",
        .openInBrowser: "在浏览器中打开",
        .copyDomain: "仅复制域名",
        .revealInFinder: "在访达中显示",

        .addCustomTitlePlaceholder: "添加自定义标题...",
        .recognizedTextOCR: "识别到的文字 (OCR)",
        .colorFormats: "颜色格式",
        .svgRendered: "渲染预览",
        .svgSource: "SVG 源码",
        .editText: "编辑文本",
        .saveChanges: "保存修改",
        .reveal: "显示",
        .fromAppFormat: "来自 %@",
        .collectionsLabel: "所属合集：",

        .collectionNamePlaceholder: "合集名称（如：品牌色卡、常用代码）",
        .iconLabel: "图标",
        .colorLabel: "主题色",

        .notchShelfTitle: "Klipra 刘海架",
        .notchTabRecent: "最近",
        .notchTabVisuals: "视觉素材",
        .notchTabPinned: "已置顶",
        .notchTimelineButton: "时间线",
        .notchDropAssets: "拖入素材",
        .notchReleaseToSave: "松手立即收录",
        .notchEmptyTitle: "“%@” 中暂无内容",
        .notchEmptySubtitle: "复制任意内容或直接将文件拖入刘海",

        .quickFilterPlaceholder: "快速筛选...",
        .visualTimeline: "打开视觉时间线",
        .takeScreenshot: "区域截屏",
        .noRecentClips: "暂无最近记录",
        .settingsEllipsis: "偏好设置...",
        .clearUnpinned: "清空未置顶",

        .tabGeneral: "通用",
        .tabNotchShelf: "刘海架",
        .tabShortcuts: "快捷键",
        .tabPrivacy: "隐私",
        .tabOCRStorage: "OCR 与存储",

        .sectionLanguage: "多语言",
        .appLanguageLabel: "界面语言",
        .sectionHistoryBehavior: "历史与行为",
        .unpinnedHistoryLimit: "未置顶历史上限",
        .limitUnlimited: "无限制",
        .clipsUnit: "%d 条",
        .directPasteToggle: "选中后直接粘贴到当前应用",
        .pastePlainByDefaultToggle: "默认以纯文本粘贴",
        .playSoundToggle: "捕获新剪贴内容时播放提示音",
        .showInDockToggle: "在程序坞 (Dock) 显示图标",
        .sectionAccessibility: "辅助功能权限（用于自动粘贴）",
        .accessibilityGrantedText: "已获得自动粘贴权限",
        .accessibilityMissingText: "请授予辅助功能权限以启用一键自动粘贴 (⌘V)",
        .grantAccess: "前往授权",
        .refresh: "刷新状态",

        .sectionMacBookNotch: "MacBook 刘海架",
        .enableNotchToggle: "在屏幕顶部启用刘海架",
        .notchHoverExpandToggle: "鼠标悬停刘海时自动展开",
        .sectionHowItWorks: "使用说明",
        .notchHowItWorksBody: "Klipra 刘海架贴合屏幕顶部中央区域。将鼠标移至刘海（或按下 ⌃⌘N）即可随时查看最近的截图、色卡与剪贴条目，支持直接拖出到其他应用，也可将文件拖入刘海暂存。",

        .sectionGlobalHotkeys: "全局快捷键",
        .shortcutToggleTimeline: "呼出 / 隐藏视觉时间线",
        .shortcutToggleNotch: "展开 / 收起刘海架",
        .shortcutTogglePasteQueue: "开启 / 关闭粘贴队列",
        .shortcutPressKeys: "按下快捷键…",
        .shortcutConflictToast: "该快捷键已被其他全局操作占用",
        .shortcutResetSingleTooltip: "恢复默认",
        .shortcutDisabled: "已关闭",
        .shortcutQuickPasteSlots: "直接粘贴最近第 1 – 9 条记录",
        .sectionInsideTimeline: "时间线内快捷键",
        .shortcutNavigateCards: "左右切换卡片",
        .shortcutPasteSelected: "粘贴选中卡片",
        .shortcutPastePlainOCR: "粘贴为纯文本 / 截图 OCR 文字",
        .shortcutQuickPreview: "打开 / 关闭快速预览",
        .shortcutFocusSearch: "聚焦搜索框",
        .shortcutPinSelected: "置顶 / 取消置顶选中卡片",
        .shortcutDeleteSelected: "删除选中卡片",

        .ignoreConcealedToggle: "自动忽略密码管理器及临时隐私剪贴内容",
        .ignoredAppsTitle: "忽略的应用列表 (Bundle ID)",
        .bundleIDPlaceholder: "例如 com.apple.keychainaccess",
        .add: "添加",

        .sectionScreenshotsOCR: "截图与本地 Vision OCR",
        .watchScreenshotsToggle: "自动监听 macOS 截图文件夹",
        .autoOCRToggle: "自动提取图片与截图中的文字（纯本地 OCR，支持中英日）",
        .watchedFolderLabel: "当前监听目录",
        .sectionLocalStorage: "本地优先存储",
        .storedClipsLabel: "已存储条目",
        .diskUsageLabel: "磁盘占用",
        .revealDataFolder: "打开数据目录",
        .exportBackup: "导出备份...",
        .importBackup: "导入备份...",
        .clearAll: "清空全部",

        .toastPaused: "已暂停剪贴板监听",
        .toastResumed: "已恢复剪贴板监听",
        .toastCopiedFallback: "已复制到剪贴板（按 ⌘V 粘贴）",
        .toastClearedUnpinned: "已清空未置顶的历史记录",
        .toastClearedAll: "已清空全部剪贴板历史",
        .toastOCRDone: "OCR 文字识别已完成",
        .toastOCRNoText: "未在图片中识别到文字",
        .toastSavedImage: "图片已保存",
        .toastExportSuccess: "已成功导出 %d 条记录",
        .toastImportSuccess: "已成功导入 %d 条记录",
        .toastInvalidJSON: "当前内容不是有效的 JSON",

        .newSnippet: "新建片段",
        .newSnippetTitlePlaceholder: "标题（可选）",
        .newSnippetContentPlaceholder: "输入或粘贴文本、代码、链接、色值 (#HEX) 或 SVG...",
        .pinImmediately: "保存后立即置顶",
        .saveSnippet: "保存",
        .resetFilters: "重置筛选",
        .copyAsDataURI: "复制为 Base64 Data URI",
        .showQRCode: "二维码",
        .scanWithPhone: "使用手机扫码获取",
        .launchAtLoginToggle: "登录 Mac 时自动启动 Klipra",
        .shortcutNewSnippet: "新建自定义片段",
        .shortcutJumpEdge: "跳至首张 / 末张卡片",
        .toastSnippetCreated: "片段已保存",

        .copyQRImage: "复制二维码图片",
        .saveQRImage: "保存 PNG",
        .qrCopiedToast: "二维码图片已复制到剪贴板",
        .qrSavedToast: "二维码图片已保存",
        .dataURITitle: "Base64 / Data URI",
        .dataURIFormatDataURI: "Data URI",
        .dataURIFormatHTML: "HTML <img> 标签",
        .dataURIFormatCSS: "CSS 背景图",
        .dataURIFormatMarkdown: "Markdown 图片",
        .dataURIFormatRawBase64: "纯 Base64 字符串",
        .copySelectedFormat: "复制 %@",
        .toastDataURICopied: "已复制 %@（%@）",

        .wcagContrast: "WCAG 对比度",
        .shadePalette: "明暗色阶（点击复制 HEX）",
        .fitToWindow: "适应",
        .formatJSON: "格式化 JSON",
        .linesCountFormat: "%d 行",
        .ocrMatchPrefix: "OCR 命中",

        .addToQueue: "加入粘贴队列",
        .removeFromQueue: "移出粘贴队列",
        .pasteQueueLabel: "粘贴队列：%d 条",
        .pasteNextQueue: "粘贴下一条",
        .queueRecordTooltip: "队列录制模式（新复制内容自动按序入队）",
        .clearQueue: "清空队列",
        .undoDelete: "撤销删除",
        .secretBadge: "敏感密钥",
        .revealSecret: "显示明文",
        .hideSecret: "隐藏脱敏",
        .maskSensitiveToggle: "卡片自动脱敏隐藏 API Key、JWT 与私钥",
        .shortcutPasteQueue: "顺序粘贴队列中的下一条",
        .shortcutUndoDelete: "撤销最近删除",
        .toastClipDeletedUndoHint: "已删除（按 ⌘Z 可撤销）",
        .toastUndoRestored: "已恢复刚才删除的记录",
        .toastAddedToQueue: "已加入粘贴队列（第 #%d 位）",
        .toastRemovedFromQueue: "已从粘贴队列移除",
        .toastQueueRecordingOn: "队列录制已开启 — 复制多条后直接按 ⌘V 顺序粘贴",
        .toastQueueRecordingOff: "已关闭队列录制",
        .toastQueueCleared: "粘贴队列已清空",
        .toastQueuePastedRemaining: "已粘贴，下一条已就绪（直接按 ⌘V • 剩余 %d 条）",
        .toastQueueCompleted: "粘贴队列已全部粘贴完成",
        .toastQueueCopiedRemaining: "已复制队列下一条，按 ⌘V 粘贴（剩余 %d 条）",
        .toastQueueCopiedCompleted: "已复制队列最后一条，按 ⌘V 粘贴",
        .toastQueueEmpty: "当前粘贴队列为空",
        .queueRecordingBadge: "录制中",
        .queueCommandVHint: "队列激活时直接按 ⌘V 即可逐条顺序粘贴",
        .queueNeedAccessibilityHint: "需授权「辅助功能」才能监听 ⌘V 自动推进队列",

        .queueUpNext: "下一条粘贴",
        .queueReadyCommandV: "按 ⌘V 粘贴",
        .queueSkipNext: "跳过",
        .queuePromoteFirst: "置为下一条",
        .queueReverseOrder: "反转顺序",
        .queueStartRecording: "开启队列",
        .queueStopRecording: "停止录制",
        .queueWidgetEmptyHint: "在任意应用中连续复制，条目将按顺序自动排列于此。",
        .queueOptionClickHint: "按住 ⌥ 点击卡片可快速入队",

        .appearanceLabel: "外观主题",
        .appearanceSystem: "跟随系统",
        .appearanceLight: "浅色",
        .appearanceDark: "深色",
        .cardDensityLabel: "卡片尺寸",
        .densityCompact: "紧凑",
        .densityComfortable: "标准",
        .densitySpacious: "宽敞",
        .eyedropperTooltip: "屏幕取色器（吸管）",
        .eyedropperSourceName: "屏幕取色",
        .toastColorPicked: "已取色 %@（已复制）",
        .editCollection: "编辑合集",
        .toastAddedToCollection: "已加入合集「%@」",
        .pruneOrphanedCache: "清理冗余缓存",
        .toastPrunedMedia: "已清理 %d 个冗余缓存文件",
        .collectionsCountLabel: "合集数量",
        .mediaClipsCountLabel: "图片与截图",
        .shortcutCycleTabs: "切换分类标签",

        .selectedCountFormat: "已选 %d 项",
        .mergeAndPaste: "合并粘贴",
        .addAllToQueue: "全部入队",
        .pinAll: "全部置顶",
        .deleteSelected: "批量删除",
        .toastMergedPasted: "已合并并粘贴 %d 条内容",
        .toastMergedCopied: "已合并 %d 条内容到剪贴板（按 ⌘V 粘贴）",
        .toastBatchAddedToQueue: "已将 %d 条内容加入粘贴队列",
        .toastBatchPinned: "已批量置顶 %d 条记录",
        .toastBatchDeleted: "已删除 %d 条记录（按 ⌘Z 撤销）",
        .copyCleanURL: "复制纯净链接（去追踪参数）",
        .queryParamsLabel: "URL 查询参数",
        .trackingParamTag: "追踪参数",
        .unixTimestampLabel: "Unix 时间戳解析",
        .localTimeLabel: "本地时间",
        .utcTimeLabel: "UTC 时间",
        .shortcutSelectAll: "全选当前卡片（批量操作）",

        .transformTitleCase: "首字母大写 (Title Case)",
        .transformCamelCase: "小驼峰 (camelCase)",
        .transformSnakeCase: "下划线 (snake_case)",
        .transformKebabCase: "短横线 (kebab-case)",
        .transformSortLines: "按行排序 (A→Z)",
        .transformDeduplicateLines: "移除重复行",
        .transformMinifyJSON: "压缩 JSON",
        .transformURLEncode: "URL 编码",
        .transformURLDecode: "URL 解码",
        .transformBase64Encode: "Base64 编码",
        .transformBase64Decode: "Base64 解码",
        .jwtInspectorTitle: "JWT 令牌解析",
        .jwtExpiredBadge: "已过期",
        .jwtValidBadge: "有效",
        .jwtHeaderLabel: "Header 头部",
        .jwtPayloadLabel: "Payload 载荷",
        .base64DecodedTitle: "Base64 自动解码",
        .templateBadge: "动态模板",
        .templatePreviewTitle: "动态模板实时预览",
        .insertVariableLabel: "插入变量：",
        .toastTransformFailed: "当前内容不支持此转换",

        .secretExpireLabel: "未置顶敏感密钥自动销毁",
        .secretExpireNever: "从不自动销毁",
        .secretExpireMinutesFormat: "%d 分钟后",
        .pinToTopFirstToggle: "时间线中始终将置顶卡片排在最前",
        .copyRetina1x: "复制 1× (50%)",
        .copyJPEG: "复制 JPEG",
        .toastCopied1xImage: "已复制 1× 缩放图片（%d×%d）",
        .toastCopiedJPEGImage: "已复制压缩 JPEG（%@）",
        .dominantPaletteLabel: "图片提取配色",
        .colorHarmonyLabel: "色彩和谐推荐",
        .tailwindApproxLabel: "Tailwind 近似色",
        .addTagPlaceholder: "+ #标签",
        .duplicateClip: "创建副本",
        .toastClipDuplicated: "已创建卡片副本",

        .recentSearchesLabel: "最近搜索",
        .clearSearchHistory: "清空记录",
        .todayStatsFormat: "今日收录 %d 条",
        .notchSearchPlaceholder: "筛选刘海架...",

        .queuePauseToggle: "暂停 ⌘V",
        .queueResumeToggle: "恢复 ⌘V",
        .queuePausedBadge: "已暂停",
        .queueAfterPasteLabel: "贴后自动：",
        .markdownRendered: "Markdown 渲染",
        .markdownRaw: "原文",
        .textStatsFormat: "%d 字符 • %d 词 • %d 行 • %@",
        .exportClipFile: "导出文件...",
        .toastClipExported: "文件已导出",
        .cheatSheetTitle: "快捷键速查表",
        .shortcutCheatSheet: "打开快捷键速查表",
        .shortcutCopyOnly: "仅复制到剪贴板（不关闭面板）",
        .shortcutDuplicate: "创建选中卡片副本",
        .shortcutPageJump: "快速跳页（每次 4 张）",

        .tabInsights: "统计洞察",
        .insightsTotalClips: "总剪贴数",
        .insightsTotalReuses: "累计复用",
        .insightsPinnedCount: "已置顶",
        .insightsOCRIndexed: "OCR 索引",
        .insightsTypeBreakdown: "内容类型分布",
        .insightsTopApps: "高频来源应用",
        .toastBackupFailed: "备份导入/导出失败，请检查文件格式",

        .notchDroppedSaved: "已收纳",
        .notchCopiedBadge: "已捕获",
        .notchPastedBadge: "已粘贴",
        .notchFooterSwitch: "切换",
        .notchFooterPaste: "粘贴",
        .notchFooterPreview: "预览",
        .notchFooterTab: "分类",
        .notchDropHint: "文件 / 图片 / 文本",
        .notchKeepOpenTooltip: "固定展开不自动收起 (L)",
        .notchKeepOpenActive: "已固定展开",
        .notchSearchAllTypes: "全部",

        .searchSyntaxHintTooltip: "结构化搜索语法",
        .extractEntitiesTitle: "智能提取",
        .extractURLsFormat: "提取 %d 个链接",
        .extractEmailsFormat: "提取 %d 个邮箱",
        .extractColorsFormat: "提取 %d 个色值",
        .filterByThisAppFormat: "仅看来自 %@",
        .queueCopyAllMerged: "合并复制剩余项",
        .toastQueueMergedCopied: "已合并复制 %d 条队列内容",
        .storageDiskUsageLabel: "磁盘占用",
        .cleanOrphanCache: "清理冗余缓存",
        .toastCacheCleanedFormat: "已清理 %d 个冗余缓存文件",
        .toastCacheAlreadyClean: "存储缓存很干净，无需清理",
        .insightsLast7Days: "近 7 日活跃趋势",
        .contrastPreviewLabel: "文字可读性预览",
        .secureHTTPSBadge: "HTTPS 安全",
        .insecureHTTPBadge: "HTTP 明文",
        .copyMarkdownImage: "复制 Markdown",
        .notchResetFilters: "重置筛选",

        .transformStripMarkdown: "去除 Markdown 格式",
        .transformEscapeJSON: "JSON 字符串转义",
        .transformUnescapeJSON: "JSON 字符串反转义",
        .transformSlugify: "转为 URL Slug",
        .cronScheduleTitle: "Cron 定时计划",
        .ipAddressBadge: "IP 地址",
        .uuidBadge: "UUID 标识符",
        .rotateImage90: "顺时针旋转 90° 复制",
        .copyGrayscaleImage: "复制灰度图",
        .toastCopiedRotatedImage: "已复制顺时针旋转 90° 图片",
        .toastCopiedGrayscaleImage: "已复制灰度图片",
        .exportMarkdownReport: "导出 Markdown 文档...",
        .toastMarkdownExported: "已将 %d 条记录导出为 Markdown",
        .resetDefaultShortcuts: "恢复默认快捷键",
        .toastShortcutsReset: "快捷键已恢复默认",
        .imageMoreTools: "图片工具",
        .transformReverseLines: "行倒序排列",
        .transformNumberLines: "添加行号",
        .transformRemoveEmptyLines: "清除空行",
        .transformSHA256: "SHA-256 哈希",
        .mathResultTitle: "算术计算结果",
        .curlRequestTitle: "cURL 请求解析",
        .curlHeadersCountFormat: "%d 个请求头",
        .flipImageHorizontal: "水平翻转复制",
        .flipImageVertical: "垂直翻转复制",
        .toastCopiedFlippedImage: "已复制翻转后的图片",
        .removeDuplicateClips: "合并重复历史记录",
        .toastDuplicatesMergedFormat: "已合并 %d 条重复记录",
        .toastNoDuplicatesFound: "未发现重复的剪贴项",
        .svgDimensionsLabel: "矢量尺寸",
        .qrCorrectionLevelLabel: "容错",
        .readingTimeFormat: "约 %d 分钟阅读",
        .shortcutCopyPlainOnly: "仅复制纯文本 / OCR",
        .shortcutResetFilters: "重置全部筛选",
        .shortcutPreviewSave: "保存 / 导出预览项",
        .toastFiltersReset: "已重置全部筛选条件",
        .notchVisualStyleLabel: "外观样式",
        .notchStyleObsidian: "黑曜石灵动岛",
        .notchStyleFrosted: "液态磨砂玻璃",
        .notchStyleAurora: "极光霓虹",
        .notchStyleMinimal: "极简哑光",
        .notchExternalDisplayLabel: "外接 / 副屏显示",
        .notchExternalAutoHide: "贴顶隐藏微光条（不遮挡菜单栏）",
        .notchExternalBelowMenuBar: "悬浮于菜单栏下方",
        .notchExternalBuiltInOnly: "仅在内置刘海屏显示",
        .notchExternalTopEdge: "贴顶胶囊（所有屏幕）",
        .notchTriggerModeLabel: "展开触发方式",
        .notchTriggerHoverClick: "悬停 + 点击",
        .notchTriggerHoverFast: "极速悬停",
        .notchTriggerClickOnly: "仅点击 / 快捷键",
        .notchDoubleClickPasteToggle: "双击收起态刘海直接粘贴最新一条",
        .notchSwitchStyleMenu: "切换刘海样式",
        .notchPasteLatestAction: "直接粘贴最新一条",
        .notchStyleTitanium: "钛金属",
        .notchStyleCyberNeon: "赛博霓虹",
        .notchShelfSizeLabel: "刘海架尺寸",
        .notchSizeCompact: "紧凑",
        .notchSizeStandard: "标准",
        .notchSizeSpacious: "宽阔",
        .notchCollapseDelayLabel: "移出自动收起速度",
        .notchDelayFast: "快速 (0.28秒)",
        .notchDelayBalanced: "均衡 (0.45秒)",
        .notchDelayRelaxed: "舒缓 (0.85秒)",
        .notchShowCapturePulseToggle: "复制时在刘海显示动态预览脉冲",
        .notchHideInFullScreenToggle: "全屏应用或观影时自动隐藏",
        .notchExternalAutoHideDesc: "副屏收起为 3.5pt 贴顶微光条，下方菜单栏图标点击 100% 穿透不遮挡。",
        .notchExternalBelowMenuBarDesc: "以圆角悬浮灵动岛形态停靠在菜单栏下方，完全避让顶部图标栏。",
        .notchExternalBuiltInOnlyDesc: "仅在带物理刘海的 MacBook 内建屏幕显示，外接副屏保持完全纯净。",
        .notchExternalTopEdgeDesc: "在所有显示器顶部居中展示经典胶囊形态。",
        .notchTestExpandButton: "测试展开刘海架",
        .notchSwitchDisplayModeMenu: "副屏显示策略",
        .notchSwitchTriggerMenu: "展开触发方式",
        .notchSwitchSizeMenu: "刘海架尺寸",
        .notchPasteLatestPlainAction: "纯文本粘贴最新记录",
        .notchClickToStashHint: "拖入或点击选取",
        .notchQueueBarTitle: "连续粘贴队列",
        .notchQueuePasteNext: "粘贴下一条",
        .notchPeekHint: "点击粘贴",
        .notchStyleSwitchedFormat: "刘海样式：%@",
        .notchCycleStyleTooltip: "切换刘海架样式 (⌘S)",
        .notchPausedIndicator: "已暂停",
        .notchDropPanelPrompt: "收入 Klipra 刘海架",
        .notchStyleSunsetGlow: "落日余晖",
        .notchStyleEmeraldGlass: "翡翠琉璃",
        .notchAccentTintLabel: "光晕强调色",
        .notchAccentDynamic: "跟随内容",
        .notchAccentIndigo: "靛蓝",
        .notchAccentRose: "玫红",
        .notchAccentEmerald: "翡翠",
        .notchAccentAmber: "琥珀",
        .notchAccentCyan: "青光",
        .notchAccentMonochrome: "素白",
        .notchCardStyleLabel: "卡片样式",
        .notchCardRichVisual: "精装视觉",
        .notchCardGlassMinimal: "清透玻璃",
        .notchCardCompactList: "高密紧凑",
        .notchAnimationStyleLabel: "动画手感",
        .notchAnimSilky: "原生液态",
        .notchAnimSnappy: "利落干脆",
        .notchAnimBouncy: "灵动回弹",
        .notchAnimMinimal: "精密快门",
        .notchWhisperStyleLabel: "副屏顶部拉手形态",
        .notchWhisperSubtleGlow: "微光拉手",
        .notchWhisperMinimalLine: "极细隐形线",
        .notchWhisperPillDot: "三点微光",
        .notchStyleDrawerTooltip: "展开实时换肤彩带 (⌘S 循环切换)",
        .notchInlineInspectTitle: "原地快览",
        .notchOpenInTimelineAction: "完整预览",
        .notchSmartOpenURL: "打开链接",
        .notchSmartCopyOCR: "复制文字",
        .notchSmartCopyRGB: "复制 RGB",
        .notchSmartRevealFinder: "访达显示",
        .notchSmartPrettyJSON: "美化 JSON",
        .notchSmartPlainPaste: "纯文本粘贴",
        .notchEmptyTakeScreenshot: "框选截屏",
        .notchEmptyPickColor: "屏幕取色",
        .notchEmptyPinLatest: "置顶最新一条",
        .notchModifierClickHint: "⇧点纯文本 · ⌘点仅复制 · ⌥点入队列",
        .notchModeSectionLabel: "形态与交互模式",
        .notchModeCarousel: "胶片暂存台",
        .notchModeCarouselDesc: "左侧拖拽暂存槽 + 横向视觉媒体胶片带",
        .notchModeCommandList: "双栏主从",
        .notchModeCommandListDesc: "左栏极简索引 + 右栏实时高保真预览（Raycast 风格）",
        .notchModeWingTabs: "双翼灵动耳",
        .notchModeWingTabsDesc: "超薄零遮挡单行灵动耳，滚轮表冠瞬切",
        .notchDropStash: "暂存历史",
        .notchDropQueue: "加入粘贴队列",
        .notchDropOCR: "立即 OCR 提取",
        .notchCopyOCR: "复制 OCR",
        .notchWingScrollHint: "滚轮 / ←→ 切条",
        .tabAbout: "关于",
        .aboutTagline: "原生本地优先 macOS 视觉剪贴板、灵动岛刘海架与连续粘贴队列",
        .sectionSoftwareUpdate: "软件更新",
        .autoCheckUpdatesToggle: "自动检查更新",
        .checkForUpdatesButton: "检查更新",
        .updateCheckingStatus: "正在检查更新…",
        .updateUpToDateStatus: "已是最新版本",
        .updateAvailableFormat: "发现新版本 v%@",
        .updateInstallNowButton: "立即下载并安装",
        .updateViewOnGitHub: "查看发布页",
        .updateDownloadingFormat: "正在下载更新… %d%%",
        .updateInstallingStatus: "正在安装更新并重启 Klipra…",
        .updateHomebrewHint: "Homebrew 升级命令",
        .aboutGitHubRepo: "GitHub 仓库",
        .aboutReportIssue: "反馈问题",
        .aboutLicenseLabel: "Apache-2.0 开源协议",
        .notchSwitchModeMenu: "切换刘海形态",
        .notchCycleModeTooltip: "切换刘海形态与交互",
        .notchModeSwitchedFormat: "已切换形态：%@",
        .notchAdvancedOptionsLabel: "高级选项",
        .notchCommandSearchPlaceholder: "直接输入关键词筛选记录...",
        .notchGridDropHint: "拖入文件或点击快速暂存",
        .notchGridFooterNav: "2D 选格",
        .queueCollapseToPill: "收起为紧凑胶囊",
        .menuFile: "文件",
        .menuEdit: "编辑",
        .menuWindow: "窗口",
        .menuHideAppFormat: "隐藏 %@",
        .menuHideOthers: "隐藏其他",
        .menuShowAll: "全部显示",
        .menuUndo: "撤销",
        .menuRedo: "重做",
        .menuCut: "剪切",
        .menuSelectAll: "全选",
        .menuMinimize: "最小化",
        .menuZoom: "缩放",
        .menuBringAllToFront: "前置全部窗口",
        .shortcutMultiSelect: "多选卡片"
    ]

    // MARK: - Traditional Chinese (繁體中文)

    private static let zhHant: [L10nKey: String] = [
        .appName: "Klipra",
        .all: "全部",
        .pinned: "已釘選",
        .allApps: "全部應用程式",
        .filterByApp: "依來源應用程式篩選",
        .sortRecent: "最近複製",
        .sortMostUsed: "最常使用",
        .active: "監聽中",
        .paused: "已暫停",
        .close: "關閉",
        .cancel: "取消",
        .create: "建立",
        .delete: "刪除",
        .copy: "複製",
        .copied: "已複製",
        .paste: "貼上",
        .pastePlainText: "貼上為純文字",
        .quickPreview: "快速預覽",
        .pin: "釘選",
        .unpin: "取消釘選",
        .pinToTop: "釘選項目",
        .collections: "合集",
        .newCollection: "新增合集",
        .deleteCollection: "刪除合集",
        .settings: "偏好設定",
        .quit: "結束",

        .typeText: "文字",
        .typeLink: "連結",
        .typeCode: "程式碼",
        .typeColor: "顏色",
        .typeImage: "圖片",
        .typeScreenshot: "截圖",
        .typeSVG: "SVG",
        .typeFile: "檔案",

        .justNow: "剛剛",
        .secondsAgo: "%d秒前",
        .minutesAgo: "%d分鐘前",
        .hoursAgo: "%d小時前",
        .yesterday: "昨天",
        .daysAgo: "%d天前",

        .searchPlaceholder: "搜尋內容、應用程式、顏色、截圖 OCR...",
        .emptyTimelineTitle: "目前分類尚無剪貼簿記錄",
        .emptySearchTitle: "找不到與「%@」相符的記錄",
        .emptyTimelineSubtitle: "複製文字、連結、色碼、程式碼、SVG、檔案或截圖，Klipra 會自動為你收錄。",
        .localFirstStatus: "本機優先 • 共 %d 筆記錄",
        .clipsCountFormat: "%d 筆記錄",
        .charsCountFormat: "%d 字元",
        .moreFilesFormat: "等另外 %d 個檔案",
        .imageUnavailable: "無法載入圖片",
        .takeScreenshotTooltip: "框選截圖並收錄至 Klipra",
        .toggleNotchTooltip: "展開/收合瀏海架 (⌃⌘N)",
        .pauseCaptureTooltip: "暫停剪貼簿監聽",
        .resumeCaptureTooltip: "恢復剪貼簿監聽",
        .languageTooltip: "切換介面語言",

        .hintNavigate: "切換",
        .hintPaste: "貼上",
        .hintPlainText: "純文字",
        .hintPreview: "預覽",
        .hintPin: "釘選",
        .hintDelete: "刪除",
        .hintClose: "關閉",

        .transformAndPaste: "文字轉換並貼上",
        .transformUppercase: "全部大寫 (UPPERCASE)",
        .transformLowercase: "全部小寫 (lowercase)",
        .transformTrim: "移除前後空白",
        .transformSingleLine: "合併為單行",
        .transformPrettyJSON: "格式化 JSON",
        .copyOCRText: "複製 OCR 辨識文字",
        .rerunOCR: "重新辨識 OCR",
        .saveImageAs: "另存圖片...",
        .openInBrowser: "在瀏覽器中開啟",
        .copyDomain: "僅複製網域",
        .revealInFinder: "在 Finder 中顯示",

        .addCustomTitlePlaceholder: "新增自訂標題...",
        .recognizedTextOCR: "辨識到的文字 (OCR)",
        .colorFormats: "顏色格式",
        .svgRendered: "渲染預覽",
        .svgSource: "SVG 原始碼",
        .editText: "編輯文字",
        .saveChanges: "儲存變更",
        .reveal: "顯示",
        .fromAppFormat: "來自 %@",
        .collectionsLabel: "所屬合集：",

        .collectionNamePlaceholder: "合集名稱（例如：品牌色卡、常用片段）",
        .iconLabel: "圖示",
        .colorLabel: "主題色",

        .notchShelfTitle: "Klipra 瀏海架",
        .notchTabRecent: "最近",
        .notchTabVisuals: "視覺素材",
        .notchTabPinned: "已釘選",
        .notchTimelineButton: "時間軸",
        .notchDropAssets: "拖入素材",
        .notchReleaseToSave: "放開立即收錄",
        .notchEmptyTitle: "「%@」中尚無項目",
        .notchEmptySubtitle: "複製任意內容或直接將檔案拖入瀏海",

        .quickFilterPlaceholder: "快速篩選...",
        .visualTimeline: "開啟視覺時間軸",
        .takeScreenshot: "區域截圖",
        .noRecentClips: "尚無最近記錄",
        .settingsEllipsis: "偏好設定...",
        .clearUnpinned: "清除未釘選",

        .tabGeneral: "一般",
        .tabNotchShelf: "瀏海架",
        .tabShortcuts: "快捷鍵",
        .tabPrivacy: "隱私",
        .tabOCRStorage: "OCR 與儲存",

        .sectionLanguage: "多國語言",
        .appLanguageLabel: "介面語言",
        .sectionHistoryBehavior: "歷史與行為",
        .unpinnedHistoryLimit: "未釘選歷史上限",
        .limitUnlimited: "無限制",
        .clipsUnit: "%d 筆",
        .directPasteToggle: "選取後直接貼上至目前應用程式",
        .pastePlainByDefaultToggle: "預設以純文字貼上",
        .playSoundToggle: "擷取新剪貼內容時播放提示音",
        .showInDockToggle: "在 Dock 顯示圖示",
        .sectionAccessibility: "輔助使用權限（用於自動貼上）",
        .accessibilityGrantedText: "已取得自動貼上權限",
        .accessibilityMissingText: "請授予輔助使用權限以啟用一鍵自動貼上 (⌘V)",
        .grantAccess: "前往授權",
        .refresh: "重新整理",

        .sectionMacBookNotch: "MacBook 瀏海架",
        .enableNotchToggle: "在螢幕頂部啟用瀏海架",
        .notchHoverExpandToggle: "滑鼠移至瀏海時自動展開",
        .sectionHowItWorks: "使用說明",
        .notchHowItWorksBody: "Klipra 瀏海架貼合螢幕頂部中央區域。將滑鼠移至瀏海（或按 ⌃⌘N）即可隨時查看最近的截圖、色卡與剪貼項目，支援直接拖曳至其他應用程式，也可將檔案拖入瀏海暫存。",

        .sectionGlobalHotkeys: "全域快捷鍵",
        .shortcutToggleTimeline: "開啟 / 關閉視覺時間軸",
        .shortcutToggleNotch: "展開 / 收合瀏海架",
        .shortcutTogglePasteQueue: "開啟 / 關閉貼上佇列",
        .shortcutPressKeys: "按下快捷鍵…",
        .shortcutConflictToast: "該快捷鍵已被其他全域操作佔用",
        .shortcutResetSingleTooltip: "恢復預設",
        .shortcutDisabled: "已關閉",
        .shortcutQuickPasteSlots: "直接貼上最近第 1 – 9 筆記錄",
        .sectionInsideTimeline: "時間軸內快捷鍵",
        .shortcutNavigateCards: "左右切換卡片",
        .shortcutPasteSelected: "貼上選取卡片",
        .shortcutPastePlainOCR: "貼上為純文字 / 截圖 OCR 文字",
        .shortcutQuickPreview: "開啟 / 關閉快速預覽",
        .shortcutFocusSearch: "聚焦搜尋欄",
        .shortcutPinSelected: "釘選 / 取消釘選選取卡片",
        .shortcutDeleteSelected: "刪除選取卡片",

        .ignoreConcealedToggle: "自動忽略密碼管理器與暫時性隱私剪貼內容",
        .ignoredAppsTitle: "忽略的應用程式清單 (Bundle ID)",
        .bundleIDPlaceholder: "例如 com.apple.keychainaccess",
        .add: "新增",

        .sectionScreenshotsOCR: "截圖與本機 Vision OCR",
        .watchScreenshotsToggle: "自動監聽 macOS 截圖資料夾",
        .autoOCRToggle: "自動擷取圖片與截圖中的文字（本機 OCR，支援中英日）",
        .watchedFolderLabel: "目前監聽目錄",
        .sectionLocalStorage: "本機優先儲存",
        .storedClipsLabel: "已儲存項目",
        .diskUsageLabel: "磁碟空間",
        .revealDataFolder: "開啟資料目錄",
        .exportBackup: "匯出備份...",
        .importBackup: "匯入備份...",
        .clearAll: "清除全部",

        .toastPaused: "已暫停剪貼簿監聽",
        .toastResumed: "已恢復剪貼簿監聽",
        .toastCopiedFallback: "已複製到剪貼簿（按 ⌘V 貼上）",
        .toastClearedUnpinned: "已清除未釘選的歷史記錄",
        .toastClearedAll: "已清除全部剪貼簿歷史",
        .toastOCRDone: "OCR 文字辨識已完成",
        .toastOCRNoText: "未在圖片中辨識到文字",
        .toastSavedImage: "圖片已儲存",
        .toastExportSuccess: "已匯出 %d 筆記錄",
        .toastImportSuccess: "已匯入 %d 筆記錄",
        .toastInvalidJSON: "目前內容不是有效的 JSON",

        .newSnippet: "新增片段",
        .newSnippetTitlePlaceholder: "標題（選填）",
        .newSnippetContentPlaceholder: "輸入或貼上文字、程式碼、連結、色碼 (#HEX) 或 SVG...",
        .pinImmediately: "儲存後立即釘選",
        .saveSnippet: "儲存",
        .resetFilters: "重設篩選",
        .copyAsDataURI: "複製為 Base64 Data URI",
        .showQRCode: "QR Code",
        .scanWithPhone: "使用手機掃碼開啟",
        .launchAtLoginToggle: "登入 Mac 時自動啟動 Klipra",
        .shortcutNewSnippet: "新增自訂片段",
        .shortcutJumpEdge: "跳至第一張 / 最後一張卡片",
        .toastSnippetCreated: "片段已儲存",

        .copyQRImage: "複製 QR Code 圖片",
        .saveQRImage: "儲存 PNG",
        .qrCopiedToast: "QR Code 圖片已複製到剪貼簿",
        .qrSavedToast: "QR Code 圖片已儲存",
        .dataURITitle: "Base64 / Data URI",
        .dataURIFormatDataURI: "Data URI",
        .dataURIFormatHTML: "HTML <img> 標籤",
        .dataURIFormatCSS: "CSS 背景圖",
        .dataURIFormatMarkdown: "Markdown 圖片",
        .dataURIFormatRawBase64: "純 Base64 字串",
        .copySelectedFormat: "複製 %@",
        .toastDataURICopied: "已複製 %@（%@）",

        .wcagContrast: "WCAG 對比度",
        .shadePalette: "明暗色階（點擊複製 HEX）",
        .fitToWindow: "符合視窗",
        .formatJSON: "格式化 JSON",
        .linesCountFormat: "%d 行",
        .ocrMatchPrefix: "OCR 符合",

        .addToQueue: "加入貼上佇列",
        .removeFromQueue: "移出貼上佇列",
        .pasteQueueLabel: "貼上佇列：%d 筆",
        .pasteNextQueue: "貼上下一筆",
        .queueRecordTooltip: "佇列錄製模式（新複製內容自動依序加入）",
        .clearQueue: "清空佇列",
        .undoDelete: "復原刪除",
        .secretBadge: "敏感金鑰",
        .revealSecret: "顯示明文",
        .hideSecret: "隱藏遮罩",
        .maskSensitiveToggle: "卡片自動遮罩 API Key、JWT 與私鑰",
        .shortcutPasteQueue: "依序貼上佇列中的下一筆",
        .shortcutUndoDelete: "復原最近刪除",
        .toastClipDeletedUndoHint: "已刪除（按 ⌘Z 可復原）",
        .toastUndoRestored: "已復原剛才刪除的記錄",
        .toastAddedToQueue: "已加入貼上佇列（第 #%d 位）",
        .toastRemovedFromQueue: "已從貼上佇列移除",
        .toastQueueRecordingOn: "佇列錄製已開啟 — 複製多筆後直接按 ⌘V 依序貼上",
        .toastQueueRecordingOff: "已關閉佇列錄製",
        .toastQueueCleared: "貼上佇列已清空",
        .toastQueuePastedRemaining: "已貼上，下一筆已就緒（直接按 ⌘V • 剩餘 %d 筆）",
        .toastQueueCompleted: "貼上佇列已全部完成",
        .toastQueueCopiedRemaining: "已複製佇列下一筆，按 ⌘V 貼上（剩餘 %d 筆）",
        .toastQueueCopiedCompleted: "已複製佇列最後一筆，按 ⌘V 貼上",
        .toastQueueEmpty: "目前貼上佇列為空",
        .queueRecordingBadge: "錄製中",
        .queueCommandVHint: "佇列啟用時直接按 ⌘V 即可依序貼上",
        .queueNeedAccessibilityHint: "需授權「輔助使用」才能監聽 ⌘V 自動推進佇列",

        .queueUpNext: "下一筆貼上",
        .queueReadyCommandV: "按 ⌘V 貼上",
        .queueSkipNext: "略過",
        .queuePromoteFirst: "移至最前",
        .queueReverseOrder: "反轉順序",
        .queueStartRecording: "開啟佇列",
        .queueStopRecording: "停止錄製",
        .queueWidgetEmptyHint: "在任意應用程式中連續複製，項目將依序自動排列於此。",
        .queueOptionClickHint: "按住 ⌥ 點擊卡片可快速加入",

        .appearanceLabel: "外觀主題",
        .appearanceSystem: "跟隨系統",
        .appearanceLight: "淺色",
        .appearanceDark: "深色",
        .cardDensityLabel: "卡片尺寸",
        .densityCompact: "緊湊",
        .densityComfortable: "標準",
        .densitySpacious: "寬敞",
        .eyedropperTooltip: "螢幕取色器（滴管）",
        .eyedropperSourceName: "螢幕取色",
        .toastColorPicked: "已取色 %@（已複製）",
        .editCollection: "編輯合集",
        .toastAddedToCollection: "已加入合集「%@」",
        .pruneOrphanedCache: "清理冗餘快取",
        .toastPrunedMedia: "已清理 %d 個冗餘快取檔案",
        .collectionsCountLabel: "合集數量",
        .mediaClipsCountLabel: "圖片與截圖",
        .shortcutCycleTabs: "切換分類標籤",

        .selectedCountFormat: "已選 %d 項",
        .mergeAndPaste: "合併貼上",
        .addAllToQueue: "全部入列",
        .pinAll: "全部釘選",
        .deleteSelected: "批次刪除",
        .toastMergedPasted: "已合併並貼上 %d 筆內容",
        .toastMergedCopied: "已合併 %d 筆內容到剪貼簿（按 ⌘V 貼上）",
        .toastBatchAddedToQueue: "已將 %d 筆內容加入貼上佇列",
        .toastBatchPinned: "已批次釘選 %d 筆記錄",
        .toastBatchDeleted: "已刪除 %d 筆記錄（按 ⌘Z 復原）",
        .copyCleanURL: "複製純淨連結（去追蹤參數）",
        .queryParamsLabel: "URL 查詢參數",
        .trackingParamTag: "追蹤參數",
        .unixTimestampLabel: "Unix 時間戳記解析",
        .localTimeLabel: "本地時間",
        .utcTimeLabel: "UTC 時間",
        .shortcutSelectAll: "全選目前卡片（批次操作）",

        .transformTitleCase: "首字母大寫 (Title Case)",
        .transformCamelCase: "小駝峰 (camelCase)",
        .transformSnakeCase: "底線命名 (snake_case)",
        .transformKebabCase: "短橫線 (kebab-case)",
        .transformSortLines: "依行排序 (A→Z)",
        .transformDeduplicateLines: "移除重複行",
        .transformMinifyJSON: "壓縮 JSON",
        .transformURLEncode: "URL 編碼",
        .transformURLDecode: "URL 解碼",
        .transformBase64Encode: "Base64 編碼",
        .transformBase64Decode: "Base64 解碼",
        .jwtInspectorTitle: "JWT 權杖解析",
        .jwtExpiredBadge: "已過期",
        .jwtValidBadge: "有效",
        .jwtHeaderLabel: "Header 標頭",
        .jwtPayloadLabel: "Payload 酬載",
        .base64DecodedTitle: "Base64 自動解碼",
        .templateBadge: "動態範本",
        .templatePreviewTitle: "動態範本即時預覽",
        .insertVariableLabel: "插入變數：",
        .toastTransformFailed: "目前內容不支援此轉換",

        .secretExpireLabel: "未釘選敏感金鑰自動銷毀",
        .secretExpireNever: "永不自動銷毀",
        .secretExpireMinutesFormat: "%d 分鐘後",
        .pinToTopFirstToggle: "時間軸中始終將釘選卡片排在最前",
        .copyRetina1x: "複製 1× (50%)",
        .copyJPEG: "複製 JPEG",
        .toastCopied1xImage: "已複製 1× 縮放圖片（%d×%d）",
        .toastCopiedJPEGImage: "已複製壓縮 JPEG（%@）",
        .dominantPaletteLabel: "圖片擷取配色",
        .colorHarmonyLabel: "色彩和諧推薦",
        .tailwindApproxLabel: "Tailwind 近似色",
        .addTagPlaceholder: "+ #標籤",
        .duplicateClip: "建立副本",
        .toastClipDuplicated: "已建立卡片副本",

        .recentSearchesLabel: "最近搜尋",
        .clearSearchHistory: "清除記錄",
        .todayStatsFormat: "今日收錄 %d 筆",
        .notchSearchPlaceholder: "篩選瀏海架...",

        .queuePauseToggle: "暫停 ⌘V",
        .queueResumeToggle: "恢復 ⌘V",
        .queuePausedBadge: "已暫停",
        .queueAfterPasteLabel: "貼後自動：",
        .markdownRendered: "Markdown 渲染",
        .markdownRaw: "原文",
        .textStatsFormat: "%d 字元 • %d 詞 • %d 行 • %@",
        .exportClipFile: "匯出檔案...",
        .toastClipExported: "檔案已匯出",
        .cheatSheetTitle: "快捷鍵速查表",
        .shortcutCheatSheet: "開啟快捷鍵速查表",
        .shortcutCopyOnly: "僅複製到剪貼簿（不關閉面板）",
        .shortcutDuplicate: "建立選取卡片副本",
        .shortcutPageJump: "快速翻頁（每次 4 張）",

        .tabInsights: "統計洞察",
        .insightsTotalClips: "總剪貼數",
        .insightsTotalReuses: "累計複用",
        .insightsPinnedCount: "已釘選",
        .insightsOCRIndexed: "OCR 索引",
        .insightsTypeBreakdown: "內容類型分布",
        .insightsTopApps: "高頻來源應用",
        .toastBackupFailed: "備份匯入/匯出失敗，請檢查檔案格式",

        .notchDroppedSaved: "已收錄",
        .notchCopiedBadge: "已擷取",
        .notchPastedBadge: "已貼上",
        .notchFooterSwitch: "切換",
        .notchFooterPaste: "貼上",
        .notchFooterPreview: "預覽",
        .notchFooterTab: "分類",
        .notchDropHint: "檔案 / 圖片 / 文字",
        .notchKeepOpenTooltip: "固定展開不自動收起 (L)",
        .notchKeepOpenActive: "已固定展開",
        .notchSearchAllTypes: "全部",

        .searchSyntaxHintTooltip: "結構化搜尋語法",
        .extractEntitiesTitle: "智慧擷取",
        .extractURLsFormat: "擷取 %d 個連結",
        .extractEmailsFormat: "擷取 %d 個信箱",
        .extractColorsFormat: "擷取 %d 個色碼",
        .filterByThisAppFormat: "僅看來自 %@",
        .queueCopyAllMerged: "合併複製剩餘項目",
        .toastQueueMergedCopied: "已合併複製 %d 筆佇列內容",
        .storageDiskUsageLabel: "磁碟佔用",
        .cleanOrphanCache: "清理冗餘快取",
        .toastCacheCleanedFormat: "已清理 %d 個冗餘快取檔案",
        .toastCacheAlreadyClean: "儲存快取已很乾淨，無需清理",
        .insightsLast7Days: "近 7 日活躍趨勢",
        .contrastPreviewLabel: "文字可讀性預覽",
        .secureHTTPSBadge: "HTTPS 安全",
        .insecureHTTPBadge: "HTTP 明文",
        .copyMarkdownImage: "複製 Markdown",
        .notchResetFilters: "重設篩選",

        .transformStripMarkdown: "移除 Markdown 格式",
        .transformEscapeJSON: "JSON 字串跳脫",
        .transformUnescapeJSON: "JSON 字串反跳脫",
        .transformSlugify: "轉為 URL Slug",
        .cronScheduleTitle: "Cron 排程計畫",
        .ipAddressBadge: "IP 位址",
        .uuidBadge: "UUID 識別碼",
        .rotateImage90: "順時針旋轉 90° 複製",
        .copyGrayscaleImage: "複製灰階圖",
        .toastCopiedRotatedImage: "已複製順時針旋轉 90° 圖片",
        .toastCopiedGrayscaleImage: "已複製灰階圖片",
        .exportMarkdownReport: "匯出 Markdown 文件...",
        .toastMarkdownExported: "已將 %d 筆項目匯出為 Markdown",
        .resetDefaultShortcuts: "重設為預設快捷鍵",
        .toastShortcutsReset: "快捷鍵已重設為預設值",
        .imageMoreTools: "圖片工具",
        .transformReverseLines: "行倒序排列",
        .transformNumberLines: "新增行號",
        .transformRemoveEmptyLines: "清除空行",
        .transformSHA256: "SHA-256 雜湊",
        .mathResultTitle: "算術計算結果",
        .curlRequestTitle: "cURL 請求解析",
        .curlHeadersCountFormat: "%d 個標頭",
        .flipImageHorizontal: "水平翻轉複製",
        .flipImageVertical: "垂直翻轉複製",
        .toastCopiedFlippedImage: "已複製翻轉後的圖片",
        .removeDuplicateClips: "合併重複歷史紀錄",
        .toastDuplicatesMergedFormat: "已合併 %d 筆重複紀錄",
        .toastNoDuplicatesFound: "未發現重複的剪貼項目",
        .svgDimensionsLabel: "向量尺寸",
        .qrCorrectionLevelLabel: "容錯",
        .readingTimeFormat: "約 %d 分鐘閱讀",
        .shortcutCopyPlainOnly: "僅複製純文字 / OCR",
        .shortcutResetFilters: "重設全部篩選",
        .shortcutPreviewSave: "儲存 / 匯出預覽項目",
        .toastFiltersReset: "已重設全部篩選條件",
        .notchVisualStyleLabel: "外觀樣式",
        .notchStyleObsidian: "黑曜石靈動島",
        .notchStyleFrosted: "液態磨砂玻璃",
        .notchStyleAurora: "極光霓虹",
        .notchStyleMinimal: "極簡啞光",
        .notchExternalDisplayLabel: "外接 / 副螢幕顯示",
        .notchExternalAutoHide: "貼頂隱藏微光條（不遮擋選單列）",
        .notchExternalBelowMenuBar: "懸浮於選單列下方",
        .notchExternalBuiltInOnly: "僅在內建瀏海螢幕顯示",
        .notchExternalTopEdge: "貼頂膠囊（所有螢幕）",
        .notchTriggerModeLabel: "展開觸發方式",
        .notchTriggerHoverClick: "懸停 + 點擊",
        .notchTriggerHoverFast: "極速懸停",
        .notchTriggerClickOnly: "僅點擊 / 快速鍵",
        .notchDoubleClickPasteToggle: "雙擊收起態瀏海直接貼上最新一筆",
        .notchSwitchStyleMenu: "切換瀏海樣式",
        .notchPasteLatestAction: "直接貼上最新一筆",
        .notchStyleTitanium: "鈦金屬",
        .notchStyleCyberNeon: "賽博霓虹",
        .notchShelfSizeLabel: "瀏海架尺寸",
        .notchSizeCompact: "精簡",
        .notchSizeStandard: "標準",
        .notchSizeSpacious: "寬敞",
        .notchCollapseDelayLabel: "移出自動收合速度",
        .notchDelayFast: "快速 (0.28秒)",
        .notchDelayBalanced: "均衡 (0.45秒)",
        .notchDelayRelaxed: "舒緩 (0.85秒)",
        .notchShowCapturePulseToggle: "複製時在瀏海顯示動態預覽脈衝",
        .notchHideInFullScreenToggle: "全螢幕應用程式或觀影時自動隱藏",
        .notchExternalAutoHideDesc: "副螢幕收合為 3.5pt 貼頂微光條，下方選單列圖示點擊 100% 穿透不遮擋。",
        .notchExternalBelowMenuBarDesc: "以圓角懸浮靈動島形態停靠在選單列下方，完全避讓頂部圖示列。",
        .notchExternalBuiltInOnlyDesc: "僅在具備實體瀏海的 MacBook 內建螢幕顯示，外接副螢幕保持純淨。",
        .notchExternalTopEdgeDesc: "在所有顯示器頂部置中顯示經典膠囊形態。",
        .notchTestExpandButton: "測試展開瀏海架",
        .notchSwitchDisplayModeMenu: "副螢幕顯示策略",
        .notchSwitchTriggerMenu: "展開觸發方式",
        .notchSwitchSizeMenu: "瀏海架尺寸",
        .notchPasteLatestPlainAction: "純文字貼上最新記錄",
        .notchClickToStashHint: "拖入或點擊選取",
        .notchQueueBarTitle: "連續貼上佇列",
        .notchQueuePasteNext: "貼上下一筆",
        .notchPeekHint: "點擊貼上",
        .notchStyleSwitchedFormat: "瀏海樣式：%@",
        .notchCycleStyleTooltip: "切換瀏海架樣式 (⌘S)",
        .notchPausedIndicator: "已暫停",
        .notchDropPanelPrompt: "收入 Klipra 瀏海架",
        .notchStyleSunsetGlow: "落日餘暉",
        .notchStyleEmeraldGlass: "翡翠琉璃",
        .notchAccentTintLabel: "光暈強調色",
        .notchAccentDynamic: "跟隨內容",
        .notchAccentIndigo: "靛藍",
        .notchAccentRose: "玫紅",
        .notchAccentEmerald: "翡翠",
        .notchAccentAmber: "琥珀",
        .notchAccentCyan: "青光",
        .notchAccentMonochrome: "素白",
        .notchCardStyleLabel: "卡片樣式",
        .notchCardRichVisual: "精裝視覺",
        .notchCardGlassMinimal: "清透玻璃",
        .notchCardCompactList: "高密精簡",
        .notchAnimationStyleLabel: "動畫手感",
        .notchAnimSilky: "原生液態",
        .notchAnimSnappy: "俐落乾脆",
        .notchAnimBouncy: "靈動回彈",
        .notchAnimMinimal: "精密快門",
        .notchWhisperStyleLabel: "副螢幕頂部拉手形態",
        .notchWhisperSubtleGlow: "微光拉手",
        .notchWhisperMinimalLine: "極細隱形線",
        .notchWhisperPillDot: "三點微光",
        .notchStyleDrawerTooltip: "展開即時換膚彩帶 (⌘S 循環切換)",
        .notchInlineInspectTitle: "原地快覽",
        .notchOpenInTimelineAction: "完整預覽",
        .notchSmartOpenURL: "開啟連結",
        .notchSmartCopyOCR: "複製文字",
        .notchSmartCopyRGB: "複製 RGB",
        .notchSmartRevealFinder: "在 Finder 顯示",
        .notchSmartPrettyJSON: "美化 JSON",
        .notchSmartPlainPaste: "純文字貼上",
        .notchEmptyTakeScreenshot: "框選截圖",
        .notchEmptyPickColor: "螢幕取色",
        .notchEmptyPinLatest: "釘選最新一筆",
        .notchModifierClickHint: "⇧點純文字 · ⌘點僅複製 · ⌥點入佇列",
        .notchModeSectionLabel: "形態與互動模式",
        .notchModeCarousel: "膠片暫存台",
        .notchModeCarouselDesc: "左側拖放暫存槽 + 橫向視覺媒體膠片帶",
        .notchModeCommandList: "雙欄主從",
        .notchModeCommandListDesc: "左欄極簡索引 + 右欄即時高保真預覽（Raycast 風格）",
        .notchModeWingTabs: "雙翼靈動耳",
        .notchModeWingTabsDesc: "超薄零遮擋單行靈動耳，滾輪錶冠瞬切",
        .notchDropStash: "暫存歷史",
        .notchDropQueue: "加入貼上佇列",
        .notchDropOCR: "立即 OCR 擷取",
        .notchCopyOCR: "複製 OCR",
        .notchWingScrollHint: "滾輪 / ←→ 切條",
        .tabAbout: "關於",
        .aboutTagline: "原生本機優先 macOS 視覺剪貼簿、靈動島瀏海架與連續貼上佇列",
        .sectionSoftwareUpdate: "軟體更新",
        .autoCheckUpdatesToggle: "自動檢查更新",
        .checkForUpdatesButton: "檢查更新",
        .updateCheckingStatus: "正在檢查更新…",
        .updateUpToDateStatus: "已是最新版本",
        .updateAvailableFormat: "發現新版本 v%@",
        .updateInstallNowButton: "立即下載並安裝",
        .updateViewOnGitHub: "查看發佈頁",
        .updateDownloadingFormat: "正在下載更新… %d%%",
        .updateInstallingStatus: "正在安裝更新並重新啟動 Klipra…",
        .updateHomebrewHint: "Homebrew 升級指令",
        .aboutGitHubRepo: "GitHub 儲存庫",
        .aboutReportIssue: "回報問題",
        .aboutLicenseLabel: "Apache-2.0 開源授權",
        .notchSwitchModeMenu: "切換瀏海形態",
        .notchCycleModeTooltip: "切換瀏海形態與互動",
        .notchModeSwitchedFormat: "已切換形態：%@",
        .notchAdvancedOptionsLabel: "進階選項",
        .notchCommandSearchPlaceholder: "直接輸入關鍵字篩選記錄...",
        .notchGridDropHint: "拖入檔案或點擊快速暫存",
        .notchGridFooterNav: "2D 選格",
        .queueCollapseToPill: "收合為精簡膠囊",
        .menuFile: "檔案",
        .menuEdit: "編輯",
        .menuWindow: "視窗",
        .menuHideAppFormat: "隱藏 %@",
        .menuHideOthers: "隱藏其他",
        .menuShowAll: "全部顯示",
        .menuUndo: "還原",
        .menuRedo: "重做",
        .menuCut: "剪下",
        .menuSelectAll: "全選",
        .menuMinimize: "縮到最小",
        .menuZoom: "縮放",
        .menuBringAllToFront: "將此程式所有視窗移至最前",
        .shortcutMultiSelect: "多選卡片"
    ]

    // MARK: - Japanese (日本語)

    private static let ja: [L10nKey: String] = [
        .appName: "Klipra",
        .all: "すべて",
        .pinned: "ピン留め",
        .allApps: "すべてのアプリ",
        .filterByApp: "コピー元アプリで絞り込む",
        .sortRecent: "最近コピーした順",
        .sortMostUsed: "使用頻度順",
        .active: "監視中",
        .paused: "一時停止",
        .close: "閉じる",
        .cancel: "キャンセル",
        .create: "作成",
        .delete: "削除",
        .copy: "コピー",
        .copied: "コピーしました",
        .paste: "ペースト",
        .pastePlainText: "プレーンテキストでペースト",
        .quickPreview: "クイックプレビュー",
        .pin: "ピン留め",
        .unpin: "ピン解除",
        .pinToTop: "ピン留めする",
        .collections: "コレクション",
        .newCollection: "新規コレクション",
        .deleteCollection: "コレクションを削除",
        .settings: "設定",
        .quit: "終了",

        .typeText: "テキスト",
        .typeLink: "リンク",
        .typeCode: "コード",
        .typeColor: "カラー",
        .typeImage: "画像",
        .typeScreenshot: "スクリーンショット",
        .typeSVG: "SVG",
        .typeFile: "ファイル",

        .justNow: "たった今",
        .secondsAgo: "%d秒前",
        .minutesAgo: "%d分前",
        .hoursAgo: "%d時間前",
        .yesterday: "昨日",
        .daysAgo: "%d日前",

        .searchPlaceholder: "クリップ・アプリ・色・OCR文字を検索...",
        .emptyTimelineTitle: "このビューにクリップはまだありません",
        .emptySearchTitle: "「%@」に一致するクリップが見つかりません",
        .emptyTimelineSubtitle: "テキスト、リンク、カラー、コード、SVG、ファイル、スクリーンショットをコピーすると自動保存されます。",
        .localFirstStatus: "ローカル保存 • %d 件のクリップ",
        .clipsCountFormat: "%d 件",
        .charsCountFormat: "%d 文字",
        .moreFilesFormat: "他 %d 件のファイル",
        .imageUnavailable: "画像を表示できません",
        .takeScreenshotTooltip: "範囲スクリーンショットを撮って保存",
        .toggleNotchTooltip: "ノッチシェルフを切り替え (⌃⌘N)",
        .pauseCaptureTooltip: "クリップボード監視を一時停止",
        .resumeCaptureTooltip: "クリップボード監視を再開",
        .languageTooltip: "表示言語を切り替え",

        .hintNavigate: "移動",
        .hintPaste: "ペースト",
        .hintPlainText: "プレーン",
        .hintPreview: "プレビュー",
        .hintPin: "ピン",
        .hintDelete: "削除",
        .hintClose: "閉じる",

        .transformAndPaste: "変換してペースト",
        .transformUppercase: "大文字に変換 (UPPERCASE)",
        .transformLowercase: "小文字に変換 (lowercase)",
        .transformTrim: "前後の空白を削除",
        .transformSingleLine: "1行に結合",
        .transformPrettyJSON: "JSON を整形",
        .copyOCRText: "OCR テキストをコピー",
        .rerunOCR: "OCR を再実行",
        .saveImageAs: "画像を別名で保存...",
        .openInBrowser: "ブラウザで開く",
        .copyDomain: "ドメインのみコピー",
        .revealInFinder: "Finder で表示",

        .addCustomTitlePlaceholder: "カスタムタイトルを追加...",
        .recognizedTextOCR: "認識されたテキスト (OCR)",
        .colorFormats: "カラー形式",
        .svgRendered: "プレビュー",
        .svgSource: "SVG ソース",
        .editText: "テキストを編集",
        .saveChanges: "変更を保存",
        .reveal: "表示",
        .fromAppFormat: "コピー元: %@",
        .collectionsLabel: "コレクション:",

        .collectionNamePlaceholder: "コレクション名（例: ブランドカラー）",
        .iconLabel: "アイコン",
        .colorLabel: "カラー",

        .notchShelfTitle: "Klipra シェルフ",
        .notchTabRecent: "最近",
        .notchTabVisuals: "ビジュアル",
        .notchTabPinned: "ピン留め",
        .notchTimelineButton: "タイムライン",
        .notchDropAssets: "ここにドロップ",
        .notchReleaseToSave: "離して保存",
        .notchEmptyTitle: "「%@」に項目がありません",
        .notchEmptySubtitle: "コピーまたはノッチへファイルをドロップ",

        .quickFilterPlaceholder: "クイック検索...",
        .visualTimeline: "ビジュアルタイムライン",
        .takeScreenshot: "スクリーンショット撮影",
        .noRecentClips: "最近のクリップはありません",
        .settingsEllipsis: "設定...",
        .clearUnpinned: "ピン未設定を削除",

        .tabGeneral: "一般",
        .tabNotchShelf: "ノッチシェルフ",
        .tabShortcuts: "ショートカット",
        .tabPrivacy: "プライバシー",
        .tabOCRStorage: "OCR と保存先",

        .sectionLanguage: "言語",
        .appLanguageLabel: "表示言語",
        .sectionHistoryBehavior: "履歴と動作",
        .unpinnedHistoryLimit: "未ピン留め履歴の上限",
        .limitUnlimited: "無制限",
        .clipsUnit: "%d 件",
        .directPasteToggle: "アクティブなアプリへ直接ペースト",
        .pastePlainByDefaultToggle: "デフォルトでプレーンテキストとしてペースト",
        .playSoundToggle: "コピー検出時にサウンドを再生",
        .showInDockToggle: "Dock にアイコンを表示",
        .sectionAccessibility: "アクセシビリティ権限（直接ペースト用）",
        .accessibilityGrantedText: "直接ペーストの権限が許可されています",
        .accessibilityMissingText: "自動ペースト (⌘V) のためアクセシビリティ権限を許可してください",
        .grantAccess: "権限を許可",
        .refresh: "再確認",

        .sectionMacBookNotch: "MacBook ノッチシェルフ",
        .enableNotchToggle: "画面上端にノッチシェルフを表示",
        .notchHoverExpandToggle: "ホバー時に自動で展開",
        .sectionHowItWorks: "使い方",
        .notchHowItWorksBody: "Klipra ノッチシェルフは画面上部中央に常駐します。ノッチにカーソルを合わせる（または ⌃⌘N）と最近のスクリーンショットや色・クリップにアクセスでき、他アプリへのドラッグ＆ドロップやファイルの一時保管が行えます。",

        .sectionGlobalHotkeys: "グローバルショートカット",
        .shortcutToggleTimeline: "タイムラインを開く / 閉じる",
        .shortcutToggleNotch: "ノッチシェルフを展開 / 折りたたむ",
        .shortcutTogglePasteQueue: "ペーストキューを開始 / 終了",
        .shortcutPressKeys: "キーを入力…",
        .shortcutConflictToast: "このショートカットは他のグローバル操作で使用中です",
        .shortcutResetSingleTooltip: "デフォルトに戻す",
        .shortcutDisabled: "無効",
        .shortcutQuickPasteSlots: "直近 1 〜 9 件を即座にペースト",
        .sectionInsideTimeline: "タイムライン内の操作",
        .shortcutNavigateCards: "カードを選択移動",
        .shortcutPasteSelected: "選択したクリップをペースト",
        .shortcutPastePlainOCR: "プレーン / OCR テキストでペースト",
        .shortcutQuickPreview: "クイックプレビュー",
        .shortcutFocusSearch: "検索欄にフォーカス",
        .shortcutPinSelected: "ピン留め切り替え",
        .shortcutDeleteSelected: "選択したクリップを削除",

        .ignoreConcealedToggle: "パスワードや一時的な機密クリップを自動除外",
        .ignoredAppsTitle: "除外するアプリ (Bundle ID)",
        .bundleIDPlaceholder: "例: com.apple.keychainaccess",
        .add: "追加",

        .sectionScreenshotsOCR: "スクリーンショットとローカル Vision OCR",
        .watchScreenshotsToggle: "macOS スクリーンショットフォルダを自動監視",
        .autoOCRToggle: "画像・スクリーンショットから文字を自動抽出（ローカル OCR）",
        .watchedFolderLabel: "監視フォルダ",
        .sectionLocalStorage: "ローカルストレージ",
        .storedClipsLabel: "保存済みクリップ",
        .diskUsageLabel: "使用容量",
        .revealDataFolder: "保存フォルダを開く",
        .exportBackup: "JSON を書き出す...",
        .importBackup: "JSON を読み込む...",
        .clearAll: "すべて削除",

        .toastPaused: "クリップボード監視を一時停止しました",
        .toastResumed: "クリップボード監視を再開しました",
        .toastCopiedFallback: "クリップボードにコピーしました (⌘V でペースト)",
        .toastClearedUnpinned: "ピン未設定の履歴を削除しました",
        .toastClearedAll: "すべての履歴を削除しました",
        .toastOCRDone: "OCR テキストを更新しました",
        .toastOCRNoText: "画像から文字が検出されませんでした",
        .toastSavedImage: "画像を保存しました",
        .toastExportSuccess: "%d 件のクリップを書き出しました",
        .toastImportSuccess: "%d 件のクリップを読み込みました",
        .toastInvalidJSON: "有効な JSON ではありません",

        .newSnippet: "新規スニペット",
        .newSnippetTitlePlaceholder: "タイトル（任意）",
        .newSnippetContentPlaceholder: "テキスト・コード・URL・#カラー・SVG を入力...",
        .pinImmediately: "作成時にピン留めする",
        .saveSnippet: "保存",
        .resetFilters: "フィルターをリセット",
        .copyAsDataURI: "Base64 Data URI としてコピー",
        .showQRCode: "QR コード",
        .scanWithPhone: "スマホでスキャン",
        .launchAtLoginToggle: "ログイン時に Klipra を自動起動",
        .shortcutNewSnippet: "新規スニペットを作成",
        .shortcutJumpEdge: "最初 / 最後のカードへ移動",
        .toastSnippetCreated: "スニペットを保存しました",

        .copyQRImage: "QR 画像をコピー",
        .saveQRImage: "PNG を保存",
        .qrCopiedToast: "QR コード画像をコピーしました",
        .qrSavedToast: "QR コード PNG を保存しました",
        .dataURITitle: "Base64 / Data URI",
        .dataURIFormatDataURI: "Data URI",
        .dataURIFormatHTML: "HTML <img> タグ",
        .dataURIFormatCSS: "CSS 背景画像",
        .dataURIFormatMarkdown: "Markdown 画像",
        .dataURIFormatRawBase64: "生 Base64 文字列",
        .copySelectedFormat: "%@ をコピー",
        .toastDataURICopied: "%@ をコピーしました（%@）",

        .wcagContrast: "WCAG コントラスト",
        .shadePalette: "明暗パレット（クリックでコピー）",
        .fitToWindow: "フィット",
        .formatJSON: "JSON 整形",
        .linesCountFormat: "%d 行",
        .ocrMatchPrefix: "OCR 一致",

        .addToQueue: "ペーストキューに追加",
        .removeFromQueue: "キューから削除",
        .pasteQueueLabel: "キュー: %d 件",
        .pasteNextQueue: "次をペースト",
        .queueRecordTooltip: "キュー録画モード（コピーを自動で順番に追加）",
        .clearQueue: "キューを空にする",
        .undoDelete: "削除を取り消す",
        .secretBadge: "機密情報",
        .revealSecret: "表示",
        .hideSecret: "隠す",
        .maskSensitiveToggle: "API キー・JWT・秘密鍵をカード上で自動マスク",
        .shortcutPasteQueue: "ペーストキューの次をペースト",
        .shortcutUndoDelete: "直前の削除を取り消す",
        .toastClipDeletedUndoHint: "削除しました（⌘Z で取り消し）",
        .toastUndoRestored: "削除したクリップを復元しました",
        .toastAddedToQueue: "ペーストキューに追加しました (#%d)",
        .toastRemovedFromQueue: "ペーストキューから削除しました",
        .toastQueueRecordingOn: "キュー録画 ON — コピー後に ⌘V で順番にペースト",
        .toastQueueRecordingOff: "キュー録画 OFF",
        .toastQueueCleared: "ペーストキューをクリアしました",
        .toastQueuePastedRemaining: "ペースト完了・次を準備済み（⌘V • 残り %d 件）",
        .toastQueueCompleted: "ペーストキューをすべて完了しました",
        .toastQueueCopiedRemaining: "キューの次をコピーしました — ⌘V でペースト（残り %d 件）",
        .toastQueueCopiedCompleted: "キューの最後をコピーしました — ⌘V でペースト",
        .toastQueueEmpty: "ペーストキューは空です",
        .queueRecordingBadge: "録画中",
        .queueCommandVHint: "キュー有効時はそのまま ⌘V で順番にペーストできます",
        .queueNeedAccessibilityHint: "⌘V 自動送りにはアクセシビリティ権限が必要です",

        .queueUpNext: "次にペースト",
        .queueReadyCommandV: "⌘V で貼付",
        .queueSkipNext: "スキップ",
        .queuePromoteFirst: "先頭へ移動",
        .queueReverseOrder: "順序を反転",
        .queueStartRecording: "キュー開始",
        .queueStopRecording: "録画停止",
        .queueWidgetEmptyHint: "他アプリでコピーした内容が順番にここへ追加されます。",
        .queueOptionClickHint: "⌥クリックでカードをキュー追加",

        .appearanceLabel: "外観テーマ",
        .appearanceSystem: "システムに従う",
        .appearanceLight: "ライト",
        .appearanceDark: "ダーク",
        .cardDensityLabel: "カードサイズ",
        .densityCompact: "コンパクト",
        .densityComfortable: "標準",
        .densitySpacious: "ゆったり",
        .eyedropperTooltip: "画面からカラーを抽出（スポイト）",
        .eyedropperSourceName: "カラーピッカー",
        .toastColorPicked: "カラー %@ を取得しました（コピー済み）",
        .editCollection: "コレクションを編集",
        .toastAddedToCollection: "「%@」に追加しました",
        .pruneOrphanedCache: "不要キャッシュを削除",
        .toastPrunedMedia: "%d 件の不要キャッシュを削除しました",
        .collectionsCountLabel: "コレクション数",
        .mediaClipsCountLabel: "画像・スクリーンショット",
        .shortcutCycleTabs: "フィルタータブ切替",

        .selectedCountFormat: "%d 件選択中",
        .mergeAndPaste: "結合してペースト",
        .addAllToQueue: "すべてキューへ",
        .pinAll: "すべてピン留め",
        .deleteSelected: "一括削除",
        .toastMergedPasted: "%d 件を結合してペーストしました",
        .toastMergedCopied: "%d 件を結合コピーしました（⌘V でペースト）",
        .toastBatchAddedToQueue: "%d 件をペーストキューに追加しました",
        .toastBatchPinned: "%d 件をピン留めしました",
        .toastBatchDeleted: "%d 件を削除しました（⌘Z で取り消し）",
        .copyCleanURL: "クリーン URL をコピー",
        .queryParamsLabel: "クエリパラメータ",
        .trackingParamTag: "トラッキング",
        .unixTimestampLabel: "Unix タイムスタンプ",
        .localTimeLabel: "ローカル",
        .utcTimeLabel: "UTC",
        .shortcutSelectAll: "表示中のカードをすべて選択",

        .transformTitleCase: "タイトルケース (Title Case)",
        .transformCamelCase: "キャメルケース (camelCase)",
        .transformSnakeCase: "スネークケース (snake_case)",
        .transformKebabCase: "ケバブケース (kebab-case)",
        .transformSortLines: "行をソート (A→Z)",
        .transformDeduplicateLines: "重複行を削除",
        .transformMinifyJSON: "JSON を圧縮",
        .transformURLEncode: "URL エンコード",
        .transformURLDecode: "URL デコード",
        .transformBase64Encode: "Base64 エンコード",
        .transformBase64Decode: "Base64 デコード",
        .jwtInspectorTitle: "JWT トークン解析",
        .jwtExpiredBadge: "期限切れ",
        .jwtValidBadge: "有効",
        .jwtHeaderLabel: "Header",
        .jwtPayloadLabel: "Payload",
        .base64DecodedTitle: "Base64 デコード結果",
        .templateBadge: "テンプレート",
        .templatePreviewTitle: "テンプレート展開プレビュー",
        .insertVariableLabel: "変数:",
        .toastTransformFailed: "この変換は現在の内容に適用できません",

        .secretExpireLabel: "未ピン機密データの自動削除",
        .secretExpireNever: "自動削除しない",
        .secretExpireMinutesFormat: "%d 分後",
        .pinToTopFirstToggle: "ピン留めクリップを常に先頭に表示",
        .copyRetina1x: "1× (50%) コピー",
        .copyJPEG: "JPEG コピー",
        .toastCopied1xImage: "1× 縮小画像をコピーしました（%d×%d）",
        .toastCopiedJPEGImage: "圧縮 JPEG をコピーしました（%@）",
        .dominantPaletteLabel: "抽出パレット",
        .colorHarmonyLabel: "カラーハーモニー",
        .tailwindApproxLabel: "Tailwind 近似色",
        .addTagPlaceholder: "+ #タグ",
        .duplicateClip: "クリップを複製",
        .toastClipDuplicated: "クリップを複製しました",

        .recentSearchesLabel: "最近の検索",
        .clearSearchHistory: "履歴を消去",
        .todayStatsFormat: "本日 %d 件",
        .notchSearchPlaceholder: "シェルフを検索...",

        .queuePauseToggle: "⌘V 一時停止",
        .queueResumeToggle: "⌘V 再開",
        .queuePausedBadge: "一時停止",
        .queueAfterPasteLabel: "貼付後:",
        .markdownRendered: "Markdown",
        .markdownRaw: "原文",
        .textStatsFormat: "%d 文字 • %d 語 • %d 行 • %@",
        .exportClipFile: "ファイル書き出し...",
        .toastClipExported: "ファイルを書き出しました",
        .cheatSheetTitle: "キーボードショートカット",
        .shortcutCheatSheet: "ショートカット一覧",
        .shortcutCopyOnly: "閉じずにコピー",
        .shortcutDuplicate: "選択クリップを複製",
        .shortcutPageJump: "4枚ずつページ移動",

        .tabInsights: "統計",
        .insightsTotalClips: "総クリップ数",
        .insightsTotalReuses: "累計コピー回数",
        .insightsPinnedCount: "ピン留め",
        .insightsOCRIndexed: "OCR 済画像",
        .insightsTypeBreakdown: "コンテンツ内訳",
        .insightsTopApps: "よく使うアプリ",
        .toastBackupFailed: "バックアップの読み込み・書き出しに失敗しました",

        .notchDroppedSaved: "保存しました",
        .notchCopiedBadge: "取得済",
        .notchPastedBadge: "貼付済",
        .notchFooterSwitch: "切替",
        .notchFooterPaste: "貼付",
        .notchFooterPreview: "プレビュー",
        .notchFooterTab: "タブ",
        .notchDropHint: "ファイル・画像・テキスト",
        .notchKeepOpenTooltip: "開いたまま固定 (L)",
        .notchKeepOpenActive: "固定中",
        .notchSearchAllTypes: "すべて",

        .searchSyntaxHintTooltip: "検索構文",
        .extractEntitiesTitle: "抽出",
        .extractURLsFormat: "%d 件のURLをコピー",
        .extractEmailsFormat: "%d 件のメールをコピー",
        .extractColorsFormat: "%d 件の色をコピー",
        .filterByThisAppFormat: "%@ で絞り込む",
        .queueCopyAllMerged: "残りを結合してコピー",
        .toastQueueMergedCopied: "%d 件のキューを結合コピーしました",
        .storageDiskUsageLabel: "ディスク使用量",
        .cleanOrphanCache: "キャッシュ整理",
        .toastCacheCleanedFormat: "%d 件の不要キャッシュを削除しました",
        .toastCacheAlreadyClean: "キャッシュは既にクリーンです",
        .insightsLast7Days: "過去7日間のアクティビティ",
        .contrastPreviewLabel: "コントラストプレビュー",
        .secureHTTPSBadge: "HTTPS 安全",
        .insecureHTTPBadge: "HTTP",
        .copyMarkdownImage: "Markdown をコピー",
        .notchResetFilters: "フィルタをリセット",

        .transformStripMarkdown: "Markdown を除去",
        .transformEscapeJSON: "JSON エスケープ",
        .transformUnescapeJSON: "JSON アンエスケープ",
        .transformSlugify: "URL スラッグ化",
        .cronScheduleTitle: "Cron スケジュール",
        .ipAddressBadge: "IP アドレス",
        .uuidBadge: "UUID",
        .rotateImage90: "90°回転してコピー",
        .copyGrayscaleImage: "グレースケールでコピー",
        .toastCopiedRotatedImage: "90°回転した画像をコピーしました",
        .toastCopiedGrayscaleImage: "グレースケール画像をコピーしました",
        .exportMarkdownReport: "Markdown で書き出し...",
        .toastMarkdownExported: "%d 件を Markdown に書き出しました",
        .resetDefaultShortcuts: "デフォルトに戻す",
        .toastShortcutsReset: "ショートカットを初期化しました",
        .imageMoreTools: "画像ツール",
        .transformReverseLines: "行を逆順に並べ替え",
        .transformNumberLines: "行番号を追加",
        .transformRemoveEmptyLines: "空行を削除",
        .transformSHA256: "SHA-256 ハッシュ",
        .mathResultTitle: "計算結果",
        .curlRequestTitle: "cURL リクエスト",
        .curlHeadersCountFormat: "ヘッダー %d 件",
        .flipImageHorizontal: "左右反転してコピー",
        .flipImageVertical: "上下反転してコピー",
        .toastCopiedFlippedImage: "反転画像をコピーしました",
        .removeDuplicateClips: "重複履歴を統合",
        .toastDuplicatesMergedFormat: "%d 件の重複を統合しました",
        .toastNoDuplicatesFound: "重複するクリップはありません",
        .svgDimensionsLabel: "ベクターサイズ",
        .qrCorrectionLevelLabel: "誤り訂正",
        .readingTimeFormat: "約 %d 分で読了",
        .shortcutCopyPlainOnly: "プレーンテキスト / OCR のみコピー",
        .shortcutResetFilters: "すべてのフィルターを解除",
        .shortcutPreviewSave: "プレビューを保存 / 書き出し",
        .toastFiltersReset: "すべてのフィルターを解除しました",
        .notchVisualStyleLabel: "外観スタイル",
        .notchStyleObsidian: "オブシディアン",
        .notchStyleFrosted: "フロストガラス",
        .notchStyleAurora: "オーロラネオン",
        .notchStyleMinimal: "ミニマルマット",
        .notchExternalDisplayLabel: "外部ディスプレイ",
        .notchExternalAutoHide: "上端バー自動隠し（メニューバー非干渉）",
        .notchExternalBelowMenuBar: "メニューバー下にフロート",
        .notchExternalBuiltInOnly: "内蔵ノッチ画面のみ",
        .notchExternalTopEdge: "全画面で上端に固定",
        .notchTriggerModeLabel: "展開トリガー",
        .notchTriggerHoverClick: "ホバー + クリック",
        .notchTriggerHoverFast: "高速ホバー",
        .notchTriggerClickOnly: "クリック / ショートカットのみ",
        .notchDoubleClickPasteToggle: "折りたたみバーをダブルクリックで最新をペースト",
        .notchSwitchStyleMenu: "ノッチスタイル切替",
        .notchPasteLatestAction: "最新クリップをペースト",
        .notchStyleTitanium: "チタニウム",
        .notchStyleCyberNeon: "サイバーネオン",
        .notchShelfSizeLabel: "シェルフサイズ",
        .notchSizeCompact: "コンパクト",
        .notchSizeStandard: "標準",
        .notchSizeSpacious: "ワイド",
        .notchCollapseDelayLabel: "自動収納スピード",
        .notchDelayFast: "速い (0.28秒)",
        .notchDelayBalanced: "バランス (0.45秒)",
        .notchDelayRelaxed: "ゆったり (0.85秒)",
        .notchShowCapturePulseToggle: "コピー時にノッチでプレビューパルスを表示",
        .notchHideInFullScreenToggle: "フルスクリーンアプリ・動画再生時は自動非表示",
        .notchExternalAutoHideDesc: "外部画面では上端3.5ptのスリムバーになり、メニューバー操作を一切妨げません。",
        .notchExternalBelowMenuBarDesc: "メニューバーの真下に角丸フロート表示され、アイコンと重なりません。",
        .notchExternalBuiltInOnlyDesc: "物理ノッチのある内蔵MacBookディスプレイのみに表示します。",
        .notchExternalTopEdgeDesc: "すべての接続ディスプレイの上端中央にクラシックピルを表示します。",
        .notchTestExpandButton: "ノッチ展開をテスト",
        .notchSwitchDisplayModeMenu: "外部ディスプレイ表示",
        .notchSwitchTriggerMenu: "展開トリガー",
        .notchSwitchSizeMenu: "シェルフサイズ",
        .notchPasteLatestPlainAction: "最新をプレーンテキストでペースト",
        .notchClickToStashHint: "ドロップ / クリックで保存",
        .notchQueueBarTitle: "連続ペーストキュー",
        .notchQueuePasteNext: "次をペースト",
        .notchPeekHint: "クリックで貼付",
        .notchStyleSwitchedFormat: "ノッチスタイル：%@",
        .notchCycleStyleTooltip: "ノッチスタイル切替 (⌘S)",
        .notchPausedIndicator: "一時停止中",
        .notchDropPanelPrompt: "Klipra シェルフに追加",
        .notchStyleSunsetGlow: "サンセット",
        .notchStyleEmeraldGlass: "エメラルドグラス",
        .notchAccentTintLabel: "アクセント発光",
        .notchAccentDynamic: "自動連動",
        .notchAccentIndigo: "インディゴ",
        .notchAccentRose: "ローズ",
        .notchAccentEmerald: "エメラルド",
        .notchAccentAmber: "アンバー",
        .notchAccentCyan: "シアン",
        .notchAccentMonochrome: "モノクロ",
        .notchCardStyleLabel: "カードスタイル",
        .notchCardRichVisual: "リッチビジュアル",
        .notchCardGlassMinimal: "グラスミニマル",
        .notchCardCompactList: "高密度コンパクト",
        .notchAnimationStyleLabel: "モーション物理",
        .notchAnimSilky: "リキッドネイティブ",
        .notchAnimSnappy: "スナッピー",
        .notchAnimBouncy: "バウンシー",
        .notchAnimMinimal: "クリスプリニア",
        .notchWhisperStyleLabel: "外部ハンドル形状",
        .notchWhisperSubtleGlow: "グロウバー",
        .notchWhisperMinimalLine: "ヘアライン",
        .notchWhisperPillDot: "3ドット",
        .notchStyleDrawerTooltip: "ライブスタイル切替リボン (⌘S 循環)",
        .notchInlineInspectTitle: "クイック検視",
        .notchOpenInTimelineAction: "フルプレビュー",
        .notchSmartOpenURL: "URLを開く",
        .notchSmartCopyOCR: "OCRコピー",
        .notchSmartCopyRGB: "RGBコピー",
        .notchSmartRevealFinder: "Finderで表示",
        .notchSmartPrettyJSON: "JSON整形",
        .notchSmartPlainPaste: "プレーン貼付",
        .notchEmptyTakeScreenshot: "スクリーンショット",
        .notchEmptyPickColor: "カラーピック",
        .notchEmptyPinLatest: "最新をピン留め",
        .notchModifierClickHint: "⇧クリック純文 · ⌘コピー · ⌥キュー",
        .notchModeSectionLabel: "フォーム & 操作モード",
        .notchModeCarousel: "フィルムストリップ",
        .notchModeCarouselDesc: "ドロップ収納＋横並びビジュアルフィルム帯",
        .notchModeCommandList: "スプリット検査",
        .notchModeCommandListDesc: "左リスト＋右リアルタイム詳細プレビュー",
        .notchModeWingTabs: "ウィングタブ",
        .notchModeWingTabsDesc: "画面を遮らない超薄型バー＆ホイール瞬切",
        .notchDropStash: "履歴に保存",
        .notchDropQueue: "キューに追加",
        .notchDropOCR: "OCR 文字抽出",
        .notchCopyOCR: "OCR コピー",
        .notchWingScrollHint: "スクロール / ←→",
        .tabAbout: "このアプリについて",
        .aboutTagline: "ネイティブ＆ローカルファーストの macOS ビジュアルクリップボード＆ノッチシェルフ",
        .sectionSoftwareUpdate: "ソフトウェアアップデート",
        .autoCheckUpdatesToggle: "自動的にアップデートを確認",
        .checkForUpdatesButton: "アップデートを確認",
        .updateCheckingStatus: "アップデートを確認中…",
        .updateUpToDateStatus: "最新バージョンです",
        .updateAvailableFormat: "新しいバージョン v%@ が利用可能です",
        .updateInstallNowButton: "ダウンロードしてインストール",
        .updateViewOnGitHub: "リリースを見る",
        .updateDownloadingFormat: "アップデートをダウンロード中… %d%%",
        .updateInstallingStatus: "インストールして再起動中…",
        .updateHomebrewHint: "Homebrew アップグレード",
        .aboutGitHubRepo: "GitHub",
        .aboutReportIssue: "問題を報告",
        .aboutLicenseLabel: "Apache-2.0 ライセンス",
        .notchSwitchModeMenu: "ノッチ形態切替",
        .notchCycleModeTooltip: "ノッチ形態を切替",
        .notchModeSwitchedFormat: "モード：%@",
        .notchAdvancedOptionsLabel: "詳細オプション",
        .notchCommandSearchPlaceholder: "キーワードで絞り込み...",
        .notchGridDropHint: "ファイルをドロップまたはクリックで保存",
        .notchGridFooterNav: "2D 移動",
        .queueCollapseToPill: "コンパクト表示に折りたたむ",
        .menuFile: "ファイル",
        .menuEdit: "編集",
        .menuWindow: "ウインドウ",
        .menuHideAppFormat: "%@ を隠す",
        .menuHideOthers: "ほかを隠す",
        .menuShowAll: "すべてを表示",
        .menuUndo: "取り消す",
        .menuRedo: "やり直す",
        .menuCut: "カット",
        .menuSelectAll: "すべてを選択",
        .menuMinimize: "しまう",
        .menuZoom: "拡大/縮小",
        .menuBringAllToFront: "すべてを手前に移動",
        .shortcutMultiSelect: "複数カードを選択"
    ]
}
