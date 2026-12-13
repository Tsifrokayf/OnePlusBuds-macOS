import Foundation

// MARK: - Headless smoke test for the theme store
//
//   .build/debug/OnePlusBuds --store-test [productId] [color]
//
// Exercises the signed API client, the archive download, SHA-256 verification,
// the unpack/merge step and HeyMelodyThemePack resolution, then exits.

@MainActor
enum StoreSmoke {
    static func run(productId: String, color: Int) async {
        let region = HeyMelodyRegion.default
        print("[store] product=\(productId) region=\(region.code) host=\(region.host)")

        // Signature sanity check — same value as `python3 -c "import hmac,hashlib;..."`.
        let probe = Data("test".utf8)
        print("[store] sign(test, CN) = \(HeyMelodyAPI.sign(body: probe, secret: region.secret))")

        var themes: [HeyMelodyTheme] = []
        var seen = Set<Int64>()
        let colors = color >= 0 ? [color] : Array(0...16)
        for c in colors {
            do {
                let list = try await HeyMelodyAPI.listThemes(productId: productId, color: c,
                                                             language: "en", region: region)
                print("[store] color \(c): \(list.count) themes")
                for t in list {
                    if seen.contains(t.id) { continue }
                    seen.insert(t.id)
                    themes.append(t)
                }
            } catch {
                print("[store] color \(c): ERROR \(error.localizedDescription)")
            }
        }
        print("[store] total themes: \(themes.count), "
              + "bytes: \(ByteFormatter.string(themes.reduce(0) { $0 + $1.totalBytes }))")
        guard let first = themes.first(where: { $0.anim != nil || $0.darkAnim != nil }) else {
            print("[store] nothing to download")
            return
        }
        print("[store] downloading: \(first.displayName) (id \(first.themeId), color \(first.color))")
        if let a = first.anim { print("[store]   day  \(a.sizeText)  \(a.url.lastPathComponent)") }
        if let d = first.darkAnim { print("[store]   night \(d.sizeText)  \(d.url.lastPathComponent)") }

        do {
            var lastStep = -1
            try await ThemeInstaller.install(first) { frac in
                let step = Int(frac * 10)
                if step != lastStep {
                    lastStep = step
                    print(String(format: "[store]   %d0%%", step))
                }
            }
        } catch {
            print("[store] INSTALL FAILED: \(error.localizedDescription)")
            return
        }

        let dir = ThemeInstaller.folderURL(first)
        print("[store] installed -> \(dir.path)")
        print("[store] folderName=\(first.folderName)")
        print("[store] installedFolders=\(ThemeInstaller.installedFolders(productId: productId))")
        if let items = try? FileManager.default.subpathsOfDirectory(atPath: dir.path) {
            for i in items.sorted() { print("[store]     \(i)") }
        }
        HeyMelodyThemePack.invalidateCache()
        if let pack = HeyMelodyThemePack.resolve(productId: productId) {
            print("[store] pack resolved: video=\(pack.videoURL.path) night=\(pack.isNightVideo) "
                  + "bg=#\(String(pack.backgroundHex, radix: 16)) "
                  + "init=\(pack.initStart)..\(pack.initEnd) conn=\(pack.connectedStart)..\(pack.connectedEnd)")
        } else {
            print("[store] PACK DID NOT RESOLVE")
        }
        print("[store] OK")
    }
}
