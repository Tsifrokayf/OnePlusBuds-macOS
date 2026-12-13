import SwiftUI
import AppKit
import AVFoundation
import CoreImage
import ImageIO

// MARK: - Extracted HeyMelody artwork loader (bundled fallback PNGs from APK)
enum HeyMelodyArt {
    private static var cache: [String: NSImage] = [:]

    static func image(_ filename: String) -> NSImage? {
        if let hit = cache[filename] { return hit }
        var candidates: [URL] = []
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("HeyMelody/\(filename)"))
            candidates.append(res.appendingPathComponent(filename))
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent("Resources/HeyMelody/\(filename)"))
        let exeDir = Bundle.main.executableURL?.deletingLastPathComponent()
        if let exeDir {
            candidates.append(exeDir.appendingPathComponent("Resources/HeyMelody/\(filename)"))
            candidates.append(exeDir.appendingPathComponent("../Resources/HeyMelody/\(filename)"))
            candidates.append(exeDir.appendingPathComponent("../../../Resources/HeyMelody/\(filename)"))
        }
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            if let img = NSImage(contentsOf: url) {
                cache[filename] = img
                return img
            }
        }
        return nil
    }
}

// MARK: - Per-model individual component artwork (img_left, img_right, connected_buds, connected_box, open case)
struct ModelComponentArt {
    let left: NSImage?       // Front/in-case orientation: ear tip pointing RIGHT (-->), matches L & earbud.left
    let right: NSImage?      // Front/in-case orientation: ear tip pointing LEFT (<--), matches R & earbud.right
    let hasModelBuds: Bool   // true when left/right came from model's control_* folder rather than generic APK fallback
    let budsPair: NSImage?   // Earbuds pair only (connected_buds.png / earbuds_pair.png) — never a case
    let closedBox: NSImage?  // Closed charging case only (connected_box.png)
    let openCase: NSImage?   // Single open charging case with buds inside (img_detail.png / disconnected.png / img_box.png)

    private static var cache: [String: ModelComponentArt] = [:]
    static func invalidateCache() { cache.removeAll() }

    static func resolve(productId: String, formFactor: EarbudFormFactor, pack: HeyMelodyThemePack?) -> ModelComponentArt {
        let key = "\(productId.uppercased())::\(formFactor.rawValue)::\(pack?.folderURL.lastPathComponent ?? "")"
        if let hit = cache[key] { return hit }

        let fm = FileManager.default
        let supportDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OnePlusBuds/Themes", isDirectory: true)
        var controlDir: URL?
        if let items = try? fm.contentsOfDirectory(at: supportDir, includingPropertiesForKeys: nil) {
            let pidLow = productId.lowercased()
            controlDir = items.first {
                let n = $0.lastPathComponent.lowercased()
                return n.hasPrefix("control_") && n.contains(pidLow)
            }
        }

        func loadControl(_ name: String) -> NSImage? {
            guard let dir = controlDir else { return nil }
            let url = dir.appendingPathComponent("res/image/\(name)")
            return fm.fileExists(atPath: url.path) ? NSImage(contentsOf: url) : nil
        }

        // HeyMelody's img_right / ear_right renders have the ear tip pointing RIGHT (-->),
        // which matches the Left bud in the open case (L), boot.mp4 (00:13), and macOS SF Symbol `earbud.left`.
        // img_left / ear_left have the ear tip pointing LEFT (<--), matching the Right bud (R) and `earbud.right`.
        let fallbackLeft = HeyMelodyArt.image(formFactor == .ows ? "ear_right_ows.png" : "ear_right.png")
        let fallbackRight = HeyMelodyArt.image(formFactor == .ows ? "ear_left_ows.png" : "ear_left.png")
        let fallbackPair = HeyMelodyArt.image(
            formFactor == .neck ? "earbuds_neck.png" : (formFactor == .ows ? "earbuds_ows.png" : "earbuds_pair.png")
        )
        let ctrlLeft = loadControl("img_right.png")
        let ctrlRight = loadControl("img_left.png")
        let packSplit = pack?.connectedBudsURL.flatMap { splitConnectedBuds(url: $0) }

        // Prefer exact earbuds from the active theme pack's connected_buds.png (matches chosen model/color!),
        // falling back to control_<pid> renders and finally generic APK renders.
        let resolvedLeft = packSplit?.left ?? ctrlLeft ?? fallbackLeft
        let resolvedRight = packSplit?.right ?? ctrlRight ?? fallbackRight

        let art = ModelComponentArt(
            left: resolvedLeft,
            right: resolvedRight,
            hasModelBuds: (packSplit != nil) || (ctrlLeft != nil && ctrlRight != nil),
            budsPair: pack?.connectedBudsURL.flatMap { NSImage(contentsOf: $0) } ?? fallbackPair,
            closedBox: pack?.connectedBoxURL.flatMap { NSImage(contentsOf: $0) },
            openCase: pack?.disconnectedURL.flatMap { NSImage(contentsOf: $0) }
                ?? loadControl("img_detail.png")
                ?? loadControl("img_box.png")
        )
        cache[key] = art
        return art
    }

    /// Splits HeyMelody's side-by-side connected_buds.png along its central transparent gap into
    /// individual Left (tip pointing RIGHT) and Right (tip pointing LEFT) earbud images.
    private static func splitConnectedBuds(url: URL) -> (left: NSImage, right: NSImage)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        guard w >= 20, h >= 20 else { return nil }

        let bytesPerRow = w * 4
        var buf = [UInt8](repeating: 0, count: h * bytesPerRow)
        guard let ctx = CGContext(
            data: &buf,
            width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Find cleanest transparent split column in middle 35%..65%
        let xStart = w * 35 / 100
        let xEnd = w * 65 / 100
        var splitX = w / 2
        var bestAlpha = Int.max
        for x in xStart...xEnd {
            var sum = 0
            for y in 0..<h { sum += Int(buf[y * bytesPerRow + x * 4 + 3]) }
            if sum < bestAlpha { bestAlpha = sum; splitX = x }
        }

        var minY = h, maxY = 0
        for y in 0..<h {
            let row = y * bytesPerRow
            for x in 0..<w where buf[row + x * 4 + 3] > 10 {
                if y < minY { minY = y }
                if y > maxY { maxY = y }
                break
            }
        }
        guard maxY > minY else { return nil }

        func bounds(minX: Int, maxX: Int) -> CGRect? {
            var bx0 = maxX, bx1 = minX
            for y in minY...maxY {
                let row = y * bytesPerRow
                for x in minX..<maxX where buf[row + x * 4 + 3] > 10 {
                    if x < bx0 { bx0 = x }
                    if x > bx1 { bx1 = x }
                }
            }
            guard bx1 > bx0 else { return nil }
            let pad = 4
            let rx = max(minX, bx0 - pad)
            let rw = min(maxX, bx1 + pad + 1) - rx
            let ry = max(0, minY - pad)
            let rh = min(h, maxY + pad + 1) - ry
            guard rw > 4, rh > 4 else { return nil }
            return CGRect(x: rx, y: ry, width: rw, height: rh)
        }

        // Left half (0..splitX) = tip <-- = Right bud (R); Right half (splitX..w) = tip --> = Left bud (L)
        guard let rightRect = bounds(minX: 0, maxX: splitX),
              let leftRect = bounds(minX: splitX, maxX: w),
              let leftCG = cg.cropping(to: leftRect),
              let rightCG = cg.cropping(to: rightRect) else { return nil }

        return (
            left: NSImage(cgImage: leftCG, size: NSSize(width: leftCG.width, height: leftCG.height)),
            right: NSImage(cgImage: rightCG, size: NSSize(width: rightCG.width, height: rightCG.height))
        )
    }
}

// MARK: - Active elements mode (case + buds vs single earbud vs buds only vs case only)
enum PopupElementMode: Equatable {
    case fullCase
    case leftOnly
    case rightOnly
    case budsOnly
    case caseOnly

    static func detect(from entries: [Proto.BatteryEntry]) -> PopupElementMode {
        let active = entries.filter { $0.percent >= 0 && $0.percent <= 100 }
        guard !active.isEmpty else { return .fullCase }
        let hasL = active.contains { $0.name == "Left" }
        let hasR = active.contains { $0.name == "Right" }
        let hasC = active.contains { $0.name == "Case" }
        if hasC && (hasL || hasR) { return .fullCase }
        if hasL && !hasR && !hasC { return .leftOnly }
        if !hasL && hasR && !hasC { return .rightOnly }
        if hasL && hasR && !hasC  { return .budsOnly }
        if !hasL && !hasR && hasC { return .caseOnly }
        return .fullCase
    }
}

// MARK: - Native HeyMelody Theme Pack Loader (config.json + boot.mp4 + overlays)
struct HeyMelodyThemePack: Equatable {
    let productId: String
    let folderURL: URL
    let videoURL: URL
    let isNightVideo: Bool
    let backgroundHex: UInt32
    let hasInitState: Bool
    let initStart: Double
    let initEnd: Double
    let hasReadyState: Bool
    let readyStart: Double
    let readyEnd: Double
    let readyLoop: Double
    let connectedStart: Double
    let connectedEnd: Double
    let isBgVideoTheme: Bool
    let resShowDelay: Double
    let connectedBudsURL: URL?
    let connectedBoxURL: URL?
    let connectedForegroundURL: URL?
    let disconnectedURL: URL?

    private static var cache: [String: HeyMelodyThemePack?] = [:]

    static func invalidateCache() {
        cache.removeAll()
        ModelComponentArt.invalidateCache()
    }

    static func resolve(productId: String, colorId: Int? = nil) -> HeyMelodyThemePack? {
        let pid = productId.uppercased()
        let key = colorId.map { "\(pid)#\($0)" } ?? pid
        if let cached = cache[key] { return cached }
        let found = scan(for: pid, colorId: colorId)
        cache[key] = found
        return found
    }

    private static func scan(for pid: String, colorId: Int? = nil) -> HeyMelodyThemePack? {
        let fm = FileManager.default
        let supportDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OnePlusBuds/Themes", isDirectory: true)
        var roots: [URL] = [supportDir]
        if let res = Bundle.main.resourceURL {
            roots.append(res.appendingPathComponent("HeyMelody/Themes", isDirectory: true))
        }

        let preferred = UserDefaults.standard.string(forKey: "themePack.\(pid)")?.lowercased()
        var matchingDirs: [URL] = []
        let pidLow = pid.lowercased()
        for root in roots {
            guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey]) else { continue }
            for item in items {
                let name = item.lastPathComponent.lowercased()
                if name.hasPrefix(".") || name.hasPrefix("control_") || name.hasPrefix("fetch") { continue }
                if (preferred != nil && name == preferred) || name.contains(pidLow) {
                    matchingDirs.append(item)
                }
            }
        }
        let colorToken = colorId.map { "\(pidLow)_\($0)_" }
        matchingDirs.sort { a, b in
            if let preferred {
                let ap = a.lastPathComponent.lowercased() == preferred
                let bp = b.lastPathComponent.lowercased() == preferred
                if ap != bp { return ap }
            }
            if let colorToken {
                let ac = a.lastPathComponent.lowercased().contains(colorToken)
                let bc = b.lastPathComponent.lowercased().contains(colorToken)
                if ac != bc { return ac }
            }
            let an = a.lastPathComponent.lowercased().contains("night")
            let bn = b.lastPathComponent.lowercased().contains("night")
            if an != bn { return an }
            return a.lastPathComponent < b.lastPathComponent
        }
        for dir in matchingDirs {
            if let pack = load(from: dir, productId: pid) { return pack }
        }
        return nil
    }

    private static func findBootVideo(in dir: URL) -> URL? {
        let fm = FileManager.default
        let exact = dir.appendingPathComponent("boot.mp4")
        if fm.fileExists(atPath: exact.path) { return exact }
        guard let items = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }
        if let match = items.sorted().first(where: { $0.lowercased().hasPrefix("boot") }) {
            return dir.appendingPathComponent(match)
        }
        return nil
    }

    private static func load(from dir: URL, productId: String) -> HeyMelodyThemePack? {
        let fm = FileManager.default
        let nightVid = findBootVideo(in: dir.appendingPathComponent("res/video-night"))
        let normalVid = findBootVideo(in: dir.appendingPathComponent("res/video"))
        let isNight: Bool
        let vidURL: URL
        if let nightVid {
            isNight = true; vidURL = nightVid
        } else if let normalVid {
            isNight = false; vidURL = normalVid
        } else {
            return nil
        }

        var hasInit = false
        var initStart = 0.0, initEnd = 0.0
        var hasReady = false
        var readyStart = 0.0, readyEnd = 0.0, readyLoop = 0.0
        var connStart = 0.0, connEnd = 0.0
        var isBgVideo = false
        var resShowDelay = 0.8
        var bgHex: UInt32 = isNight ? 0x404040 : 0xFAFAFA

        let cfgURL = dir.appendingPathComponent("config.json")
        if let data = try? Data(contentsOf: cfgURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let vres = root["videoRes"] as? [String: Any] {
                let key = isNight ? "nightBackgroundColor" : "backgroundColor"
                if let hexStr = vres[key] as? String, let parsed = parseHexColor(hexStr) {
                    bgHex = parsed
                }
            }
            if let states = root["discoveryStates"] as? [String: Any] {
                var initAutoCrop = false
                if let initSt = states["initState"] as? [String: Any] {
                    let s = (initSt["startTime"] as? NSNumber)?.doubleValue ?? 0
                    let e = (initSt["endTime"] as? NSNumber)?.doubleValue ?? 0
                    if e > s + 100 {
                        hasInit = true
                        initStart = s / 1000.0
                        initEnd = e / 1000.0
                    }
                    initAutoCrop = (initSt["autoCrop"] as? Bool) ?? false
                }
                if let readySt = states["readyState"] as? [String: Any] {
                    let s = (readySt["startTime"] as? NSNumber)?.doubleValue ?? 0
                    let e = (readySt["endTime"] as? NSNumber)?.doubleValue ?? 0
                    let lp = (readySt["loopTime"] as? NSNumber)?.doubleValue ?? s
                    if e > s + 500 {
                        hasReady = true
                        readyStart = s / 1000.0
                        readyEnd = e / 1000.0
                        readyLoop = lp / 1000.0
                    }
                }
                if let connSt = states["connectedState"] as? [String: Any] {
                    if let s = connSt["startTime"] as? NSNumber { connStart = s.doubleValue / 1000.0 }
                    if let e = connSt["endTime"] as? NSNumber { connEnd = e.doubleValue / 1000.0 }
                    if connSt["bgVideoRes"] != nil || connSt["fgAnimRes"] != nil || (!hasReady && initAutoCrop) {
                        isBgVideo = true
                    }
                    if let d = connSt["resShowDelay"] as? NSNumber {
                        resShowDelay = min(1.8, max(0.2, d.doubleValue / 1000.0))
                    }
                }
            }
        }

        let budsURL = dir.appendingPathComponent("res/image/connected_buds.png")
        let boxURL = dir.appendingPathComponent("res/image/connected_box.png")
        let fgURL = dir.appendingPathComponent("res/image/connected_foreground.webp")
        let discURL = dir.appendingPathComponent("res/image/disconnected.png")

        return HeyMelodyThemePack(
            productId: productId,
            folderURL: dir,
            videoURL: vidURL,
            isNightVideo: isNight,
            backgroundHex: bgHex,
            hasInitState: hasInit,
            initStart: initStart,
            initEnd: initEnd,
            hasReadyState: hasReady,
            readyStart: readyStart,
            readyEnd: readyEnd,
            readyLoop: readyLoop,
            connectedStart: connStart,
            connectedEnd: connEnd,
            isBgVideoTheme: isBgVideo,
            resShowDelay: resShowDelay,
            connectedBudsURL: fm.fileExists(atPath: budsURL.path) ? budsURL : nil,
            connectedBoxURL: fm.fileExists(atPath: boxURL.path) ? boxURL : nil,
            connectedForegroundURL: fm.fileExists(atPath: fgURL.path) ? fgURL : nil,
            disconnectedURL: fm.fileExists(atPath: discURL.path) ? discURL : nil
        )
    }

    private static func parseHexColor(_ s: String) -> UInt32? {
        var clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("#") { clean.removeFirst() }
        if clean.count == 8 { clean = String(clean.dropFirst(2)) }
        guard clean.count == 6 else { return nil }
        return UInt32(clean, radix: 16)
    }
}

// MARK: - Themes (Phone bottom-sheet popup + HeyMelody 3D top banner + classic themes)
enum PopupTheme: String, CaseIterable, Identifiable {
    case phoneCard, heymelody, glass, aurora, neon, island, minimal, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .phoneCard: return tr("Phone Popup")
        case .heymelody: return tr("HeyMelody 3D")
        case .glass:     return tr("Glass")
        case .aurora:    return tr("Aurora")
        case .neon:      return tr("Neon")
        case .island:    return tr("Island")
        case .minimal:   return tr("Minimal")
        case .custom:    return tr("Custom")
        }
    }
}

struct PopupStyle {
    var theme: PopupTheme
    var glass: Bool
    var customPath: String
    var videoMode: VideoRenderMode = .standard
    var blur: Double
    var showBattery: Bool
    var formFactor: EarbudFormFactor = .tws
    var supportsHiRes: Bool = false
    var statusSubtitle: String = ""
    var productId: String = ""
    var themePack: HeyMelodyThemePack? = nil

    var isBottomSheet: Bool {
        theme == .phoneCard || (theme == .custom && videoMode != .standard && !customPath.isEmpty)
    }
}

enum PopupKind {
    case none
    case connected(String, [Proto.BatteryEntry]? = nil, String? = nil)
    case disconnected(String)
    case info(icon: String, text: String)
    case volume(level: Float, muted: Bool)
}

final class PopupState: ObservableObject {
    @Published var visible = false
    @Published var kind: PopupKind = .none
    @Published var theme: PopupTheme = .phoneCard
    @Published var isBottomSheet = true
    @Published var serial = 0
}

// MARK: - Controller
final class PopupController {
    private unowned let model: AppModel
    private var panel: NSPanel?
    private let state = PopupState()
    private var hideWork: DispatchWorkItem?
    private var pendingDuration: TimeInterval = 7.5
    private var hovering = false
    private(set) var lastShown = Date.distantPast

    static let compactSize = CGSize(width: 500, height: 155)
    static let tallSize    = CGSize(width: 420, height: 184)
    static let phoneSize   = CGSize(width: 380, height: 364)

    init(model: AppModel) { self.model = model }

    private func isBottom(kind: PopupKind, theme: PopupTheme) -> Bool {
        guard case .connected = kind else { return false }
        return model.popupStyle(theme).isBottomSheet
    }

    private func targetSize(for kind: PopupKind, theme: PopupTheme) -> CGSize {
        if case .connected = kind {
            if isBottom(kind: kind, theme: theme) { return Self.phoneSize }
            if theme == .heymelody { return Self.tallSize }
        }
        return Self.compactSize
    }

    private func ensurePanel(size: CGSize, interactive: Bool) -> NSPanel {
        if let p = panel {
            p.ignoresMouseEvents = !interactive
            p.setContentSize(size)
            p.contentView?.frame = NSRect(origin: .zero, size: size)
            return p
        }
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = false
        p.ignoresMouseEvents = !interactive
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: PopupHost(
            state: state,
            onHoverChanged: { [weak self] inside in self?.setHovering(inside) },
            onDismiss: { [weak self] in self?.hide() },
            onOpenSettings: { [weak self] in
                self?.hide()
                self?.model.openMainWindow()
            }
        ).environmentObject(model))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        p.contentView = host
        panel = p
        return p
    }

    private func scheduleHide(_ duration: TimeInterval) {
        pendingDuration = duration
        hideWork?.cancel()
        guard !hovering else { return }
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: w)
    }

    private func setHovering(_ inside: Bool) {
        hovering = inside
        if inside {
            hideWork?.cancel()
        } else if state.visible {
            scheduleHide(2.2)
        }
    }

    func show(_ kind: PopupKind, theme: PopupTheme? = nil, duration: TimeInterval = 7.5, force: Bool = false, refresh: Bool = false) {
        guard model.showPopup || force else { return }
        let prevShown = lastShown
        lastShown = Date()
        let sameFamily: Bool = {
            switch (state.kind, kind) {
            case (.volume, .volume), (.info, .info), (.info, .volume), (.volume, .info): return true
            default: return false
            }
        }()
        if state.visible, sameFamily, Date().timeIntervalSince(prevShown) < 2.5 {
            state.kind = kind
            scheduleHide(duration)
            return
        }
        let chosenTheme = theme ?? model.popupTheme
        let bottom = isBottom(kind: kind, theme: chosenTheme)
        let sz = targetSize(for: kind, theme: chosenTheme)
        let p = ensurePanel(size: sz, interactive: bottom)
        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let f = screen.visibleFrame
            let x = f.midX - sz.width / 2
            let y = bottom ? (f.minY + 14) : (f.maxY - sz.height)
            p.setFrame(NSRect(x: x, y: y, width: sz.width, height: sz.height), display: false)
        }
        hovering = false
        hideWork?.cancel()
        state.isBottomSheet = bottom
        state.kind = kind
        state.theme = chosenTheme
        state.serial += 1
        p.orderFrontRegardless()
        withAnimation(.spring(response: 0.50, dampingFraction: 0.78)) { state.visible = true }
        scheduleHide(bottom ? max(duration, 7.5) : duration)
    }

    func hide() {
        hovering = false
        hideWork?.cancel()
        withAnimation(.easeIn(duration: 0.26)) { state.visible = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak self] in
            guard let self, !self.state.visible else { return }
            self.panel?.orderOut(nil)
        }
    }
}

struct PopupHost: View {
    @ObservedObject var state: PopupState
    @EnvironmentObject var m: AppModel
    var onHoverChanged: (Bool) -> Void = { _ in }
    var onDismiss: () -> Void = {}
    var onOpenSettings: () -> Void = {}

    private var frameSize: CGSize {
        if case .connected = state.kind {
            if state.isBottomSheet { return PopupController.phoneSize }
            if state.theme == .heymelody { return PopupController.tallSize }
        }
        return PopupController.compactSize
    }

    var body: some View {
        ZStack(alignment: state.isBottomSheet ? .bottom : .top) {
            if state.visible {
                content
                    .id(state.serial)
                    .padding(.top, state.isBottomSheet ? 0 : 8)
                    .padding(.bottom, state.isBottomSheet ? 16 : 0)
                    .onHover { onHoverChanged($0) }
                    .transition(state.isBottomSheet
                        ? .asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .scale(scale: 0.90, anchor: .bottom)).combined(with: .opacity),
                            removal: .move(edge: .bottom).combined(with: .opacity))
                        : .asymmetric(
                            insertion: .move(edge: .top).combined(with: .scale(scale: 0.65, anchor: .top)).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)))
            }
        }
        .frame(width: frameSize.width, height: frameSize.height, alignment: state.isBottomSheet ? .bottom : .top)
    }

    @ViewBuilder private var content: some View {
        switch state.kind {
        case .none: EmptyView()
        case .connected(let title, let overrideEntries, let overridePid):
            ConnectedPopup(title: title, theme: state.theme, overrideEntries: overrideEntries, overrideProductId: overridePid, onDismiss: onDismiss, onOpenSettings: onOpenSettings)
        case .disconnected(let title): InfoPopup(icon: "xmark.circle", text: trf("%@ Disconnected", title))
        case .info(let icon, let text): InfoPopup(icon: icon, text: text)
        case .volume(let l, let mu): VolumeHUD(level: l, muted: mu)
        }
    }
}

// MARK: - Connected popup (live battery + native case-opening video / single-element renders)
struct ConnectedPopup: View {
    @EnvironmentObject var m: AppModel
    let title: String
    let theme: PopupTheme
    var overrideEntries: [Proto.BatteryEntry]? = nil
    var overrideProductId: String? = nil
    var onDismiss: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    @State private var bounce = 0

    private var entries: [Proto.BatteryEntry] {
        if let overrideEntries { return overrideEntries }
        if !m.batteryEntries.isEmpty { return m.batteryEntries }
        if !m.cachedBattery.isEmpty { return m.cachedBattery }
        return ["Left", "Right", "Case"].map { Proto.BatteryEntry(name: $0, percent: -1, charging: false) }
    }

    private var resolvedStyle: PopupStyle {
        var st = m.popupStyle(theme)
        if let pid = overrideProductId, !pid.isEmpty {
            st.productId = pid
            st.themePack = HeyMelodyThemePack.resolve(productId: pid)
            if let prof = ModelCatalog.byId[pid.uppercased()] {
                st.formFactor = prof.formFactor
                st.supportsHiRes = false
            }
        }
        return st
    }

    var body: some View {
        ThemedConnectCard(
            style: resolvedStyle,
            title: title,
            entries: entries,
            bounce: bounce,
            animateOpening: true,
            onDismiss: onDismiss,
            onOpenSettings: onOpenSettings
        )
        .shadow(color: .black.opacity(0.42), radius: 26, y: 12)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { bounce += 1 } }
    }
}

/// Pure view — also used for the theme previews in the settings.
struct ThemedConnectCard: View {
    let style: PopupStyle
    let title: String
    let entries: [Proto.BatteryEntry]
    var bounce = 0
    var animateOpening = false
    var onDismiss: () -> Void = {}
    var onOpenSettings: () -> Void = {}

    var body: some View {
        switch style.theme {
        case .phoneCard: phoneSheetCard
        case .heymelody: heymelodyCard
        case .island:    island
        case .minimal:   minimal
        case .custom where style.isBottomSheet: phoneSheetCard
        default:         card
        }
    }

    private var ringTint: Color? { style.theme == .neon ? Color(hex: 0x39FFB6) : nil }

    private var rings: some View {
        HStack(spacing: 12) {
            ForEach(entries, id: \.name) { e in
                RingGauge(label: tr(e.name), percent: e.percent, charging: e.charging, size: 50, tint: ringTint)
            }
        }
        .fixedSize()
    }

    // MARK: Compact OnePlus / HeyMelody Phone Card (tight crop, zero dead void, case-only OR single-element!)
    private var phoneSheetCard: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        let elementMode = PopupElementMode.detect(from: entries)
        let useNativeCaseVideo = (style.theme == .phoneCard) && (style.themePack != nil) && (elementMode == .fullCase)
        let isLightCard = useNativeCaseVideo && (style.themePack?.isNightVideo == false) && (style.themePack?.isBgVideoTheme == false)
        let packBg = style.themePack.map { Color(hex: $0.backgroundHex) }

        let cardWidth: CGFloat = (elementMode == .leftOnly || elementMode == .rightOnly || elementMode == .caseOnly) ? 268 : 332
        let cardHeight: CGFloat = {
            if useNativeCaseVideo {
                return style.showBattery ? 304 : 240
            }
            if elementMode == .leftOnly || elementMode == .rightOnly || elementMode == .caseOnly {
                return style.showBattery ? 262 : 204
            }
            return style.showBattery ? 278 : 218
        }()

        return HeyMelodyPhoneCardContent(
            style: style,
            title: title,
            entries: entries,
            elementMode: elementMode,
            animateOpening: animateOpening,
            isLightCard: isLightCard,
            cardWidth: cardWidth,
            cardHeight: cardHeight,
            onDismiss: onDismiss,
            onOpenSettings: onOpenSettings
        )
        .frame(width: cardWidth, height: cardHeight)
        .background(
            ZStack {
                if let bg = packBg, useNativeCaseVideo, style.themePack?.isBgVideoTheme == false {
                    bg
                } else {
                    LinearGradient(
                        colors: [Color(hex: 0x1D202A).opacity(0.96), Color(hex: 0x13151C).opacity(0.98)],
                        startPoint: .top, endPoint: .bottom
                    )
                    RadialGradient(
                        colors: [Color.accent.opacity(0.22), Color(hex: 0x23C6B4).opacity(0.07), .clear],
                        center: UnitPoint(x: 0.5, y: 0.34), startRadius: 12, endRadius: 190
                    )
                }
            }
            .clipShape(shape)
        )
        .clipShape(shape)
        .overlay(shape.stroke(
            isLightCard ? Color.black.opacity(0.09) : Color.white.opacity(0.18),
            lineWidth: 1
        ))
    }

    // MARK: Compact HeyMelody 3D Top Banner Card (real model renders, dynamically sized per element mode)
    private var heymelodyCard: some View {
        let mode = PopupElementMode.detect(from: entries)
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let cardW: CGFloat = {
            switch mode {
            case .leftOnly, .rightOnly, .caseOnly: return 262
            case .budsOnly: return 316
            case .fullCase: return 366
            }
        }()
        let cardH: CGFloat = style.showBattery ? 138 : 112
        return HeyMelodyTopCardContent(
            style: style,
            title: title,
            entries: entries,
            mode: mode,
            animateOpening: animateOpening
        )
        .frame(width: cardW, height: cardH)
        .background(
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x181C28).opacity(0.94), Color(hex: 0x0E1118).opacity(0.96)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color.accent.opacity(0.24), Color(hex: 0x23C6B4).opacity(0.09), .clear],
                    center: .top, startRadius: 8, endRadius: 150
                )
            }
            .clipShape(shape)
        )
        .glassSurface(shape, glass: style.glass, fallback: Color(hex: 0x161A24))
        .overlay(shape.stroke(LinearGradient(
            colors: [Color.white.opacity(0.26), Color.white.opacity(0.06)],
            startPoint: .top, endPoint: .bottom
        ), lineWidth: 1))
    }

    @ViewBuilder
    private func elementBadgeImage(mode: PopupElementMode, art: ModelComponentArt, size: CGFloat) -> some View {
        switch mode {
        case .fullCase, .caseOnly:
            if let img = art.openCase ?? art.closedBox ?? art.budsPair {
                Image(nsImage: img).resizable().scaledToFit().frame(width: size, height: size)
            } else {
                Image(systemName: "airpodspro.chargingcase.wireless").font(.system(size: size * 0.65))
            }
        case .leftOnly:
            if let l = art.left {
                Image(nsImage: l).resizable().scaledToFit().frame(height: size)
            } else {
                Image(systemName: "earbud.left").font(.system(size: size * 0.65))
            }
        case .rightOnly:
            if let r = art.right {
                Image(nsImage: r).resizable().scaledToFit().frame(height: size)
            } else {
                Image(systemName: "earbud.right").font(.system(size: size * 0.65))
            }
        case .budsOnly:
            if style.formFactor == .neck, let pair = art.budsPair {
                Image(nsImage: pair).resizable().scaledToFit().frame(width: size, height: size)
            } else if let l = art.left, let r = art.right {
                HStack(spacing: max(2, size * 0.08)) {
                    Image(nsImage: l).resizable().scaledToFit().frame(height: size * 0.92)
                    Image(nsImage: r).resizable().scaledToFit().frame(height: size * 0.92)
                }
            } else {
                Image(systemName: "earbuds").font(.system(size: size * 0.65))
            }
        }
    }

    private func elementSubtitle(for mode: PopupElementMode) -> String {
        switch mode {
        case .leftOnly:  return tr("Left earbud")
        case .rightOnly: return tr("Right earbud")
        case .caseOnly:  return tr("Case")
        default:         return style.statusSubtitle.isEmpty ? tr("Connected") : style.statusSubtitle
        }
    }

    private var content: some View {
        let mode = PopupElementMode.detect(from: entries)
        let art = ModelComponentArt.resolve(productId: style.productId, formFactor: style.formFactor, pack: style.themePack)
        return HStack(spacing: 16) {
            elementBadgeImage(mode: mode, art: art, size: 46)
                .foregroundColor(style.theme == .neon ? Color(hex: 0x39FFB6) : .white)
                .shadow(color: Color.accent.opacity(0.35), radius: 8, y: 2)
                .scaleEffect(bounce > 0 ? 1.0 : 0.82)
                .animation(.spring(response: 0.45, dampingFraction: 0.62), value: bounce)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Text(elementSubtitle(for: mode)).font(.system(size: 12)).foregroundColor(Color.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if style.showBattery { rings }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 22).padding(.vertical, 16)
        .frame(width: 460)
    }

    @ViewBuilder private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        switch style.theme {
        case .glass:
            content.glassSurface(shape, glass: style.glass, fallback: Color(hex: 0x1E2128))
        case .aurora:
            content.background(MiniAurora().clipShape(shape))
                .overlay(shape.stroke(Color.white.opacity(0.18), lineWidth: 1))
        case .neon:
            content.background(shape.fill(Color.black))
                .overlay(shape.stroke(LinearGradient(colors: [Color(hex: 0x39FFB6), Color(hex: 0x4C77F0), Color(hex: 0xC04CF0)],
                                                     startPoint: .leading, endPoint: .trailing), lineWidth: 2))
                .shadow(color: Color(hex: 0x39FFB6).opacity(0.45), radius: 16)
        case .custom:
            content.background(
                MediaBackground(path: style.customPath, mode: style.videoMode, blur: style.blur, glass: style.glass)
                    .clipShape(shape)
            )
            .overlay(shape.stroke(Color.white.opacity(0.22), lineWidth: 1))
        default:
            content
        }
    }

    private var island: some View {
        let mode = PopupElementMode.detect(from: entries)
        let art = ModelComponentArt.resolve(productId: style.productId, formFactor: style.formFactor, pack: style.themePack)
        return HStack(spacing: 12) {
            elementBadgeImage(mode: mode, art: art, size: 26)
                .scaleEffect(bounce > 0 ? 1.0 : 0.82)
                .animation(.spring(response: 0.45, dampingFraction: 0.65), value: bounce)
            Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize()
            Spacer(minLength: 10)
            if style.showBattery {
                ForEach(entries, id: \.name) { e in
                    HStack(spacing: 3) {
                        Text(String(tr(e.name).prefix(1))).foregroundColor(Color.white.opacity(0.55))
                        Text(e.percent < 0 ? "–" : "\(e.percent)")
                            .foregroundColor(e.charging || e.percent >= 20 ? Color.charge : .red)
                            .contentTransition(.numericText())
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 22).padding(.vertical, 14)
        .frame(width: 380)
        .background(Capsule().fill(Color.black))
    }

    private var minimal: some View {
        let mode = PopupElementMode.detect(from: entries)
        let art = ModelComponentArt.resolve(productId: style.productId, formFactor: style.formFactor, pack: style.themePack)
        return HStack(spacing: 10) {
            elementBadgeImage(mode: mode, art: art, size: 22)
            if style.showBattery {
                Text(entries.map { "\(String(tr($0.name).prefix(1))) \($0.percent < 0 ? "–" : "\($0.percent)")" }
                        .joined(separator: "  ·  "))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            } else {
                Text(title).font(.system(size: 13, weight: .semibold))
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .glassSurface(Capsule(), glass: style.glass, fallback: Color(hex: 0x1E2128))
    }
}

// MARK: - Compact Phone Card Content (tight case-only crop + PersonalDress bgVideoRes overlay + per-element modes)
struct HeyMelodyPhoneCardContent: View {
    let style: PopupStyle
    let title: String
    let entries: [Proto.BatteryEntry]
    let elementMode: PopupElementMode
    let animateOpening: Bool
    let isLightCard: Bool
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    var onDismiss: () -> Void = {}
    var onOpenSettings: () -> Void = {}

    @State private var infoVisible = false
    @State private var overlayResVisible = false

    private var hasNativeCasePack: Bool {
        style.theme == .phoneCard && style.themePack != nil && elementMode == .fullCase
    }
    private var hasCustomMedia: Bool {
        style.theme == .custom && !style.customPath.isEmpty && FileManager.default.fileExists(atPath: style.customPath)
    }
    private var isBgVideo: Bool { style.themePack?.isBgVideoTheme == true }

    private var fgPrimary: Color { isLightCard ? Color(hex: 0x16181E) : .white }
    private var fgSecondary: Color { isLightCard ? Color(hex: 0x5E6370) : Color.white.opacity(0.72) }

    private var elementSubtitle: String {
        switch elementMode {
        case .leftOnly:  return tr("Left earbud")
        case .rightOnly: return tr("Right earbud")
        case .caseOnly:  return tr("Case")
        default:         return style.statusSubtitle.isEmpty ? tr("Connected") : style.statusSubtitle
        }
    }

    var body: some View {
        let art = ModelComponentArt.resolve(productId: style.productId, formFactor: style.formFactor, pack: style.themePack)

        ZStack(alignment: .top) {
            // Background video for PersonalDress bgVideoRes themes (e.g. 开盖迎喜 — full card background in ALL element modes!)
            if style.theme == .phoneCard, let pack = style.themePack, isBgVideo {
                if animateOpening {
                    HeyMelodyBootVideoView(pack: pack)
                        .id(pack.videoURL.path)
                        .frame(width: cardWidth, height: cardHeight)
                }
                if let fgURL = pack.connectedForegroundURL, animateOpening {
                    AnimatedWebPView(url: fgURL)
                        .frame(width: cardWidth, height: 112)
                        .offset(y: 6)
                        .allowsHitTesting(false)
                }
                // Soft bottom readability scrim so battery pills & title stay crisp over bright artwork
                VStack {
                    Spacer()
                    LinearGradient(colors: [.clear, Color.black.opacity(0.62)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 145)
                }
            }

            // Main tight vertical layout — zero dead empty void!
            VStack(spacing: 0) {
                // Hero Visual Stage
                ZStack {
                    if hasNativeCasePack, let pack = style.themePack {
                        if isBgVideo {
                            // PersonalDress bgVideoRes: slide in connected_buds + connected_box over the scene!
                            HStack(spacing: 14) {
                                if let b = pack.connectedBudsURL.flatMap({ NSImage(contentsOf: $0) }) {
                                    Image(nsImage: b).resizable().scaledToFit().frame(height: 116)
                                        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                                }
                                if let c = pack.connectedBoxURL.flatMap({ NSImage(contentsOf: $0) }) {
                                    Image(nsImage: c).resizable().scaledToFit().frame(height: 106)
                                        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                                }
                            }
                            .opacity(overlayResVisible ? 1 : 0)
                            .offset(x: overlayResVisible ? 0 : 22)
                            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: overlayResVisible)
                        } else if animateOpening {
                            // Standard 960x1040 HeyMelody case-opening video:
                            // Tightly crop the top ~50% (where the 3D opening & 360°-spinning case lives!)
                            // trimming the entire blank lower half so there's ZERO wasted empty space!
                            let vidW: CGFloat = cardWidth + 14
                            let vidH: CGFloat = vidW * (1040.0 / 960.0)
                            HeyMelodyBootVideoView(pack: pack)
                                .id(pack.videoURL.path)
                                .frame(width: vidW, height: vidH)
                                .offset(y: -14)
                                .frame(width: cardWidth, height: 176, alignment: .top)
                                .clipped()
                        } else {
                            // Static Settings thumbnail: show real single open case render!
                            if let caseImg = art.openCase ?? art.closedBox ?? art.budsPair {
                                Image(nsImage: caseImg).resizable().scaledToFit().frame(height: 136)
                                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                            }
                        }
                    } else if hasCustomMedia {
                        MediaBackground(path: style.customPath, mode: style.videoMode, blur: style.blur, glass: style.glass)
                            .frame(width: cardWidth - 20, height: 164)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    } else {
                        // Individual-element animated stage (Single Left / Single Right / Both Buds / Case Only / Fallback)
                        SingleOrPairElementStage(
                            mode: elementMode,
                            art: art,
                            formFactor: style.formFactor,
                            animateOpening: animateOpening,
                            height: (elementMode == .leftOnly || elementMode == .rightOnly || elementMode == .caseOnly) ? 122 : 128
                        )
                    }
                }
                .frame(width: cardWidth, height: hasNativeCasePack ? 176 : 148)
                .contentShape(Rectangle())
                .onTapGesture { if animateOpening { onOpenSettings() } }

                // Compact Model Title + Connected Status + Hi-Res badge
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundColor(fgPrimary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 16)
                    HStack(spacing: 5) {
                        Circle().fill(Color(hex: 0x30D158)).frame(width: 6, height: 6)
                        Text(elementSubtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(fgSecondary)
                            .lineLimit(1)
                        if style.supportsHiRes {
                            Text("Hi-Res")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(isLightCard ? Color(hex: 0xB88200) : Color(hex: 0xF5C84C))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(Color(hex: 0xF5C84C).opacity(isLightCard ? 0.22 : 0.16)))
                                .overlay(Capsule().stroke(Color(hex: 0xD49B00).opacity(0.45), lineWidth: 0.6))
                        }
                    }
                }
                .padding(.top, 2)
                .opacity(infoVisible ? 1 : 0)
                .animation(.easeOut(duration: 0.30), value: infoVisible)

                // Live Battery Tiles (dynamically fits 1, 2, or 3 active elements — zero empty slots!)
                if style.showBattery {
                    HStack(spacing: 8) {
                        ForEach(entries, id: \.name) { e in
                            PhoneBatteryTile(entry: e, isLight: isLightCard)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 14)
                    .opacity(infoVisible ? 1 : 0)
                    .offset(y: infoVisible ? 0 : 6)
                    .animation(.spring(response: 0.42, dampingFraction: 0.84), value: infoVisible)
                } else {
                    Spacer(minLength: 10)
                }
            }

            // Subtle top-right close button (doesn't add any extra vertical space!)
            if animateOpening {
                HStack {
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(isLightCard ? Color.black.opacity(0.55) : Color.white.opacity(0.78))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isLightCard ? Color.black.opacity(0.08) : Color.black.opacity(0.28)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 11)
                .padding(.trailing, 11)
            }
        }
        .onAppear {
            if animateOpening {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { infoVisible = true }
                if let pack = style.themePack, pack.isBgVideoTheme {
                    DispatchQueue.main.asyncAfter(deadline: .now() + pack.resShowDelay) { overlayResVisible = true }
                } else {
                    overlayResVisible = true
                }
            } else {
                infoVisible = true
                overlayResVisible = true
            }
        }
    }
}

// MARK: - Per-Element Animated Stage (Single Left / Single Right / Both Buds / Case Only)
struct SingleOrPairElementStage: View {
    let mode: PopupElementMode
    let art: ModelComponentArt
    let formFactor: EarbudFormFactor
    let animateOpening: Bool
    let height: CGFloat
    @State private var shown = false

    var body: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(
                    colors: [Color.accent.opacity(shown ? 0.28 : 0.05), .clear],
                    center: .center, startRadius: 4, endRadius: height * 0.78
                ))
                .frame(width: height * 1.45, height: height * 0.28)
                .offset(y: height * 0.44)
                .animation(.easeOut(duration: 0.55), value: shown)

            if animateOpening {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    elementView(floatY: CGFloat(sin(t * 2.1)) * 3.5, tilt: sin(t * 1.4) * 9.0)
                }
            } else {
                elementView(floatY: 0, tilt: 0)
            }
        }
        .onAppear {
            if animateOpening {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { shown = true }
            } else {
                shown = true
            }
        }
    }

    @ViewBuilder
    private func elementView(floatY: CGFloat, tilt: Double) -> some View {
        switch mode {
        case .leftOnly:
            if let img = art.left {
                Image(nsImage: img)
                    .resizable().scaledToFit()
                    .frame(height: height)
                    .shadow(color: .black.opacity(0.42), radius: 12, y: 6)
                    .scaleEffect(shown ? 1.0 : 0.60)
                    .offset(y: (shown ? 0 : 28) + floatY)
                    .rotationEffect(.degrees(shown ? -4 : 10))
                    .rotation3DEffect(.degrees(shown ? tilt : -35), axis: (x: 0.12, y: 1, z: 0))
                    .animation(.spring(response: 0.58, dampingFraction: 0.68), value: shown)
            }
        case .rightOnly:
            if let img = art.right {
                Image(nsImage: img)
                    .resizable().scaledToFit()
                    .frame(height: height)
                    .shadow(color: .black.opacity(0.42), radius: 12, y: 6)
                    .scaleEffect(shown ? 1.0 : 0.60)
                    .offset(y: (shown ? 0 : 28) + floatY)
                    .rotationEffect(.degrees(shown ? 4 : -10))
                    .rotation3DEffect(.degrees(shown ? tilt : 35), axis: (x: 0.12, y: 1, z: 0))
                    .animation(.spring(response: 0.58, dampingFraction: 0.68), value: shown)
            }
        case .caseOnly:
            if let img = art.closedBox ?? art.openCase {
                Image(nsImage: img)
                    .resizable().scaledToFit()
                    .frame(height: height)
                    .shadow(color: .black.opacity(0.42), radius: 12, y: 6)
                    .scaleEffect(shown ? 1.0 : 0.65)
                    .offset(y: (shown ? 0 : 26) + floatY * 0.7)
                    .rotation3DEffect(.degrees(shown ? tilt * 0.8 : 20), axis: (x: 0.1, y: 1, z: 0))
                    .animation(.spring(response: 0.58, dampingFraction: 0.70), value: shown)
            }
        case .budsOnly, .fullCase:
            if formFactor == .neck, let img = art.budsPair {
                Image(nsImage: img)
                    .resizable().scaledToFit()
                    .frame(height: height)
                    .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                    .scaleEffect(shown ? 1.0 : 0.72)
                    .offset(y: (shown ? 0 : 24) + floatY)
                    .rotation3DEffect(.degrees(shown ? tilt * 0.6 : 16), axis: (x: 0.15, y: 1, z: 0))
                    .animation(.spring(response: 0.6, dampingFraction: 0.7), value: shown)
            } else if let l = art.left, let r = art.right {
                HStack(spacing: shown ? height * 0.14 : 4) {
                    Image(nsImage: l)
                        .resizable().scaledToFit()
                        .frame(height: height * 0.94)
                        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                        .scaleEffect(shown ? 1.0 : 0.62)
                        .offset(x: shown ? 0 : 10, y: (shown ? 0 : 26) + floatY)
                        .rotationEffect(.degrees(shown ? -3 : 8))
                        .rotation3DEffect(.degrees(shown ? -8 + tilt * 0.55 : -30), axis: (x: 0.15, y: 1, z: 0))

                    Image(nsImage: r)
                        .resizable().scaledToFit()
                        .frame(height: height * 0.94)
                        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                        .scaleEffect(shown ? 1.0 : 0.62)
                        .offset(x: shown ? 0 : -10, y: (shown ? 0 : 26) - floatY * 0.85)
                        .rotationEffect(.degrees(shown ? 3 : -8))
                        .rotation3DEffect(.degrees(shown ? 8 + tilt * 0.55 : 30), axis: (x: 0.15, y: 1, z: 0))
                }
                .animation(.spring(response: 0.60, dampingFraction: 0.68), value: shown)
            } else {
                Image(systemName: "earbuds")
                    .font(.system(size: height * 0.55))
                    .foregroundColor(.white)
                    .offset(y: floatY)
            }
        }
    }
}

// MARK: - HeyMelody Case-Only Video Player (continuous initState -> readyState 360° case loop; or clean bgVideoRes loop)
struct HeyMelodyBootVideoView: NSViewRepresentable {
    let pack: HeyMelodyThemePack
    func makeNSView(context: Context) -> HeyMelodyBootPlayerNSView { HeyMelodyBootPlayerNSView(pack: pack) }
    func updateNSView(_ nsView: HeyMelodyBootPlayerNSView, context: Context) {}
}

final class HeyMelodyBootPlayerNSView: NSView {
    private let player: AVPlayer
    private var timeObserver: Any?
    private let pack: HeyMelodyThemePack

    init(pack: HeyMelodyThemePack) {
        self.pack = pack
        let item = AVPlayerItem(url: pack.videoURL)
        self.player = AVPlayer(playerItem: item)
        super.init(frame: .zero)

        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        layer.backgroundColor = NSColor.clear.cgColor
        self.layer = layer
        wantsLayer = true

        player.isMuted = true
        player.actionAtItemEnd = .none

        // Mode 1: Standard HeyMelody pack with readyState (case opens 0..1.7s -> flows directly into 360° spinning open case readyState!)
        // Mode 2: Special PersonalDress bgVideoRes theme (no initState/readyState — plays smoothly 0..connectedEnd / full duration without any 1.7s jump!)
        let startSec: Double
        let loopStartSec: Double
        let loopEndSec: Double

        if !pack.isBgVideoTheme && pack.hasReadyState {
            startSec = pack.hasInitState ? pack.initStart : pack.readyStart
            loopStartSec = pack.readyLoop
            loopEndSec = pack.readyEnd
        } else {
            startSec = pack.connectedStart
            loopStartSec = pack.connectedStart
            loopEndSec = pack.connectedEnd
        }

        if startSec > 0.01 {
            player.seek(to: CMTime(seconds: startSec, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }

        // Loop back cleanly at loopEndSec (or at end of video if connectedEnd >= actual file duration)
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.03, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            let sec = CMTimeGetSeconds(time)
            guard sec.isFinite else { return }
            let itemDur = CMTimeGetSeconds(self.player.currentItem?.duration ?? .invalid)
            let effectiveEnd: Double = {
                if loopEndSec > loopStartSec + 0.3 {
                    if itemDur.isFinite && itemDur > 0.5 {
                        return min(loopEndSec, itemDur - 0.04)
                    }
                    return loopEndSec
                }
                return (itemDur.isFinite && itemDur > 0.5) ? (itemDur - 0.04) : 0
            }()
            if effectiveEnd > loopStartSec + 0.2 && sec >= effectiveEnd - 0.04 {
                let target = CMTime(seconds: loopStartSec, preferredTimescale: 600)
                self.player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
            }
        }
        player.play()
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let obs = timeObserver { player.removeTimeObserver(obs) }
        player.pause()
    }
}

// MARK: - Lightweight native Animated WebP player (for PersonalDress connected_foreground.webp)
struct AnimatedWebPView: View {
    let url: URL
    @State private var frames: [NSImage] = []
    @State private var fps: Double = 30
    @State private var startDate = Date()

    var body: some View {
        Group {
            if !frames.isEmpty {
                TimelineView(.animation(minimumInterval: 1.0 / fps)) { ctx in
                    let idx = Int(max(0, ctx.date.timeIntervalSince(startDate)) * fps) % frames.count
                    Image(nsImage: frames[idx])
                        .resizable()
                        .scaledToFit()
                }
            }
        }
        .onAppear {
            startDate = Date()
            if frames.isEmpty { loadFrames() }
        }
    }

    private func loadFrames() {
        let fileURL = url
        DispatchQueue.global(qos: .userInitiated).async {
            guard let src = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return }
            let count = CGImageSourceGetCount(src)
            guard count > 0 else { return }
            // Sample every 2nd frame for very long 180-frame overlays to keep RAM light while smooth
            let strideStep = count > 90 ? 2 : 1
            var out: [NSImage] = []
            out.reserveCapacity(count / strideStep)
            for i in stride(from: 0, to: count, by: strideStep) {
                if let cg = CGImageSourceCreateImageAtIndex(src, i, nil) {
                    out.append(NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                }
            }
            let rate: Double = strideStep == 2 ? 15.0 : 30.0
            DispatchQueue.main.async {
                self.fps = rate
                self.frames = out
            }
        }
    }
}

private struct PhoneBatteryTile: View {
    let entry: Proto.BatteryEntry
    let isLight: Bool

    private var iconName: String {
        switch entry.name {
        case "Left":  return "earbud.left"
        case "Right": return "earbud.right"
        case "Case":  return "airpodspro.chargingcase.wireless"
        default:      return "battery.100"
        }
    }

    private var barColor: Color {
        if entry.percent < 0 { return isLight ? Color.black.opacity(0.18) : Color.white.opacity(0.25) }
        if entry.charging { return Color(hex: 0x30D158) }
        return entry.percent <= 20 ? Color(hex: 0xFF453A) : Color(hex: 0x30D158)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 3.5) {
                Image(systemName: iconName)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isLight ? Color(hex: 0x4C515E) : Color.white.opacity(0.78))
                Text(tr(entry.name))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(isLight ? Color(hex: 0x5B606E) : Color.white.opacity(0.72))
                    .lineLimit(1)
            }
            HStack(spacing: 2) {
                Text(entry.percent < 0 ? "–" : "\(entry.percent)%")
                    .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(isLight ? Color(hex: 0x16181E) : .white)
                    .contentTransition(.numericText())
                if entry.charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(hex: 0x30D158))
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(isLight ? Color.black.opacity(0.09) : Color.white.opacity(0.16))
                    Capsule().fill(barColor)
                        .frame(width: max(4, g.size.width * CGFloat(max(0, min(100, entry.percent))) / 100.0))
                }
            }
            .frame(height: 3.5)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(isLight ? Color.black.opacity(0.045) : Color.black.opacity(0.24)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
            .stroke(isLight ? Color.black.opacity(0.06) : Color.white.opacity(0.10), lineWidth: 0.7))
    }
}

// MARK: - Compact HeyMelody 3D Top Banner Content (animated real model renders + per-element awareness + compact rings)
struct HeyMelodyTopCardContent: View {
    let style: PopupStyle
    let title: String
    let entries: [Proto.BatteryEntry]
    let mode: PopupElementMode
    let animateOpening: Bool
    @State private var shown = false
    @State private var infoVisible = false

    private var subtitle: String {
        switch mode {
        case .leftOnly:  return tr("Left earbud")
        case .rightOnly: return tr("Right earbud")
        case .caseOnly:  return tr("Case")
        default:         return style.statusSubtitle.isEmpty ? tr("Connected") : style.statusSubtitle
        }
    }

    var body: some View {
        let art = ModelComponentArt.resolve(productId: style.productId, formFactor: style.formFactor, pack: style.themePack)
        VStack(spacing: 5) {
            ZStack {
                if mode == .fullCase, let caseHero = art.openCase ?? art.closedBox {
                    if animateOpening {
                        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                            let t = ctx.date.timeIntervalSinceReferenceDate
                            let floatY = CGFloat(sin(t * 2.0)) * 2.2
                            Image(nsImage: caseHero).resizable().scaledToFit().frame(height: 56)
                                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                                .scaleEffect(shown ? 1.0 : 0.72)
                                .offset(y: (shown ? 0 : 12) + floatY)
                                .animation(.spring(response: 0.52, dampingFraction: 0.72), value: shown)
                        }
                    } else {
                        Image(nsImage: caseHero).resizable().scaledToFit().frame(height: 56)
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                    }
                } else {
                    SingleOrPairElementStage(mode: mode, art: art, formFactor: style.formFactor, animateOpening: animateOpening, height: 54)
                }
            }
            .frame(height: 58)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    HStack(spacing: 4) {
                        Circle().fill(Color(hex: 0x30D158)).frame(width: 5.5, height: 5.5)
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundColor(Color.white.opacity(0.68))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if style.showBattery {
                    HStack(spacing: 8) {
                        ForEach(entries, id: \.name) { e in
                            RingGauge(label: tr(e.name), percent: e.percent, charging: e.charging, size: 38)
                        }
                    }
                    .fixedSize()
                }
            }
            .opacity(infoVisible ? 1 : 0)
            .offset(y: infoVisible ? 0 : 8)
            .animation(.spring(response: 0.45, dampingFraction: 0.82), value: infoVisible)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 10)
        .onAppear {
            if animateOpening {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { shown = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { infoVisible = true }
            } else {
                shown = true
                infoVisible = true
            }
        }
    }
}

struct MiniAurora: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                Color(hex: 0x0B0D12)
                Circle().fill(Color.accent.opacity(0.7)).frame(width: 190)
                    .offset(x: CGFloat(sin(t * 0.8)) * 90 - 90, y: CGFloat(cos(t * 0.6)) * 20)
                Circle().fill(Color(hex: 0x8A4CF0).opacity(0.6)).frame(width: 170)
                    .offset(x: CGFloat(cos(t * 0.7)) * 90 + 110, y: CGFloat(sin(t * 0.9)) * 20)
                Circle().fill(Color(hex: 0x23C6B4).opacity(0.5)).frame(width: 140)
                    .offset(x: CGFloat(sin(t * 0.5)) * 60, y: CGFloat(cos(t * 0.5)) * 30 + 40)
            }
            .blur(radius: 38)
        }
    }
}

// MARK: - Custom image / video background (with HeyMelody Alpha & Dark Matte shader support)
struct MediaBackground: View {
    let path: String
    let mode: VideoRenderMode
    let blur: Double
    let glass: Bool

    private var isVideo: Bool {
        ["mp4", "mov", "m4v"].contains(URL(fileURLWithPath: path).pathExtension.lowercased())
    }

    var body: some View {
        ZStack {
            if mode == .standard {
                Color.black
            } else {
                Color(hex: 0x161A22).opacity(glass ? 0.65 : 0.95)
            }
            if !path.isEmpty && FileManager.default.fileExists(atPath: path) {
                if isVideo {
                    VideoBackground(url: URL(fileURLWithPath: path), mode: mode)
                        .id("\(path)::\(mode.rawValue)")
                        .blur(radius: mode == .standard ? blur : 0)
                } else if let img = NSImage(contentsOfFile: path) {
                    Image(nsImage: img).resizable().scaledToFill().blur(radius: blur)
                }
            } else {
                LinearGradient(colors: [Color(hex: 0x2E3A63), Color(hex: 0x15171C)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            if mode == .standard {
                Color.black.opacity(0.3)
            }
        }
    }
}

struct VideoBackground: NSViewRepresentable {
    let url: URL
    let mode: VideoRenderMode
    func makeNSView(context: Context) -> LoopingPlayerView { LoopingPlayerView(url: url, mode: mode) }
    func updateNSView(_ nsView: LoopingPlayerView, context: Context) {}
}

final class LoopingPlayerView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    init(url: URL, mode: VideoRenderMode) {
        super.init(frame: .zero)
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = mode == .standard ? .resizeAspectFill : .resizeAspect
        layer.backgroundColor = NSColor.clear.cgColor
        layer.isOpaque = (mode == .standard)
        if mode != .standard {
            layer.pixelBufferAttributes = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
        }
        self.layer = layer
        wantsLayer = true

        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        if mode != .standard {
            applyVideoComposition(to: item, asset: asset, mode: mode)
        }
        looper = AVPlayerLooper(player: player, templateItem: item)
        player.isMuted = true
        player.play()
    }

    private func applyVideoComposition(to item: AVPlayerItem, asset: AVURLAsset, mode: VideoRenderMode) {
        let comp = AVMutableVideoComposition(asset: asset) { request in
            let src = request.sourceImage
            let ext = src.extent
            switch mode {
            case .standard:
                request.finish(with: src, context: nil)

            case .heymelodyAlpha:
                let halfW = floor(ext.width * 0.5)
                let leftRect = CGRect(x: ext.minX, y: ext.minY, width: halfW, height: ext.height)
                let rightRect = CGRect(x: ext.minX + halfW, y: ext.minY, width: halfW, height: ext.height)
                let rgb = src.cropped(to: leftRect)
                    .transformed(by: CGAffineTransform(translationX: -leftRect.minX, y: -leftRect.minY))
                let mask = src.cropped(to: rightRect)
                    .transformed(by: CGAffineTransform(translationX: -rightRect.minX, y: -rightRect.minY))
                let clearBg = CIImage(color: .clear).cropped(to: CGRect(x: 0, y: 0, width: halfW, height: ext.height))
                if let blend = CIFilter(name: "CIBlendWithMask", parameters: [
                    kCIInputImageKey: rgb,
                    kCIInputBackgroundImageKey: clearBg,
                    kCIInputMaskImageKey: mask
                ])?.outputImage {
                    request.finish(with: blend, context: nil)
                } else {
                    request.finish(with: rgb, context: nil)
                }

            case .darkMatte:
                if let cubeData = Self.darkMatteCubeData,
                   let filter = CIFilter(name: "CIColorCube", parameters: [
                       "inputCubeDimension": Self.darkMatteDim,
                       "inputCubeData": cubeData,
                       kCIInputImageKey: src
                   ]),
                   let out = filter.outputImage {
                    request.finish(with: out, context: nil)
                } else {
                    request.finish(with: src, context: nil)
                }
            }
        }
        if mode == .heymelodyAlpha {
            Task { @MainActor in
                if let track = try? await asset.loadTracks(withMediaType: .video).first,
                   let nat = try? await track.load(.naturalSize),
                   let xf = try? await track.load(.preferredTransform) {
                    let sz = nat.applying(xf)
                    let w = abs(sz.width), h = abs(sz.height)
                    if w > 2 && h > 2 {
                        comp.renderSize = CGSize(width: floor(w * 0.5), height: h)
                        item.videoComposition = comp
                    }
                }
            }
        }
        item.videoComposition = comp
    }

    private static let darkMatteDim = 16
    private static let darkMatteCubeData: Data? = {
        let n = darkMatteDim
        var cube = [Float](repeating: 0, count: n * n * n * 4)
        let bgR: Float = 0.984, bgG: Float = 0.980, bgB: Float = 0.984
        var idx = 0
        for b in 0..<n {
            let bf = Float(b) / Float(n - 1)
            for g in 0..<n {
                let gf = Float(g) / Float(n - 1)
                for r in 0..<n {
                    let rf = Float(r) / Float(n - 1)
                    let d = max(abs(rf - bgR), max(abs(gf - bgG), abs(bf - bgB)))
                    let t = max(0, min(1, (d - 0.025) / 0.055))
                    let alpha = t * t * (3 - 2 * t)
                    cube[idx]     = rf * alpha
                    cube[idx + 1] = gf * alpha
                    cube[idx + 2] = bf * alpha
                    cube[idx + 3] = alpha
                    idx += 4
                }
            }
        }
        return Data(bytes: &cube, count: cube.count * MemoryLayout<Float>.size)
    }()

    required init?(coder: NSCoder) { fatalError() }
    deinit { player.pause() }
}

// MARK: - Short info HUD
struct InfoPopup: View {
    @EnvironmentObject var m: AppModel
    let icon: String
    let text: String
    @State private var pulse = 0

    @ViewBuilder private var glyph: some View {
        let img = Image(systemName: icon).font(.system(size: 22)).foregroundColor(.white)
        if icon.hasPrefix("play") {
            img.symbolEffect(.bounce.up, value: pulse)
        } else if icon.hasPrefix("pause") {
            img.symbolEffect(.bounce.down, value: pulse)
        } else if icon.contains("waveform") || icon == "sparkles" {
            img.symbolEffect(.variableColor.iterative, options: .repeat(2), isActive: pulse > 0)
        } else if icon.hasPrefix("hand") {
            img.symbolEffect(.pulse, options: .repeat(2), isActive: pulse > 0)
        } else {
            img.symbolEffect(.bounce, value: pulse)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            glyph
            Text(text).font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                .lineLimit(1).frame(maxWidth: 360)
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
        .glassSurface(Capsule(), glass: m.liquidGlass, fallback: Color(hex: 0x1E2128))
        .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { pulse += 1 } }
    }
}

// MARK: - Volume HUD (earbud volume buttons)
struct VolumeHUD: View {
    @EnvironmentObject var m: AppModel
    let level: Float
    let muted: Bool

    private var icon: String {
        if muted || level <= 0.001 { return "speaker.slash.fill" }
        return level < 0.34 ? "speaker.wave.1.fill" : (level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22)).foregroundColor(.white)
                .frame(width: 30)
                .contentTransition(.symbolEffect(.replace))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25))
                    Capsule().fill(Color.white)
                        .frame(width: max(6, g.size.width * CGFloat(muted ? 0 : level)))
                }
            }
            .frame(width: 170, height: 6)
            Text("\(Int((level * 100).rounded()))").font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundColor(.white).frame(width: 30, alignment: .trailing)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: level)
        .padding(.horizontal, 22).padding(.vertical, 14)
        .glassSurface(Capsule(), glass: m.liquidGlass, fallback: Color(hex: 0x1E2128))
        .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
    }
}
