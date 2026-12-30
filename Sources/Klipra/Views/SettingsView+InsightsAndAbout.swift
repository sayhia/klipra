import AppKit
import SwiftUI

extension SettingsView {
    // MARK: - Insights Dashboard

    var insightsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 4 KPI Cards
                HStack(spacing: 10) {
                    kpiCard(title: store.t(.insightsTotalClips), value: "\(store.clips.count)", icon: "tray.full", tint: .secondary)
                    kpiCard(title: store.t(.insightsTotalReuses), value: "\(store.totalCopyInteractions)", icon: "arrow.triangle.2.circlepath", tint: .secondary)
                    kpiCard(title: store.t(.insightsPinnedCount), value: "\(store.count(for: .pinned))", icon: "pin", tint: .secondary)
                    kpiCard(title: store.t(.insightsOCRIndexed), value: "\(store.ocrIndexedCount)", icon: "text.viewfinder", tint: .secondary)
                }

                // Last 7 Days Activity Bar Chart
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.t(.insightsLast7Days))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)

                    let days = store.last7DaysActivityBreakdown
                    let maxCount = max(1, days.map(\.count).max() ?? 1)
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(days) { point in
                            InsightsActivityBar(point: point, maxCount: maxCount)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }

                // Content Type Breakdown Bar Chart
                if !store.clips.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t(.insightsTypeBreakdown))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        let total = max(1, store.clips.count)
                        VStack(spacing: 6) {
                            ForEach(ClipType.allCases) { type in
                                let c = store.count(for: .type(type))
                                if c > 0 {
                                    HStack(spacing: 8) {
                                        Image(systemName: type.systemImage)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(type.accentColor)
                                            .frame(width: 16)
                                        Text(type.localizedName(in: store.language))
                                            .font(.system(size: 11.5, weight: .medium))
                                            .frame(width: 82, alignment: .leading)
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(Color.primary.opacity(0.06))
                                                Capsule()
                                                    .fill(type.accentColor.opacity(0.82))
                                                    .frame(width: max(6, geo.size.width * CGFloat(c) / CGFloat(total)))
                                                    .animation(KlipraMotion.gentle(reduceMotion: reduceMotion), value: c)
                                            }
                                        }
                                        .frame(height: 6.5)
                                        Text("\(c)")
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                            .frame(width: 30, alignment: .trailing)
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }

                // Top Source Apps
                let topApps = store.topSourceAppsBreakdown
                if !topApps.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.t(.insightsTopApps))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        VStack(spacing: 5) {
                            let totalClips = max(1, store.clips.count)
                            ForEach(Array(topApps.enumerated()), id: \.element.app) { idx, entry in
                                let pct = Int(round(Double(entry.count) / Double(totalClips) * 100))
                                InsightsSourceAppRow(
                                    rank: idx + 1,
                                    appName: entry.app,
                                    icon: store.sourceAppIcon(for: entry.bundleID),
                                    countText: store.tf(.clipsCountFormat, entry.count),
                                    sharePercent: pct
                                )
                            }
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }
            }
            .padding(16)
        }
    }

    private func kpiCard(title: String, value: String, icon: String, tint: Color) -> some View {
        InsightsKPICard(title: title, value: value, icon: icon, tint: tint)
    }

    // MARK: - About & Software Updates

    var aboutTab: some View {
        Form {
            // Relocated Brand Hero Card (Icon + Name + Version + Architecture)
            Section {
                HStack(spacing: 14) {
                    aboutAppIconView
                        .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(store.t(.appName))
                                .font(.system(size: 19, weight: .bold, design: .rounded))

                            SettingsVersionCopyBadge(label: appVersionLabel, copyTooltip: store.t(.copy)) {
                                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                                store.copyRawValue("\(store.t(.appName)) \(appVersionLabel) (\(updater.architectureLabel))", label: appVersionLabel)
                            }
                            .accessibilityLabel("\(store.t(.copy)) \(appVersionLabel)")

                            Text(updater.architectureLabel)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }

                        Text(store.t(.aboutTagline))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            }

            // Software Update Section (Auto-Check + Live GitHub Releases Self-Updater)
            Section(store.t(.sectionSoftwareUpdate)) {
                Toggle(store.t(.autoCheckUpdatesToggle), isOn: $store.settings.autoCheckUpdates)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        updateStatusLabel
                        Spacer()
                        updatePrimaryActionControls
                    }

                    if case .available(let release) = updater.status, !release.releaseNotes.isEmpty {
                        ScrollView {
                            Text(release.releaseNotes)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxHeight: 88)
                        .padding(9)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    if case .downloading(let progress, _) = updater.status {
                        VStack(alignment: .leading, spacing: 4) {
                            ProgressView(value: progress)
                                .progressViewStyle(.linear)
                            HStack {
                                Text(store.tf(.updateDownloadingFormat, Int(round(progress * 100))))
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button(store.t(.cancel)) {
                                    updater.cancelActiveDownload()
                                }
                                .controlSize(.mini)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)

                // Convenient 1-click copy Homebrew upgrade command
                HStack(spacing: 8) {
                    Text(store.t(.updateHomebrewHint))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("brew upgrade --cask sayhia/tap/klipra")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        store.copyRawValue("brew update && brew upgrade --cask sayhia/tap/klipra", label: "Homebrew")
                        copiedBrewToken += 1
                        let expected = copiedBrewToken
                        withAnimation(KlipraMotion.micro) {
                            copiedBrewCommand = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
                            guard copiedBrewToken == expected else { return }
                            withAnimation(KlipraMotion.contentSwitch) {
                                copiedBrewCommand = false
                            }
                        }
                    } label: {
                        Image(systemName: copiedBrewCommand ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: copiedBrewCommand ? .bold : .regular))
                            .contentTransition(.symbolEffect(.replace))
                            .foregroundStyle(copiedBrewCommand ? Color(nsColor: .systemGreen) : .primary)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help(store.t(.copy))
                    .accessibilityLabel(store.t(.copy))
                }
            }

            // Links & Open Source Info
            Section {
                HStack(spacing: 10) {
                    Button {
                        NSWorkspace.shared.open(UpdateService.repoWebURL)
                    } label: {
                        Label(store.t(.aboutGitHubRepo), systemImage: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        NSWorkspace.shared.open(UpdateService.issuesWebURL)
                    } label: {
                        Label(store.t(.aboutReportIssue), systemImage: "exclamationmark.bubble")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button {
                        NSWorkspace.shared.open(UpdateService.licenseWebURL)
                    } label: {
                        Text(store.t(.aboutLicenseLabel))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
                    .klipraHoverEffect(idleOpacity: 0.80, hoverOpacity: 1.0)
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
        .animation(KlipraMotion.gentle(reduceMotion: reduceMotion), value: updater.status)
        .onDisappear {
            copiedBrewToken += 1
            copiedBrewCommand = false
        }
    }

    @ViewBuilder
    private var aboutAppIconView: some View {
        if let appIcon = NSApp.applicationIconImage, updater.isRunningFromAppBundle {
            Image(nsImage: appIcon)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                    )
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.82))
            }
        }
    }

    @ViewBuilder
    private var updateStatusLabel: some View {
        switch updater.status {
        case .idle:
            Label(appVersionLabel, systemImage: "sparkles")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        case .checking:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.t(.updateCheckingStatus))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        case .upToDate(let checkedAt):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color(nsColor: .systemGreen))
                Text("\(store.t(.updateUpToDateStatus)) (\(appVersionLabel))")
                    .font(.system(size: 12, weight: .medium))
                Text("· \(checkedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 10.5, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        case .available(let release):
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Color(nsColor: .systemGreen))
                Text(store.tf(.updateAvailableFormat, release.version))
                    .font(.system(size: 12.5, weight: .semibold))
                    .monospacedDigit()
            }
        case .downloading(let progress, _):
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.tf(.updateDownloadingFormat, Int(round(progress * 100))))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        case .installing:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                Text(store.t(.updateInstallingStatus))
                    .font(.system(size: 12, weight: .medium))
            }
        case .failed(let message):
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    @ViewBuilder
    private var updatePrimaryActionControls: some View {
        switch updater.status {
        case .available(let release):
            HStack(spacing: 6) {
                Button(store.t(.updateViewOnGitHub)) {
                    NSWorkspace.shared.open(release.htmlURL)
                }
                .controlSize(.small)

                Button(store.t(.updateInstallNowButton)) {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                    updater.downloadAndInstallUpdate {
                        store.flushPendingPersistence()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        case .checking, .downloading, .installing:
            EmptyView()
        default:
            Button(store.t(.checkForUpdatesButton)) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                updater.checkForUpdates(userInitiated: true)
            }
            .controlSize(.small)
        }
    }
}

private struct InsightsKPICard: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(isHovering ? 0.065 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(isHovering ? 0.14 : 0.08), lineWidth: 0.8)
        )
        .offset(y: isHovering && !reduceMotion ? -1.5 : 0)
        .animation(KlipraMotion.hover, value: isHovering)
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
}

private struct InsightsActivityBar: View {
    let point: ClipboardStore.DailyActivityPoint
    let maxCount: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 4) {
            Text(point.count > 0 ? "\(point.count)" : "")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle((point.isToday || isHovering) ? Color.primary : .secondary)
                .frame(height: 12)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(
                    point.isToday
                        ? Color.accentColor
                        : Color.primary.opacity(isHovering ? 0.36 : 0.20)
                )
                .frame(height: max(4, 58 * CGFloat(point.count) / CGFloat(maxCount)))
                .animation(KlipraMotion.gentle(reduceMotion: reduceMotion), value: point.count)

            Text(point.label)
                .font(.system(size: 9.5, weight: (point.isToday || isHovering) ? .semibold : .regular, design: .monospaced))
                .foregroundStyle((point.isToday || isHovering) ? .primary : .secondary)
        }
        .frame(maxWidth: .infinity)
        .animation(KlipraMotion.hover, value: isHovering)
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(point.label): \(point.count)")
    }
}

private struct InsightsSourceAppRow: View {
    let rank: Int
    let appName: String
    let icon: NSImage?
    let countText: String
    let sharePercent: Int

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 9) {
            Text("\(rank)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(rank == 1 ? Color.accentColor : .secondary)
                .frame(width: 16, height: 16)
                .background(
                    Circle()
                        .fill(rank == 1 ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }
            Text(appName)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Text("\(sharePercent)%")
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(rank == 1 ? Color.accentColor : .secondary)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background((rank == 1 ? Color.accentColor : Color.primary).opacity(0.08), in: Capsule())
            Text(countText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.secondary)
                .frame(minWidth: 52, alignment: .trailing)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovering ? Color.primary.opacity(0.055) : Color.clear)
        )
        .animation(KlipraMotion.hover, value: isHovering)
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
    }
}


private struct SettingsVersionCopyBadge: View {
    let label: String
    let copyTooltip: String
    let action: () -> Void
    @State private var isHovering: Bool = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.primary.opacity(isHovering ? 1.0 : 0.85))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Color.primary.opacity(isHovering ? 0.12 : 0.07),
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(isHovering ? 0.22 : 0.11), lineWidth: 0.6)
                )
                .animation(KlipraMotion.hover, value: isHovering)
        }
        .buttonStyle(KlipraTactilePressStyle(pressedScale: 0.95))
        .onHover { isHovering = $0 }
        .onDisappear { isHovering = false }
        .help(copyTooltip)
        .accessibilityLabel("\(copyTooltip) \(label)")
    }
}
