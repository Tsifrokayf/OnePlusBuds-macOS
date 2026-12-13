import Foundation
import CryptoKit

// MARK: - Theme pack downloader / installer
//
// An official PersonalDress archive is the popup pack HeyMelodyThemePack expects:
//
//   <folder>/config.json
//   <folder>/res/video/boot.mp4        (day)
//   <folder>/res/video-night/boot.mp4  (night)
//   <folder>/res/image/*.png
//   <folder>/res/raw/*.json
//
// The normal archive carries the day video, the dark archive carries the night
// one; both share an identical config.json, so only res/video-night is merged
// in from the dark archive.

enum ThemeInstaller {
    static var themesRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("OnePlusBuds/Themes", isDirectory: true)
    }

    static func ensureRoot() throws {
        try FileManager.default.createDirectory(at: themesRoot, withIntermediateDirectories: true)
    }

    static func slug(_ s: String) -> String {
        var out = ""
        for ch in s {
            if ch.isLetter || ch.isNumber || ch == "-" || ch == "_" {
                out.append(ch)
            } else if ch == " " {
                guard !out.hasSuffix("_") else { continue }
                out.append("_")
            } else {
                guard !out.hasSuffix("_") else { continue }
                out.append("_")
            }
            if out.count >= 30 { break }
        }
        while out.hasSuffix("_") { out.removeLast() }
        return out
    }

    static func folderURL(_ theme: HeyMelodyTheme) -> URL {
        themesRoot.appendingPathComponent(theme.folderName, isDirectory: true)
    }

    static func isInstalled(_ theme: HeyMelodyTheme) -> Bool {
        FileManager.default.fileExists(atPath: folderURL(theme).path)
    }

    /// Folder name currently selected for this product (UserDefaults key "themePack.<pid>").
    static func activeFolder(productId: String) -> String? {
        UserDefaults.standard.string(forKey: "themePack.\(productId.uppercased())")
    }

    static func setActive(_ theme: HeyMelodyTheme, forProductId targetPid: String? = nil) {
        UserDefaults.standard.set(theme.folderName, forKey: "themePack.\(theme.productId.uppercased())")
        if let target = targetPid, !target.isEmpty {
            UserDefaults.standard.set(theme.folderName, forKey: "themePack.\(target.uppercased())")
        }
        HeyMelodyThemePack.invalidateCache()
    }

    static func installedFolders(productId: String) -> [String] {
        let pid = productId.uppercased()
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: themesRoot.path) else { return [] }
        return items.filter {
            let low = $0.lowercased()
            return !$0.hasPrefix(".") && !low.hasPrefix("control_") && !low.hasPrefix("fetch")
                && low.contains(pid.lowercased())
        }.sorted()
    }

    /// Drops staging folders left behind by an interrupted download.
    /// Only ones older than an hour are touched — a staging folder that belongs
    /// to a download running right now must survive (unzip used to fail with
    /// "cannot find or open …zip" because a second install wiped it).
    private static func clearStaging() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: themesRoot.path) else { return }
        let cutoff = Date().addingTimeInterval(-3600)
        for name in items where name.hasPrefix(".staging_") || name.hasPrefix(".retired_") {
            let url = themesRoot.appendingPathComponent(name)
            let created = (try? fm.attributesOfItem(atPath: url.path)[.creationDate] as? Date) ?? nil
            if let created, created > cutoff { continue }
            try? fm.removeItem(at: url)
        }
    }

    /// Installs run one at a time: two parallel ones (a row button plus
    /// "Download all") used to delete each other's staging folder mid-flight.
    private actor Gate {
        private var held = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func enter() async {
            if !held { held = true; return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func leave() {
            if waiters.isEmpty { held = false }
            else { waiters.removeFirst().resume() }
        }
    }
    private static let gate = Gate()

    @MainActor private static var autoAttempted: Set<String> = []
    @MainActor private static var autoInFlight: Set<String> = []

    /// Automatically downloads and registers the official default HeyMelody theme for `productId`
    /// if no matching theme pack is installed yet. Safe to call repeatedly across reconnects.
    @MainActor
    static func ensureDefaultInstalled(productId: String, colorId: Int?) async -> HeyMelodyTheme? {
        let pid = productId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !pid.isEmpty else { return nil }

        // Already have a resolved or explicitly active pack for this model?
        if HeyMelodyThemePack.resolve(productId: pid, colorId: colorId) != nil {
            return nil
        }

        let attemptKey = "\(pid)#\(colorId.map(String.init) ?? "any")"
        guard !autoAttempted.contains(attemptKey), !autoInFlight.contains(pid) else { return nil }
        autoInFlight.insert(pid)
        defer { autoInFlight.remove(pid) }

        func hasAnim(_ t: HeyMelodyTheme) -> Bool { t.anim != nil || t.darkAnim != nil }

        func pickBest(_ items: [HeyMelodyTheme]) -> HeyMelodyTheme? {
            let anim = items.filter(hasAnim)
            guard !anim.isEmpty else { return nil }
            return anim.sorted { a, b in
                let aDef = a.themeId == 1 || a.title.contains("默认") || a.title.localizedCaseInsensitiveContains("default")
                let bDef = b.themeId == 1 || b.title.contains("默认") || b.title.localizedCaseInsensitiveContains("default")
                if aDef != bDef { return aDef }
                return a.themeId < b.themeId
            }.first
        }

        func fetchForColor(_ c: Int, region: HeyMelodyRegion) async -> [HeyMelodyTheme] {
            var out: [HeyMelodyTheme] = []
            if let list = try? await HeyMelodyAPI.listThemes(productId: pid, color: c, language: "en", region: region) {
                out.append(contentsOf: list)
            }
            if out.allSatisfy({ !hasAnim($0) }),
               let series = try? await HeyMelodyAPI.listSeries(productId: pid, color: c, language: "en", region: region) {
                for ser in series {
                    if let sid = HeyMelodyAPI.intValue(ser["id"] ?? ser["seriesId"]),
                       let sList = try? await HeyMelodyAPI.listSeriesThemes(productId: pid, seriesId: sid, color: c, language: "en", region: region) {
                        out.append(contentsOf: sList)
                    }
                }
            }
            return out
        }

        var chosen: HeyMelodyTheme? = nil
        let regions: [HeyMelodyRegion] = [.cn, .india, .sg, .eu]
        for region in regions {
            if Task.isCancelled { return nil }
            if let col = colorId, (0...16).contains(col) {
                let exact = await fetchForColor(col, region: region)
                if let best = pickBest(exact) { chosen = best; break }
            }
            // Fallback probe colors 0...16, stopping as soon as an official animated pack is found
            for c in 0...16 {
                if Task.isCancelled { return nil }
                if c == colorId { continue }
                let list = await fetchForColor(c, region: region)
                if let best = pickBest(list) { chosen = best; break }
            }
            if chosen != nil { break }
        }

        autoAttempted.insert(attemptKey)
        guard let theme = chosen else { return nil }

        do {
            let shouldActivate = activeFolder(productId: pid) == nil
            try await install(theme, activate: shouldActivate) { _ in }
            if shouldActivate {
                setActive(theme, forProductId: pid)
            } else {
                HeyMelodyThemePack.invalidateCache()
            }
            return theme
        } catch {
            return nil
        }
    }

    // ------------------------------------------------------- install -----

    /// Downloads the day/night archives, verifies SHA-256, unpacks and registers
    /// the pack. `progress` reports 0...1 across the whole theme.
    @MainActor
    static func install(_ theme: HeyMelodyTheme,
                        activate: Bool = true,
                        progress: @escaping (Double) -> Void) async throws {
        var jobs: [(asset: HeyMelodyAsset, isDark: Bool)] = []
        if let a = theme.anim { jobs.append((a, false)) }
        if let d = theme.darkAnim { jobs.append((d, true)) }
        guard !jobs.isEmpty else {
            throw HeyMelodyAPIError.transport("Theme has no animation archive")
        }
        try ensureRoot()
        clearStaging()

        await gate.enter()
        defer { Task { await gate.leave() } }

        let fm = FileManager.default
        let dir = folderURL(theme)
        // Staging must not contain the product id, or a mid-download pack could
        // be picked up by HeyMelodyThemePack.scan().
        let staging = themesRoot.appendingPathComponent(".staging_\(UUID().uuidString)", isDirectory: true)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let total = max(1, jobs.reduce(0) { $0 + max($1.asset.bytes, 1) })
        var done = 0

        for job in jobs {
            let asset = job.asset
            let zip = staging.appendingPathComponent(UUID().uuidString + ".zip")
            try await fetch(asset.url, to: zip, expected: asset.bytes, sha: asset.sha256) { got in
                let frac = Double(done + got) / Double(total)
                progress(min(1, max(0, frac)))
            }
            done += max(asset.bytes, 1)

            if job.isDark {
                let tmp = staging.appendingPathComponent("dark", isDirectory: true)
                try? fm.removeItem(at: tmp)
                try await unzip(zip, to: tmp)
                try mergeNight(from: tmp, into: staging)
                try? fm.removeItem(at: tmp)
            } else {
                try await unzip(zip, to: staging)
            }
            try? fm.removeItem(at: zip)
        }

        // A pack is only useful if it carries a popup video.
        let dayVideo = firstBoot(in: staging.appendingPathComponent("res/video"))
        let nightVideo = firstBoot(in: staging.appendingPathComponent("res/video-night"))
        guard dayVideo != nil || nightVideo != nil else {
            throw HeyMelodyAPIError.transport("Archive contains no popup video")
        }

        // The old pack is only touched now — the new one is fully on disk and
        // verified. Swap it in, and put the old copy back if the move fails.
        var retired: URL?
        if fm.fileExists(atPath: dir.path) {
            let old = themesRoot.appendingPathComponent(".retired_\(UUID().uuidString)")
            try fm.moveItem(at: dir, to: old)
            retired = old
        }
        do {
            try fm.moveItem(at: staging, to: dir)
        } catch {
            if let retired { try? fm.moveItem(at: retired, to: dir) }
            throw error
        }
        if let retired { try? fm.removeItem(at: retired) }
        if activate || activeFolder(productId: theme.productId) == nil {
            setActive(theme)
        } else {
            HeyMelodyThemePack.invalidateCache()
        }
        progress(1)
    }

    // ------------------------------------------------------- helpers -----

    private static func firstBoot(in dir: URL) -> URL? {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }
        for name in items where name.hasPrefix("boot") {
            return dir.appendingPathComponent(name)
        }
        return nil
    }

    /// Copies only the night video out of the dark archive, leaving the day
    /// config.json / images untouched.
    private static func mergeNight(from tmp: URL, into staging: URL) throws {
        let fm = FileManager.default
        let nightDir = staging.appendingPathComponent("res/video-night", isDirectory: true)

        let srcNight = tmp.appendingPathComponent("res/video-night")
        if fm.fileExists(atPath: srcNight.path) {
            try fm.createDirectory(at: nightDir, withIntermediateDirectories: true)
            for name in (try? fm.contentsOfDirectory(atPath: srcNight.path)) ?? [] {
                let s = srcNight.appendingPathComponent(name)
                let d = nightDir.appendingPathComponent(name)
                try? fm.removeItem(at: d)
                try fm.moveItem(at: s, to: d)
            }
            return
        }
        // Dark archive with a plain day-shaped layout: keep it as the night video.
        if let boot = firstBoot(in: tmp.appendingPathComponent("res/video")) {
            try fm.createDirectory(at: nightDir, withIntermediateDirectories: true)
            let dest = nightDir.appendingPathComponent(boot.lastPathComponent)
            try? fm.removeItem(at: dest)
            try fm.moveItem(at: boot, to: dest)
        }
    }

    @MainActor
    static func fetch(_ url: URL,
                      to dest: URL,
                      expected: Int,
                      sha: String?,
                      onBytes: (Int) -> Void) async throws {
        var req = URLRequest(url: url)
        req.timeoutInterval = 60
        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw HeyMelodyAPIError.http(http.statusCode, url.lastPathComponent)
        }

        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        fm.createFile(atPath: dest.path, contents: nil)
        let handle = try FileHandle(forWritingTo: dest)
        defer { try? handle.close() }

        var hasher = SHA256()
        var buf = Data()
        buf.reserveCapacity(65536)
        var total = 0

        func flush() throws {
            guard !buf.isEmpty else { return }
            try handle.write(contentsOf: buf)
            hasher.update(data: buf)
            total += buf.count
            buf.removeAll(keepingCapacity: true)
            onBytes(total)
        }

        for try await b in bytes {
            buf.append(b)
            if buf.count >= 65536 { try flush() }
        }
        try flush()

        if let expect = sha, !expect.isEmpty {
            let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            if hex.lowercased() != expect.lowercased() {
                try? fm.removeItem(at: dest)
                throw HeyMelodyAPIError.transport("SHA-256 mismatch for \(url.lastPathComponent)")
            }
        } else {
            _ = hasher.finalize()
        }
    }

    static func unzip(_ zip: URL, to dir: URL) async throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-o", "-q", zip.path, "-d", dir.path]
        let err = Pipe()
        proc.standardError = err
        proc.standardOutput = Pipe()

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            proc.terminationHandler = { p in
                if p.terminationStatus == 0 {
                    cont.resume()
                } else {
                    let data = err.fileHandleForReading.readDataToEndOfFile()
                    let msg = String(data: data, encoding: .utf8) ?? ""
                    cont.resume(throwing: HeyMelodyAPIError.transport("unzip failed (\(p.terminationStatus)): \(msg.prefix(200))"))
                }
            }
            do {
                try proc.run()
            } catch {
                cont.resume(throwing: error)
            }
        }
    }
}
