import SwiftUI
import AppKit

// MARK: - Store model
@MainActor
final class ThemeStoreModel: ObservableObject {
    @Published var productId: String = ""
    @Published var connectedProductId: String = ""
    @Published var connectedColorId: Int? = nil
    @Published var colorChoice: Int? = nil          // nil = every colour (0...16)
    @Published var region: HeyMelodyRegion = .default
    @Published var themes: [HeyMelodyTheme] = []
    @Published var loading = false
    @Published var busyAll = false
    @Published var installing: [Int64: Double] = [:]
    @Published var installed: Set<String> = []
    @Published var activeFolder: String? = nil
    @Published var status: String = ""
    @Published var errorText: String? = nil

    private static let apiLanguage = "en"

    var modelNames: [EarbudProfile] { ModelCatalog.all.sorted { $0.name < $1.name } }

    var totalBytes: Int { themes.reduce(0) { $0 + $1.totalBytes } }

    var freeSpace: Int64 {
        let url = ThemeInstaller.themesRoot
        let vals = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return Int64(vals?.volumeAvailableCapacityForImportantUsage ?? 0)
    }

    var hasRoom: Bool { Int64(totalBytes) < freeSpace }

    func bind(productId: String, colorId: Int? = nil) {
        connectedProductId = productId
        connectedColorId = colorId
        guard self.productId.isEmpty else { return }
        self.productId = productId
        if let c = colorId, (0...16).contains(c) {
            self.colorChoice = c
        }
        refreshInstalled()
    }

    func refreshInstalled() {
        guard !productId.isEmpty else { return }
        installed = Set(ThemeInstaller.installedFolders(productId: productId))
        let targetPid = connectedProductId.isEmpty ? productId : connectedProductId
        activeFolder = ThemeInstaller.activeFolder(productId: targetPid)
            ?? ThemeInstaller.activeFolder(productId: productId)
    }

    // ---------------------------------------------------------- load ----
    func load() async {
        guard !productId.isEmpty else {
            errorText = tr("Pick a model first")
            return
        }
        loading = true
        errorText = nil
        status = tr("Loading themes…")
        defer { loading = false }

        let colors = colorChoice.map { [$0] } ?? Array(0...16)
        var seen = Set<Int64>()
        var all: [HeyMelodyTheme] = []
        var firstError: String?

        for c in colors {
            do {
                let list = try await HeyMelodyAPI.listThemes(productId: productId, color: c,
                                                             language: Self.apiLanguage, region: region)
                for t in list {
                    if seen.contains(t.id) { continue }
                    seen.insert(t.id)
                    all.append(t)
                }
            } catch {
                if firstError == nil { firstError = error.localizedDescription }
            }
            if let series = try? await HeyMelodyAPI.listSeries(productId: productId, color: c,
                                                               language: Self.apiLanguage, region: region) {
                for ser in series {
                    if let sid = HeyMelodyAPI.intValue(ser["id"] ?? ser["seriesId"]),
                       let sList = try? await HeyMelodyAPI.listSeriesThemes(productId: productId, seriesId: sid, color: c,
                                                                            language: Self.apiLanguage, region: region) {
                        for t in sList {
                            if seen.contains(t.id) { continue }
                            seen.insert(t.id)
                            all.append(t)
                        }
                    }
                }
            }
        }

        themes = all.sorted {
            if $0.color != $1.color { return $0.color < $1.color }
            if $0.themeId != $1.themeId { return $0.themeId < $1.themeId }
            return $0.displayName < $1.displayName
        }
        refreshInstalled()

        if let e = firstError, all.isEmpty {
            errorText = e
            status = ""
        } else if all.isEmpty {
            status = tr("No themes published for this model yet")
        } else {
            status = trf("%d themes · %@", themes.count, ByteFormatter.string(totalBytes))
        }
    }

    // ------------------------------------------------------- download ----
    func download(_ t: HeyMelodyTheme) async {
        guard installing[t.id] == nil else { return }
        guard !busyAll else {
            status = tr("Download all is running — wait for it to finish")
            return
        }
        installing[t.id] = 0
        errorText = nil
        defer { installing.removeValue(forKey: t.id) }

        do {
            try await ThemeInstaller.install(t, activate: true) { frac in
                self.installing[t.id] = frac
            }
            ThemeInstaller.setActive(t, forProductId: connectedProductId.isEmpty ? nil : connectedProductId)
            installed.insert(t.folderName)
            activeFolder = t.folderName
            AppModel.shared?.notifyThemeChanged()
            status = trf("Ready: %@", t.displayName)
        } catch {
            errorText = error.localizedDescription
            status = ""
        }
    }

    func downloadAll() async {
        guard !busyAll else { return }
        guard installing.isEmpty else {
            status = tr("A download is already running — wait for it to finish")
            return
        }
        busyAll = true
        defer { busyAll = false }
        errorText = nil
        let pending = themes.filter {
            ($0.anim != nil || $0.darkAnim != nil) && !installed.contains($0.folderName)
        }
        guard !pending.isEmpty else {
            status = tr("Everything for this model is already downloaded")
            return
        }
        var ok = 0
        for t in pending {
            status = trf("Downloading %d of %d…", ok + 1, pending.count)
            installing[t.id] = 0
            do {
                try await ThemeInstaller.install(t, activate: false) { frac in
                    self.installing[t.id] = frac
                }
                installed.insert(t.folderName)
                activeFolder = ThemeInstaller.activeFolder(productId: productId)
                ok += 1
            } catch {
                errorText = trf("%@ — %@", t.displayName, error.localizedDescription)
                installing.removeValue(forKey: t.id)
                break
            }
            installing.removeValue(forKey: t.id)
        }
        refreshInstalled()
        AppModel.shared?.notifyThemeChanged()
        status = trf("Downloaded %d packs", ok)
    }

    func use(_ t: HeyMelodyTheme) {
        ThemeInstaller.setActive(t, forProductId: connectedProductId.isEmpty ? nil : connectedProductId)
        activeFolder = t.folderName
        AppModel.shared?.notifyThemeChanged()
        status = trf("Active pack: %@", t.displayName)
    }

    private var skipColorReset = false

    func consumeSkipColorReset() -> Bool {
        if skipColorReset { skipColorReset = false; return true }
        return false
    }

    func switchCatalog(pid: String, color: Int?) {
        region = .cn
        skipColorReset = true
        colorChoice = color
        if productId != pid {
            productId = pid
        } else {
            skipColorReset = false
            Task { await load() }
        }
    }

    func revealFolder() {
        try? ThemeInstaller.ensureRoot()
        NSWorkspace.shared.activateFileViewerSelecting([ThemeInstaller.themesRoot])
    }

    func reveal(_ t: HeyMelodyTheme) {
        NSWorkspace.shared.activateFileViewerSelecting([ThemeInstaller.folderURL(t)])
    }
}

// MARK: - Store view
@MainActor
struct ThemeStoreView: View {
    @EnvironmentObject var m: AppModel
    @StateObject private var s = ThemeStoreModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                controls
                if let e = s.errorText { errorBanner(e) }
                statusBar
                if s.themes.isEmpty {
                    emptyState
                } else {
                    themeList
                }
                if !s.loading && s.themes.count <= 1 && s.productId != "06EC10" {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").foregroundColor(.accent)
                        Text(tr("OPPO published only 1 default theme for this model. Pick OPPO Enco X4 (14 themes) or Enco Free4 (7 themes) above — any theme can be applied to your earbuds!"))
                            .font(.system(size: 11.5))
                            .foregroundColor(.textLo)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button(tr("Browse OPPO Enco X4 (14)")) {
                            s.switchCatalog(pid: "06EC10", color: 3)
                        }
                        .font(.system(size: 11.5))
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.accent.opacity(0.10)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.accent.opacity(0.28), lineWidth: 0.7))
                }
            }
            .padding(16)
        }
        .background(Group { if m.liquidGlass { AuroraBackground() } else { Color.bg } }.ignoresSafeArea())
        .frame(minWidth: 780, minHeight: 560)
        .navigationTitle(tr("Theme store"))
        .preferredColorScheme(.dark)
        .onAppear {
            // --store-ui <pid> preset, used for screenshots / checks (one-shot)
            let preset = UserDefaults.standard.string(forKey: "storeUIPreset")
            if preset != nil { UserDefaults.standard.removeObject(forKey: "storeUIPreset") }
            s.bind(productId: preset ?? m.detectedProductId ?? m.profile.id,
                   colorId: preset == nil ? m.detectedColorId : nil)
            if s.themes.isEmpty && !s.loading { Task { await s.load() } }
        }
    }

    // MARK: Controls
    private var controls: some View {
        Card(title: tr("Theme store")) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Model")).font(.system(size: 11)).foregroundColor(.textLo)
                    Picker("", selection: $s.productId) {
                        ForEach(s.modelNames) { p in
                            Text("\(p.name)  ·  \(p.id)").tag(p.id)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: s.productId) { _, newPid in
                        if !s.consumeSkipColorReset() && newPid != s.connectedProductId {
                            s.colorChoice = nil
                        }
                        s.themes = []
                        s.status = ""
                        s.refreshInstalled()
                        Task { await s.load() }
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Colour")).font(.system(size: 11)).foregroundColor(.textLo)
                    Picker("", selection: $s.colorChoice) {
                        Text(tr("All")).tag(Int?.none)
                        ForEach(0...16, id: \.self) { c in
                            Text("\(c)").tag(Optional(c))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 90)
                    .onChange(of: s.colorChoice) { _, _ in
                        guard !s.productId.isEmpty, !s.loading else { return }
                        Task { await s.load() }
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Region")).font(.system(size: 11)).foregroundColor(.textLo)
                    Picker("", selection: $s.region) {
                        ForEach(HeyMelodyRegion.allCases) { r in
                            Text(r.code).tag(r)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                    .onChange(of: s.region) { _, _ in
                        guard !s.productId.isEmpty, !s.loading else { return }
                        Task { await s.load() }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        Button { Task { await s.load() } } label: {
                            if s.loading { ProgressView().controlSize(.small) } else { Text(tr("Load")) }
                        }
                        .disabled(s.loading || s.productId.isEmpty)
                        .keyboardShortcut(.defaultAction)
                        Button(s.busyAll ? tr("Working…") : tr("Download all")) {
                            Task { await s.downloadAll() }
                        }
                        .disabled(s.loading || s.busyAll || s.themes.isEmpty)
                    }
                    HStack(spacing: 6) {
                        Button(tr("Open folder")) { s.revealFolder() }
                        if let pid = m.detectedProductId, pid == s.productId {
                            badge(tr("Connected"))
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                Text(tr("Popular catalogs")).font(.system(size: 11)).foregroundColor(.textLo)
                if !s.connectedProductId.isEmpty {
                    Button(tr("My earbuds")) { s.switchCatalog(pid: s.connectedProductId, color: s.connectedColorId) }
                        .font(.system(size: 11))
                }
                Button("OPPO Enco X4 (14)") { s.switchCatalog(pid: "06EC10", color: 3) }
                    .font(.system(size: 11))
                Button("OPPO Enco Free4 (7)") { s.switchCatalog(pid: "068C10", color: 1) }
                    .font(.system(size: 11))
                Button("OPPO Enco Air5 Pro (5)") { s.switchCatalog(pid: "06C410", color: 1) }
                    .font(.system(size: 11))
                Spacer()
            }
            if !s.hasRoom && !s.themes.isEmpty {
                Text(trf("Not enough free space for the full set — %.1f GB free", Double(s.freeSpace) / 1_073_741_824))
                    .font(.system(size: 11))
                    .foregroundColor(.autoOff)
            }
        }
    }

    // MARK: Status
    private var statusBar: some View {
        HStack(spacing: 8) {
            if s.loading || s.busyAll { ProgressView().controlSize(.small) }
            Text(s.status)
                .font(.system(size: 11.5))
                .foregroundColor(.textLo)
                .lineLimit(1)
            Spacer()
            if !s.installed.isEmpty {
                Text(trf("%d downloaded", s.themes.filter { s.installed.contains($0.folderName) }.count))
                    .font(.system(size: 11))
                    .foregroundColor(.charge)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.autoOff)
            Text(text).font(.system(size: 11.5)).foregroundColor(.textHi)
                .textSelection(.enabled)
            Spacer()
            Button("×") { s.errorText = nil }.buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.autoOff.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.autoOff.opacity(0.35), lineWidth: 0.7))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 30)).foregroundColor(.textLo.opacity(0.5))
            Text(tr("No themes loaded"))
                .font(.system(size: 13)).foregroundColor(.textLo)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: Theme list
    private var themeList: some View {
        Card(title: trf("%d themes", s.themes.count)) {
            LazyVStack(spacing: 6) {
                ForEach(s.themes) { t in
                    row(t)
                    if t.id != s.themes.last?.id { Divider() }
                }
            }
        }
    }

    private func row(_ t: HeyMelodyTheme) -> some View {
        let isInstalled = s.installed.contains(t.folderName)
        let isActive = s.activeFolder == t.folderName
        let noAnim = t.anim == nil && t.darkAnim == nil
        let progress = s.installing[t.id]

        return HStack(spacing: 10) {
            AsyncImage(url: t.previewImage) { phase in
                switch phase {
                case .success(let img): img.resizable().scaledToFill()
                case .failure: placeholderThumb
                case .empty: placeholderThumb
                @unknown default: placeholderThumb
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.08), lineWidth: 0.7))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t.displayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.textHi)
                        .lineLimit(1)
                    badge("c\(t.color)")
                    if let a = t.anim { badge(a.sizeText) }
                    if t.darkAnim != nil { badge(tr("night")) }
                    if t.isStatic { badge(tr("static")) }
                    if isInstalled { badge(tr("downloaded")) }
                    if isActive { badge(tr("active")) }
                }
                HStack(spacing: 6) {
                    Text("ID \(t.themeId)")
                        .font(.system(size: 10.5)).foregroundColor(.textLo)
                    if !t.summary.isEmpty {
                        Text(t.summary)
                            .font(.system(size: 10.5)).foregroundColor(.textLo.opacity(0.75))
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            if let p = progress {
                VStack(alignment: .trailing, spacing: 3) {
                    ProgressView(value: p).frame(width: 120)
                    Text("\(Int(p * 100))%")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.textLo)
                }
            } else if noAnim {
                Text(tr("Preview only"))
                    .font(.system(size: 11)).foregroundColor(.textLo.opacity(0.7))
            } else if isInstalled {
                HStack(spacing: 6) {
                    if !isActive {
                        Button(tr("Use")) { s.use(t) }.font(.system(size: 11))
                    }
                    Button(tr("Preview")) {
                        s.use(t)
                        let modelName = ModelCatalog.byId[t.productId]?.name ?? m.title
                        m.popups.show(.connected(modelName, [
                            Proto.BatteryEntry(name: "Left", percent: 90, charging: false),
                            Proto.BatteryEntry(name: "Right", percent: 90, charging: false),
                            Proto.BatteryEntry(name: "Case", percent: 75, charging: true)
                        ], t.productId), theme: .phoneCard, duration: 7.5, force: true)
                    }
                    .font(.system(size: 11))
                    Button(tr("Redo")) { Task { await s.download(t) } }
                        .font(.system(size: 11))
                    Button { s.reveal(t) } label: { Image(systemName: "folder") }
                        .buttonStyle(.plain)
                        .help(tr("Show in Finder"))
                }
            } else {
                Button(tr("Download")) { Task { await s.download(t) } }
                    .font(.system(size: 11.5))
            }
        }
        .padding(.vertical, 3)
    }

    private var placeholderThumb: some View {
        ZStack {
            Color.white.opacity(0.05)
            Image(systemName: "photo").foregroundColor(.textLo.opacity(0.5))
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium, design: .rounded))
            .foregroundColor(.textHi)
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .background(Capsule().fill(Color.accent.opacity(0.22)))
            .overlay(Capsule().stroke(Color.accent.opacity(0.4), lineWidth: 0.6))
    }
}
