import AppKit
import SwiftUI

// MARK: - QR Code Studio Popover

struct QRCodePopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem
    let content: String

    @State private var copiedImageFeedback = false
    @State private var copiedTextFeedback = false
    @State private var reticleGlow = false
    @State private var correctionLevel: String = "M"
    @State private var cachedQRImage: NSImage? = nil
    @State private var isHoveringQR = false
    @State private var isHoveringCopy = false
    @State private var isHoveringSave = false

    private func refreshQRCode() {
        cachedQRImage = MediaUtilities.generateQRCode(
            from: content,
            dimension: 220,
            correctionLevel: correctionLevel
        )
    }

    var body: some View {
        VStack(spacing: 14) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "#6366F1") ?? .accentColor, Color(hex: "#EC4899") ?? .pink],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "qrcode")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 24, height: 24)

                Text(store.t(.showQRCode))
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                Picker(store.t(.qrCorrectionLevelLabel), selection: $correctionLevel) {
                    Text("M").tag("M")
                    Text("Q").tag("Q")
                    Text("H").tag("H")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 78)
                .controlSize(.mini)
                .help(store.t(.qrCorrectionLevelLabel))
                .accessibilityLabel(store.t(.qrCorrectionLevelLabel))

                Text(store.tf(.charsCountFormat, content.count))
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            // Styled QR Code Frame with Subtle Scanner Reticle Corners
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.14), radius: 14, y: 6)

                if let qrImage = cachedQRImage {
                    Image(nsImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(18)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.gray.opacity(0.6))
                        Text(store.t(.toastTransformFailed))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.gray)
                            .multilineTextAlignment(.center)
                    }
                    .padding(20)
                }

                ScannerReticleOverlay()
                    .stroke(
                        (Color(hex: "#6366F1") ?? .accentColor).opacity(reticleGlow ? 0.78 : 0.42),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                    )
                    .padding(7)
            }
            .frame(width: 224, height: 224)
            .scaleEffect(isHoveringQR ? 1.018 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isHoveringQR)
            .onHover { isHoveringQR = $0 }
            .onAppear {
                refreshQRCode()
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                    reticleGlow = true
                }
            }
            .onChange(of: correctionLevel) { _, _ in
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                refreshQRCode()
            }
            .onChange(of: content) { _, _ in
                refreshQRCode()
            }

            // Encoded Content Preview Pill
            VStack(spacing: 5) {
                Text(store.t(.scanWithPhone))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Image(systemName: item.type.systemImage)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(item.type.accentColor)

                    Text(content.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 11, design: item.type == .code ? .monospaced : .default))
                        .foregroundStyle(.primary.opacity(0.86))
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        store.copyRawValue(content, label: store.t(.copied))
                        triggerTextFeedback()
                    } label: {
                        Image(systemName: copiedTextFeedback ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(.system(size: 11.5))
                            .foregroundStyle(copiedTextFeedback ? .green : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(store.t(.copy))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Action Buttons: Copy QR Image + Save PNG
            HStack(spacing: 8) {
                Button {
                    store.copyQRCodeImage(from: content, correctionLevel: correctionLevel)
                    triggerImageFeedback()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: copiedImageFeedback ? "checkmark.circle.fill" : "photo.on.rectangle")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(copiedImageFeedback ? store.t(.copied) : store.t(.copyQRImage))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(copiedImageFeedback ? Color.green : Color.accentColor)
                            .brightness(isHoveringCopy ? 0.06 : 0)
                    )
                    .foregroundStyle(.white)
                    .scaleEffect(isHoveringCopy ? 1.015 : 1.0)
                    .animation(.easeOut(duration: 0.13), value: isHoveringCopy)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringCopy = $0 }
                .disabled(cachedQRImage == nil)
                .opacity(cachedQRImage == nil ? 0.45 : 1.0)

                Button {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    store.saveQRCodeImage(from: content, suggestedName: item.displayTitle, correctionLevel: correctionLevel)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(store.t(.saveQRImage))
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(isHoveringSave ? 0.13 : 0.08))
                    )
                    .scaleEffect(isHoveringSave ? 1.015 : 1.0)
                    .animation(.easeOut(duration: 0.13), value: isHoveringSave)
                }
                .buttonStyle(.plain)
                .onHover { isHoveringSave = $0 }
                .disabled(cachedQRImage == nil)
                .opacity(cachedQRImage == nil ? 0.45 : 1.0)
            }
        }
        .padding(16)
        .frame(width: 288)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: copiedImageFeedback)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: copiedTextFeedback)
    }

    private func triggerImageFeedback() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        copiedImageFeedback = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            copiedImageFeedback = false
        }
    }

    private func triggerTextFeedback() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        copiedTextFeedback = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            copiedTextFeedback = false
        }
    }
}

private struct ScannerReticleOverlay: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let corner: CGFloat = 14
        let r: CGFloat = 11

        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + corner + r))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + corner + r, y: rect.minY))

        // Top-right
        path.move(to: CGPoint(x: rect.maxX - corner - r, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + corner + r))

        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - corner - r))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - corner - r, y: rect.maxY))

        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + corner + r, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - corner - r))

        return path
    }
}

// MARK: - Base64 / Data URI Studio Popover

struct DataURIPopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipItem

    @Namespace private var formatNamespace
    @State private var selectedFormat: DataURIFormat = .dataURI
    @State private var copiedFeedback = false
    @State private var cachedPayload: DataURIPayload? = nil
    @State private var isHoveringCopy = false

    private var payload: DataURIPayload? {
        cachedPayload
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "#06B6D4") ?? .cyan, Color(hex: "#3B82F6") ?? .blue],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "curlybraces")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 24, height: 24)

                Text(store.t(.dataURITitle))
                    .font(.system(size: 13.5, weight: .semibold))

                Spacer()

                if let payload {
                    Text(payload.mimeType)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#06B6D4") ?? .cyan)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background((Color(hex: "#06B6D4") ?? .cyan).opacity(0.14), in: Capsule())

                    Text(payload.formattedByteSize)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            // Format Selector Pills (Liquid sliding indicator)
            HStack(spacing: 3) {
                ForEach(DataURIFormat.allCases) { format in
                    let isSelected = selectedFormat == format
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                            selectedFormat = format
                            copiedFeedback = false
                        }
                    } label: {
                        Text(format.shortLabel)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color.accentColor)
                                        .matchedGeometryEffect(id: "dataURIActiveFormat", in: formatNamespace)
                                }
                            }
                            .foregroundStyle(isSelected ? .white : .primary.opacity(0.78))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            // Monospaced Preview Box
            if let payload {
                let outputCount = payload.formattedCharacterCount(for: selectedFormat, title: item.displayTitle)
                VStack(alignment: .leading, spacing: 6) {
                    Text(payload.previewSnippet(for: selectedFormat, title: item.displayTitle, maxLength: 195))
                        .id(selectedFormat)
                        .transition(.opacity)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.88))
                        .lineSpacing(3)
                        .lineLimit(5)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack {
                        Text(store.t(selectedFormat.l10nKey))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(store.tf(.charsCountFormat, outputCount))
                            .font(.system(size: 10, design: .monospaced))
                            .contentTransition(.numericText())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(10)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }

            // Primary Copy Button with Animated Confirmation
            Button {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                store.copyAsDataURI(item, format: selectedFormat)
                copiedFeedback = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    copiedFeedback = false
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(copiedFeedback
                         ? store.t(.copied)
                         : store.tf(.copySelectedFormat, store.t(selectedFormat.l10nKey)))
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(copiedFeedback ? Color.green : Color.accentColor)
                        .brightness(isHoveringCopy ? 0.06 : 0)
                )
                .foregroundStyle(.white)
                .scaleEffect(isHoveringCopy ? 1.012 : 1.0)
                .animation(.easeOut(duration: 0.13), value: isHoveringCopy)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringCopy = $0 }
            .disabled(payload == nil)
        }
        .padding(16)
        .frame(width: 344)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: selectedFormat)
        .animation(.spring(response: 0.24, dampingFraction: 0.8), value: copiedFeedback)
        .onAppear {
            cachedPayload = store.dataURIPayload(for: item)
        }
        .onChange(of: item.id) { _, _ in
            cachedPayload = store.dataURIPayload(for: item)
        }
    }
}
