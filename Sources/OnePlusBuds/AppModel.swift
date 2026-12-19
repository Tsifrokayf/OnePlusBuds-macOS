import Foundation
import IOBluetooth
import ServiceManagement
import UserNotifications
import AppKit
import Combine
import WidgetKit
import UniformTypeIdentifiers
import AVFoundation

struct BudsDevice: Identifiable, Hashable {
    let name: String
    let mac: String
    var id: String { mac }
}

struct ActionItem: Identifiable, Hashable {
    let id: UInt8
    let label: String
}

struct GestureKey: Hashable { let side: UInt8, cat: UInt8, gid: UInt8 }

enum NoiseSel { case none, anc, adaptive, trans, off }

enum GoldenStage: Equatable {
    case idle
    case scanning
    case testing(Int)   // 0...11 (0..5 Left 1..6, 6..11 Right 1..6)
    case finishing
    case done
    case error(String)
}

enum VideoRenderMode: String, CaseIterable, Identifiable {
    case standard, heymelodyAlpha, darkMatte
    var id: String { rawValue }
    var label: String {
        switch self {
        case .standard:       return tr("Standard video")
        case .heymelodyAlpha: return tr("HeyMelody Alpha")
        case .darkMatte:      return tr("Dark Matte")
        }
    }
}

struct LogLine: Identifiable {
    let id = UUID()
    let text: String
}

final class AppModel: NSObject, ObservableObject, IOBluetoothRFCOMMChannelDelegate {
    // MARK: Connection & Model Identity
    @Published var devices: [BudsDevice] = []
    @Published var selectedMac: String = ""
    @Published var manualMac: String = ""
    @Published var status: String = "Select a device and press Connect"
    @Published var ready = false
    @Published var connecting = false
    @Published var profile: EarbudProfile = ModelCatalog.defaultProfile
    @Published var detectedProductId: String? = nil
    @Published var detectedColorId: Int? = nil
    @Published var firmwareVersion: String = ""
    @Published var supportedCmds: Set<UInt16> = []
    @Published var currentCodec: UInt8? = nil
    @Published var offeredCodecs: [UInt8] = []
    @Published var pushSubscribed = false

    var isPro3: Bool { profile.isPro3 }

    // MARK: Device state
    @Published var batteryEntries: [Proto.BatteryEntry] = []
    @Published var bleCaseHint = false
    @Published var bothInCase: Bool? = nil
    @Published var anyInEar: Bool? = nil
    @Published var inEarSensorSeen = false
    @Published var noiseSel: NoiseSel = .none
    @Published var levelSel: String? = nil          // High / Moderate / Low / Auto
    @Published var autoSub: String? = nil           // level Auto is currently applying
    @Published var adaptiveScopeSel: String? = nil  // Less noise / Standard / More noise (Buds Pro 4 / Enco X4)
    @Published var vocalTransOn = false             // Enco X2/X3 vocal transparency
    @Published var ancHoldMask: UInt16 = 0
    @Published var ancHoldSupported = false
    @Published var eqPreset: UInt8? = nil
    @Published var bassOn = false
    @Published var bassValue: Double = 0
    @Published var realmeDynamicBands: [UInt8: Int] = [:]
    @Published var customSlots: [Proto.EqEntry] = []
    @Published var selectedSlot: UInt8? = nil
    @Published var eqBands: [Int] = Proto.eqBands
    @Published var bands: [Double] = Array(repeating: 0, count: 6)
    @Published var eqName = ""
    @Published var gestureMap: [GestureKey: UInt8] = [:]
    @Published var gestureSide: UInt8 = 1

    // MARK: Advanced & Buds Pro 4 state
    @Published var spatialMode: UInt8 = 0           // 0 = Off, 1 = Fixed, 2 = Head-tracking
    @Published var promptVolume: Double = 6         // 1...10 (10%...100%)
    @Published var featureSwitches: [UInt8: Bool] = [:]
    @Published var reportedSwitches: Set<UInt8> = []
    @Published var headMotionType: Int = 0          // 0 = Nod answer / Shake decline, 1 = Shake answer / Nod decline
    @Published var multiConnectDevices: [Proto.MultiConnectDevice] = []
    @Published var preferredDeviceMac: String? = nil
    @Published var preferredDeviceSupported = false
    @Published var tapSensitivity: Int = 3          // 1...5
    @Published var tapSensitivityDefault: Int = 3
    @Published var tapSensitivitySupported = false
    @Published var gameSoundSelected: UInt8 = 0
    @Published var gameSoundAvailable: [UInt8] = []
    @Published var findingEarbuds = false

    // MARK: Calibration (Fit Test, Golden Sound, Personalized ANC)
    @Published var fitTestRunning = false
    @Published var fitTestResult: Proto.FitTestResult? = nil
    @Published var fitTestError: String? = nil

    @Published var goldenStage: GoldenStage = .idle
    @Published var goldenSliderIndex: Int = Proto.goldenStartIndex
    @Published var goldenLoudWarned = false
    @Published var goldenRecords: [Proto.GoldenRecord] = []
    @Published var goldenActiveUid: UInt32 = 0
    @Published var goldenHearingFilter: Proto.GoldenFilterReply? = nil
    @Published var goldenScanFilter: Proto.GoldenFilterReply? = nil
    @Published var goldenSessionName: String = ""
    private var goldenSessionUid: UInt32 = 0
    private var goldenSessionValues: [Int8] = Array(repeating: -25, count: 12)
    private var goldenSessionScan: [UInt8] = []
    private var goldenToneWork: DispatchWorkItem?
    private var goldenLastToneSent = Date.distantPast
    private var goldenWatchdog: DispatchWorkItem?
    private var autoThemeTask: Task<Void, Never>?
    private var fitTestWatchdog: DispatchWorkItem?

    @Published var personalAncStored = false
    @Published var personalAncRunning = false
    @Published var personalAncStatus: String? = nil
    private var personalAncWatchdog: DispatchWorkItem?

    // MARK: App preferences
    @Published var startAtLogin = false
    static weak var shared: AppModel?
    @Published var liquidGlass = true { didSet { UserDefaults.standard.set(liquidGlass, forKey: "liquidGlass") } }
    @Published var showPopup = true { didSet { UserDefaults.standard.set(showPopup, forKey: "showPopup") } }
    @Published var earbudHUD = true { didSet { UserDefaults.standard.set(earbudHUD, forKey: "earbudHUD") } }
    @Published var popupShowBattery = true { didSet { UserDefaults.standard.set(popupShowBattery, forKey: "popupShowBattery") } }
    @Published var popupTheme: PopupTheme = .phoneCard { didSet { UserDefaults.standard.set(popupTheme.rawValue, forKey: "popupTheme") } }
    @Published var carouselOn = false { didSet { UserDefaults.standard.set(carouselOn, forKey: "carouselOn") } }
    @Published var carouselThemes: [String] = ["phoneCard", "heymelody", "aurora"] { didSet { UserDefaults.standard.set(carouselThemes, forKey: "carouselThemes") } }
    var onOpenMainWindow: (() -> Void)?
    @Published var carouselFreq = "connection" { didSet { UserDefaults.standard.set(carouselFreq, forKey: "carouselFreq") } }
    @Published var customMediaPath = "" { didSet { UserDefaults.standard.set(customMediaPath, forKey: "customMediaPath") } }
    @Published var customVideoMode: VideoRenderMode = .standard { didSet { UserDefaults.standard.set(customVideoMode.rawValue, forKey: "customVideoMode") } }
    @Published var customBlur = 12.0 { didSet { UserDefaults.standard.set(customBlur, forKey: "customBlur") } }
    @Published var language: AppLanguage = .auto {
        willSet { Lang.current = newValue }
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: "language")
            Lang.current = language
            status = statusProvider()
        }
    }
    @Published var cachedBattery: [Proto.BatteryEntry] = []
    @Published var tapCounter = 0
    @Published var tapSide: UInt8 = 0
    lazy var popups = PopupController(model: self)
    lazy var activity = ActivityMonitor(model: self)
    private var lastUserCommand = Date.distantPast
    private var connectedAt = Date.distantPast
    private var popupShownSession = false
    private var connectNote: IOBluetoothUserNotification?
    private var cancellables = Set<AnyCancellable>()
    private var lastWidgetKey = Data()
    private var widgetReloadWork: DispatchWorkItem?

    // MARK: Log
    @Published var logLines: [LogLine] = []
    @Published var packetCount = 0
    @Published var autoScroll = true
    private let maxLines = 2000
    private let logFileURL: URL

    // MARK: Internals
    private var channel: IOBluetoothRFCOMMChannel?
    private var frameAssembler = Proto.FrameAssembler()
    private var sendQueue: [[UInt8]] = []
    private var sendDrainScheduled = false
    private let bleMonitor = BLEBatteryMonitor()
    private var lastBleBurst = Date.distantPast
    private var lidClosedDisconnect = false
    private var lastFallAlertTime = Date.distantPast
    private var lastWearTuple: (UInt8?, UInt8?, UInt8?) = (nil, nil, nil)
    private var pollTimer: Timer?
    private var reconnectTimer: Timer?
    private var wasConnected = false
    private var batteryNotificationShown = false
    private var ancAuto = false
    private var pendingAck: [UInt8: () -> String] = [:]
    private var statusProvider: () -> String = { tr("Select a device and press Connect") }
    private var lastStateRequest = Date.distantPast
    private var connectToken = 0
    private var resolvedChannels: [String: UInt8] = [:]
    private var pendingCandidates: [(channel: UInt8, trusted: Bool)] = []
    private var activeCandidateChannel: UInt8 = Proto.channel
    private var activeCandidateTrusted = true
    private var activeChannelOpened = false
    private var candidateGotValidFrame = false
    private var probePromoted = false
    private var sdpQueryTriggered = false
    private var lastNotifKey = ""
    private var lastNotifTime = Date.distantPast

    private func setStatus(_ make: @escaping () -> String) {
        statusProvider = make
        status = make()
    }

    override init() {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/OnePlusBuds", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        logFileURL = dir.appendingPathComponent("packet_log.txt")
        super.init()
        startAtLogin = SMAppService.mainApp.status == .enabled
        AppModel.shared = self
        let ud = UserDefaults.standard
        language = AppLanguage(rawValue: ud.string(forKey: "language") ?? "") ?? .auto
        Lang.current = language
        status = statusProvider()
        liquidGlass = ud.object(forKey: "liquidGlass") as? Bool ?? true
        showPopup = ud.object(forKey: "showPopup") as? Bool ?? true
        popupShowBattery = ud.object(forKey: "popupShowBattery") as? Bool ?? true
        earbudHUD = ud.object(forKey: "earbudHUD") as? Bool ?? true
        if !ud.bool(forKey: "popupThemeMigratedV2") {
            ud.set(true, forKey: "popupThemeMigratedV2")
            let saved = ud.string(forKey: "popupTheme")
            if saved == nil || saved == "glass" || saved == "heymelody" {
                ud.set(PopupTheme.phoneCard.rawValue, forKey: "popupTheme")
            }
        }
        popupTheme = PopupTheme(rawValue: ud.string(forKey: "popupTheme") ?? "") ?? .phoneCard
        carouselOn = ud.bool(forKey: "carouselOn")
        carouselThemes = ud.stringArray(forKey: "carouselThemes") ?? ["phoneCard", "heymelody", "aurora"]
        carouselFreq = ud.string(forKey: "carouselFreq") ?? "connection"
        customMediaPath = ud.string(forKey: "customMediaPath") ?? ""
        customVideoMode = VideoRenderMode(rawValue: ud.string(forKey: "customVideoMode") ?? "") ?? .standard
        customBlur = ud.object(forKey: "customBlur") as? Double ?? 12
        if let data = ud.data(forKey: "cachedBattery"),
           let arr = try? JSONDecoder().decode([WidgetBattery].self, from: data) {
            cachedBattery = arr.map { Proto.BatteryEntry(name: $0.name, percent: $0.percent, charging: $0.charging) }
        }
        try? FileManager.default.createDirectory(at: WidgetIO.dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o777])
        objectWillChange.debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncWidget() }
            .store(in: &cancellables)
        _ = activity
        bleMonitor.onReading = { [weak self] reading in
            self?.applyBleReading(reading)
        }
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                 selector: #selector(deviceConnected(_:device:)))
        requestNotificationAuth()
        DispatchQueue.main.async { [weak self] in self?.start() }
    }

    // MARK: Derived
    var title: String {
        if detectedProductId != nil { return profile.name }
        if let n = currentDeviceName, Proto.isSupportedName(n) { return n }
        return profile.name
    }

    var ancEnabled: Bool {
        guard ready else { return false }
        if bothInCase == true { return false }
        if inEarSensorSeen && anyInEar == false { return false }
        return true
    }

    var wornText: String {
        guard ready else { return "" }
        if bothInCase == true { return tr("In case") }
        guard inEarSensorSeen else { return "" }
        switch anyInEar { case .some(true): return tr("Worn"); case .some(false): return tr("Not worn"); case .none: return "" }
    }

    var supportsFitTest: Bool {
        supportedCmds.contains(1029) // 0x0405 (bit 9)
    }

    var supportsGoldenCalibration: Bool {
        supportedCmds.contains(1037) || supportedCmds.contains(277) || profile.supportsGoldenSound
    }

    var supportsPersonalAncTest: Bool {
        profile.supportsPersonalAnc && (supportedCmds.contains(1042) || supportedCmds.contains(282))
    }

    var activeGameModeSwitchId: UInt8 {
        if supportedCmds.contains(61192) || reportedSwitches.contains(Proto.FeatureID.gameModeMain) {
            return Proto.FeatureID.gameModeMain
        }
        return Proto.FeatureID.gameMode
    }

    private func formatBattery(_ entries: [Proto.BatteryEntry]) -> String {
        entries.map { "\(tr($0.name)): \($0.percent)%\($0.charging ? " ⚡" : "")" }.joined(separator: "  •  ")
    }
    var batterySummary: String { formatBattery(batteryEntries) }
    private var lastBatterySummary: String? {
        let src = batteryEntries.isEmpty ? cachedBattery : batteryEntries
        return src.isEmpty ? nil : formatBattery(src)
    }
    var currentMac: String? {
        if !selectedMac.isEmpty { return selectedMac }
        let t = manualMac.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }
    var currentDeviceName: String? { devices.first { $0.mac == selectedMac }?.name }

    func switchOn(_ id: UInt8) -> Bool { featureSwitches[id] ?? false }

    /// Firmware capability & 0x010D switch-list gating (matches HeyMelody DetailMainRecyclerViewManager).
    func isSwitchAvailable(_ id: UInt8) -> Bool {
        if !supportedCmds.isEmpty {
            switch id {
            case Proto.FeatureID.voiceCommand where profile.id != "063C10":
                if !supportedCmds.contains(61193) { return false }
            case Proto.FeatureID.autoVolume:
                if !supportedCmds.contains(28) { return false }
            case Proto.FeatureID.headMotion:
                if !supportedCmds.contains(308) { return false }
            case Proto.FeatureID.goldenSound:
                if !supportedCmds.contains(277) { return false }
            default:
                break
            }
        }
        // Once connected buds reply to 0x010D, omitted switch IDs are unsupported by this firmware region/version.
        if !reportedSwitches.isEmpty && !reportedSwitches.contains(id) {
            return false
        }
        return true
    }

    // MARK: Popup themes & HeyMelody animation pack importer
    var popupStatusSubtitle: String {
        guard ready else { return tr("Connected") }
        var parts: [String] = [tr("Connected")]
        switch noiseSel {
        case .anc: parts.append(tr("ANC") + (levelSel.map { " · \(tr($0))" } ?? ""))
        case .adaptive: parts.append(tr("Adaptive") + (adaptiveScopeSel.map { " · \(tr($0))" } ?? ""))
        case .trans: parts.append(tr(vocalTransOn ? "Vocal enhancement" : "Transparency"))
        case .off, .none: break
        }
        return parts.joined(separator: " · ")
    }

    func popupStyle(_ t: PopupTheme) -> PopupStyle {
        let pid = detectedProductId ?? profile.id
        let isHiResActive = currentCodec.map { [3, 5, 6, 7, 8].contains($0) } ?? false
        return PopupStyle(theme: t, glass: liquidGlass, customPath: customMediaPath,
                          videoMode: customVideoMode, blur: customBlur,
                          showBattery: popupShowBattery, formFactor: profile.formFactor,
                          supportsHiRes: isHiResActive,
                          statusSubtitle: popupStatusSubtitle,
                          productId: pid,
                          themePack: HeyMelodyThemePack.resolve(productId: pid, colorId: detectedColorId))
    }

    func openMainWindow() {
        if let win = NSApp.windows.first(where: { !($0 is NSPanel) && $0.identifier?.rawValue != "log" && !$0.title.contains("Log") }) {
            win.makeKeyAndOrderFront(nil)
        } else {
            onOpenMainWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func tapTheme(_ t: PopupTheme) {
        if carouselOn {
            if let i = carouselThemes.firstIndex(of: t.rawValue) { carouselThemes.remove(at: i) }
            else { carouselThemes.append(t.rawValue) }
        } else {
            popupTheme = t
        }
        if t == .custom && customMediaPath.isEmpty { chooseMedia() }
    }

    func chooseMedia() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .movie, .zip]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if url.pathExtension.lowercased() == "zip" {
            importHeyMelodyPack(zipURL: url)
        } else {
            customMediaPath = url.path
            autoDetectVideoMode(for: url)
        }
    }

    /// Unpacks an official HeyMelody PersonalDress .zip theme pack and locates boot video / background.
    private func importHeyMelodyPack(zipURL: URL) {
        let supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("OnePlusBuds/Themes", isDirectory: true)
        let packName = zipURL.deletingPathExtension().lastPathComponent
        let destDir = supportDir.appendingPathComponent(packName, isDirectory: true)
        HeyMelodyThemePack.invalidateCache()
        try? FileManager.default.removeItem(at: destDir)
        try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-o", "-q", zipURL.path, "-d", destDir.path]
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            setStatus { trf("Failed to extract theme pack: %@", error.localizedDescription) }
            return
        }

        // Look for HeyMelody's res/video/boot* or any mp4/mov/png inside the unpacked directory
        let fm = FileManager.default
        var foundVideo: URL?
        var foundImage: URL?
        if let enumerator = fm.enumerator(at: destDir, includingPropertiesForKeys: nil) {
            for case let fileURL as URL in enumerator {
                let name = fileURL.lastPathComponent.lowercased()
                let ext = fileURL.pathExtension.lowercased()
                if name == "boot" || name.hasPrefix("boot.") || ["mp4", "mov", "m4v"].contains(ext) {
                    // Ensure .mp4 extension so AVFoundation opens extensionless "res/video/boot" files cleanly
                    if ext.isEmpty {
                        let mp4URL = fileURL.appendingPathExtension("mp4")
                        try? fm.copyItem(at: fileURL, to: mp4URL)
                        foundVideo = mp4URL
                    } else {
                        foundVideo = fileURL
                    }
                    if name.hasPrefix("boot") { break }
                } else if foundImage == nil && ["png", "jpg", "jpeg", "webp"].contains(ext) && name.contains("background") {
                    foundImage = fileURL
                }
            }
        }
        if let v = foundVideo {
            customMediaPath = v.path
            autoDetectVideoMode(for: v)
            setStatus { trf("Imported HeyMelody theme: %@", packName) }
        } else if let img = foundImage {
            customMediaPath = img.path
            customVideoMode = .standard
            setStatus { trf("Imported HeyMelody theme: %@", packName) }
        } else {
            setStatus { tr("No video or image found inside the theme archive") }
        }
    }

    private func autoDetectVideoMode(for url: URL) {
        let ext = url.pathExtension.lowercased()
        guard ["mp4", "mov", "m4v"].contains(ext) else {
            customVideoMode = .standard
            return
        }
        let asset = AVURLAsset(url: url)
        Task {
            if let track = try? await asset.loadTracks(withMediaType: .video).first,
               let size = try? await track.load(.naturalSize) {
                let w = abs(size.width), h = abs(size.height)
                await MainActor.run {
                    // HeyMelody side-by-side alpha videos have RGB on left half & alpha on right half (aspect ~2:1)
                    if h > 0 && (w / h) >= 1.85 && url.lastPathComponent.lowercased().contains("boot") {
                        self.customVideoMode = .heymelodyAlpha
                    }
                }
            }
        }
    }

    func previewPopup(entries: [Proto.BatteryEntry]? = nil) {
        popups.show(.connected(title, entries), theme: effectiveTheme(advance: false), duration: 7.5, force: true)
    }

    func notifyThemeChanged() {
        HeyMelodyThemePack.invalidateCache()
        objectWillChange.send()
    }

    private func effectiveTheme(advance: Bool) -> PopupTheme {
        guard carouselOn else { return popupTheme }
        let list = carouselThemes.compactMap { PopupTheme(rawValue: $0) }
        guard list.count >= 2 else { return popupTheme }
        let ud = UserDefaults.standard
        var idx = ud.integer(forKey: "carouselIndex")
        if advance {
            let last = ud.object(forKey: "carouselStamp") as? Date
            let cal = Calendar.current
            let due: Bool
            switch carouselFreq {
            case "day": due = last == nil || !cal.isDate(last!, inSameDayAs: Date())
            case "week": due = last == nil || !cal.isDate(last!, equalTo: Date(), toGranularity: .weekOfYear)
            default: due = true
            }
            if due { idx += 1; ud.set(idx, forKey: "carouselIndex"); ud.set(Date(), forKey: "carouselStamp") }
        }
        return list[((idx % list.count) + list.count) % list.count]
    }

    private func showConnectedPopup() {
        guard !popupShownSession else { return }
        popupShownSession = true
        popups.show(.connected(title), theme: effectiveTheme(advance: true), duration: 5.5)
    }

    @objc func deviceConnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.ready, !self.connecting else { return }
            let name = (device.name ?? "").lowercased()
            let addr = (device.addressString ?? "").lowercased().replacingOccurrences(of: ":", with: "-")
            let cur = (self.currentMac ?? "").lowercased().replacingOccurrences(of: ":", with: "-")
            let isBuds = Proto.isSupportedName(name)
            guard (!cur.isEmpty && addr == cur) || isBuds else { return }
            if cur.isEmpty || addr != cur {
                self.loadDevices()
                if isBuds, let match = self.devices.first(where: { self.normalize($0.mac).lowercased() == addr }) {
                    self.selectedMac = match.mac
                    self.updateProfile()
                }
            }
            self.connect()
        }
    }

    // MARK: Widget bridge
    private func syncWidget() {
        var snap = WidgetSnapshot()
        snap.ready = ready
        snap.title = title
        snap.isPro3 = profile.isPro3
        snap.supportsAdaptive = profile.noise.hasAdaptive
        snap.hasNoiseControl = profile.noise.isSupported
        snap.battery = (batteryEntries.isEmpty ? cachedBattery : batteryEntries)
            .map { WidgetBattery(name: $0.name, percent: $0.percent, charging: $0.charging) }
        switch noiseSel {
        case .anc: snap.mode = "anc"; snap.level = levelSel ?? ""
        case .adaptive: snap.mode = "adaptive"; snap.level = adaptiveScopeSel ?? ""
        case .trans: snap.mode = "trans"; snap.level = ""
        case .off: snap.mode = "off"; snap.level = ""
        case .none: snap.mode = "none"; snap.level = ""
        }
        snap.worn = anyInEar == nil ? -1 : (anyInEar! ? 1 : 0)
        snap.lang = Lang.code
        if !ready {
            snap.battery = []
            snap.mode = "none"
            snap.level = ""
            snap.worn = -1
        }
        var cmp = snap
        cmp.updated = Date(timeIntervalSince1970: 0)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        enc.outputFormatting = .sortedKeys
        guard let key = try? enc.encode(cmp), key != lastWidgetKey else { return }
        lastWidgetKey = key
        snap.updated = Date()
        WidgetIO.save(snap)
        widgetReloadWork?.cancel()
        let w = DispatchWorkItem { WidgetCenter.shared.reloadAllTimelines() }
        widgetReloadWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: w)
    }

    func markWidgetOffline() {
        var s = WidgetIO.load() ?? WidgetSnapshot()
        s.ready = false
        s.battery = []
        s.mode = "none"
        s.level = ""
        s.worn = -1
        s.updated = Date()
        WidgetIO.save(s)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// oneplusbuds://mode/anc|adaptive|trans|off — used by the widget's buttons.
    func handleURL(_ url: URL) {
        guard url.scheme == "oneplusbuds", url.host == "mode" else { return }
        switch url.lastPathComponent {
        case "anc": setAnc()
        case "adaptive": if profile.noise.hasAdaptive { setAdaptive() }
        case "trans": setTransparency()
        case "off": setOff()
        default: break
        }
    }

    // MARK: Device list
    func loadDevices() {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var list: [BudsDevice] = []
        var preferred: BudsDevice?      // OnePlus buds (default priority)
        var fallback: BudsDevice?       // Nord / OPPO, used only if no OnePlus buds are paired
        for d in paired {
            let name = d.name ?? d.addressString ?? "?"
            let n = name.lowercased()
            guard Proto.isSupportedName(name), let addr = d.addressString else { continue }
            let item = BudsDevice(name: name, mac: addr)
            list.append(item)
            let isOnePlus = n.contains("oneplus") && n.contains("buds")
            if isOnePlus {
                if preferred == nil || n.contains("buds pro 4") || n.contains("buds 4") { preferred = item }
            } else if fallback == nil {
                fallback = item
            }
        }
        preferred = preferred ?? fallback
        if let lastMac = UserDefaults.standard.string(forKey: "lastDeviceMac"),
           let last = list.first(where: { $0.mac.caseInsensitiveCompare(lastMac) == .orderedSame }) {
            preferred = last
        }
        devices = list
        if let p = preferred, !list.contains(where: { $0.mac == selectedMac }) { selectedMac = p.mac }
        if list.isEmpty {
            selectedMac = ""
            let noPaired = paired.isEmpty
            setStatus {
                noPaired
                    ? tr("No paired OnePlus Buds found — pair in System Settings → Bluetooth or type a MAC")
                    : tr("Type a MAC, then Connect")
            }
        } else if !ready && !connecting {
            setStatus { tr("Select a device and press Connect") }
        }
        updateProfile()
    }

    /// Builds prioritized RFCOMM candidates: cached channel -> SDP match for profile/HeyMelody UUIDs
    /// -> unknown 128-bit vendor SDP services -> fallback channels (15, 7, 16, 14, ...).
    private func resolveCandidateChannels(_ dev: IOBluetoothDevice, mac: String) -> [(channel: UInt8, trusted: Bool)] {
        let key = normalize(mac).uppercased()
        var result: [(channel: UInt8, trusted: Bool)] = []
        var seen = Set<UInt8>()
        func add(_ ch: UInt8, trusted: Bool) {
            guard ch >= 1, ch <= 30, !seen.contains(ch) else { return }
            seen.insert(ch)
            result.append((ch, trusted))
        }

        // 0. Cached working channel for this MAC in this session
        if let cached = resolvedChannels[key] {
            add(cached, trusted: true)
        }

        // 1. Exact SDP match for profile UUID + known HeyMelody/OPPO/realme UUIDs
        let uuids = [profile.uuid] + Proto.serviceUUIDs.filter { $0.caseInsensitiveCompare(profile.uuid) != .orderedSame }
        var matchedSdp = false
        for s in uuids {
            guard let u = UUID(uuidString: s) else { continue }
            var bytes = [UInt8](repeating: 0, count: 16)
            withUnsafeBytes(of: u.uuid) { for i in 0..<16 { bytes[i] = $0[i] } }
            let sdp = IOBluetoothSDPUUID(data: Data(bytes))
            guard let rec = dev.getServiceRecord(for: sdp) else { continue }
            var id: BluetoothRFCOMMChannelID = 0
            if rec.getRFCOMMChannelID(&id) == kIOReturnSuccess, id > 0 {
                log(Array("SDP \(s) -> channel \(id)".utf8), incoming: false)
                let isPlainSpp = s.caseInsensitiveCompare("00001101-0000-1000-8000-00805F9B34FB") == .orderedSame
                add(UInt8(id), trusted: !isPlainSpp)
                if !isPlainSpp { matchedSdp = true }
            }
        }

        // 2. Inspect all cached SDP records: find unknown custom 128-bit vendor services
        //    and record standard SIG profile channels (HFP/HSP/PBAP/etc.) to skip during fallback probing.
        var standardProfileChannels = Set<UInt8>()
        if let records = dev.services as? [IOBluetoothSDPServiceRecord] {
            for rec in records {
                var id: BluetoothRFCOMMChannelID = 0
                guard rec.getRFCOMMChannelID(&id) == kIOReturnSuccess, id > 0 else { continue }
                let ch = UInt8(id)
                let hasCustomVendorUuid = Self.recordHasCustomVendorUUID(rec)
                if hasCustomVendorUuid {
                    add(ch, trusted: false)
                } else if !seen.contains(ch) {
                    standardProfileChannels.insert(ch)
                }
            }
        }

        // 3. Trigger an async SDP refresh if no known vendor UUID was found in macOS's cache
        if !matchedSdp {
            dev.performSDPQuery(nil)
            sdpQueryTriggered = true
        }

        // 4. Classic fixed channel 15 + auto-probe fallback channels (excluding standard HFP/HSP/PBAP)
        let ch15Trusted = Proto.usesFixedChannel(dev.name ?? "")
        add(Proto.channel, trusted: ch15Trusted || result.isEmpty)
        for ch in Proto.fallbackChannels where !standardProfileChannels.contains(ch) {
            add(ch, trusted: false)
        }
        return result
    }

    private static let btSigBaseTail: [UInt8] = [0x00, 0x00, 0x10, 0x00, 0x80, 0x00, 0x00, 0x80, 0x5F, 0x9B, 0x34, 0xFB]

    private static func recordHasCustomVendorUUID(_ rec: IOBluetoothSDPServiceRecord) -> Bool {
        guard let attr = rec.getAttributeDataElement(0x0001),
              let items = attr.getArrayValue() as? [IOBluetoothSDPDataElement] else { return false }
        for item in items {
            guard let uuid = item.getUUIDValue() else { continue }
            let raw = uuid.bytes
            let len = Int(uuid.length)
            if len == 16 {
                let bytes = Array(UnsafeBufferPointer(start: raw.assumingMemoryBound(to: UInt8.self), count: 16))
                if Array(bytes[4..<16]) != btSigBaseTail { return true }
            }
        }
        return false
    }

    func updateProfile(resetHardwareId: Bool = true) {
        if resetHardwareId {
            detectedProductId = nil
            detectedColorId = nil
            firmwareVersion = ""
            supportedCmds = []
            reportedSwitches = []
            currentCodec = nil
            offeredCodecs = []
            ancHoldMask = 0
            ancHoldSupported = false
            tapSensitivitySupported = false
            gameSoundAvailable = []
            preferredDeviceSupported = false
            preferredDeviceMac = nil
            realmeDynamicBands = [:]
            personalAncStored = false
            goldenHearingFilter = nil
            goldenScanFilter = nil
        }
        let resolved = ModelCatalog.resolve(productId: detectedProductId, deviceName: currentDeviceName)
        profile = resolved
        inEarSensorSeen = UserDefaults.standard.bool(forKey: "inEarSeen.\(resolved.id)")
        loadGoldenRecords(for: resolved.id)
        syncEqBands(resolved.customEqBands.isEmpty ? Proto.eqBands : resolved.customEqBands)
        scheduleAutoThemeDownload(productId: detectedProductId ?? resolved.id, colorId: detectedColorId)
    }

    func scheduleAutoThemeDownload(productId: String, colorId: Int?) {
        let pid = productId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !pid.isEmpty else { return }
        if HeyMelodyThemePack.resolve(productId: pid, colorId: colorId) != nil { return }

        autoThemeTask?.cancel()
        autoThemeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 750_000_000)
            guard !Task.isCancelled else { return }
            let installed = await ThemeInstaller.ensureDefaultInstalled(productId: pid, colorId: colorId)
            guard !Task.isCancelled, installed != nil else { return }
            HeyMelodyThemePack.invalidateCache()
            self?.objectWillChange.send()
            self?.setStatus { tr("Default theme downloaded ✓") }
        }
    }

    private func syncEqBands(_ targetBands: [Int]) {
        guard !targetBands.isEmpty else { return }
        if eqBands != targetBands {
            eqBands = targetBands
            bands = Array(repeating: 0, count: targetBands.count)
        } else if bands.count != targetBands.count {
            bands = Array(repeating: 0, count: targetBands.count)
        }
    }

    private func isDeviceConnected(_ mac: String) -> Bool {
        IOBluetoothDevice(addressString: normalize(mac))?.isConnected() ?? false
    }

    private func normalize(_ mac: String) -> String {
        mac.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ":", with: "-")
    }

    // MARK: Startup
    func start() {
        loadDevices()
        guard let mac = currentMac else { return }
        if isDeviceConnected(mac) { connect() }
        else {
            setStatus { tr("Waiting for earbuds to connect to macOS…") }
            startReconnectWatcher()
        }
    }

    func shutdown() {
        wasConnected = false
        reconnectTimer?.invalidate()
        pollTimer?.invalidate()
        bleMonitor.stop()
        closeChannel()
    }

    // MARK: Connect
    func connect() {
        guard let mac = currentMac else { setStatus { tr("Pick a device or type a MAC first") }; return }
        guard !connecting else { return }
        guard let dev = IOBluetoothDevice(addressString: normalize(mac)) else {
            setStatus { tr("Invalid MAC address") }; return
        }
        updateProfile(resetHardwareId: true)
        if isDeviceConnected(mac) { showConnectedPopup() }
        connecting = true
        ready = false
        bothInCase = nil; anyInEar = nil
        findingEarbuds = false
        multiConnectDevices = []
        reconnectTimer?.invalidate()
        pollTimer?.invalidate()
        closeChannel()
        frameAssembler.reset()
        setStatus { trf("Connecting to %@…", mac) }

        connectToken += 1
        let token = connectToken
        sdpQueryTriggered = false
        pendingCandidates = resolveCandidateChannels(dev, mac: mac)
        openNextCandidate(dev: dev, mac: mac, token: token)
    }

    private func openNextCandidate(dev: IOBluetoothDevice, mac: String, token: Int) {
        guard connectToken == token else { return }
        guard !pendingCandidates.isEmpty else {
            connecting = false
            setStatus { tr("Waiting for earbuds to connect…") }
            startReconnectWatcher()
            return
        }
        let next = pendingCandidates.removeFirst()
        activeCandidateChannel = next.channel
        activeCandidateTrusted = next.trusted
        activeChannelOpened = false
        candidateGotValidFrame = false
        probePromoted = false
        closeChannel()
        frameAssembler.reset()

        var ch: IOBluetoothRFCOMMChannel?
        let r = dev.openRFCOMMChannelAsync(&ch, withChannelID: BluetoothRFCOMMChannelID(next.channel), delegate: self)
        if r != kIOReturnSuccess {
            if dev.isConnected() && !pendingCandidates.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.openNextCandidate(dev: dev, mac: mac, token: token)
                }
                return
            }
            connecting = false
            setStatus { trf("Waiting for earbuds to connect… (error %d)", Int(r)) }
            startReconnectWatcher()
            return
        }
        channel = ch

        let attemptTimeout: TimeInterval = next.trusted ? 6.5 : 2.5
        DispatchQueue.main.asyncAfter(deadline: .now() + attemptTimeout) { [weak self] in
            guard let self, self.connectToken == token, self.connecting, !self.activeChannelOpened,
                  self.activeCandidateChannel == next.channel, self.channel === ch else { return }
            self.closeChannel()
            if dev.isConnected() && !self.pendingCandidates.isEmpty {
                self.openNextCandidate(dev: dev, mac: mac, token: token)
            } else {
                self.connecting = false
                self.setStatus { tr("Waiting for earbuds to connect…") }
                self.startReconnectWatcher()
            }
        }
    }

    private func closeChannel() {
        sendQueue.removeAll()
        sendDrainScheduled = false
        let ch = channel
        channel = nil
        _ = ch?.setDelegate(nil)
        _ = ch?.close()
    }

    // IOBluetoothRFCOMMChannelDelegate
    @objc func rfcommChannelOpenComplete(_ rfcommChannel: IOBluetoothRFCOMMChannel!, status error: IOReturn) {
        DispatchQueue.main.async {
            guard rfcommChannel === self.channel else { return }
            let mac = self.currentMac ?? ""
            let macKey = self.normalize(mac).uppercased()
            let token = self.connectToken
            if error != kIOReturnSuccess {
                if self.resolvedChannels[macKey] == self.activeCandidateChannel {
                    self.resolvedChannels.removeValue(forKey: macKey)
                }
                self.channel = nil
                if !mac.isEmpty, let dev = IOBluetoothDevice(addressString: self.normalize(mac)),
                   dev.isConnected(), !self.pendingCandidates.isEmpty {
                    if !self.sdpQueryTriggered {
                        dev.performSDPQuery(nil)
                        self.sdpQueryTriggered = true
                    }
                    self.openNextCandidate(dev: dev, mac: mac, token: token)
                    return
                }
                self.connecting = false
                self.setStatus { trf("Waiting for earbuds to connect… (error %d)", Int(error)) }
                self.startReconnectWatcher()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    guard let self, !self.ready, !self.connecting, let mac = self.currentMac,
                          self.isDeviceConnected(mac) else { return }
                    self.connect()
                }
                return
            }
            self.activeChannelOpened = true
            if self.activeCandidateTrusted {
                self.handshake()
            } else {
                // Speculatively probed channel: verify it speaks the 0xAA HeyMelody protocol before committing.
                self.send(Proto.hello)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    guard let self, self.connectToken == token, self.channel === rfcommChannel,
                          !self.candidateGotValidFrame else { return }
                    self.send(Proto.getProductId)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    guard let self, self.connectToken == token, self.channel === rfcommChannel,
                          !self.probePromoted else { return }
                    if self.candidateGotValidFrame {
                        self.promoteProbedChannel(rfcommChannel, token: token, macKey: macKey)
                    } else {
                        self.closeChannel()
                        if !mac.isEmpty, let dev = IOBluetoothDevice(addressString: self.normalize(mac)),
                           dev.isConnected(), !self.pendingCandidates.isEmpty {
                            self.openNextCandidate(dev: dev, mac: mac, token: token)
                        } else {
                            self.connecting = false
                            self.setStatus { tr("Waiting for earbuds to connect…") }
                            self.startReconnectWatcher()
                        }
                    }
                }
            }
        }
    }

    private func promoteProbedChannel(_ rfcommChannel: IOBluetoothRFCOMMChannel, token: Int, macKey: String) {
        guard !probePromoted else { return }
        probePromoted = true
        resolvedChannels[macKey] = activeCandidateChannel
        send(Proto.register)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.connectToken == token, self.channel === rfcommChannel else { return }
            self.onConnected()
        }
    }

    @objc func rfcommChannelData(_ rfcommChannel: IOBluetoothRFCOMMChannel!, data dataPointer: UnsafeMutableRawPointer!, length dataLength: Int) {
        let bytes = Array(UnsafeBufferPointer(start: dataPointer.assumingMemoryBound(to: UInt8.self), count: dataLength))
        DispatchQueue.main.async {
            guard rfcommChannel === self.channel else { return }
            for frame in self.frameAssembler.feed(bytes) {
                if !self.candidateGotValidFrame && frame.count >= 9 && frame[0] == 0xAA {
                    self.candidateGotValidFrame = true
                    if let mac = self.currentMac {
                        let macKey = self.normalize(mac).uppercased()
                        self.resolvedChannels[macKey] = self.activeCandidateChannel
                        if !self.activeCandidateTrusted && !self.probePromoted && self.connecting {
                            self.promoteProbedChannel(rfcommChannel, token: self.connectToken, macKey: macKey)
                        }
                    }
                }
                self.log(frame, incoming: true)
                self.handlePacket(frame)
            }
        }
    }

    @objc func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        DispatchQueue.main.async {
            guard rfcommChannel === self.channel else { return }
            self.channel = nil
            self.onDisconnected()
        }
    }

    private func handshake() {
        send(Proto.hello)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.channel != nil else { return }
            self.send(Proto.register)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.channel != nil else { return }
                self.onConnected()
            }
        }
    }

    private func onConnected() {
        connecting = false
        ready = true
        wasConnected = true
        if !selectedMac.isEmpty {
            UserDefaults.standard.set(selectedMac, forKey: "lastDeviceMac")
        }
        lidClosedDisconnect = false
        pushSubscribed = false
        bleCaseHint = false
        connectedAt = Date()
        batteryNotificationShown = false
        reconnectTimer?.invalidate()
        let mac = currentMac ?? ""
        setStatus { trf("Connected to %@", mac) }
        // Identify exact hardware model, capabilities, firmware, color & event push table first
        send(Proto.getProductId)
        send(Proto.getCapabilities)
        send(Proto.getFirmwareVersion)
        send(Proto.getColorId)
        send(Proto.getBroadcastCodes)
        requestBattery()
        requestFullState()
        startPollTimer(interval: 4)

        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, !self.batteryNotificationShown, self.ready else { return }
            self.batteryNotificationShown = true
            self.notify(trf("%@ Connected", self.title), self.lastBatterySummary ?? tr("Connected successfully"))
        }
    }

    private func onDisconnected() {
        connecting = false
        let closedCleanly = lidClosedDisconnect
        lidClosedDisconnect = false
        if wasConnected {
            wasConnected = false
            batteryNotificationShown = false
            notify(trf("%@ Disconnected", title),
                   lastBatterySummary.map { trf("Last battery: %@", $0) } ?? tr("Bluetooth connection lost."))
            popups.show(.disconnected(title), duration: 3)
        }
        ready = false
        pushSubscribed = false
        bothInCase = nil; anyInEar = nil
        popupShownSession = false
        batteryEntries = []
        bleCaseHint = false
        findingEarbuds = false
        fitTestRunning = false
        personalAncRunning = false
        if case .idle = goldenStage {} else { goldenStage = .idle }
        fitTestWatchdog?.cancel(); goldenWatchdog?.cancel(); personalAncWatchdog?.cancel()
        multiConnectDevices = []
        pollTimer?.invalidate()
        if closedCleanly {
            setStatus { tr("Case closed — waiting for earbuds…") }
            bleMonitor.triggerBurst(productId: detectedProductId ?? profile.id, duration: 10)
            startReconnectWatcher(interval: 12)
        } else {
            setStatus { tr("Reconnecting…") }
            startReconnectWatcher(interval: 2)
        }
    }

    private func startPollTimer(interval: TimeInterval = 5) {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self, self.ready else { return }
            self.requestBattery()
            if !self.pushSubscribed {
                self.send(Proto.getWear)
                if self.profile.noise.isSupported { self.requestAncNow() }
            }
        }
    }

    private func startReconnectWatcher(interval: TimeInterval = 2) {
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if self.ready || self.connecting { return }
            guard let mac = self.currentMac else { return }
            if self.isDeviceConnected(mac) {
                t.invalidate()
                self.connect()
            }
        }
    }

    // MARK: Sending (paced queue prevents overflowing the earbuds' RFCOMM RX buffer on connect)
    func send(_ packet: [UInt8], urgent: Bool = false) {
        guard channel != nil else { return }
        if urgent {
            writePacketNow(packet)
            return
        }
        sendQueue.append(packet)
        drainSendQueueIfNeeded()
    }

    private func drainSendQueueIfNeeded() {
        guard !sendDrainScheduled, !sendQueue.isEmpty, channel != nil else { return }
        let next = sendQueue.removeFirst()
        writePacketNow(next)
        if !sendQueue.isEmpty {
            sendDrainScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.028) { [weak self] in
                guard let self else { return }
                self.sendDrainScheduled = false
                self.drainSendQueueIfNeeded()
            }
        }
    }

    private func writePacketNow(_ packet: [UInt8]) {
        guard let ch = channel else { return }
        var p = packet
        let r = p.withUnsafeMutableBytes { raw -> IOReturn in
            ch.writeSync(raw.baseAddress, length: UInt16(packet.count))
        }
        if r != kIOReturnSuccess { setStatus { trf("Send failed (error %d)", Int(r)) } }
        log(packet, incoming: false)
    }

    func requestBattery() { send(Proto.battery) }
    func requestAncNow() { send(Proto.getAncNow); send(Proto.getAncAuto) }

    func requestFullState() {
        requestBattery()
        if profile.noise.isSupported {
            requestAncNow()
            send(Proto.getAncHoldCycle())
        }
        if !profile.eqPresets.isEmpty { send(Proto.getEq) }
        if profile.supportsDynamicSound3Band { send(Proto.getRealmeDynamicSound) }
        else if profile.supportsBassWave { send(Proto.getBwValue) }
        let swIds = profile.switchIdsToQuery
        if !swIds.isEmpty { send(Proto.getFeatureSwitches(swIds)) }
        else { send(Proto.getBwSwitch) }
        send(Proto.getWear)
        if profile.supportsCustomEq { send(Proto.getCustomEq) }
        if profile.supportsGestures { send(Proto.getGestures) }
        requestModelExtras()
    }

    private func requestModelExtras() {
        if profile.supportsSpatialAudio { send(Proto.getSpatialAudio) }
        if profile.supportsPromptVolume { send(Proto.getPromptVolume) }
        if profile.supportsHeadMotion { send(Proto.getHeadMotionType) }
        if profile.supportsMultiConnectManager { send(Proto.getMultiConnect) }
        if supportedCmds.isEmpty || supportedCmds.contains(276) { send(Proto.getHighAudioCodec) }
        if supportedCmds.contains(291) { send(Proto.getOfferedCodecs) }
        if supportedCmds.contains(307) { send(Proto.getTapSensitivity) }
        if supportedCmds.contains(299) { send(Proto.getGameSound) }
        if supportedCmds.contains(306) { send(Proto.getPreferredDevice) }
        if profile.supportsPersonalAnc && supportedCmds.contains(282) { send(Proto.getPersonalAncStored) }
        if supportedCmds.contains(277) { send(Proto.getGoldenActive) }
        if supportedCmds.contains(286) { send(Proto.getGoldenScan) }
    }

    private func requestFullStateThrottled() {
        guard ready else { return }
        let now = Date()
        if now.timeIntervalSince(lastStateRequest) < 0.25 { return }
        lastStateRequest = now
        requestFullState()
    }

    func command(_ packet: [UInt8], _ label: @escaping () -> String) {
        guard ready else { setStatus { tr("Not connected") }; return }
        lastUserCommand = Date()
        if packet.count > 4 { pendingAck[packet[4]] = label }
        send(packet)
        setStatus { label() + "…" }
    }

    func command(_ packet: [UInt8], _ key: String) {
        command(packet) { tr(key) }
    }

    // MARK: Incoming
    private func handlePacket(_ d: [UInt8]) {
        // 1) Expand 0x812F batch replies into individual normalized sub-frames
        if d.count >= 11 && d[4] == 0x2F && d[5] == 0x81 {
            for sub in Proto.decodeBatchReplies(d) {
                handlePacket(sub)
            }
            return
        }

        // 2) Immediately reply to bud-initiated requests (0x0500 Unix time, 0x050C/1C/1D, F2/F4)
        //    so newer firmwares (e.g. Nord Buds 3 Pro) do not drop the RFCOMM link.
        if let autoReply = Proto.replyToBudRequest(d) {
            send(autoReply, urgent: true)
            return
        }

        // 3) Event push table reply (0x8200) -> subscribe to offered codes & relax poll timer
        if let offeredCodes = Proto.decodeBroadcastCodes(d) {
            subscribeToPushEvents(offered: offeredCodes)
            return
        }

        if d.count >= 10 && d[5] == 0x84 {
            let cmd = d[4]
            let code = d[9]
            if let makeLabel = pendingAck.removeValue(forKey: cmd) {
                setStatus { code == 0 ? "\(makeLabel()) ✓" : trf("%@ failed (error %d)", makeLabel(), Int(code)) }
            }
            // Catch failed start on Fit Test / Golden Sound / Personalized ANC
            if cmd == 0x05 && code != 0 && fitTestRunning {
                fitTestRunning = false
                fitTestWatchdog?.cancel()
                fitTestError = tr("Earbuds must be worn in both ears to run Fit Test")
            }
            if cmd == 0x0D && code != 0 {
                if case .scanning = goldenStage {
                    // Some models (e.g. Enco Air5 Pro) refuse ear scan — fall back cleanly to 12-step hearing test
                    beginGoldenHearingTest()
                } else if case .testing = goldenStage {
                    goldenStage = .error(tr("Earbuds refused Golden Sound test — check that both earbuds are in ear"))
                    goldenWatchdog?.cancel()
                }
            }
            if cmd == 0x12 && code != 0 && personalAncRunning {
                personalAncRunning = false
                personalAncWatchdog?.cancel()
                personalAncStatus = tr("Personalized ANC test refused — make sure both earbuds are worn")
            }
            // Re-sync firmware switches / spatial / head-motion / extras after SET ACKs
            if cmd == 0x03 || cmd == 0x1A || cmd == 0x22 || cmd == 0x31 || cmd == 0x04 || cmd == 0x2D || cmd == 0x23 || cmd == 0x29 || cmd == 0x0B {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    guard let self, self.ready else { return }
                    if cmd == 0x03 || cmd == 0x1A || cmd == 0x22 || cmd == 0x31 {
                        let swIds = self.profile.switchIdsToQuery
                        if !swIds.isEmpty { self.send(Proto.getFeatureSwitches(swIds)) }
                    }
                    if (cmd == 0x22 || cmd == 0x03 || cmd == 0x1A) && self.profile.supportsSpatialAudio {
                        self.send(Proto.getSpatialAudio)
                    }
                    if (cmd == 0x31 || cmd == 0x03) && self.profile.supportsHeadMotion {
                        self.send(Proto.getHeadMotionType)
                    }
                    if cmd == 0x04 && self.ancHoldSupported { self.send(Proto.getAncHoldCycle()) }
                    if cmd == 0x2D && self.tapSensitivitySupported { self.send(Proto.getTapSensitivity) }
                    if cmd == 0x23 && !self.gameSoundAvailable.isEmpty { self.send(Proto.getGameSound) }
                    if (cmd == 0x29 || cmd == 0x0B) && self.profile.supportsMultiConnectManager {
                        self.send(Proto.getMultiConnect)
                        if self.preferredDeviceSupported { self.send(Proto.getPreferredDevice) }
                    }
                }
            }
        }

        if let pid = Proto.decodeProductId(d) {
            let changed = detectedProductId != pid
            detectedProductId = pid
            let resolved = ModelCatalog.resolve(productId: pid, deviceName: currentDeviceName)
            if resolved != profile || changed {
                profile = resolved
                inEarSensorSeen = UserDefaults.standard.bool(forKey: "inEarSeen.\(resolved.id)")
                loadGoldenRecords(for: resolved.id)
                syncEqBands(resolved.customEqBands.isEmpty ? Proto.eqBands : resolved.customEqBands)
                // Re-query switches & model-specific capabilities for the newly identified hardware
                let swIds = resolved.switchIdsToQuery
                if !swIds.isEmpty { send(Proto.getFeatureSwitches(swIds)) }
                if resolved.supportsDynamicSound3Band { send(Proto.getRealmeDynamicSound) }
                requestModelExtras()
            }
            scheduleAutoThemeDownload(productId: pid, colorId: detectedColorId)
        }
        if let caps = Proto.decodeCapabilities(d) {
            let firstCaps = supportedCmds.isEmpty
            supportedCmds = caps
            if firstCaps {
                // Re-query capability-gated extras now that we know exact firmware bitmap
                requestModelExtras()
            }
        }
        if let fw = Proto.decodeFirmwareVersion(d) { firmwareVersion = fw }
        if let col = Proto.decodeColorId(d), col != detectedColorId {
            detectedColorId = col
            HeyMelodyThemePack.invalidateCache()
            scheduleAutoThemeDownload(productId: detectedProductId ?? profile.id, colorId: col)
        }
        if let codec = Proto.decodeCurrentCodec(d) { currentCodec = codec }
        if let codecs = Proto.decodeOfferedCodecs(d) { offeredCodecs = codecs }

        // Standard GET replies & unsolicited pushes (0x05xx / 0x0204)
        if Proto.hasMarker(d, 0x0F, 0x81) || (d.count >= 10 && d[4] == 0x04 && d[5] == 0x05) { applyEq(d) }
        if Proto.hasMarker(d, 0x24, 0x81) || (d.count >= 12 && d[4] == 0x08 && d[5] == 0x05) { applyBassValue(d) }
        if let dyn = Proto.decodeRealmeDynamicSound(d) {
            for (k, v) in dyn { realmeDynamicBands[k] = v }
        }
        if Proto.hasMarker(d, 0x0D, 0x81) || (d.count >= 10 && d[4] == 0x03 && d[5] == 0x05) { applyFeatureSwitches(d) }
        if Proto.hasMarker(d, 0x81, 0x25) || (d.count >= 10 && d[4] == 0x06 && d[5] == 0x81)
            || (d.count >= 12 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0x01) {
            applyBattery(d)
        }
        if Proto.hasMarker(d, 0x22, 0x81) || (d.count >= 10 && d[4] == 0x06 && d[5] == 0x05) { applyCustomEqList(d) }
        if Proto.hasMarker(d, 0x08, 0x81) { applyGestures(d) }
        if let sp = Proto.decodeSpatialAudio(d) { spatialMode = sp }
        if let pv = Proto.decodePromptVolume(d) { promptVolume = Double(pv) }
        if let hm = Proto.decodeHeadMotionType(d) { headMotionType = hm }
        if let mc = Proto.decodeMultiConnect(d) { multiConnectDevices = mc }
        if let hc = Proto.decodeAncHoldCycle(d) {
            ancHoldMask = hc.mask
            ancHoldSupported = true
        }
        if let ts = Proto.decodeTapSensitivity(d) {
            tapSensitivity = ts.level
            tapSensitivityDefault = ts.defaultLevel
            tapSensitivitySupported = true
        }
        if let gs = Proto.decodeGameSound(d) {
            gameSoundSelected = gs.selected
            gameSoundAvailable = gs.available
        }
        if let pref = Proto.decodePreferredDevice(d) {
            preferredDeviceMac = pref
            preferredDeviceSupported = true
        }
        if let gm = Proto.decodeGameModePush(d, productId: detectedProductId ?? profile.id) {
            featureSwitches[activeGameModeSwitchId] = gm
            reportedSwitches.insert(activeGameModeSwitchId)
        }
        if let ev = Proto.decodePublicEvent(d) {
            switch ev {
            case .promptVolume(let v): promptVolume = Double(v)
            case .preferredDevice(let mac): preferredDeviceMac = mac; preferredDeviceSupported = true
            case .tapSensitivity(let v): tapSensitivity = v; tapSensitivitySupported = true
            }
        }

        // Calibration replies & pushes
        if let fit = Proto.decodeFitTest(d) {
            fitTestRunning = false
            fitTestWatchdog?.cancel()
            fitTestResult = fit
            fitTestError = nil
            setStatus { tr("Fit test complete") }
        }
        if let pStored = Proto.decodePersonalAncStored(d) {
            personalAncStored = pStored
        }
        if let pRes = Proto.decodePersonalAncResult(d) {
            personalAncRunning = false
            personalAncWatchdog?.cancel()
            if pRes == 1 {
                personalAncStored = true
                personalAncStatus = tr("Personalized ANC calibration complete")
                send(Proto.setPersonalAnc(op: 2))
            } else {
                personalAncStatus = tr("Personalized ANC test inconclusive — adjust earbuds and retry")
            }
        }
        handleGoldenPacket(d)

        if let s = Proto.decodeAncReply(d, profile: profile) { applyAnc(s) }
        if let s = Proto.decodeAncMode(d, profile: profile) { applyAnc(s) }
        if let lvl = Proto.decodeAncAutoLevel(d) ?? Proto.decodeAncReplyAutoLevel(d) { applyAutoLevel(lvl) }

        if let w = Proto.decodeWear(d) { applyWear(w) }

        let isGesture = d.count >= 10 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0xF1
        let handledPush05: Set<UInt8> = [0x00, 0x01, 0x02, 0x03, 0x04, 0x06, 0x08, 0x0C, 0x10, 0x1C, 0x1D]
        let isUnhandledChange = d.count >= 6 && d[5] == 0x05 && !handledPush05.contains(d[4])
        if isGesture {
            tapSide = d.count > 10 ? d[10] : 0
            tapCounter += 1
            activity.gesture(side: tapSide, data: d)
        }
        if isGesture || isUnhandledChange {
            requestFullStateThrottled()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.ready, self.profile.noise.isSupported else { return }
                self.requestAncNow()
            }
        }
    }

    private func subscribeToPushEvents(offered: [UInt8]) {
        let desired: [UInt8] = [0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x08, 0x0B, 0x0E, 0x0F, 0xF1, 0xF2, 0xF4, 0xF5]
        let offeredSet = Set(offered)
        let toSub = desired.filter { offeredSet.contains($0) }
        guard !toSub.isEmpty else { return }
        if supportedCmds.isEmpty || supportedCmds.contains(517) { // 0x0205 batch subscribe
            send(Proto.subscribeEvents(toSub))
        } else {
            for code in toSub { send(Proto.subscribeSingleEvent(code)) }
        }
        pushSubscribed = true
        // Keep battery polling brisk (5s) because buds only push battery every 1-6 minutes on their own clock
        startPollTimer(interval: 5)
    }

    private func applyAnc(_ s: Proto.AncState) {
        ancAuto = s.auto
        let beforeMode = noiseSel, beforeLevel = levelSel, beforeScope = adaptiveScopeSel
        if s.off {
            noiseSel = .off; levelSel = nil; autoSub = nil; adaptiveScopeSel = nil; vocalTransOn = false
        } else if s.trans {
            noiseSel = .trans; levelSel = nil; autoSub = nil; adaptiveScopeSel = nil; vocalTransOn = s.vocalTrans
        } else if s.adaptive && profile.noise.hasAdaptive {
            noiseSel = .adaptive; levelSel = nil; autoSub = nil; vocalTransOn = false
            if !s.adaptiveScope.isEmpty { adaptiveScopeSel = s.adaptiveScope }
        } else if s.anc {
            noiseSel = .anc; adaptiveScopeSel = nil; vocalTransOn = false
            if ["High", "Moderate", "Low", "Auto"].contains(s.level) { levelSel = s.level }
            if !s.auto { autoSub = nil }
        }
        let external = ready
            && Date().timeIntervalSince(lastUserCommand) > 1.5
            && Date().timeIntervalSince(connectedAt) > 2.5
        if external && (noiseSel != beforeMode || (noiseSel == .anc && levelSel != beforeLevel) || (noiseSel == .adaptive && adaptiveScopeSel != beforeScope)) {
            switch noiseSel {
            case .anc: popups.show(.info(icon: "ear.badge.waveform",
                                         text: tr("Noise Cancellation") + (levelSel.map { " · \(tr($0))" } ?? "")), duration: 2)
            case .trans: popups.show(.info(icon: "ear.and.waveform", text: tr(vocalTransOn ? "Vocal enhancement" : "Transparency")), duration: 2)
            case .adaptive: popups.show(.info(icon: "sparkles",
                                              text: tr("Adaptive") + (adaptiveScopeSel.map { " · \(tr($0))" } ?? "")), duration: 2)
            case .off: popups.show(.info(icon: "ear", text: tr("Noise control off")), duration: 2)
            case .none: break
            }
        }
        markOffWhenNotWorn()
    }

    private func applyAutoLevel(_ level: String) {
        guard ancAuto else { return }
        autoSub = level
    }

    private func markOffWhenNotWorn() {
        if bothInCase == true || (inEarSensorSeen && anyInEar == false) {
            noiseSel = .off; levelSel = nil; autoSub = nil; adaptiveScopeSel = nil
        }
    }

    private func applyWear(_ w: Proto.WearState) {
        if w.anyInEar && !inEarSensorSeen {
            inEarSensorSeen = true
            let pid = detectedProductId ?? profile.id
            UserDefaults.standard.set(true, forKey: "inEarSeen.\(pid)")
        }
        if w.lidJustClosed {
            lidClosedDisconnect = true
        }
        if w.fallDetected && switchOn(Proto.FeatureID.lostReminder)
            && Date().timeIntervalSince(lastFallAlertTime) > 30 {
            lastFallAlertTime = Date()
            notify(tr("Earbud may have fallen out"), tr("Use Find My Earbuds if you cannot locate it."))
            popups.show(.info(icon: "exclamationmark.triangle.fill", text: tr("Earbud may have fallen out")), duration: 4)
        }
        let was = anyInEar
        let newTuple = (w.leftState, w.rightState, w.caseState)
        let wearDetailChanged = newTuple.0 != lastWearTuple.0 || newTuple.1 != lastWearTuple.1 || newTuple.2 != lastWearTuple.2
        lastWearTuple = newTuple
        if inEarSensorSeen, let was, was != w.anyInEar, ready, Date().timeIntervalSince(connectedAt) > 2.5 {
            popups.show(.info(icon: w.anyInEar ? "ear" : "earbuds",
                              text: w.anyInEar ? tr("Earbuds in ear") : tr("Earbuds removed")), duration: 1.8)
        }
        bothInCase = w.bothInCase
        anyInEar = w.anyInEar
        markOffWhenNotWorn()
        if was != anyInEar {
            requestFullStateThrottled()
        } else if wearDetailChanged && ready {
            // Bud inserted/removed from case or lid toggled -> immediately refresh battery & charging icons
            requestBattery()
        }
    }

    private func applyEq(_ d: [UInt8]) {
        if let p = Proto.decodeEqPreset(d) { eqPreset = p }
    }

    private func applyBassValue(_ d: [UInt8]) {
        if let v = Proto.decodeBassWaveValue(d) { bassValue = Double(v) }
    }

    private func applyFeatureSwitches(_ d: [UInt8]) {
        let decoded = Proto.decodeFeatureSwitches(d)
        guard !decoded.isEmpty else { return }
        reportedSwitches.formUnion(decoded.keys)
        for (k, v) in decoded {
            featureSwitches[k] = v
            if k == Proto.FeatureID.bassWave { bassOn = v }
        }
    }

    private func applyBattery(_ d: [UInt8]) {
        guard let entries = Proto.decodeBattery(d) else { return }
        let hadCase = batteryEntries.contains { $0.name == "Case" } && !bleCaseHint
        let hasCaseNow = entries.contains { $0.name == "Case" }
        var merged = entries
        if hasCaseNow {
            bleCaseHint = false
        } else {
            if let prevCase = batteryEntries.first(where: { $0.name == "Case" }), bleCaseHint {
                merged.append(prevCase)
            }
            if Date().timeIntervalSince(lastBleBurst) > 60 {
                lastBleBurst = Date()
                bleMonitor.triggerBurst(productId: detectedProductId ?? profile.id, duration: 10)
            }
        }
        batteryEntries = merged
        if merged != cachedBattery {
            cachedBattery = merged
            let arr = merged.map { WidgetBattery(name: $0.name, percent: $0.percent, charging: $0.charging) }
            if let data = try? JSONEncoder().encode(arr) { UserDefaults.standard.set(data, forKey: "cachedBattery") }
        }
        if !batteryNotificationShown {
            batteryNotificationShown = true
            notify(trf("%@ Connected", title), batterySummary)
        } else if !hadCase && hasCaseNow && ready
                    && Date().timeIntervalSince(connectedAt) > 4.0
                    && Date().timeIntervalSince(popups.lastShown) > 15.0 {
            // Case lid just opened while earbuds were already connected — show phone-style case-opening popup!
            popups.show(.connected(title), theme: effectiveTheme(advance: true), duration: 6.2)
        }
    }

    private func applyBleReading(_ r: BLEBatteryMonitor.Reading) {
        if let col = r.colorId, detectedColorId == nil {
            detectedColorId = col
            HeyMelodyThemePack.invalidateCache()
            scheduleAutoThemeDownload(productId: detectedProductId ?? profile.id, colorId: col)
        }
        var current = batteryEntries
        var changed = false
        if let c = r.caseLevel {
            let entry = Proto.BatteryEntry(name: "Case", percent: c, charging: r.caseCharging)
            if let idx = current.firstIndex(where: { $0.name == "Case" }) {
                if bleCaseHint || !ready { current[idx] = entry; changed = true }
            } else {
                current.append(entry)
                bleCaseHint = true
                changed = true
            }
        }
        if !ready {
            if let l = r.left {
                let entry = Proto.BatteryEntry(name: "Left", percent: l, charging: r.leftCharging)
                if let idx = current.firstIndex(where: { $0.name == "Left" }) { current[idx] = entry }
                else { current.insert(entry, at: 0) }
                changed = true
            }
            if let rt = r.right {
                let entry = Proto.BatteryEntry(name: "Right", percent: rt, charging: r.rightCharging)
                if let idx = current.firstIndex(where: { $0.name == "Right" }) { current[idx] = entry }
                else { current.append(entry) }
                changed = true
            }
        }
        if changed {
            if ready { batteryEntries = current }
            cachedBattery = current
            let arr = current.map { WidgetBattery(name: $0.name, percent: $0.percent, charging: $0.charging) }
            if let data = try? JSONEncoder().encode(arr) { UserDefaults.standard.set(data, forKey: "cachedBattery") }
        }
    }

    private func applyCustomEqList(_ d: [UInt8]) {
        let list = Proto.decodeCustomEqList(d)
        let hadSlots = !customSlots.isEmpty
        let oldActive = customSlots.first(where: { $0.isSelected })?.id
        let newActive = list.first(where: { $0.isSelected })?.id
        if list != customSlots { customSlots = list }
        // Adapt band count dynamically if hardware reports 10 bands or 6 bands
        if let firstFreqs = (list.first(where: { $0.isSelected }) ?? list.first)?.freqs,
           !firstFreqs.isEmpty, firstFreqs.allSatisfy({ $0 > 0 }) {
            syncEqBands(firstFreqs)
        }
        if !hadSlots || oldActive != newActive || selectedSlot == nil
            || !list.contains(where: { $0.id == selectedSlot }) {
            selectedSlot = (list.first(where: { $0.isSelected }) ?? list.first)?.id
            loadSlotValues()
        }
    }

    private func loadSlotValues() {
        guard let id = selectedSlot, let eq = customSlots.first(where: { $0.id == id }) else { return }
        if !eq.freqs.isEmpty && eq.freqs.allSatisfy({ $0 > 0 }) { syncEqBands(eq.freqs) }
        bands = (0..<eqBands.count).map { $0 < eq.db.count ? Double(eq.db[$0]) : 0 }
        eqName = eq.name
    }

    func selectSlot(_ id: UInt8) {
        selectedSlot = id
        loadSlotValues()
    }

    private func applyGestures(_ d: [UInt8]) {
        let entries = Proto.decodeGestures(d)
        guard !entries.isEmpty else { return }
        for e in entries { gestureMap[GestureKey(side: e.side, cat: e.category, gid: e.gesture)] = e.action }
    }

    // MARK: User actions — noise control
    func setAnc() {
        noiseSel = .anc
        adaptiveScopeSel = nil
        vocalTransOn = false
        if !profile.isPro3 && levelSel == nil && profile.noise.levels.contains(where: { $0.label == "Auto" }) {
            levelSel = "Auto"
        }
        let mask = profile.noise.ancSend != 0 ? profile.noise.ancSend : 0x0002
        command(Proto.ancMask(mask), profile.isPro3 ? "ANC on" : "Noise Cancellation")
    }

    func setAdaptive() {
        noiseSel = .adaptive; levelSel = nil; autoSub = nil; vocalTransOn = false
        let mask = profile.noise.adaptiveMask != 0 ? profile.noise.adaptiveMask : 0x0800
        command(Proto.ancMask(mask), "Adaptive")
    }

    func setAdaptiveScope(_ opt: NoiseMaskOption) {
        noiseSel = .adaptive
        levelSel = nil
        autoSub = nil
        adaptiveScopeSel = opt.label
        command(Proto.ancAdaptiveScope(opt.mask)) { "\(tr("Adaptive")) · \(tr(opt.label))" }
    }

    func setTransparency() {
        noiseSel = .trans; levelSel = nil; autoSub = nil; adaptiveScopeSel = nil; vocalTransOn = false
        let mask = profile.noise.transSend != 0 ? profile.noise.transSend : 0x0004
        command(Proto.ancMask(mask), "Transparency")
    }

    func setVocalTransparency() {
        guard profile.noise.vocalTransMask != 0 else { return }
        noiseSel = .trans; levelSel = nil; autoSub = nil; adaptiveScopeSel = nil; vocalTransOn = true
        command(Proto.ancMask(profile.noise.vocalTransMask), "Vocal enhancement")
    }

    func setOff() {
        noiseSel = .off; levelSel = nil; autoSub = nil; adaptiveScopeSel = nil; vocalTransOn = false
        let mask = profile.noise.offSend != 0 ? profile.noise.offSend : 0x0001
        command(Proto.ancMask(mask), "ANC off")
    }

    func setLevel(_ opt: NoiseMaskOption) {
        levelSel = opt.label
        noiseSel = .anc
        adaptiveScopeSel = nil
        if opt.label != "Auto" { autoSub = nil }
        let key: String
        switch opt.label {
        case "High": key = "ANC High"
        case "Moderate": key = "ANC Moderate"
        case "Low": key = "ANC Low"
        case "Auto": key = "ANC Auto"
        default: key = opt.label
        }
        command(Proto.ancMask(opt.mask), key)
    }

    // MARK: EQ presets
    var eqPresets: [ActionItem] { profile.eqPresets }

    func setEq(_ item: ActionItem) {
        eqPreset = item.id
        command(Proto.eq(item.id)) { "\(tr("EQ")): \(tr(item.label))" }
    }

    // MARK: Spatial Audio
    func setSpatialMode(_ mode: UInt8) {
        let hadHiRes = mode != 0 && switchOn(Proto.FeatureID.hiResAudio)
        spatialMode = mode
        if hadHiRes { featureSwitches[Proto.FeatureID.hiResAudio] = false }
        guard ready else { return }
        let labelKey = mode == 0 ? "Spatial Audio: Off" : (mode == 1 ? "Spatial Audio: Fixed" : "Spatial Audio: Head tracking")
        let pkt = (supportedCmds.isEmpty || supportedCmds.contains(1058))
            ? Proto.setSpatialAudio(mode)
            : Proto.featureSwitch(Proto.FeatureID.spatialSwitch, on: mode != 0)
        if hadHiRes {
            send(Proto.featureSwitch(Proto.FeatureID.hiResAudio, on: false))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.ready else { return }
                self.command(pkt, labelKey)
            }
        } else {
            command(pkt, labelKey)
        }
    }

    // MARK: BassWave
    func setBassOn(_ on: Bool) {
        bassOn = on
        featureSwitches[Proto.FeatureID.bassWave] = on
        guard ready else { return }
        let v = Int(bassValue.rounded())
        let vs = "\(v > 0 ? "+" : "")\(v)"
        command(Proto.featureSwitch(Proto.FeatureID.bassWave, on: on)) { on ? trf("BassWave on (%@)", vs) : tr("BassWave off") }
        if on { send(Proto.bassWave(v)) }
    }

    func commitBassValue() {
        guard ready, bassOn else { return }
        let v = Int(bassValue.rounded())
        let vs = "\(v > 0 ? "+" : "")\(v)"
        command(Proto.bassWave(v)) { trf("BassWave %@", vs) }
    }

    // MARK: Feature Switches (Buds Pro 4 & multi-model)
    func setFeatureSwitch(_ id: UInt8, on: Bool) {
        // Check firmware-enforced mutexes (HeyMelody turns off the conflicting switch BEFORE enabling the new one)
        var mutexPacket: [UInt8]? = nil
        if on && id == Proto.FeatureID.speechPerception && switchOn(Proto.FeatureID.voiceCommand) {
            featureSwitches[Proto.FeatureID.voiceCommand] = false
            mutexPacket = Proto.featureSwitch(Proto.FeatureID.voiceCommand, on: false)
        } else if on && id == Proto.FeatureID.voiceCommand && switchOn(Proto.FeatureID.speechPerception) {
            featureSwitches[Proto.FeatureID.speechPerception] = false
            mutexPacket = Proto.featureSwitch(Proto.FeatureID.speechPerception, on: false)
        } else if on && id == Proto.FeatureID.hiResAudio && spatialMode != 0 {
            spatialMode = 0
            featureSwitches[Proto.FeatureID.spatialSwitch] = false
            mutexPacket = (supportedCmds.isEmpty || supportedCmds.contains(1058))
                ? Proto.setSpatialAudio(0)
                : Proto.featureSwitch(Proto.FeatureID.spatialSwitch, on: false)
        }
        featureSwitches[id] = on
        guard ready else { return }

        let nameKey = Proto.FeatureID.name(id)
        let sendTarget = { [weak self] in
            guard let self, self.ready else { return }
            if id == Proto.FeatureID.hiResAudio && on && self.supportedCmds.contains(1050) {
                self.send(Proto.setHighAudioCodec(codecType: 8, hiRes: true, allCapability: 0))
            }
            self.command(Proto.featureSwitch(id, on: on)) { "\(tr(nameKey)): \(tr(on ? "On" : "Off"))" }
            if id == Proto.FeatureID.dualConnection {
                // HeyMelody sends 0x0413 companion auto-switch packet (08 00 00 after ON, 08 00 01 after OFF)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                    guard let self, self.ready else { return }
                    self.send(Proto.setDualAutoSwitch(on: !on))
                }
                if on && self.profile.supportsMultiConnectManager {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                        guard let self, self.ready else { return }
                        self.refreshMultiConnect()
                    }
                }
            }
        }
        if let mp = mutexPacket {
            send(mp)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: sendTarget)
        } else {
            sendTarget()
        }
    }

    func commitPromptVolume() {
        guard ready else { return }
        let lvl = max(1, min(10, Int(promptVolume.rounded())))
        command(Proto.setPromptVolume(lvl)) { trf("Prompt volume: %d%%", lvl * 10) }
    }

    func setHeadMotionType(_ type: Int) {
        headMotionType = type
        guard ready else { return }
        let key = type == 0 ? "Head motion: Nod to answer" : "Head motion: Shake to answer"
        command(Proto.setHeadMotionType(type), key)
    }

    func toggleFindEarbuds() {
        guard ready else { setStatus { tr("Not connected") }; return }
        let next = !findingEarbuds
        findingEarbuds = next
        command(Proto.setFindMode(on: next), next ? "Ringing earbuds" : "Stopped ringing")
    }

    func refreshMultiConnect() {
        guard ready else { return }
        send(Proto.getMultiConnect)
    }

    func operateMultiConnect(_ dev: Proto.MultiConnectDevice, op: UInt8) {
        guard ready else { return }
        let pkt: [UInt8]?
        if profile.isRealme && !supportedCmds.contains(1065) {
            // realme Link uses 0x040B: 00=disconnect, 01=connect, 02=forget
            let realmeOp: UInt8 = op == 1 ? 0x01 : (op == 2 ? 0x00 : 0x02)
            pkt = Proto.setRealmeDeviceAction(op: realmeOp, mac: dev.mac)
        } else {
            pkt = Proto.setMultiConnectOp(op, mac: dev.mac)
        }
        guard let pkt else { return }
        let actionKey = op == 1 ? "Connecting %@" : (op == 2 ? "Disconnecting %@" : "Unpairing %@")
        command(pkt) { trf(actionKey, dev.name) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self, self.ready else { return }
            self.refreshMultiConnect()
        }
    }

    func setPreferredDevice(_ mac: String?) {
        guard ready else { return }
        preferredDeviceMac = mac
        let targetName = mac.flatMap { m in multiConnectDevices.first(where: { $0.mac.caseInsensitiveCompare(m) == .orderedSame })?.name }
        command(Proto.setPreferredDevice(mac: mac)) {
            if let targetName { return trf("Preferred device: %@", targetName) }
            return tr("Preferred device: Automatic")
        }
    }

    // MARK: ANC Hold Cycle, Tap Sensitivity, Game Sound, realme 3-Band Dynamic Sound
    func toggleAncHoldBit(_ bit: UInt16) {
        guard ready else { return }
        let next = ancHoldMask ^ bit
        // Never send empty mask (0); keep at least 1 mode in hold cycle
        guard next != 0 else {
            setStatus { tr("Keep at least one mode in the hold cycle") }
            return
        }
        ancHoldMask = next
        command(Proto.setAncHoldCycle(mask: next), "Hold cycle updated")
    }

    func commitTapSensitivity(_ level: Int) {
        let clamped = max(1, min(5, level))
        tapSensitivity = clamped
        guard ready else { return }
        command(Proto.setTapSensitivity(clamped)) { trf("Tap sensitivity: %d", clamped) }
    }

    func setGameSound(_ type: UInt8) {
        gameSoundSelected = type
        guard ready else { return }
        command(Proto.setGameSound(type)) { trf("Game sound: %@", Self.gameSoundLabel(type)) }
    }

    static func gameSoundLabel(_ type: UInt8) -> String {
        switch type {
        case 0: return tr("Off")
        case 1: return "Peacekeeper Elite"
        case 2: return "MOBA"
        case 3: return tr("Shooting games")
        case 4: return "RPG"
        default: return trf("Mode %d", Int(type))
        }
    }

    func setRealmeDynamicBand(_ band: UInt8, level: Int) {
        let clamped = max(-5, min(5, level))
        realmeDynamicBands[band] = clamped
        guard ready else { return }
        let name = band == 0 ? tr("Low") : (band == 1 ? tr("Mid") : tr("High"))
        let vs = "\(clamped > 0 ? "+" : "")\(clamped)"
        command(Proto.setRealmeDynamicBand(band: band, level: clamped)) { "\(name) \(vs)" }
    }

    // MARK: Fit Test (0x0405 + push 0x04)
    func startFitTest() {
        guard ready, !fitTestRunning else { return }
        fitTestRunning = true
        fitTestResult = nil
        fitTestError = nil
        command(Proto.setFitTest(start: true), "Running Fit Test")
        fitTestWatchdog?.cancel()
        let wd = DispatchWorkItem { [weak self] in
            guard let self, self.fitTestRunning else { return }
            self.fitTestRunning = false
            self.fitTestError = tr("Fit test timed out — ensure both earbuds are in ear")
        }
        fitTestWatchdog = wd
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: wd)
    }

    func stopFitTest() {
        fitTestWatchdog?.cancel()
        if fitTestRunning && ready {
            send(Proto.setFitTest(start: false))
        }
        fitTestRunning = false
    }

    // MARK: Personalized ANC Test (0x011A / 0x0412 / push 0x0B)
    func startPersonalAncTest() {
        guard ready, !personalAncRunning else { return }
        personalAncRunning = true
        personalAncStatus = tr("Calibrating Personalized ANC… keep still for ~10s")
        command(Proto.setPersonalAnc(op: 1), "Personalized ANC test")
        personalAncWatchdog?.cancel()
        let wd = DispatchWorkItem { [weak self] in
            guard let self, self.personalAncRunning else { return }
            self.personalAncRunning = false
            self.personalAncStatus = tr("Personalized ANC timed out — ensure both earbuds are worn")
        }
        personalAncWatchdog = wd
        DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: wd)
    }

    func applyStoredPersonalAnc() {
        guard ready else { return }
        command(Proto.setPersonalAnc(op: 2), "Applied Personalized ANC")
        personalAncStatus = tr("Stored Personalized ANC profile applied")
    }

    func cancelPersonalAncTest() {
        personalAncWatchdog?.cancel()
        if personalAncRunning && ready { send(Proto.setPersonalAnc(op: 3)) }
        personalAncRunning = false
        personalAncStatus = tr("Calibration cancelled")
    }

    // MARK: Golden Sound Calibration & Radar (0x040D/0x040E/0x0411/0x0415/0x0115/0x0116/0x011E/0x011F)
    private func loadGoldenRecords(for pid: String) {
        let key = "goldenRecords.\(pid.uppercased())"
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([Proto.GoldenRecord].self, from: data) {
            goldenRecords = decoded
        } else {
            goldenRecords = []
        }
    }

    private func saveGoldenRecords() {
        let pid = (detectedProductId ?? profile.id).uppercased()
        let key = "goldenRecords.\(pid)"
        if let data = try? JSONEncoder().encode(goldenRecords) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func startGoldenCalibration(profileName: String = "") {
        guard ready else { return }
        goldenWatchdog?.cancel()
        goldenToneWork?.cancel()
        goldenSessionUid = UInt32.random(in: 100_000...UInt32.max - 1)
        goldenSessionValues = Array(repeating: -25, count: 12)
        goldenSessionScan = []
        let trimmed = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
        goldenSessionName = trimmed.isEmpty ? "Profile \(goldenRecords.count + 1)" : trimmed
        goldenSliderIndex = Proto.goldenStartIndex
        goldenLoudWarned = false

        if profile.supportsHearingScan && supportedCmds.contains(1045) {
            goldenStage = .scanning
            send(Proto.goldenEarScan(start: true, uid: goldenSessionUid))
            let wd = DispatchWorkItem { [weak self] in
                guard let self, case .scanning = self.goldenStage else { return }
                self.send(Proto.goldenEarScan(start: false, uid: self.goldenSessionUid))
                self.beginGoldenHearingTest()
            }
            goldenWatchdog = wd
            DispatchQueue.main.asyncAfter(deadline: .now() + 14, execute: wd)
        } else {
            beginGoldenHearingTest()
        }
    }

    private func beginGoldenHearingTest() {
        goldenWatchdog?.cancel()
        goldenStage = .testing(0)
        goldenSliderIndex = Proto.goldenStartIndex
        goldenLoudWarned = false
        send(Proto.goldenHearingTest(start: true))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.sendGoldenToneNow(step: 0, stopIndex: Proto.goldenStartIndex)
        }
    }

    func goldenUpdateSlider(_ idx: Int) {
        let clamped = max(0, min(Proto.goldenSliderStops.count - 1, idx))
        goldenSliderIndex = clamped
        if clamped >= Proto.goldenLoudIndex { goldenLoudWarned = true }
        guard case .testing(let step) = goldenStage, ready else { return }
        // Throttle in-ear tone writes to >= 300ms so firmware doesn't queue stale tones
        goldenToneWork?.cancel()
        let elapsed = Date().timeIntervalSince(goldenLastToneSent)
        if elapsed >= 0.30 {
            sendGoldenToneNow(step: step, stopIndex: clamped)
        } else {
            let work = DispatchWorkItem { [weak self] in
                self?.sendGoldenToneNow(step: step, stopIndex: clamped)
            }
            goldenToneWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (0.30 - elapsed), execute: work)
        }
    }

    private func sendGoldenToneNow(step: Int, stopIndex: Int) {
        guard ready, (0..<12).contains(step), (0..<Proto.goldenSliderStops.count).contains(stopIndex) else { return }
        goldenLastToneSent = Date()
        let side: UInt8 = step < 6 ? 1 : 2
        let freq: UInt8 = UInt8((step % 6) + 1)
        let db = Proto.goldenSliderStops[stopIndex]
        send(Proto.goldenToneStop)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self, self.ready else { return }
            self.send(Proto.goldenTone(side: side, freqIndex: freq, level: db))
        }
    }

    func goldenNextStep() {
        guard case .testing(let step) = goldenStage else { return }
        goldenToneWork?.cancel()
        let rawVal = Proto.goldenSliderStops[max(0, min(Proto.goldenSliderStops.count - 1, goldenSliderIndex))]
        goldenSessionValues[step] = Proto.snapGoldenValue(rawVal)
        send(Proto.goldenToneStop)
        if step + 1 < 12 {
            let next = step + 1
            goldenStage = .testing(next)
            goldenSliderIndex = Proto.goldenStartIndex
            goldenLoudWarned = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.sendGoldenToneNow(step: next, stopIndex: Proto.goldenStartIndex)
            }
        } else {
            finishGoldenCalibration()
        }
    }

    private func finishGoldenCalibration() {
        goldenStage = .finishing
        send(Proto.goldenHearingTest(start: false))
        let rec = Proto.GoldenRecord(
            uid: goldenSessionUid,
            name: goldenSessionName,
            values: goldenSessionValues,
            scan: goldenSessionScan,
            desc: 0
        )
        goldenRecords.removeAll { $0.uid == rec.uid }
        goldenRecords.insert(rec, at: 0)
        saveGoldenRecords()
        // Query firmware biquad filters for accurate radar chart & apply the profile
        send(Proto.goldenFilterQuery(uid: rec.uid, values: rec.values))
        if !rec.scan.isEmpty {
            send(Proto.goldenScanFilterQuery(uid: rec.uid, scan: rec.scan))
        }
        applyGoldenRecord(rec)
        goldenStage = .done
    }

    func abortGoldenCalibration() {
        goldenWatchdog?.cancel()
        goldenToneWork?.cancel()
        if ready {
            if case .scanning = goldenStage {
                send(Proto.goldenEarScan(start: false, uid: goldenSessionUid))
            } else if case .testing = goldenStage {
                send(Proto.goldenToneStop)
                send(Proto.goldenHearingTest(start: false))
            }
        }
        goldenStage = .idle
    }

    func applyGoldenRecord(_ rec: Proto.GoldenRecord) {
        guard ready else { return }
        goldenActiveUid = rec.uid
        let pkts = Proto.goldenApplyPackets(uid: rec.uid, name: rec.name, values: rec.values, scan: rec.scan, desc: rec.desc)
        for (idx, pkt) in pkts.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(idx) * 0.14) { [weak self] in
                guard let self, self.ready else { return }
                self.send(pkt)
            }
        }
        featureSwitches[Proto.FeatureID.goldenSound] = true
        setStatus { trf("Applied Golden Sound: %@", rec.name) }
        queryGoldenFiltersForRecord(rec)
    }

    func queryGoldenFiltersForRecord(_ rec: Proto.GoldenRecord) {
        guard ready else { return }
        if supportedCmds.isEmpty || supportedCmds.contains(278) {
            send(Proto.goldenFilterQuery(uid: rec.uid, values: rec.values))
        }
        if !rec.scan.isEmpty && (supportedCmds.isEmpty || supportedCmds.contains(287)) {
            send(Proto.goldenScanFilterQuery(uid: rec.uid, scan: rec.scan))
        }
    }

    func deleteGoldenRecord(_ rec: Proto.GoldenRecord) {
        goldenRecords.removeAll { $0.uid == rec.uid }
        saveGoldenRecords()
    }

    private func handleGoldenPacket(_ d: [UInt8]) {
        if let active = Proto.decodeGoldenActive(d) {
            goldenActiveUid = active.uid
            if let idx = goldenRecords.firstIndex(where: { $0.uid == active.uid }) {
                var updated = goldenRecords[idx]
                updated.values = active.values
                if !active.name.isEmpty { updated.name = active.name }
                goldenRecords[idx] = updated
            } else {
                goldenRecords.insert(active, at: 0)
            }
            saveGoldenRecords()
            if goldenHearingFilter == nil {
                send(Proto.goldenFilterQuery(uid: active.uid, values: active.values))
            }
        }
        if let activeScan = Proto.decodeGoldenActiveScan(d) {
            if let idx = goldenRecords.firstIndex(where: { $0.uid == activeScan.uid }) {
                goldenRecords[idx].scan = activeScan.scan
                saveGoldenRecords()
                if goldenScanFilter == nil {
                    send(Proto.goldenScanFilterQuery(uid: activeScan.uid, scan: activeScan.scan))
                }
            }
        }
        if let scanPush = Proto.decodeGoldenEarScanPush(d) {
            goldenWatchdog?.cancel()
            goldenSessionScan = scanPush.scan
            if case .scanning = goldenStage {
                beginGoldenHearingTest()
            }
        }
        if let statusPush = Proto.decodeGoldenStatusPush(d) {
            // Non-zero error status during scanning/testing
            if statusPush.status != 0 {
                if case .scanning = goldenStage {
                    beginGoldenHearingTest()
                } else if case .testing = goldenStage {
                    goldenStage = .error(tr("Test paused — keep both earbuds worn"))
                }
            }
        }
        if let flt = Proto.decodeGoldenFilter(d) {
            let isScan = d.count >= 6 && d[4] == 0x1F && d[5] == 0x81
            if isScan {
                goldenScanFilter = flt
            } else {
                goldenHearingFilter = flt
                if flt.enhanceType != 0, let idx = goldenRecords.firstIndex(where: { $0.uid == flt.uid }) {
                    goldenRecords[idx].desc = flt.enhanceType
                    saveGoldenRecords()
                }
            }
        }
    }

    // MARK: Custom EQ (6-band or 10-band)
    private var effectiveEqName: String {
        let t = eqName.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Custom" : t
    }

    func createCustomEq() {
        guard ready else { setStatus { tr("Not connected") }; return }
        let name = effectiveEqName
        command(Proto.customEq(name: name, db: bands.map { Int($0.rounded()) }, bands: eqBands, op: 1, eqId: 0)) {
            trf("Create EQ '%@'", name)
        }
        send(Proto.getCustomEq)
    }

    func selectCustomEq() {
        guard ready else { setStatus { tr("Not connected") }; return }
        guard let id = selectedSlot, let eq = customSlots.first(where: { $0.id == id }) else {
            setStatus { tr("Slot is empty — create an EQ first") }; return
        }
        let targetBands = eq.freqs.isEmpty ? eqBands : eq.freqs
        command(Proto.customEq(name: eq.name, db: eq.db, bands: targetBands, op: 2, eqId: id)) {
            trf("Select EQ '%@' (slot %d)", eq.name, Int(id))
        }
    }

    func deleteCustomEq() {
        guard ready else { setStatus { tr("Not connected") }; return }
        guard let id = selectedSlot, let eq = customSlots.first(where: { $0.id == id }) else {
            setStatus { tr("Slot is empty — nothing to delete") }; return
        }
        let targetBands = eq.freqs.isEmpty ? eqBands : eq.freqs
        command(Proto.customEq(name: eq.name, db: eq.db, bands: targetBands, op: 3, eqId: id)) {
            trf("Delete EQ '%@' (slot %d)", eq.name, Int(id))
        }
        send(Proto.getCustomEq)
    }

    // MARK: Gestures (Tap models & Pinch models: Buds Pro 4 / Pro 3 / Pro 2 / Enco X3 / X4)
    static let singleTap   = [ActionItem(id: 0x01, label: "Play / Pause"), ActionItem(id: 0x00, label: "None")]
    static let doubleTap   = [ActionItem(id: 0x06, label: "Next track"), ActionItem(id: 0x05, label: "Previous track"),
                              ActionItem(id: 0x01, label: "Play / Pause"), ActionItem(id: 0x03, label: "Voice Assistant"),
                              ActionItem(id: 0x11, label: "Game Mode"), ActionItem(id: 0x00, label: "None")]
    static let tripleTap   = [ActionItem(id: 0x03, label: "Voice Assistant"), ActionItem(id: 0x05, label: "Previous track"),
                              ActionItem(id: 0x06, label: "Next track"), ActionItem(id: 0x11, label: "Game Mode"),
                              ActionItem(id: 0x00, label: "None")]
    static let slide       = [ActionItem(id: 0x08, label: "Volume control"), ActionItem(id: 0x00, label: "None")]
    static let pinchSlide  = [ActionItem(id: 0x07, label: "Volume control"), ActionItem(id: 0x00, label: "None")]
    static let touchHold   = [ActionItem(id: 0x07, label: "Noise control"), ActionItem(id: 0x03, label: "Voice Assistant"),
                              ActionItem(id: 0x00, label: "None")]
    static let pinchHold   = [ActionItem(id: 0x08, label: "Noise control"), ActionItem(id: 0x03, label: "Voice Assistant"),
                              ActionItem(id: 0x00, label: "None")]
    static let callDouble  = [ActionItem(id: 0x1D, label: "Answer / End call"), ActionItem(id: 0x00, label: "None")]
    static let callHold    = [ActionItem(id: 0x1C, label: "Decline call"), ActionItem(id: 0x00, label: "None")]
    static let callMute    = [ActionItem(id: 0x19, label: "Mute / Unmute mic"), ActionItem(id: 0x00, label: "None")]

    func gestureAction(cat: UInt8, gid: UInt8, def: UInt8) -> UInt8 {
        if let v = gestureMap[GestureKey(side: gestureSide, cat: cat, gid: gid)] { return v }
        if cat == 6, let both = gestureMap[GestureKey(side: 4, cat: cat, gid: gid)] { return both }
        return def
    }

    func setGesture(cat: UInt8, gid: UInt8, name: String, item: ActionItem) {
        let sideKey = gestureSide == 1 ? "Left" : "Right"
        let effectiveSide: UInt8 = (profile.supportsPinch && cat == 6) ? 4 : gestureSide
        gestureMap[GestureKey(side: effectiveSide, cat: cat, gid: gid)] = item.id
        let pkt = profile.supportsPinch
            ? Proto.setKeyFunction(side: gestureSide, category: cat, gesture: gid, action: item.id)
            : Proto.setGesture(side: gestureSide, category: cat, gesture: gid, action: item.id)
        command(pkt) {
            "\(tr(sideKey)) \(tr(name)) -> \(tr(item.label))"
        }
    }

    // MARK: Login item
    func setStartAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            let msg = error.localizedDescription
            setStatus { trf("Login item failed: %@", msg) }
        }
        startAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Notifications
    private func requestNotificationAuth() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func notify(_ title: String, _ body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let key = "\(title)::\(body)"
        if key == lastNotifKey && Date().timeIntervalSince(lastNotifTime) < 3 { return }
        lastNotifKey = key; lastNotifTime = Date()
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    // MARK: Packet log
    private static let timeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()

    private func log(_ data: [UInt8], incoming: Bool) {
        guard !data.isEmpty else { return }
        packetCount += 1
        let time = Self.timeFmt.string(from: Date())
        let dir = incoming ? "[RECV]" : "[SEND]"
        let hex = Proto.hex(data)
        let ann = Proto.annotate(data, incoming: incoming)
        let len = String(format: "%2d", data.count)
        let paddedHex = hex.count < 36 ? hex.padding(toLength: 36, withPad: " ", startingAt: 0) : hex
        let line = ann.isEmpty
            ? "[\(time)] \(dir) (\(len)B) \(hex)"
            : "[\(time)] \(dir) (\(len)B) \(paddedHex) | \(ann)"
        logLines.append(LogLine(text: line))
        if logLines.count > maxLines { logLines.removeFirst(logLines.count - maxLines) }
        appendToFile(line)
    }

    private func appendToFile(_ line: String) {
        let data = Data((line + "\n").utf8)
        DispatchQueue.global(qos: .utility).async { [logFileURL] in
            if let h = try? FileHandle(forWritingTo: logFileURL) {
                h.seekToEndOfFile(); h.write(data); try? h.close()
            } else {
                try? data.write(to: logFileURL)
            }
        }
    }

    func clearLog() { logLines.removeAll(); packetCount = 0 }
    func copyLog() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logLines.map(\.text).joined(separator: "\n"), forType: .string)
    }

    func sendHex(_ text: String) -> String? {
        guard ready else { return "Not connected to earbuds." }
        let raw = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
        guard !raw.isEmpty, raw.count % 2 == 0 else { return "Invalid hex string (needs an even number of hex characters)." }
        var bytes: [UInt8] = []
        var idx = raw.startIndex
        while idx < raw.endIndex {
            let next = raw.index(idx, offsetBy: 2)
            guard let b = UInt8(raw[idx..<next], radix: 16) else { return "Invalid hex digits." }
            bytes.append(b); idx = next
        }
        send(bytes)
        return nil
    }

    @Published var probing = false
    func probeFeatures() {
        guard ready, !probing else { return }
        probing = true
        logLines.append(LogLine(text: "─── PROBE STEP 1: Querying Function Codes 0x01..0x38 ───"))
        var packets: [[UInt8]] = []
        for fn in UInt8(0x01)...UInt8(0x38) where fn != 0x06 {
            packets.append(Proto.build(cmd: 0x0100 | UInt16(fn)))
        }
        for id in UInt8(0x01)...UInt8(0x3F) {
            packets.append(Proto.getFeatureSwitches([id]))
        }
        Task { @MainActor in
            for p in packets {
                self.send(p)
                try? await Task.sleep(nanoseconds: 80_000_000)
            }
            self.logLines.append(LogLine(text: "─── PROBE COMPLETE: Check [RECV] lines above for replies ───"))
            self.probing = false
        }
    }
}
