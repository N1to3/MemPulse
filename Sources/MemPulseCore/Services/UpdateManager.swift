import Foundation
import AppKit
import CryptoKit

public struct AppSemanticVersion: Comparable, Sendable, Equatable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
    }

    public init?(parsing raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        guard !trimmed.isEmpty else { return nil }

        // Strip build metadata (+...)
        if let plusIdx = trimmed.firstIndex(of: "+") {
            trimmed = String(trimmed[..<plusIdx])
        }

        let dashParts = trimmed.split(separator: "-", maxSplits: 1).map(String.init)
        let coreParts = dashParts[0].split(separator: ".").map(String.init)
        guard !coreParts.isEmpty, coreParts.count <= 3 else { return nil }
        guard let maj = Int(coreParts[0]), maj >= 0 else { return nil }
        let minVal: Int
        if coreParts.count >= 2 {
            guard let parsed = Int(coreParts[1]), parsed >= 0 else { return nil }
            minVal = parsed
        } else {
            minVal = 0
        }
        let patVal: Int
        if coreParts.count == 3 {
            guard let parsed = Int(coreParts[2]), parsed >= 0 else { return nil }
            patVal = parsed
        } else {
            patVal = 0
        }

        let pre = dashParts.count > 1 && !dashParts[1].isEmpty ? dashParts[1] : nil
        self.init(major: maj, minor: minVal, patch: patVal, prerelease: pre)
    }

    public var description: String {
        let core = "\(major).\(minor).\(patch)"
        if let prerelease {
            return "\(core)-\(prerelease)"
        }
        return core
    }

    public static func < (lhs: AppSemanticVersion, rhs: AppSemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            // Pre-release has lower precedence than final release
            return true
        case (nil, _?):
            return false
        case (let l?, let r?):
            return l.localizedStandardCompare(r) == .orderedAscending
        }
    }
}

public struct GitHubReleaseInfo: Sendable, Equatable {
    public let tagName: String
    public let version: AppSemanticVersion
    public let title: String
    public let notes: String
    public let htmlURL: URL
    public let publishedAt: String?
    public let downloadAssetName: String?
    public let downloadAssetURL: URL?
    public let downloadAssetSize: Int64?
    public let checksumsURL: URL?

    public init(
        tagName: String,
        version: AppSemanticVersion,
        title: String,
        notes: String,
        htmlURL: URL,
        publishedAt: String?,
        downloadAssetName: String?,
        downloadAssetURL: URL?,
        downloadAssetSize: Int64?,
        checksumsURL: URL?
    ) {
        self.tagName = tagName
        self.version = version
        self.title = title
        self.notes = notes
        self.htmlURL = htmlURL
        self.publishedAt = publishedAt
        self.downloadAssetName = downloadAssetName
        self.downloadAssetURL = downloadAssetURL
        self.downloadAssetSize = downloadAssetSize
        self.checksumsURL = checksumsURL
    }

    public var supportsInAppInstall: Bool {
        guard let name = downloadAssetName?.lowercased(), downloadAssetURL != nil else { return false }
        return name.hasSuffix(".zip") || name.hasSuffix(".dmg")
    }
}

public enum UpdateState: Sendable, Equatable {
    case idle
    case checking
    case upToDate(Date)
    case available(GitHubReleaseInfo)
    case downloading(GitHubReleaseInfo, Double)
    case verifying(GitHubReleaseInfo)
    case installing(GitHubReleaseInfo)
    case error(String)

    public var availableRelease: GitHubReleaseInfo? {
        switch self {
        case .available(let r), .downloading(let r, _), .verifying(let r), .installing(let r):
            return r
        default:
            return nil
        }
    }

    public var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }
}

public enum GitHubReleaseParser {
    private struct RawRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let published_at: String?
        let draft: Bool?
        let prerelease: Bool?
        let assets: [RawAsset]?
    }

    private struct RawAsset: Decodable {
        let name: String
        let browser_download_url: String
        let size: Int64?
    }

    public static func parseReleaseJSON(_ data: Data) -> GitHubReleaseInfo? {
        guard let raw = try? JSONDecoder().decode(RawRelease.self, from: data),
              raw.draft != true,
              let version = AppSemanticVersion(parsing: raw.tag_name),
              let htmlURL = URL(string: raw.html_url) else {
            return nil
        }

        let assets = raw.assets ?? []

        // Prefer .zip (fast, zero-mount in-app extraction), prioritizing arm64/MemPulse naming; fallback to .dmg
        let zipAsset = assets.first(where: {
            let lower = $0.name.lowercased()
            return lower.hasSuffix(".zip") && lower.contains("mempulse")
        }) ?? assets.first(where: { $0.name.lowercased().hasSuffix(".zip") })

        let dmgAsset = assets.first(where: {
            let lower = $0.name.lowercased()
            return lower.hasSuffix(".dmg") && lower.contains("mempulse")
        }) ?? assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") })

        let chosen = zipAsset ?? dmgAsset
        let checksums = assets.first(where: {
            let lower = $0.name.lowercased()
            return lower.contains("sha256") || lower.contains("checksum")
        })

        return GitHubReleaseInfo(
            tagName: raw.tag_name,
            version: version,
            title: (raw.name?.isEmpty == false ? raw.name! : raw.tag_name),
            notes: raw.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            htmlURL: htmlURL,
            publishedAt: raw.published_at,
            downloadAssetName: chosen?.name,
            downloadAssetURL: chosen.flatMap { URL(string: $0.browser_download_url) },
            downloadAssetSize: chosen?.size,
            checksumsURL: checksums.flatMap { URL(string: $0.browser_download_url) }
        )
    }

    /// Parses standard `shasum -a 256` output (`<64-hex-hash>  <filename>`)
    public static func parseSHA256Checksum(from text: String, matchingFilename filename: String) -> String? {
        let targetBase = URL(fileURLWithPath: filename).lastPathComponent.lowercased()
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard parts.count >= 2 else { continue }
            let hash = parts[0].lowercased()
            guard hash.count == 64, hash.allSatisfy({ $0.isHexDigit }) else { continue }
            let fileToken = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "*")).lowercased()
            if URL(fileURLWithPath: fileToken).lastPathComponent == targetBase {
                return hash
            }
        }
        return nil
    }
}

@MainActor
public final class UpdateManager: ObservableObject {
    public static let defaultFallbackVersion = "1.0.0"

    @Published public private(set) var state: UpdateState = .idle
    @Published public private(set) var lastCheckedAt: Date?

    public let currentVersionString: String
    public let currentVersion: AppSemanticVersion
    public let repositorySlug: String

    private var activeTask: Task<Void, Never>?
    private let defaults: UserDefaults
    private static let lastCheckKey = "mempulse.lastUpdateCheckDate"

    public init(
        bundle: Bundle = .main,
        defaults: UserDefaults = .standard,
        repositoryOverride: String? = nil
    ) {
        self.defaults = defaults
        let bundleVersion = (bundle.infoDictionary?["CFBundleShortVersionString"] as? String)
            ?? Self.defaultFallbackVersion
        self.currentVersionString = bundleVersion
        self.currentVersion = AppSemanticVersion(parsing: bundleVersion) ?? AppSemanticVersion(major: 1, minor: 0, patch: 0)

        let infoRepo = (bundle.infoDictionary?["MemPulseGitHubRepo"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.repositorySlug = repositoryOverride ?? (infoRepo?.isEmpty == false ? infoRepo! : "")

        if let ts = defaults.object(forKey: Self.lastCheckKey) as? Double, ts > 0 {
            self.lastCheckedAt = Date(timeIntervalSince1970: ts)
        }
    }

    public var isConfigured: Bool {
        !repositorySlug.isEmpty && repositorySlug.contains("/")
    }

    public var repositoryWebURL: URL? {
        guard isConfigured else { return nil }
        return URL(string: "https://github.com/\(repositorySlug)")
    }

    public var releasesWebURL: URL? {
        guard isConfigured else { return nil }
        return URL(string: "https://github.com/\(repositorySlug)/releases")
    }

    public func scheduleBackgroundCheckIfDue(enabled: Bool) {
        guard enabled, isConfigured else { return }
        if let last = lastCheckedAt, Date().timeIntervalSince(last) < 6 * 3600 {
            return
        }
        Task { [weak self] in
            // Wait 8 seconds after launch so startup stays instant
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            await self?.checkForUpdates(silent: true, language: .systemDefault)
        }
    }

    public func checkForUpdates(silent: Bool = false, language: AppLanguage) async {
        guard !state.isBusy else { return }
        let strings = L10n(language)

        guard isConfigured,
              let apiURL = URL(string: "https://api.github.com/repos/\(repositorySlug)/releases/latest") else {
            if !silent {
                state = .error(strings.updateNotConfigured)
            }
            return
        }

        if !silent {
            state = .checking
        }

        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MemPulse/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                if !silent { state = .error(strings.updateNetworkFailed) }
                return
            }

            if http.statusCode == 404 {
                let now = Date()
                recordCheckDate(now)
                if !silent { state = .upToDate(now) }
                return
            }

            // Fallback to web redirect when GitHub REST API hits shared-IP rate limit (403/429)
            if http.statusCode == 403 || http.statusCode == 429 {
                if let fallbackRelease = try await fetchLatestViaWebRedirect() {
                    let now = Date()
                    recordCheckDate(now)
                    if fallbackRelease.version > currentVersion {
                        state = .available(fallbackRelease)
                    } else if !silent {
                        state = .upToDate(now)
                    }
                    return
                }
            }

            guard (200...299).contains(http.statusCode) else {
                if !silent { state = .error("\(strings.updateNetworkFailed) (HTTP \(http.statusCode))") }
                return
            }

            let now = Date()
            recordCheckDate(now)

            guard let release = GitHubReleaseParser.parseReleaseJSON(data) else {
                if !silent { state = .error(strings.updateParseFailed) }
                return
            }

            if release.version > currentVersion {
                state = .available(release)
            } else if !silent {
                state = .upToDate(now)
            }
        } catch {
            if !silent {
                state = .error("\(strings.updateNetworkFailed): \(error.localizedDescription)")
            }
        }
    }

    public func downloadAndInstall(_ release: GitHubReleaseInfo, language: AppLanguage) {
        guard !state.isBusy else { return }
        let strings = L10n(language)

        guard let assetURL = release.downloadAssetURL,
              let assetName = release.downloadAssetName,
              release.supportsInAppInstall else {
            NSWorkspace.shared.open(release.htmlURL)
            return
        }

        state = .downloading(release, 0.02)

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stagingDir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("MemPulseUpdate-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)

                let downloadedURL = stagingDir.appendingPathComponent(assetName)
                let downloader = StreamingFileDownloader { [weak self] progress in
                    Task { @MainActor [weak self] in
                        self?.state = .downloading(release, progress)
                    }
                }
                try await downloader.download(from: assetURL, to: downloadedURL)

                self.state = .verifying(release)

                // Verify SHA-256 integrity if SHA256SUMS.txt is attached to the release
                if let checksumsURL = release.checksumsURL {
                    let (sumData, sumResp) = try await URLSession.shared.data(from: checksumsURL)
                    if let http = sumResp as? HTTPURLResponse,
                       (200...299).contains(http.statusCode),
                       let sumText = String(data: sumData, encoding: .utf8),
                       let expectedHash = GitHubReleaseParser.parseSHA256Checksum(from: sumText, matchingFilename: assetName) {
                        let actualHash = try Self.sha256Hex(of: downloadedURL)
                        guard actualHash == expectedHash else {
                            try? FileManager.default.removeItem(at: stagingDir)
                            self.state = .error(strings.updateChecksumMismatch)
                            return
                        }
                    }
                }

                // Extract downloaded archive and locate MemPulse.app
                let extractDir = stagingDir.appendingPathComponent("extracted")
                try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

                let extractedAppURL = try await Self.extractAppBundle(
                    from: downloadedURL,
                    into: extractDir
                )

                // Verify bundle code signature before replacing installed app
                let validSig = await Self.verifyCodeSignature(of: extractedAppURL)
                guard validSig else {
                    try? FileManager.default.removeItem(at: stagingDir)
                    self.state = .error(strings.updateSignatureInvalid)
                    return
                }

                self.state = .installing(release)

                let targetAppURL = Self.resolveTargetAppURL()
                try Self.launchSelfReplaceScript(
                    newAppURL: extractedAppURL,
                    targetAppURL: targetAppURL,
                    stagingDir: stagingDir,
                    currentPID: ProcessInfo.processInfo.processIdentifier
                )

                // Give the helper script a brief moment to start, then exit cleanly so it swaps & relaunches
                try? await Task.sleep(nanoseconds: 250_000_000)
                NSApp.terminate(nil)
            } catch {
                self.state = .error("\(strings.updateInstallFailed): \(error.localizedDescription)")
            }
        }
    }

    public func openReleasePage(_ release: GitHubReleaseInfo) {
        NSWorkspace.shared.open(release.htmlURL)
    }

    public func openRepositoryPage() {
        if let url = repositoryWebURL {
            NSWorkspace.shared.open(url)
        }
    }

    private func fetchLatestViaWebRedirect() async throws -> GitHubReleaseInfo? {
        guard let latestWebURL = URL(string: "https://github.com/\(repositorySlug)/releases/latest") else {
            return nil
        }
        var req = URLRequest(url: latestWebURL)
        req.timeoutInterval = 15
        req.setValue("MemPulse/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await URLSession.shared.data(for: req)
        guard let finalURL = response.url,
              finalURL.path.contains("/releases/tag/") else {
            return nil
        }

        let tagName = finalURL.lastPathComponent
        guard let version = AppSemanticVersion(parsing: tagName) else {
            return nil
        }

        let cleanVersion = version.description
        let arch = Self.currentArch
        let zipName = "MemPulse-\(cleanVersion)-\(arch).zip"
        let zipURL = URL(string: "https://github.com/\(repositorySlug)/releases/download/\(tagName)/\(zipName)")
        let sumsURL = URL(string: "https://github.com/\(repositorySlug)/releases/download/\(tagName)/SHA256SUMS.txt")

        return GitHubReleaseInfo(
            tagName: tagName,
            version: version,
            title: "MemPulse \(tagName)",
            notes: "",
            htmlURL: finalURL,
            publishedAt: nil,
            downloadAssetName: zipName,
            downloadAssetURL: zipURL,
            downloadAssetSize: nil,
            checksumsURL: sumsURL
        )
    }

    private static var currentArch: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    private func recordCheckDate(_ date: Date) {
        lastCheckedAt = date
        defaults.set(date.timeIntervalSince1970, forKey: Self.lastCheckKey)
    }

    private static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 1024 * 1024)
            guard !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func extractAppBundle(from archiveURL: URL, into extractDir: URL) async throws -> URL {
        let lower = archiveURL.lastPathComponent.lowercased()
        if lower.hasSuffix(".zip") {
            let ok = await runProcess("/usr/bin/ditto", ["-xk", archiveURL.path, extractDir.path])
            guard ok else {
                throw NSError(domain: "MemPulseUpdater", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to unzip update package."])
            }
            if let found = findAppBundle(in: extractDir) {
                return found
            }
            throw NSError(domain: "MemPulseUpdater", code: 2, userInfo: [NSLocalizedDescriptionKey: "MemPulse.app not found in zip archive."])
        } else if lower.hasSuffix(".dmg") {
            let mountPoint = extractDir.appendingPathComponent("mnt")
            try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
            let attached = await runProcess("/usr/bin/hdiutil", ["attach", archiveURL.path, "-nobrowse", "-readonly", "-mountpoint", mountPoint.path])
            guard attached else {
                throw NSError(domain: "MemPulseUpdater", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to mount update DMG."])
            }
            defer {
                let detach = Process()
                detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                detach.arguments = ["detach", mountPoint.path, "-force"]
                try? detach.run()
                detach.waitUntilExit()
            }
            guard let mountedApp = findAppBundle(in: mountPoint) else {
                throw NSError(domain: "MemPulseUpdater", code: 4, userInfo: [NSLocalizedDescriptionKey: "MemPulse.app not found in DMG."])
            }
            let copiedApp = extractDir.appendingPathComponent("MemPulse.app")
            let copied = await runProcess("/usr/bin/ditto", [mountedApp.path, copiedApp.path])
            guard copied else {
                throw NSError(domain: "MemPulseUpdater", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed to copy MemPulse.app from DMG."])
            }
            return copiedApp
        }
        throw NSError(domain: "MemPulseUpdater", code: 6, userInfo: [NSLocalizedDescriptionKey: "Unsupported update archive format."])
    }

    private static func findAppBundle(in directory: URL) -> URL? {
        let fm = FileManager.default
        if let direct = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            if let exact = direct.first(where: { $0.lastPathComponent == "MemPulse.app" }) {
                return exact
            }
            if let anyApp = direct.first(where: { $0.pathExtension == "app" }) {
                return anyApp
            }
            for child in direct {
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: child.path, isDirectory: &isDir), isDir.boolValue {
                    if let nested = try? fm.contentsOfDirectory(at: child, includingPropertiesForKeys: nil),
                       let match = nested.first(where: { $0.lastPathComponent == "MemPulse.app" }) {
                        return match
                    }
                }
            }
        }
        return nil
    }

    private static func verifyCodeSignature(of appURL: URL) async -> Bool {
        await runProcess("/usr/bin/codesign", ["--verify", "--deep", "--strict", appURL.path])
    }

    private static func resolveTargetAppURL() -> URL {
        let currentBundle = Bundle.main.bundleURL
        if currentBundle.pathExtension == "app" {
            return currentBundle
        }
        return URL(fileURLWithPath: "/Applications/MemPulse.app")
    }

    private static func launchSelfReplaceScript(
        newAppURL: URL,
        targetAppURL: URL,
        stagingDir: URL,
        currentPID: Int32
    ) throws {
        func sq(_ path: String) -> String {
            "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }

        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mempulse-apply-update-\(UUID().uuidString).sh")
        let backupPath = targetAppURL.path + ".backup-\(currentPID)"

        let script = """
        #!/bin/sh
        set -e
        OLD_PID=\(currentPID)
        NEW_APP=\(sq(newAppURL.path))
        TARGET_APP=\(sq(targetAppURL.path))
        BACKUP_APP=\(sq(backupPath))
        STAGING_DIR=\(sq(stagingDir.path))
        SELF_SCRIPT=\(sq(scriptURL.path))

        # Wait up to 10s for running MemPulse process to exit cleanly
        i=0
        while /bin/kill -0 "$OLD_PID" 2>/dev/null && [ "$i" -lt 50 ]; do
            /bin/sleep 0.2
            i=$((i + 1))
        done

        # Atomic swap with rollback protection
        /bin/rm -rf "$BACKUP_APP"
        if [ -d "$TARGET_APP" ]; then
            /bin/mv "$TARGET_APP" "$BACKUP_APP"
        fi

        if /usr/bin/ditto "$NEW_APP" "$TARGET_APP"; then
            /usr/bin/xattr -cr "$TARGET_APP" 2>/dev/null || true
            /bin/rm -rf "$BACKUP_APP"
            /usr/bin/open "$TARGET_APP"
        else
            if [ -d "$BACKUP_APP" ]; then
                /bin/mv "$BACKUP_APP" "$TARGET_APP"
            fi
        fi

        /bin/rm -rf "$STAGING_DIR" "$SELF_SCRIPT"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "/usr/bin/nohup \(sq(scriptURL.path)) >/dev/null 2>&1 &"]
        try proc.run()
    }

    private static func runProcess(_ path: String, _ arguments: [String]) async -> Bool {
        await withCheckedContinuation { continuation in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: path)
            proc.arguments = arguments
            proc.standardOutput = Pipe()
            proc.standardError = Pipe()
            proc.terminationHandler = { p in
                continuation.resume(returning: p.terminationStatus == 0)
            }
            do {
                try proc.run()
            } catch {
                continuation.resume(returning: false)
            }
        }
    }
}

private final class StreamingFileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var destinationURL: URL?

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func download(from url: URL, to destination: URL) async throws {
        self.destinationURL = destination
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.continuation = cont
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 300
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let ratio = min(1.0, max(0.02, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        onProgress(ratio)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let dest = destinationURL else {
            continuation?.resume(throwing: NSError(domain: "MemPulseUpdater", code: 10, userInfo: nil))
            continuation = nil
            session.finishTasksAndInvalidate()
            return
        }
        do {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: location, to: dest)
            onProgress(1.0)
            continuation?.resume()
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
            continuation = nil
        }
        session.finishTasksAndInvalidate()
    }
}
