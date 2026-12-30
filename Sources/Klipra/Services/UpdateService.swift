import AppKit
import CryptoKit
import Foundation
import Security

struct GitHubReleaseAsset: Codable, Equatable {
    let name: String
    let browserDownloadURL: String
    let size: Int64?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }
}

struct GitHubReleasePayload: Codable, Equatable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let publishedAt: String?
    let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }
}

struct UpdateReleaseInfo: Equatable {
    let version: String
    let tagName: String
    let title: String
    let releaseNotes: String
    let htmlURL: URL
    let downloadURL: URL?
    let assetSizeBytes: Int64?
    let publishedDate: Date?
    /// File name of the matched `.zip` asset, used to look up its line in `SHA256SUMS.txt`.
    var assetName: String? = nil
    /// URL of the release's `SHA256SUMS.txt`; auto-install is refused without it.
    var checksumsURL: URL? = nil
}

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(UpdateReleaseInfo)
    case downloading(progress: Double, release: UpdateReleaseInfo)
    case installing(UpdateReleaseInfo)
    case failed(String)

    var availableRelease: UpdateReleaseInfo? {
        switch self {
        case .available(let info), .downloading(_, let info), .installing(let info):
            return info
        default:
            return nil
        }
    }

    var hasUpdateAvailable: Bool {
        availableRelease != nil
    }
}

@MainActor
final class UpdateService: ObservableObject {
    static let shared = UpdateService()

    static let repoOwner = "sayhia"
    static let repoName = "klipra"
    static let latestReleaseEndpoint = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
    static let repoWebURL = URL(string: "https://github.com/\(repoOwner)/\(repoName)")!
    private static let publishedAtFormatter = ISO8601DateFormatter()
    static let issuesWebURL = URL(string: "https://github.com/\(repoOwner)/\(repoName)/issues")!
    static let licenseWebURL = URL(string: "https://github.com/\(repoOwner)/\(repoName)/blob/main/LICENSE")!

    @Published private(set) var status: UpdateStatus = .idle
    @Published private(set) var lastCheckedAt: Date? = nil

    private var backgroundTimer: Timer?
    private var activeDownloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var downloadDelegate: UpdateDownloadDelegate?
    private var checksumTask: Task<Void, Never>?
    private var downloadGeneration: Int = 0
    private var isEnabledProvider: (() -> Bool)?

    private init() {}

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    var architectureLabel: String {
        #if arch(arm64)
        return "Apple Silicon (arm64)"
        #else
        return "Intel (x86_64)"
        #endif
    }

    var isRunningFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension.lowercased() == "app"
    }

    // MARK: - Background Scheduler

    func startBackgroundScheduler(isEnabled: @escaping () -> Bool) {
        self.isEnabledProvider = isEnabled
        backgroundTimer?.invalidate()

        // Gentle initial check 8 seconds after app launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
            guard let self, isEnabled() else { return }
            self.checkForUpdates(userInitiated: false)
        }

        // Periodic check every 24 hours
        let timer = Timer(timeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isEnabledProvider?() == true else { return }
                self.checkForUpdates(userInitiated: false)
            }
        }
        timer.tolerance = 3600
        RunLoop.main.add(timer, forMode: .common)
        self.backgroundTimer = timer
    }

    // MARK: - Check Latest GitHub Release

    func checkForUpdates(userInitiated: Bool = false) {
        if case .checking = status { return }
        if case .downloading = status { return }
        if case .installing = status { return }

        if !userInitiated, let last = lastCheckedAt, Date().timeIntervalSince(last) < 6 * 60 * 60 {
            return
        }

        if userInitiated {
            status = .checking
        }

        let currentVer = currentVersion
        Task { [weak self] in
            guard let self else { return }
            do {
                var request = URLRequest(url: Self.latestReleaseEndpoint)
                request.timeoutInterval = 15
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("Klipra/\(currentVer)", forHTTPHeaderField: "User-Agent")

                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    if userInitiated {
                        self.status = .failed("HTTP response unavailable")
                    }
                    return
                }
                guard (200...299).contains(http.statusCode) else {
                    if userInitiated {
                        self.status = .failed("GitHub API (\(http.statusCode))")
                    }
                    return
                }

                let payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
                let latestVersion = Self.normalizeVersion(payload.tagName)
                let now = Date()
                self.lastCheckedAt = now

                if Self.isVersion(latestVersion, newerThan: currentVer) {
                    #if arch(arm64)
                    let preferArm64 = true
                    #else
                    let preferArm64 = false
                    #endif
                    let matchedAsset = Self.selectMatchingAsset(from: payload.assets, preferArm64: preferArm64)
                    let downloadURL = matchedAsset.flatMap { URL(string: $0.browserDownloadURL) }
                    let htmlURL = URL(string: payload.htmlURL) ?? Self.repoWebURL
                    let publishedDate = payload.publishedAt.flatMap { Self.publishedAtFormatter.date(from: $0) }
                    let cleanedNotes = (payload.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                    let info = UpdateReleaseInfo(
                        version: latestVersion,
                        tagName: payload.tagName,
                        title: payload.name ?? payload.tagName,
                        releaseNotes: cleanedNotes,
                        htmlURL: htmlURL,
                        downloadURL: downloadURL,
                        assetSizeBytes: matchedAsset?.size,
                        publishedDate: publishedDate,
                        assetName: matchedAsset?.name,
                        checksumsURL: Self.selectChecksumsAsset(from: payload.assets)
                            .flatMap { URL(string: $0.browserDownloadURL) }
                    )
                    self.status = .available(info)
                } else {
                    self.status = .upToDate(checkedAt: now)
                }
            } catch {
                if userInitiated {
                    self.status = .failed(error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Download, Extract & Atomic Self-Update

    func downloadAndInstallUpdate(beforeTerminate: @escaping () -> Void) {
        guard case .available(let release) = status else { return }
        // Without a published checksum we cannot verify the archive, so fall back to the manual download page.
        guard let downloadURL = release.downloadURL,
              let assetName = release.assetName,
              let checksumsURL = release.checksumsURL else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        // If running from a dev build (`swift run`) rather than an installed `.app` bundle, open Release page directly
        let appURL = Bundle.main.bundleURL
        let parentDir = appURL.deletingLastPathComponent()
        guard isRunningFromAppBundle,
              FileManager.default.isWritableFile(atPath: parentDir.path) else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        cancelActiveDownload()
        downloadGeneration &+= 1
        let generation = downloadGeneration
        status = .downloading(progress: 0.0, release: release)

        let delegate = UpdateDownloadDelegate(
            onProgress: { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self, self.downloadGeneration == generation else { return }
                    if case .downloading(_, let rel) = self.status {
                        self.status = .downloading(progress: max(0, min(1, progress)), release: rel)
                    }
                }
            },
            onFinished: { [weak self] tempZipURL in
                Task { @MainActor [weak self] in
                    guard let self, self.downloadGeneration == generation else {
                        try? FileManager.default.removeItem(at: tempZipURL)
                        return
                    }
                    let task = Task { @MainActor [weak self] in
                        guard let self, self.downloadGeneration == generation else {
                            try? FileManager.default.removeItem(at: tempZipURL)
                            return
                        }
                        do {
                            let expectedSHA256 = try await Self.fetchExpectedSHA256(
                                checksumsURL: checksumsURL,
                                assetName: assetName,
                                userAgent: "Klipra/\(self.currentVersion)"
                            )
                            guard !Task.isCancelled, self.downloadGeneration == generation else {
                                try? FileManager.default.removeItem(at: tempZipURL)
                                return
                            }
                            self.checksumTask = nil
                            self.installDownloadedArchive(
                                tempZipURL,
                                expectedSHA256: expectedSHA256,
                                release: release,
                                targetAppURL: appURL,
                                beforeTerminate: beforeTerminate
                            )
                        } catch {
                            try? FileManager.default.removeItem(at: tempZipURL)
                            guard self.downloadGeneration == generation else { return }
                            self.checksumTask = nil
                            self.activeDownloadSession?.finishTasksAndInvalidate()
                            self.activeDownloadSession = nil
                            self.activeDownloadTask = nil
                            self.downloadDelegate = nil
                            if (error as? CancellationError) != nil || (error as? URLError)?.code == .cancelled {
                                return
                            }
                            self.status = .failed(error.localizedDescription)
                        }
                    }
                    self.checksumTask = task
                }
            },
            onError: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self, self.downloadGeneration == generation else { return }
                    if (error as? URLError)?.code == .cancelled {
                        return
                    }
                    self.activeDownloadSession?.invalidateAndCancel()
                    self.activeDownloadSession = nil
                    self.activeDownloadTask = nil
                    self.downloadDelegate = nil
                    self.status = .failed(error.localizedDescription)
                }
            }
        )

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        let task = session.downloadTask(with: downloadURL)

        self.downloadDelegate = delegate
        self.activeDownloadSession = session
        self.activeDownloadTask = task
        task.resume()
    }

    func cancelActiveDownload() {
        downloadGeneration &+= 1
        checksumTask?.cancel()
        checksumTask = nil
        activeDownloadTask?.cancel()
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadTask = nil
        activeDownloadSession = nil
        downloadDelegate = nil
        if case .downloading(_, let release) = status {
            status = .available(release)
        }
    }

    private func installDownloadedArchive(
        _ downloadedZipURL: URL,
        expectedSHA256: String,
        release: UpdateReleaseInfo,
        targetAppURL: URL,
        beforeTerminate: @escaping () -> Void
    ) {
        status = .installing(release)
        activeDownloadSession?.finishTasksAndInvalidate()
        activeDownloadSession = nil
        activeDownloadTask = nil
        downloadDelegate = nil

        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraUpdate_\(UUID().uuidString)", isDirectory: true)
        let copiedZip = stagingRoot.appendingPathComponent("update.zip")
        let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: downloadedZipURL, to: copiedZip)
        } catch {
            try? FileManager.default.removeItem(at: downloadedZipURL)
            try? FileManager.default.removeItem(at: stagingRoot)
            status = .failed(error.localizedDescription)
            return
        }

        let currentPID = ProcessInfo.processInfo.processIdentifier
        let currentBundleID = Bundle.main.bundleIdentifier
        let currentVersion = self.currentVersion
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            func fail(_ message: String) {
                try? FileManager.default.removeItem(at: stagingRoot)
                Task { @MainActor [weak self] in
                    self?.status = .failed(message)
                }
            }

            // 0. Verify the archive against the release's SHA256SUMS.txt before touching its contents
            guard let actualSHA256 = Self.sha256Hex(ofFileAt: copiedZip) else {
                fail("Could not read the downloaded update archive.")
                return
            }
            guard actualSHA256 == expectedSHA256 else {
                fail("Update archive checksum mismatch. The download was not installed.")
                return
            }

            // 1. Extract via macOS native `ditto` (preserves symlinks, permissions & code signatures)
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-xk", copiedZip.path, extractDir.path]
            do {
                try unzip.run()
                unzip.waitUntilExit()
                guard unzip.terminationStatus == 0 else {
                    throw NSError(domain: "KlipraUpdate", code: Int(unzip.terminationStatus), userInfo: [
                        NSLocalizedDescriptionKey: "Archive extraction failed (exit \(unzip.terminationStatus))"
                    ])
                }
            } catch {
                try? FileManager.default.removeItem(at: stagingRoot)
                Task { @MainActor [weak self] in
                    self?.status = .failed(error.localizedDescription)
                }
                return
            }

            // 2. Require exactly one top-level `.app` bundle (release zips are built with `ditto --keepParent`)
            let topLevelApps = ((try? FileManager.default.contentsOfDirectory(
                at: extractDir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []).filter { $0.pathExtension.lowercased() == "app" }

            guard topLevelApps.count == 1,
                  let stagedApp = topLevelApps.first,
                  let stagedInfo = NSDictionary(contentsOf: stagedApp.appendingPathComponent("Contents/Info.plist")) else {
                fail("Downloaded archive does not contain a valid Klipra.app bundle.")
                return
            }

            // 2b. Same app, and actually newer than what is running (blocks swapped or replayed older builds)
            let stagedBundleID = stagedInfo["CFBundleIdentifier"] as? String
            let stagedVersion = (stagedInfo["CFBundleShortVersionString"] as? String) ?? ""
            guard let currentBundleID, stagedBundleID == currentBundleID else {
                fail("Update bundle identifier does not match Klipra.")
                return
            }
            guard Self.isVersion(stagedVersion, newerThan: currentVersion) else {
                fail("Update bundle version \(stagedVersion) is not newer than \(currentVersion).")
                return
            }

            // 2c. Valid code signature; if this build is Developer ID signed, the update must carry the same Team ID
            if let signatureError = Self.verifyCodeSignature(
                ofAppAt: stagedApp,
                bundleID: currentBundleID,
                requiredTeamID: Self.currentTeamIdentifier()
            ) {
                fail(signatureError)
                return
            }

            // 3. Clear quarantine attributes on the verified staged app before swap
            let xattr = Process()
            xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            xattr.arguments = ["-cr", stagedApp.path]
            if (try? xattr.run()) != nil {
                xattr.waitUntilExit()
            }

            // 4. Spawn detached helper script that waits for current PID exit, atomically swaps bundles, and relaunches
            let backupPath = targetAppURL.path + ".klipra-backup"
            let script = """
            PID=\(currentPID)
            TARGET=\(Self.shellQuote(targetAppURL.path))
            STAGED=\(Self.shellQuote(stagedApp.path))
            BACKUP=\(Self.shellQuote(backupPath))
            ROOT=\(Self.shellQuote(stagingRoot.path))
            i=0
            while kill -0 "$PID" 2>/dev/null && [ $i -lt 60 ]; do
                sleep 0.25
                i=$((i + 1))
            done
            if kill -0 "$PID" 2>/dev/null; then
                rm -rf "$ROOT"
                exit 1
            fi
            rm -rf "$BACKUP"
            if mv "$TARGET" "$BACKUP"; then
                if mv "$STAGED" "$TARGET"; then
                    /usr/bin/xattr -cr "$TARGET" 2>/dev/null || true
                    rm -rf "$BACKUP" "$ROOT"
                    /usr/bin/open -n "$TARGET"
                else
                    rm -rf "$TARGET"
                    mv "$BACKUP" "$TARGET"
                    rm -rf "$ROOT"
                fi
            else
                rm -rf "$ROOT"
            fi
            """

            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
            launcher.arguments = ["-c", script]
            launcher.standardInput = FileHandle.nullDevice
            launcher.standardOutput = FileHandle.nullDevice
            launcher.standardError = FileHandle.nullDevice

            do {
                try launcher.run()
                Task { @MainActor in
                    beforeTerminate()
                    NSApp.terminate(nil)
                }
            } catch {
                try? FileManager.default.removeItem(at: stagingRoot)
                Task { @MainActor [weak self] in
                    self?.status = .failed(error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Pure Testable Helpers

    nonisolated static func normalizeVersion(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed = String(trimmed.dropFirst())
        }
        if let dash = trimmed.firstIndex(of: "-") {
            trimmed = String(trimmed[..<dash])
        }
        return trimmed
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = normalizeVersion(candidate).split(separator: ".").map { Int($0) ?? 0 }
        let b = normalizeVersion(current).split(separator: ".").map { Int($0) ?? 0 }
        guard !a.isEmpty, !b.isEmpty else { return false }
        let count = max(a.count, b.count)
        for idx in 0..<count {
            let av = idx < a.count ? a[idx] : 0
            let bv = idx < b.count ? b[idx] : 0
            if av != bv {
                return av > bv
            }
        }
        return false
    }

    nonisolated static func selectMatchingAsset(from assets: [GitHubReleaseAsset], preferArm64: Bool) -> GitHubReleaseAsset? {
        let zipAssets = assets.filter {
            $0.name.range(of: ".zip", options: [.caseInsensitive, .anchored, .backwards]) != nil
        }
        let primaryTokens = preferArm64 ? ["arm64", "aarch64"] : ["x86_64", "amd64", "intel"]
        if let exact = zipAssets.first(where: { asset in
            primaryTokens.contains(where: { asset.name.range(of: $0, options: .caseInsensitive) != nil })
        }) {
            return exact
        }
        return zipAssets.first(where: { $0.name.range(of: "universal", options: .caseInsensitive) != nil })
    }

    nonisolated static func selectChecksumsAsset(from assets: [GitHubReleaseAsset]) -> GitHubReleaseAsset? {
        assets.first { $0.name.caseInsensitiveCompare("SHA256SUMS.txt") == .orderedSame }
    }

    /// Finds the hash for `fileName` in `shasum -a 256` output (`<hex>  <name>` or `<hex> *<name>`).
    /// Returns a lowercased 64-character hex digest, or nil if the file is not listed or the line is malformed.
    nonisolated static func expectedSHA256(for fileName: String, inChecksumsFile contents: String) -> String? {
        for rawLine in contents.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let separator = line.firstIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            let hash = line[..<separator].lowercased()
            var name = line[separator...].trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") {
                name.removeFirst()
            }
            guard name == fileName else { continue }
            let isHex = hash.count == 64 && hash.allSatisfy { $0.isHexDigit }
            return isHex ? hash : nil
        }
        return nil
    }

    private struct UpdateVerificationError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    nonisolated static func fetchExpectedSHA256(checksumsURL: URL, assetName: String, userAgent: String) async throws -> String {
        var request = URLRequest(url: checksumsURL)
        request.timeoutInterval = 15
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw UpdateVerificationError(message: "Could not download the release checksum file.")
        }
        guard let text = String(data: data, encoding: .utf8),
              let hash = expectedSHA256(for: assetName, inChecksumsFile: text) else {
            throw UpdateVerificationError(message: "The release checksum file does not list \(assetName).")
        }
        return hash
    }

    nonisolated static func sha256Hex(ofFileAt url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        do {
            // `read(upToCount:)` returns nil (or empty data) at end of file; a thrown error means a real read failure.
            while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
        } catch {
            return nil
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Team ID of the running app's signature, or nil for ad-hoc / unsigned builds.
    nonisolated static func currentTeamIdentifier() -> String? {
        var selfCode: SecCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(selfCode, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return nil }
        return dict[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// Strictly validates the bundle's signature (all architectures, nested code). When `requiredTeamID` is set,
    /// the bundle must also be signed by that Apple-issued Developer ID team for `bundleID`.
    /// Returns nil on success, or a failure message.
    nonisolated static func verifyCodeSignature(ofAppAt appURL: URL, bundleID: String, requiredTeamID: String?) -> String? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode) == errSecSuccess, let staticCode else {
            return "Could not read the update's code signature."
        }

        var requirement: SecRequirement?
        if let requiredTeamID {
            let quote: (String) -> String = { "\"" + $0.replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
            let text = "anchor apple generic and identifier \(quote(bundleID)) and certificate leaf[subject.OU] = \(quote(requiredTeamID))"
            guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess else {
                return "Could not build the code signing requirement."
            }
        }

        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        let status = SecStaticCodeCheckValidity(staticCode, flags, requirement)
        guard status == errSecSuccess else {
            let reason = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
            return requiredTeamID == nil
                ? "Update code signature is invalid: \(reason)"
                : "Update is not signed by the expected developer: \(reason)"
        }
        return nil
    }

    private nonisolated static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

private final class UpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: (Double) -> Void
    private let onFinished: (URL) -> Void
    private let onError: (Error) -> Void

    init(
        onProgress: @escaping (Double) -> Void,
        onFinished: @escaping (URL) -> Void,
        onError: @escaping (Error) -> Void
    ) {
        self.onProgress = onProgress
        self.onFinished = onFinished
        self.onError = onError
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            onError(NSError(
                domain: "KlipraUpdate",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Update download failed (HTTP \(http.statusCode))."]
            ))
            return
        }
        // Move out of URLSession's ephemeral location synchronously before delegate returns!
        let preserved = FileManager.default.temporaryDirectory
            .appendingPathComponent("KlipraDownload_\(UUID().uuidString).zip")
        do {
            try FileManager.default.moveItem(at: location, to: preserved)
            onFinished(preserved)
        } catch {
            onError(error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            onError(error)
        }
    }
}
