import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var m: AppModel
    @ObservedObject private var updater = AppUpdater.shared
    @Environment(\.openWindow) private var openWindow
    @State private var showFitTest = false
    @State private var showGoldenSheet = false
    @State private var showPersonalAncSheet = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                if updater.shouldShowBanner { updateBanner }
                if m.profile.noise.isSupported { noiseCard }
                if !m.eqPresets.isEmpty { eqCard }
                if m.profile.supportsSpatialAudio { spatialCard }
                if m.profile.supportsBassWave { bassCard }
                if m.profile.supportsCustomEq { customEqCard }
                if m.profile.hasSmartFeatures { smartFeaturesCard }
                if m.profile.supportsDualConnection { dualConnectionCard }
                if m.profile.supportsGestures { gestureCard }
                popupCard
                Text(m.status)
                    .font(.system(size: 11))
                    .foregroundColor(.textLo)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(16)
        }
        .background(Group { if m.liquidGlass { AuroraBackground() } else { Color.bg } }.ignoresSafeArea())
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: m.noiseSel)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: m.bassOn)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: m.profile.id)
        .frame(minWidth: 460, idealWidth: 500, minHeight: 580)
        .navigationTitle(m.title)
        .preferredColorScheme(.dark)
        .onAppear { m.onOpenMainWindow = { openWindow(id: "main") } }
        .sheet(isPresented: $showFitTest) { FitTestSheet().environmentObject(m) }
        .sheet(isPresented: $showGoldenSheet) { GoldenSoundSheet().environmentObject(m) }
        .sheet(isPresented: $showPersonalAncSheet) { PersonalAncSheet().environmentObject(m) }
    }

    // MARK: Header
    private var header: some View {
        Card(title: m.title) {
            HStack(spacing: 8) {
                if m.devices.isEmpty {
                    TextField(tr("Bluetooth MAC (AA:BB:CC:DD:EE:FF)"), text: $m.manualMac)
                        .textFieldStyle(.roundedBorder)
                } else {
                    Picker("", selection: $m.selectedMac) {
                        ForEach(m.devices) { Text($0.name).tag($0.mac) }
                    }
                    .labelsHidden()
                    .onChange(of: m.selectedMac) { _, _ in m.updateProfile() }
                }
                Button { m.loadDevices() } label: { Image(systemName: "arrow.clockwise") }
                    .help(tr("Refresh paired devices"))
                Button(m.ready ? tr("Reconnect") : tr("Connect")) { m.connect() }
                    .disabled(m.connecting)
                    .keyboardShortcut(.defaultAction)
            }
            // Status & Battery Cards
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    EarbudIndicator()
                    Text(tr("Battery"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.textLo)
                    if m.batteryEntries.isEmpty {
                        Text("—").font(.system(size: 12)).foregroundColor(.textLo)
                    }
                    Spacer()
                    if !m.wornText.isEmpty {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(m.anyInEar == true ? Color.charge : Color.textLo.opacity(0.6))
                                .frame(width: 6, height: 6)
                            Text(m.wornText)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(m.anyInEar == true ? .textHi : .textLo)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 0.6))
                        .animation(.easeInOut, value: m.wornText)
                    }
                }
                if !m.batteryEntries.isEmpty {
                    batteryView
                }
            }
            if m.ready && (!m.firmwareVersion.isEmpty || m.detectedProductId != nil || m.currentCodec != nil || m.detectedColorId != nil || m.profile.customEqBands.count == 10) {
                ChipFlowLayout(spacing: 6, lineSpacing: 6) {
                    if let pid = m.detectedProductId {
                        badge("PID \(pid)", accent: false)
                    }
                    if !m.firmwareVersion.isEmpty {
                        badge("FW \(m.firmwareVersion)", accent: false)
                    }
                    if let codec = m.currentCodec {
                        badge(Proto.codecName(codec), accent: true)
                    }
                    if let col = m.detectedColorId {
                        badge("\(tr("Colour")) #\(col)", accent: false)
                    }
                    if m.profile.customEqBands.count == 10 {
                        badge(tr("10-Band EQ"), accent: true)
                    }
                    if m.profile.noise.hasAdaptiveScopes {
                        badge(tr("Adaptive Pro"), accent: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)
            }
            HStack(spacing: 14) {
                Toggle(tr("Liquid Glass"), isOn: $m.liquidGlass).toggleStyle(.checkbox).font(.system(size: 11))
                Toggle(tr("Start at login"), isOn: Binding(get: { m.startAtLogin }, set: { m.setStartAtLogin($0) }))
                    .toggleStyle(.checkbox).font(.system(size: 11))
                Spacer()
                Button(tr("Packet log")) { openWindow(id: "log") }
                    .buttonStyle(.link).font(.system(size: 11))
            }
            HStack(spacing: 8) {
                Text(tr("Language")).font(.system(size: 11)).foregroundColor(.textLo)
                Picker("", selection: $m.language) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 225)
                Spacer()
                updateActionControl
            }
        }
    }

    @ViewBuilder
    private var updateActionControl: some View {
        switch updater.state {
        case .checking:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text(tr("Checking…")).font(.system(size: 11)).foregroundColor(.textLo)
            }
        case .upToDate:
            Button(trf("v%@ · Up to date", AppUpdater.currentVersion)) {
                Task { await updater.checkForUpdates(manual: true) }
            }
            .buttonStyle(.link).font(.system(size: 11)).foregroundColor(.charge)
        case .failed(let msg):
            Button(tr("Retry update")) {
                Task { await updater.checkForUpdates(manual: true) }
            }
            .buttonStyle(.link).font(.system(size: 11)).foregroundColor(.autoOff)
            .help(msg)
        case .available(let rel):
            Button(trf("Update v%@", rel.version)) {
                updater.dismissedTag = nil
            }
            .buttonStyle(.link).font(.system(size: 11, weight: .semibold)).foregroundColor(.accent)
        default:
            Button(tr("Check for updates")) {
                Task { await updater.checkForUpdates(manual: true) }
            }
            .buttonStyle(.link).font(.system(size: 11))
            .help("v\(AppUpdater.currentVersion)")
        }
    }

    @ViewBuilder
    private var updateBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch updater.state {
            case .available(let rel):
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trf("Update available: v%@", rel.version))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.textHi)
                        let line = rel.firstSummaryLine
                        if !line.isEmpty {
                            Text(line)
                                .font(.system(size: 11))
                                .foregroundColor(.textLo)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 4)
                    Button { updater.dismiss(rel) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.textLo)
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 8) {
                    Button(rel.zipAssetURL != nil ? tr("Install & relaunch") : tr("Download update")) {
                        Task { await updater.installUpdate(rel) }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Button(tr("Release notes")) { updater.openReleasePage(rel) }
                        .buttonStyle(.link)
                        .font(.system(size: 11))
                    Spacer()
                }
            case .downloading(let frac):
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(tr("Downloading update…"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.textHi)
                        Spacer()
                        Text("\(Int(frac * 100))%")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(.accent)
                    }
                    ProgressView(value: frac).progressViewStyle(.linear)
                }
            case .installing:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr("Installing update & relaunching…"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.textHi)
                }
            default:
                EmptyView()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: m.liquidGlass ? 18 : 12).fill(Color.accent.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: m.liquidGlass ? 18 : 12).stroke(Color.accent.opacity(0.40), lineWidth: 0.9))
    }

    private func badge(_ text: String, accent: Bool = true) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
            .foregroundColor(accent ? .textHi : .textHi.opacity(0.86))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: true)
            .padding(.horizontal, 8.5).padding(.vertical, 3.5)
            .background(
                Capsule().fill(accent ? Color.accent.opacity(0.22) : Color.white.opacity(0.07))
            )
            .overlay(
                Capsule().stroke(accent ? Color.accent.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 0.7)
            )
    }

    private var batteryView: some View {
        HStack(spacing: 8) {
            ForEach(m.batteryEntries, id: \.name) { e in
                let barColor: Color = e.charging ? .charge : (e.percent <= 15 ? .red : (e.percent <= 30 ? .orange : .charge))
                let iconName = e.name == "Left" ? "earbud.left" : (e.name == "Right" ? "earbud.right" : "earbuds.case")
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Image(systemName: iconName)
                            .font(.system(size: 10.5))
                            .foregroundColor(.textLo)
                        Text(tr(e.name))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.textLo)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        if e.charging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.charge)
                        }
                    }
                    Text("\(e.percent)%")
                        .font(.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(.textHi)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule()
                                .fill(barColor)
                                .frame(width: max(4, geo.size.width * CGFloat(max(0, min(100, e.percent))) / 100.0))
                        }
                    }
                    .frame(height: 3.5)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.055))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(e.charging ? Color.charge.opacity(0.32) : Color.white.opacity(0.09), lineWidth: 0.7)
                )
            }
        }
        .animation(.easeInOut(duration: 0.25), value: m.batteryEntries)
    }

    // MARK: Noise control
    private func noiseState(_ s: NoiseSel) -> PillState {
        if s == .off && m.anyInEar == false { return .auto }
        return m.noiseSel == s ? .selected : .normal
    }
    private func levelState(_ l: String) -> PillState {
        if m.levelSel == l && m.noiseSel == .anc { return .selected }
        if m.autoSub == l && m.levelSel == "Auto" { return .sub }
        return .normal
    }

    private var noiseCard: some View {
        let nr = m.profile.noise
        return Card(title: tr("Noise control"), collapseKey: "noise") {
            HStack(spacing: 6) {
                if nr.hasAnc {
                    PillButton(title: m.profile.isPro3 ? tr("ANC") : tr("Noise Cancellation"),
                               state: noiseState(.anc), enabled: m.ancEnabled) { m.setAnc() }
                }
                if nr.hasAdaptive {
                    PillButton(title: tr("Adaptive"), state: noiseState(.adaptive), enabled: m.ancEnabled) { m.setAdaptive() }
                }
                if nr.hasTransparency {
                    PillButton(title: tr("Transparency"), state: noiseState(.trans), enabled: m.ancEnabled) { m.setTransparency() }
                }
                if nr.hasOff {
                    PillButton(title: tr("Off"), state: noiseState(.off), enabled: m.ancEnabled) { m.setOff() }
                }
            }
            if !nr.levels.isEmpty && (m.profile.isPro3 || m.noiseSel == .anc) {
                HStack(spacing: 6) {
                    ForEach(nr.levels) { lvl in
                        PillButton(title: (m.profile.isPro3 && lvl.label == "Moderate") ? tr("Mid") : tr(lvl.label),
                                   state: levelState(lvl.label), enabled: m.ancEnabled) { m.setLevel(lvl) }
                    }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
            // Buds Pro 4 & Enco X4 exclusive: Adaptive noise cancellation scope (Less noise / Standard / More noise)
            if nr.hasAdaptiveScopes && m.noiseSel == .adaptive {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Adaptive noise cancellation scope"))
                        .font(.system(size: 11)).foregroundColor(.textLo)
                    HStack(spacing: 6) {
                        ForEach(nr.adaptiveScopes) { scope in
                            PillButton(title: tr(scope.label),
                                       state: m.adaptiveScopeSel == scope.label ? .selected : .normal,
                                       enabled: m.ancEnabled) { m.setAdaptiveScope(scope) }
                        }
                    }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
            // Enco X2 / X3 Vocal Transparency sub-option
            if nr.hasVocalTransparency && m.noiseSel == .trans {
                HStack(spacing: 6) {
                    PillButton(title: tr("Transparency"), state: !m.vocalTransOn ? .selected : .normal, enabled: m.ancEnabled) { m.setTransparency() }
                    PillButton(title: tr("Vocal enhancement"), state: m.vocalTransOn ? .selected : .normal, enabled: m.ancEnabled) { m.setVocalTransparency() }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
            // Long-press ANC Hold Cycle selector (0x010C 02 / 0x0404 02)
            if m.ready && m.ancHoldSupported {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Long-press cycle modes"))
                        .font(.system(size: 11)).foregroundColor(.textLo)
                    HStack(spacing: 6) {
                        if nr.hasAnc {
                            PillButton(title: tr("ANC"),
                                       state: (m.ancHoldMask & 0x0002) != 0 ? .selected : .normal,
                                       enabled: m.ready) { m.toggleAncHoldBit(0x0002) }
                        }
                        if nr.hasAdaptive {
                            PillButton(title: tr("Adaptive"),
                                       state: (m.ancHoldMask & 0x0800) != 0 ? .selected : .normal,
                                       enabled: m.ready) { m.toggleAncHoldBit(0x0800) }
                        }
                        if nr.hasTransparency {
                            PillButton(title: tr("Transparency"),
                                       state: (m.ancHoldMask & 0x0004) != 0 ? .selected : .normal,
                                       enabled: m.ready) { m.toggleAncHoldBit(0x0004) }
                        }
                        if nr.hasOff {
                            PillButton(title: tr("Off"),
                                       state: (m.ancHoldMask & 0x0001) != 0 ? .selected : .normal,
                                       enabled: m.ready) { m.toggleAncHoldBit(0x0001) }
                        }
                    }
                }
            }
            if m.ready && (m.bothInCase == true || (m.inEarSensorSeen && m.anyInEar == false)) {
                Text(tr("Put the earbuds in your ears to change noise control"))
                    .font(.system(size: 11)).foregroundColor(.textLo)
            }
        }
    }

    // MARK: Sound master EQ
    private var eqCard: some View {
        let cols = m.eqPresets.count <= 3
            ? Array(repeating: GridItem(.flexible(), spacing: 6), count: max(1, m.eqPresets.count))
            : Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)
        return Card(title: tr("Sound Master EQ"), collapseKey: "eq") {
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(m.eqPresets) { p in
                    PillButton(title: tr(p.label), state: m.eqPreset == p.id ? .selected : .normal, enabled: m.ready) { m.setEq(p) }
                }
            }
        }
    }

    // MARK: Spatial Audio
    private var spatialCard: some View {
        Card(title: tr("Spatial Audio"), collapseKey: "spatial") {
            HStack(spacing: 6) {
                PillButton(title: tr("Off"), state: m.spatialMode == 0 ? .selected : .normal, enabled: m.ready) { m.setSpatialMode(0) }
                PillButton(title: m.profile.supportsHeadTracking ? tr("Fixed") : tr("On"),
                           state: m.spatialMode == 1 ? .selected : .normal, enabled: m.ready) { m.setSpatialMode(1) }
                if m.profile.supportsHeadTracking {
                    PillButton(title: tr("Head tracking"), state: m.spatialMode == 2 ? .selected : .normal, enabled: m.ready) { m.setSpatialMode(2) }
                }
            }
        }
    }

    // MARK: BassWave / realme 3-band Dynamic Sound
    private var bassCard: some View {
        Card(title: m.profile.supportsDynamicSound3Band ? tr("Dynamic Sound (3-band)") : tr("BassWave™"), collapseKey: "bass") {
            if m.profile.supportsDynamicSound3Band {
                ForEach([(UInt8(0), "Low"), (UInt8(1), "Mid"), (UInt8(2), "High")], id: \.0) { bandId, label in
                    let curVal = m.realmeDynamicBands[bandId] ?? 0
                    HStack {
                        Text(tr(label)).font(.system(size: 12)).foregroundColor(.textLo)
                            .frame(width: 58, alignment: .leading)
                        Slider(
                            value: Binding(
                                get: { Double(m.realmeDynamicBands[bandId] ?? 0) },
                                set: { m.realmeDynamicBands[bandId] = Int($0.rounded()) }
                            ),
                            in: -5...5, step: 1
                        ) { editing in
                            if !editing { m.setRealmeDynamicBand(bandId, level: m.realmeDynamicBands[bandId] ?? 0) }
                        }
                        Text("\(curVal > 0 ? "+" : "")\(curVal)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.accent)
                            .frame(width: 30, alignment: .trailing)
                    }
                    .disabled(!m.ready)
                }
            } else {
                Toggle(tr("Enabled"), isOn: Binding(get: { m.bassOn }, set: { m.setBassOn($0) }))
                    .disabled(!m.ready)
                if m.bassOn {
                    HStack {
                        Slider(value: $m.bassValue, in: -5...5, step: 1) { editing in
                            if !editing { m.commitBassValue() }
                        }
                        Text("\(Int(m.bassValue) > 0 ? "+" : "")\(Int(m.bassValue))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.accent)
                            .frame(width: 30, alignment: .trailing)
                    }
                    .disabled(!m.ready)
                }
            }
        }
    }

    // MARK: Custom EQ (6-band or 10-band dynamically per model!)
    private var customEqCard: some View {
        let bandCount = min(m.eqBands.count, m.bands.count)
        let cardTitle = bandCount == 10 ? tr("Custom EQ (10-band)") : tr("Custom EQ")
        return Card(title: cardTitle, collapseKey: "customEq") {
            ForEach(0..<bandCount, id: \.self) { i in
                HStack {
                    let hz = m.eqBands[i]
                    Text(hz >= 1000 ? "\(hz / 1000)k" : "\(hz)")
                        .font(.system(size: 12)).foregroundColor(.textLo)
                        .frame(width: 40, alignment: .leading)
                    Slider(value: $m.bands[i], in: -6...6, step: 1)
                    let v = Int(m.bands[i])
                    Text("\(v > 0 ? "+" : "")\(v)")
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(.accent)
                        .frame(width: 30, alignment: .trailing)
                }
            }
            HStack {
                TextField(tr("Name"), text: $m.eqName).textFieldStyle(.roundedBorder)
                Button(tr("Create")) { m.createCustomEq() }.disabled(!m.ready)
            }
            HStack {
                Picker("", selection: Binding(get: { m.selectedSlot ?? 0 }, set: { m.selectSlot($0) })) {
                    ForEach(m.customSlots, id: \.id) { Text("\($0.name)\($0.isSelected ? " ✓" : "")").tag($0.id) }
                }
                .labelsHidden()
                .disabled(m.customSlots.isEmpty)
                Button(tr("Select")) { m.selectCustomEq() }.disabled(!m.ready || m.customSlots.isEmpty)
                Button(tr("Delete")) { m.deleteCustomEq() }.disabled(!m.ready || m.customSlots.isEmpty)
            }
        }
    }

    // MARK: Smart & Flagship Features (Buds Pro 4 extras + shared Pro toggles)
    private func featureToggle(_ title: String, subtitle: String? = nil, id: UInt8) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(tr(title), isOn: Binding(
                get: { m.switchOn(id) },
                set: { m.setFeatureSwitch(id, on: $0) }
            ))
            .disabled(!m.ready)
            if let subtitle {
                Text(tr(subtitle))
                    .font(.system(size: 10.5))
                    .foregroundColor(.textLo)
                    .padding(.leading, 20)
            }
        }
    }

    private var smartFeaturesCard: some View {
        let p = m.profile
        let title = p.isPro4 ? tr("Buds Pro 4 Features") : tr("Smart features")
        let showSpeech = p.supportsSpeechPerception && m.isSwitchAvailable(Proto.FeatureID.speechPerception)
        let showHead   = p.supportsHeadMotion && m.isSwitchAvailable(Proto.FeatureID.headMotion)
        let showSleep  = p.supportsSleepDetection && m.isSwitchAvailable(Proto.FeatureID.sleepDetection)
        let showVoice  = p.supportsVoiceCommand && m.isSwitchAvailable(Proto.FeatureID.voiceCommand)
        let showZen    = p.supportsZenMode && m.isSwitchAvailable(Proto.FeatureID.zenMode)
        let hasTopGroup = showSpeech || showHead || showSleep || showVoice || showZen

        let gameSwId = m.activeGameModeSwitchId
        let showGame   = p.supportsGameMode && m.isSwitchAvailable(gameSwId)
        let showWear   = p.supportsWearDetection && m.isSwitchAvailable(Proto.FeatureID.wearDetection)
        let showGolden = p.supportsGoldenSound && m.isSwitchAvailable(Proto.FeatureID.goldenSound)
        let showPersAnc = p.supportsPersonalAnc && m.isSwitchAvailable(Proto.FeatureID.personalAnc)
        let showAutoVol = p.supportsAutoVolume && m.isSwitchAvailable(Proto.FeatureID.autoVolume)
        let showSwiftPair = p.supportsSwiftPair && m.isSwitchAvailable(Proto.FeatureID.swiftPair)
        let showFall   = p.supportsFallDetection && m.isSwitchAvailable(Proto.FeatureID.lostReminder)
        let showWind   = (p.supportsWindNoise || m.reportedSwitches.contains(Proto.FeatureID.windNoise))
            && m.isSwitchAvailable(Proto.FeatureID.windNoise)
        let showVocal  = m.reportedSwitches.contains(Proto.FeatureID.vocalEnhance)
            && m.isSwitchAvailable(Proto.FeatureID.vocalEnhance)
        let showVBass  = m.reportedSwitches.contains(Proto.FeatureID.virtualBass)
            && m.isSwitchAvailable(Proto.FeatureID.virtualBass)
        let hasBottomGroup = showGame || showWear || showGolden || showPersAnc || showAutoVol
            || showSwiftPair || showFall || showWind || showVocal || showVBass
        let hasCalibration = m.ready && (m.supportsFitTest || m.supportsGoldenCalibration || m.supportsPersonalAncTest)

        return Card(title: title, collapseKey: "smart") {
            if showSpeech {
                featureToggle("Conversation awareness",
                              subtitle: "Automatically lowers volume & enables Transparency when you speak",
                              id: Proto.FeatureID.speechPerception)
            }
            if showHead {
                featureToggle("Head motion",
                              subtitle: "Nod or shake to answer/decline Bluetooth HFP calls (works on Mac & phone)",
                              id: Proto.FeatureID.headMotion)
                if m.switchOn(Proto.FeatureID.headMotion) {
                    VStack(spacing: 6) {
                        PillButton(title: tr("Nod: Answer · Shake: Decline"),
                                   state: m.headMotionType == 0 ? .selected : .normal,
                                   enabled: m.ready) { m.setHeadMotionType(0) }
                        PillButton(title: tr("Shake: Answer · Nod: Decline"),
                                   state: m.headMotionType == 1 ? .selected : .normal,
                                   enabled: m.ready) { m.setHeadMotionType(1) }
                    }
                    .padding(.leading, 20)
                    .padding(.top, 2)
                }
            }
            if showSleep {
                featureToggle("Sleep detection",
                              subtitle: "Pauses media and adjusts noise control when you fall asleep",
                              id: Proto.FeatureID.sleepDetection)
            }
            if showVoice {
                featureToggle("Voice commands",
                              subtitle: "On-bud voice control (play, pause, next, calls — works on Mac via AVRCP/HFP)",
                              id: Proto.FeatureID.voiceCommand)
            }
            if showZen {
                featureToggle("Zen Mode Air",
                              subtitle: "Built-in white noise / nature sounds stored inside the earbuds",
                              id: Proto.FeatureID.zenMode)
            }
            if hasTopGroup && hasBottomGroup {
                Divider()
            }
            if showGame {
                featureToggle("Game Mode (Low latency)", id: gameSwId)
            }
            if !m.gameSoundAvailable.isEmpty {
                HStack {
                    Text(tr("Game sound effects")).font(.system(size: 12.5)).foregroundColor(.textHi)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { m.gameSoundSelected },
                        set: { m.setGameSound($0) }
                    )) {
                        ForEach(m.gameSoundAvailable, id: \.self) { t in
                            Text(AppModel.gameSoundLabel(t)).tag(t)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    .disabled(!m.ready)
                }
            }
            if showWear {
                featureToggle("In-ear detection", id: Proto.FeatureID.wearDetection)
            }
            if showFall {
                featureToggle("Fall detection",
                              subtitle: "Alerts you with a sound and notification if an earbud falls out",
                              id: Proto.FeatureID.lostReminder)
            }
            if showWind {
                featureToggle("Wind noise reduction", id: Proto.FeatureID.windNoise)
            }
            if showVocal {
                featureToggle("Vocal enhance", id: Proto.FeatureID.vocalEnhance)
            }
            if showVBass {
                featureToggle("Virtual bass", id: Proto.FeatureID.virtualBass)
            }
            if showGolden {
                featureToggle("Golden Sound",
                              subtitle: "Personalized ear canal & hearing compensation profile",
                              id: Proto.FeatureID.goldenSound)
            }
            if showPersAnc {
                featureToggle("Personalized ANC", id: Proto.FeatureID.personalAnc)
            }
            if showAutoVol {
                featureToggle("Auto volume",
                              subtitle: "Monitors ambient noise and automatically adjusts volume for clear sound and hearing protection",
                              id: Proto.FeatureID.autoVolume)
            }
            if showSwiftPair {
                featureToggle("Swift Pair",
                              subtitle: "Windows BLE fast pairing flag stored in earbud firmware",
                              id: Proto.FeatureID.swiftPair)
            }
            if hasCalibration {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Calibration & diagnostics"))
                        .font(.system(size: 11)).foregroundColor(.textLo)
                    HStack(spacing: 6) {
                        if m.supportsFitTest {
                            Button(tr("Fit test")) { showFitTest = true }
                                .font(.system(size: 11.5))
                        }
                        if m.supportsGoldenCalibration {
                            Button(tr("Golden Sound")) { showGoldenSheet = true }
                                .font(.system(size: 11.5))
                        }
                        if m.supportsPersonalAncTest {
                            Button(tr("Personalized ANC")) { showPersonalAncSheet = true }
                                .font(.system(size: 11.5))
                        }
                        Spacer()
                    }
                }
            }
            if m.tapSensitivitySupported {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(tr("Tap sensitivity")).font(.system(size: 12.5)).foregroundColor(.textHi)
                        Spacer()
                        Text("\(m.tapSensitivity) / 5")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(.accent)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(m.tapSensitivity) },
                            set: { m.tapSensitivity = Int($0.rounded()) }
                        ),
                        in: 1...5, step: 1
                    ) { editing in
                        if !editing { m.commitTapSensitivity(m.tapSensitivity) }
                    }
                    .disabled(!m.ready)
                }
            }
            if p.supportsPromptVolume {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(tr("Prompt tone volume")).font(.system(size: 12.5)).foregroundColor(.textHi)
                        Spacer()
                        Text("\(Int(m.promptVolume.rounded()) * 10)%")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(.accent)
                    }
                    Slider(value: $m.promptVolume, in: 1...10, step: 1) { editing in
                        if !editing { m.commitPromptVolume() }
                    }
                    .disabled(!m.ready)
                }
            }
            if p.supportsFindEarbuds {
                Divider()
                HStack {
                    Text(tr("Find my earbuds")).font(.system(size: 12.5)).foregroundColor(.textHi)
                    Spacer()
                    Button(m.findingEarbuds ? tr("Stop ringing") : tr("Ring earbuds")) {
                        m.toggleFindEarbuds()
                    }
                    .disabled(!m.ready)
                }
            }
        }
    }

    // MARK: Dual Connection & Paired Devices Manager
    private var dualConnectionCard: some View {
        Card(title: tr("Dual connection"), collapseKey: "dual") {
            HStack {
                Toggle(tr("Connect to two devices simultaneously"), isOn: Binding(
                    get: { m.switchOn(Proto.FeatureID.dualConnection) },
                    set: { m.setFeatureSwitch(Proto.FeatureID.dualConnection, on: $0) }
                ))
                .disabled(!m.ready)
                Spacer()
                if m.profile.supportsMultiConnectManager {
                    Button { m.refreshMultiConnect() } label: { Image(systemName: "arrow.clockwise") }
                        .help(tr("Refresh paired devices"))
                        .disabled(!m.ready)
                }
            }
            if m.profile.supportsMultiConnectManager && !m.multiConnectDevices.isEmpty {
                Divider()
                ForEach(m.multiConnectDevices) { dev in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(dev.isConnected ? Color.charge : Color.textLo.opacity(0.4))
                            .frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(dev.name)
                                .font(.system(size: 12.5, weight: dev.isConnected ? .semibold : .regular))
                                .foregroundColor(.textHi)
                                .lineLimit(1)
                            Text(dev.isAudioActive ? tr("Audio active") : (dev.isConnected ? tr("Connected") : tr("Disconnected")))
                                .font(.system(size: 10.5))
                                .foregroundColor(.textLo)
                        }
                        Spacer()
                        if m.preferredDeviceSupported {
                            let isPref = m.preferredDeviceMac?.caseInsensitiveCompare(dev.mac) == .orderedSame
                            Button {
                                m.setPreferredDevice(isPref ? nil : dev.mac)
                            } label: {
                                Image(systemName: isPref ? "star.fill" : "star")
                                    .foregroundColor(isPref ? .yellow : .textLo)
                            }
                            .buttonStyle(.borderless)
                            .help(isPref ? tr("Preferred device (click for Automatic)") : tr("Set as preferred audio device"))
                            .disabled(!m.ready)
                        }
                        if !dev.isCurrentDevice {
                            Button(dev.isConnected ? tr("Disconnect") : tr("Connect")) {
                                m.operateMultiConnect(dev, op: dev.isConnected ? 2 : 1)
                            }
                            .font(.system(size: 11))
                            .disabled(!m.ready)
                        } else {
                            Text(tr("This Mac"))
                                .font(.system(size: 10.5))
                                .foregroundColor(.accent)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: Gestures (Tap & Pinch models)
    private func gesturePicker(_ label: String, _ items: [ActionItem], cat: UInt8, gid: UInt8, def: UInt8) -> some View {
        HStack {
            Text(tr(label)).font(.system(size: 12.5)).foregroundColor(.textHi)
            Spacer()
            Picker("", selection: Binding(
                get: { m.gestureAction(cat: cat, gid: gid, def: def) },
                set: { id in
                    if let item = items.first(where: { $0.id == id }) { m.setGesture(cat: cat, gid: gid, name: label, item: item) }
                })) {
                ForEach(items) { Text(tr($0.label)).tag($0.id) }
            }
            .labelsHidden()
            .frame(width: 185)
            .disabled(!m.ready)
        }
    }

    private var gestureCard: some View {
        Card(title: tr("Earbud controls"), collapseKey: "gestures") {
            HStack(spacing: 6) {
                PillButton(title: tr("Left"), state: m.gestureSide == 1 ? .selected : .normal) { m.gestureSide = 1 }
                PillButton(title: tr("Right"), state: m.gestureSide == 2 ? .selected : .normal) { m.gestureSide = 2 }
            }
            if m.profile.supportsPinch {
                // Pinch models: Buds Pro 4, Buds Pro 3, Buds Pro 2, Enco X4, Enco X3
                gesturePicker("Single pinch", AppModel.singleTap, cat: 1, gid: 1, def: 0x01)
                gesturePicker("Double pinch", AppModel.doubleTap, cat: 1, gid: 2, def: 0x06)
                gesturePicker("Triple pinch", AppModel.tripleTap, cat: 1, gid: 3, def: m.gestureSide == 1 ? 0x05 : 0x03)
                gesturePicker("Squeeze & hold", AppModel.pinchHold, cat: 1, gid: 4, def: 0x08)
                gesturePicker("Slide", AppModel.pinchSlide, cat: 1, gid: 5, def: 0x07)
                Divider()
                Text(tr("During a call")).font(.system(size: 11)).foregroundColor(.textLo)
                gesturePicker("Single pinch", AppModel.callDouble, cat: 6, gid: 1, def: 0x1D)
                gesturePicker("Double pinch", AppModel.callHold, cat: 6, gid: 2, def: 0x1C)
                gesturePicker("Triple pinch", AppModel.callMute, cat: 6, gid: 3, def: 0x19)
            } else {
                // Tap models: Buds 4, Buds 3, Nord Buds, Enco Free4
                gesturePicker("Single-tap", AppModel.singleTap, cat: 1, gid: 1, def: 0x01)
                gesturePicker("Double-tap", AppModel.doubleTap, cat: 1, gid: 2, def: 0x06)
                gesturePicker("Triple-tap", AppModel.tripleTap, cat: 1, gid: 3, def: m.gestureSide == 1 ? 0x03 : 0x05)
                gesturePicker("Slide", AppModel.slide, cat: 1, gid: 4, def: 0x08)
                gesturePicker("Touch & hold", AppModel.touchHold, cat: 1, gid: 5, def: 0x07)
                Divider()
                Text(tr("During a call")).font(.system(size: 11)).foregroundColor(.textLo)
                gesturePicker("Double-tap", AppModel.callDouble, cat: 6, gid: 2, def: 0x1D)
                gesturePicker("Touch & hold", AppModel.callHold, cat: 6, gid: 6, def: 0x1C)
            }
        }
    }

    // MARK: Connection popup themes & HeyMelody Opening Animations
    private var popupCard: some View {
        Card(title: tr("Connection popup"), collapseKey: "popup") {
            Toggle(tr("Connect popup"), isOn: $m.showPopup)
            Toggle(tr("Show battery"), isOn: $m.popupShowBattery)
            Toggle(tr("Earbud action HUD"), isOn: $m.earbudHUD)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 8)], spacing: 8) {
                ForEach(PopupTheme.allCases) { t in themeTile(t) }
            }
            if m.popupTheme == .custom || (m.carouselOn && m.carouselThemes.contains("custom")) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button(tr("Choose image, video or HeyMelody .zip…")) { m.chooseMedia() }
                        Spacer()
                        if m.customVideoMode == .standard {
                            Text(tr("Blur")).font(.system(size: 11)).foregroundColor(.textLo)
                            Slider(value: $m.customBlur, in: 0...30).frame(width: 90)
                        }
                    }
                    HStack(spacing: 8) {
                        Text(tr("Video shader")).font(.system(size: 11)).foregroundColor(.textLo)
                        Picker("", selection: $m.customVideoMode) {
                            ForEach(VideoRenderMode.allCases) { Text($0.label).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.segmented)
                    }
                }
            }
            Toggle(tr("Theme carousel"), isOn: $m.carouselOn)
            if m.carouselOn {
                HStack {
                    Text(tr("Rotation")).font(.system(size: 11)).foregroundColor(.textLo)
                    Picker("", selection: $m.carouselFreq) {
                        Text(tr("Every connection")).tag("connection")
                        Text(tr("Every day")).tag("day")
                        Text(tr("Every week")).tag("week")
                    }
                    .labelsHidden()
                }
                if m.carouselThemes.count < 2 {
                    Text(tr("Pick at least 2 themes for the carousel"))
                        .font(.system(size: 11)).foregroundColor(.autoOff)
                }
            }
            HStack(spacing: 6) {
                Menu(tr("Preview")) {
                    Button(tr("Case")) {
                        m.previewPopup(entries: [
                            Proto.BatteryEntry(name: "Left", percent: 90, charging: false),
                            Proto.BatteryEntry(name: "Right", percent: 90, charging: false),
                            Proto.BatteryEntry(name: "Case", percent: 75, charging: true)
                        ])
                    }
                    Button(tr("Left earbud")) {
                        m.previewPopup(entries: [Proto.BatteryEntry(name: "Left", percent: 85, charging: false)])
                    }
                    Button(tr("Right earbud")) {
                        m.previewPopup(entries: [Proto.BatteryEntry(name: "Right", percent: 85, charging: false)])
                    }
                    Button(tr("Both earbuds")) {
                        m.previewPopup(entries: [
                            Proto.BatteryEntry(name: "Left", percent: 85, charging: false),
                            Proto.BatteryEntry(name: "Right", percent: 85, charging: false)
                        ])
                    }
                }
                .fixedSize()
                Spacer()
                Button(tr("Theme store")) { openWindow(id: "store"); NSApp.activate(ignoringOtherApps: true) }
            }
        }
    }

    private func themeTile(_ t: PopupTheme) -> some View {
        let selected = m.carouselOn ? m.carouselThemes.contains(t.rawValue) : m.popupTheme == t
        let w: CGFloat = t == .phoneCard ? 332 : (t == .island ? 380 : (t == .heymelody ? 366 : 460))
        let h: CGFloat = t == .phoneCard ? 304 : (t == .heymelody ? 138 : 100)
        let scale: CGFloat = t == .phoneCard ? 0.185 : (t == .heymelody ? 0.31 : 0.28)
        return Button { m.tapTheme(t) } label: {
            VStack(spacing: 6) {
                ThemedConnectCard(style: m.popupStyle(t), title: m.title, entries: [
                    Proto.BatteryEntry(name: "Left", percent: 80, charging: false),
                    Proto.BatteryEntry(name: "Right", percent: 80, charging: false),
                    Proto.BatteryEntry(name: "Case", percent: 64, charging: true)],
                    animateOpening: false)
                    .frame(width: w, height: h)
                    .scaleEffect(scale)
                    .frame(width: 128, height: 60)
                    .clipped()
                Text(t.title).font(.system(size: 11, weight: .medium)).foregroundColor(.textHi)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.accent : Color.clear, lineWidth: 2))
        }
        .buttonStyle(ScaleButtonStyle())
    }
}
