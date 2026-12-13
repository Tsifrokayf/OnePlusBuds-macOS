import Foundation
import AppKit

/// Native GitHub Releases updater for OnePlusBuds-macOS.
/// Checks `Tsifrokayf/OnePlusBuds-macOS` releases, notifies when a newer semantic version is
/// available, and supports one-click `.zip` download, atomic app replacement & relaunch
/// (or opens the release page when no `.zip` bundle asset is attached).
@MainActor
final class AppUpdater: ObservableObject {
    static let shared = AppUpdater()
    static let repo = "Tsifrokayf/OnePlusBuds-macOS"

    struct ReleaseInfo: Equatable {
        let version: String
        let tag: String
        let title: String
        let notes: String
        let htmlURL: URL
        let zipAssetURL: URL?
        let dmgAssetURL: URL?

        var firstSummaryLine: String {
            notes
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty && !$0.hasPrefix("#") }?
                .replacingOccurrences(of: "^[-*•]\\s*", with: "", options: .regularExpression)
            ?? ""
        }
    }

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(ReleaseInfo)
        case downloading(Double)
        case installing
        case failed(String)
    }

    @Published var state: State = .idle
    @Published var dismissedTag: String? = nil

    private static let lastCheckKey = "updaterLastCheckAt"
    private static let skippedTagKey = "updaterSkippedTag"
    private static let minAutoInterval: TimeInterval = 6 * 3600

    static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "1.3.0"
    }

    var availableRelease: ReleaseInfo? {
        if case .available(let rel) = state { return rel }
        return nil
    }

    var shouldShowBanner: Bool {
        switch state {
        case .available(let rel):
            return dismissedTag != rel.tag
        case .downloading, .installing:
            return true
        default:
            return false
        }
    }

    /// Silent check on launch (throttled to once every 6 hours).
    func checkOnLaunchIfNeeded() {
        let last = UserDefaults.standard.double(forKey: Self.lastCheckKey)
        if last > 0 && Date().timeIntervalSince1970 - last < Self.minAutoInterval {
            return
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            await checkForUpdates(manual: false)
        }
    }

    func checkForUpdates(manual: Bool) async {
        if case .checking = state { return }
        if case .downloading = state { return }
        if case .installing = state { return }

        if manual {
            dismissedTag = nil
            state = .checking
        }

        guard let url = URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest") else {
            if manual { state = .failed("Invalid URL") }
            return
        }

        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("OnePlusBuds-macOS/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastCheckKey)

            if code == 404 {
                // Repository exists but has no published GitHub Release yet
                state = manual ? .upToDate : .idle
                return
            }
            guard (200...299).contains(code) else {
                if manual { state = .failed("HTTP \(code)") }
                return
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let htmlStr = json["html_url"] as? String,
                  let htmlURL = URL(string: htmlStr) else {
                if manual { state = .failed("Bad response") }
                return
            }

            let remoteVer = Self.cleanVersion(tag)
            guard Self.isNewer(remoteVer, than: Self.currentVersion) else {
                state = manual ? .upToDate : .idle
                return
            }

            let title = (json["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tag
            let notes = (json["body"] as? String) ?? ""

            var zipURL: URL? = nil
            var dmgURL: URL? = nil
            if let assets = json["assets"] as? [[String: Any]] {
                for a in assets {
                    guard let name = (a["name"] as? String)?.lowercased(),
                          let dl = a["browser_download_url"] as? String,
                          let assetURL = URL(string: dl) else { continue }
                    if name.hasSuffix(".zip") && (name.contains("mac") || name.contains("oneplusbuds")) && !name.contains("windows") {
                        zipURL = assetURL
                    } else if name.hasSuffix(".dmg") {
                        dmgURL = assetURL
                    }
                }
            }

            let info = ReleaseInfo(
                version: remoteVer,
                tag: tag,
                title: title,
                notes: notes,
                htmlURL: htmlURL,
                zipAssetURL: zipURL,
                dmgAssetURL: dmgURL
            )

            let skipped = UserDefaults.standard.string(forKey: Self.skippedTagKey)
            if !manual && skipped == tag {
                dismissedTag = tag
            }
            state = .available(info)
        } catch {
            if manual {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func dismiss(_ rel: ReleaseInfo) {
        dismissedTag = rel.tag
        UserDefaults.standard.set(rel.tag, forKey: Self.skippedTagKey)
    }

    func openReleasePage(_ rel: ReleaseInfo) {
        NSWorkspace.shared.open(rel.htmlURL)
    }

    /// Downloads `.zip` asset, extracts `OnePlusBuds.app`, atomically replaces the installed app
    /// and relaunches; falls back to opening the `.dmg` or GitHub Release page if no `.zip` asset exists.
    func installUpdate(_ rel: ReleaseInfo) async {
        guard let zipURL = rel.zipAssetURL else {
            NSWorkspace.shared.open(rel.dmgAssetURL ?? rel.htmlURL)
            return
        }

        state = .downloading(0)
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("OnePlusBuds-Update-\(UUID().uuidString)", isDirectory: true)
        let zipFile = workDir.appendingPathComponent("update.zip")
        let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)

        do {
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
            try await downloadFile(from: zipURL, to: zipFile) { [weak self] frac in
                Task { @MainActor in self?.state = .downloading(frac) }
            }

            state = .installing
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let unzipOk = try await runProcess("/usr/bin/ditto", ["-x", "-k", zipFile.path, extractDir.path])
            guard unzipOk else {
                throw NSError(domain: "AppUpdater", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("Failed to unpack update archive")])
            }

            guard let newApp = findAppBundle(in: extractDir) else {
                throw NSError(domain: "AppUpdater", code: 2, userInfo: [NSLocalizedDescriptionKey: tr("OnePlusBuds.app not found inside archive")])
            }

            let targetApp = resolveInstallTarget()
            try launchReplaceAndRelaunch(newApp: newApp, targetApp: targetApp, cleanupDir: workDir)
            AppModel.shared?.shutdown()
            NSApp.terminate(nil)
        } catch {
            try? fm.removeItem(at: workDir)
            state = .failed(error.localizedDescription)
        }
    }

    private func resolveInstallTarget() -> URL {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" && FileManager.default.isWritableFile(atPath: bundleURL.deletingLastPathComponent().path) {
            return bundleURL
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/OnePlusBuds.app", isDirectory: true)
    }

    private func findAppBundle(in root: URL) -> URL? {
        let fm = FileManager.default
        let direct = root.appendingPathComponent("OnePlusBuds.app", isDirectory: true)
        if fm.fileExists(atPath: direct.appendingPathComponent("Contents/MacOS/OnePlusBuds").path) {
            return direct
        }
        guard let it = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return nil
        }
        for case let u as URL in it where u.pathExtension == "app" {
            if fm.fileExists(atPath: u.appendingPathComponent("Contents/MacOS/OnePlusBuds").path) {
                return u
            }
        }
        return nil
    }

    private func launchReplaceAndRelaunch(newApp: URL, targetApp: URL, cleanupDir: URL) throws {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        #!/bin/sh
        PID=\(pid)
        SRC=\(shellQuote(newApp.path))
        DST=\(shellQuote(targetApp.path))
        TMP=\(shellQuote(cleanupDir.path))
        while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done
        mkdir -p "$(dirname "$DST")"
        rm -rf "$DST"
        mv "$SRC" "$DST"
        xattr -dr com.apple.quarantine "$DST" 2>/dev/null || true
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DST" 2>/dev/null || true
        if [ -d "$DST/Contents/PlugIns/OnePlusBudsWidget.appex" ]; then
          pluginkit -a "$DST/Contents/PlugIns/OnePlusBudsWidget.appex" 2>/dev/null || true
        fi
        open "$DST"
        rm -rf "$TMP"
        """
        let scriptURL = cleanupDir.appendingPathComponent("apply_update.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = [scriptURL.path]
        try proc.run()
    }

    private func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func runProcess(_ path: String, _ args: [String]) async throws -> Bool {
        try await withCheckedThrowingContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            p.terminationHandler = { proc in
                cont.resume(returning: proc.terminationStatus == 0)
            }
            do { try p.run() } catch { cont.resume(throwing: error) }
        }
    }

    private func downloadFile(from url: URL, to dest: URL, onProgress: @escaping @Sendable (Double) -> Void) async throws {
        let delegate = ProgressDelegate(onProgress: onProgress)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var req = URLRequest(url: url, timeoutInterval: 120)
        req.setValue("OnePlusBuds-macOS/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")
        let (tmp, resp) = try await session.download(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            throw NSError(domain: "AppUpdater", code: code, userInfo: [NSLocalizedDescriptionKey: "HTTP \(code)"])
        }
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: tmp, to: dest)
    }

    private final class ProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        let onProgress: @Sendable (Double) -> Void
        init(onProgress: @escaping @Sendable (Double) -> Void) { self.onProgress = onProgress }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                        didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            guard totalBytesExpectedToWrite > 0 else { return }
            onProgress(min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))))
        }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    }

    // MARK: - Semantic version comparison
    nonisolated static func cleanVersion(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        if let dash = s.firstIndex(of: "-") { s = String(s[..<dash]) }
        return s
    }

    nonisolated static func isNewer(_ remote: String, than local: String) -> Bool {
        let r = cleanVersion(remote).split(separator: ".").map { Int($0) ?? 0 }
        let l = cleanVersion(local).split(separator: ".").map { Int($0) ?? 0 }
        let count = max(r.count, l.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }
}
