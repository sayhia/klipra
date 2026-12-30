import AppKit
import SwiftUI

extension SettingsView {
    // MARK: - Privacy

    var privacyTab: some View {
        Form {
            Section(store.t(.tabPrivacy)) {
                Toggle(store.t(.ignoreConcealedToggle), isOn: $store.settings.ignoreConcealedContent)
                Toggle(store.t(.maskSensitiveToggle), isOn: $store.settings.maskSensitiveTokens)

                Picker(store.t(.secretExpireLabel), selection: $store.settings.secretAutoExpireMinutes) {
                    Text(store.t(.secretExpireNever)).tag(0)
                    Text(store.tf(.secretExpireMinutesFormat, 5)).tag(5)
                    Text(store.tf(.secretExpireMinutesFormat, 15)).tag(15)
                    Text(store.tf(.secretExpireMinutesFormat, 60)).tag(60)
                }
            }

            Section(store.t(.ignoredAppsTitle)) {
                ForEach(store.settings.ignoredBundleIDs, id: \.self) { bundleID in
                    HStack(spacing: 8) {
                        if let appIcon = store.sourceAppIcon(for: bundleID) {
                            Image(nsImage: appIcon)
                                .resizable()
                                .frame(width: 18, height: 18)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        } else {
                            Image(systemName: "hand.raised.app.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .frame(width: 18, height: 18)
                        }
                        Text(bundleID)
                            .font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                store.settings.ignoredBundleIDs.removeAll { $0 == bundleID }
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.red.opacity(0.85))
                                .frame(width: 22, height: 22)
                                .contentShape(Circle())
                                .klipraHoverEffect(idleOpacity: 0.82, hoverOpacity: 1.0, circleTint: .red.opacity(0.12))
                        }
                        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.88))
                        .help(store.t(.delete))
                        .accessibilityLabel(store.t(.delete))
                    }
                }

                HStack(spacing: 8) {
                    TextField(store.t(.bundleIDPlaceholder), text: $newIgnoredBundleID)
                        .textFieldStyle(.roundedBorder)
                        .modifier(KlipraShakeEffect(animatableData: reduceMotion ? 0 : bundleIDShakeTrigger))
                        .onSubmit {
                            addIgnoredBundleID()
                        }
                    Button(store.t(.add)) {
                        addIgnoredBundleID()
                    }
                    .disabled(newIgnoredBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func addIgnoredBundleID() {
        let trimmed = newIgnoredBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !store.settings.ignoredBundleIDs.contains(trimmed) else {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            withAnimation(KlipraMotion.snappy(reduceMotion: reduceMotion)) {
                bundleIDShakeTrigger += 1
            }
            return
        }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
            store.settings.ignoredBundleIDs.append(trimmed)
        }
        newIgnoredBundleID = ""
    }

    // MARK: - OCR & Storage

    var ocrAndStorageTab: some View {
        Form {
            Section(store.t(.sectionScreenshotsOCR)) {
                Toggle(store.t(.watchScreenshotsToggle), isOn: $store.settings.watchScreenshotsFolder)
                Toggle(store.t(.autoOCRToggle), isOn: $store.settings.autoOCREnabled)
                LabeledContent(store.t(.watchedFolderLabel)) {
                    Text(ScreenshotWatcher.resolveMacOSScreenshotDirectory().path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Section(store.t(.sectionLocalStorage)) {
                LabeledContent(store.t(.storedClipsLabel)) {
                    Text(store.tf(.clipsCountFormat, store.clips.count))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                LabeledContent(store.t(.collectionsCountLabel)) {
                    Text("\(store.collections.count)")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                LabeledContent(store.t(.mediaClipsCountLabel)) {
                    let mediaCount = store.count(for: .type(.image)) + store.count(for: .type(.screenshot))
                    Text("\(mediaCount)")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                LabeledContent(store.t(.storageDiskUsageLabel)) {
                    Text(diskUsageText)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button(store.t(.revealDataFolder)) {
                            NSWorkspace.shared.open(store.storage.baseDirectory)
                        }
                        Button(store.t(.exportBackup)) {
                            store.presentExportBackupPanel()
                        }
                        Button(store.t(.importBackup)) {
                            store.presentImportBackupPanel()
                            refreshDiskUsageAfterPersist()
                        }
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        Button(store.t(.exportMarkdownReport)) {
                            store.exportFilteredClipsAsMarkdown()
                        }
                        .disabled(store.clips.isEmpty)
                        Button(store.t(.cleanOrphanCache)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            store.pruneOrphanedMediaFiles()
                            refreshDiskUsage()
                        }
                        Button(store.t(.removeDuplicateClips)) {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                _ = store.removeDuplicateClips()
                            }
                            refreshDiskUsageAfterPersist()
                        }
                        .disabled(store.clips.count < 2)
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        let hasUnpinned = store.count(for: .pinned) < store.clips.count
                        Button(
                            confirmingClearUnpinned ? "\(store.t(.clearUnpinned))?" : store.t(.clearUnpinned),
                            role: confirmingClearUnpinned ? .destructive : nil
                        ) {
                            if confirmingClearUnpinned {
                                clearUnpinnedConfirmToken += 1
                                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                    confirmingClearUnpinned = false
                                    store.clearHistory(keepPinned: true)
                                }
                                refreshDiskUsageAfterPersist()
                            } else {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                clearUnpinnedConfirmToken += 1
                                let expected = clearUnpinnedConfirmToken
                                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                                    confirmingClearUnpinned = true
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                                    guard clearUnpinnedConfirmToken == expected else { return }
                                    withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                                        confirmingClearUnpinned = false
                                    }
                                }
                            }
                        }
                        .disabled(!hasUnpinned)
                        Button(
                            confirmingClearAll ? "\(store.t(.clearAll))?" : store.t(.clearAll),
                            role: .destructive
                        ) {
                            if confirmingClearAll {
                                clearAllConfirmToken += 1
                                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                                withAnimation(KlipraMotion.contentSwitch(reduceMotion: reduceMotion)) {
                                    confirmingClearAll = false
                                    store.clearHistory(keepPinned: false)
                                }
                                refreshDiskUsageAfterPersist()
                            } else {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                                clearAllConfirmToken += 1
                                let expected = clearAllConfirmToken
                                withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                                    confirmingClearAll = true
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                                    guard clearAllConfirmToken == expected else { return }
                                    withAnimation(KlipraMotion.micro(reduceMotion: reduceMotion)) {
                                        confirmingClearAll = false
                                    }
                                }
                            }
                        }
                        .disabled(store.clips.isEmpty)
                        Spacer()
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
        .onDisappear {
            clearUnpinnedConfirmToken += 1
            clearAllConfirmToken += 1
            confirmingClearUnpinned = false
            confirmingClearAll = false
        }
    }

    private func refreshDiskUsageAfterPersist() {
        refreshDiskUsage()
        // `store.persistClips()` debounces JSON writes by 0.18s; re-sample once persisted so byte count is accurate.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            refreshDiskUsage()
        }
    }

}
