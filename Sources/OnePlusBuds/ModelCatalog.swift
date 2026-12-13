import Foundation

enum EarbudFormFactor: String, Codable, Hashable {
    case tws, ows, neck
}

struct NoiseMaskOption: Hashable, Identifiable {
    let label: String
    let mask: UInt16
    var id: UInt16 { mask }
    init(_ label: String, _ mask: UInt16) { self.label = label; self.mask = mask }
}

struct NoiseProfile: Hashable {
    let ancSend: UInt16
    let offSend: UInt16
    let offReply: UInt16
    let transSend: UInt16
    let transReply: UInt16
    let adaptiveMask: UInt16
    let vocalTransMask: UInt16
    let levels: [NoiseMaskOption]
    let adaptiveScopes: [NoiseMaskOption]
    let isLegacy: Bool

    var isSupported: Bool { ancSend != 0 || transSend != 0 || adaptiveMask != 0 }
    var hasAnc: Bool { ancSend != 0 }
    var hasOff: Bool { offSend != 0 }
    var hasTransparency: Bool { transSend != 0 }
    var hasAdaptive: Bool { adaptiveMask != 0 }
    var hasAdaptiveScopes: Bool { !adaptiveScopes.isEmpty }
    var hasVocalTransparency: Bool { vocalTransMask != 0 }
}

struct EarbudProfile: Hashable, Identifiable {
    let id: String              // 6-hex HeyMelody Product ID (e.g. "067814" = Buds Pro 4)
    let name: String
    let aliases: [String]
    let brand: String
    let formFactor: EarbudFormFactor
    let uuid: String
    let noise: NoiseProfile
    let eqPresets: [ActionItem]
    let customEqBands: [Int]    // Empty if unsupported; 6 bands or 10 bands (Buds Pro 4 / Enco X4 / Nord 4)
    let spatialTypes: [UInt8]   // [] = none, [0,1] = Off/Fixed, [0,1,2] = Off/Fixed/Head-tracking
    let supportsBassWave: Bool
    let supportsGameMode: Bool
    let supportsWearDetection: Bool
    let supportsHiResAudio: Bool
    let multiConnectLevel: Int  // 0 = none, 1 = toggle only, 2 = full paired device manager (0x0112/0x0429)
    let supportsGoldenSound: Bool
    let supportsPersonalAnc: Bool
    let supportsAutoVolume: Bool
    let supportsPromptVolume: Bool
    let supportsFindEarbuds: Bool
    let supportsZenMode: Bool
    let supportsPinch: Bool
    let supportsGestures: Bool
    // Flagship features (OnePlus Buds Pro 4 / OPPO Enco X4)
    let supportsSpeechPerception: Bool
    let supportsHeadMotion: Bool
    let supportsSleepDetection: Bool
    let supportsVoiceCommand: Bool
    let supportsSwiftPair: Bool
    let supportsGmnVoiceAssist: Bool

    var supportsCustomEq: Bool { !customEqBands.isEmpty }
    var supportsSpatialAudio: Bool { spatialTypes.count >= 2 }
    var supportsHeadTracking: Bool { spatialTypes.contains(2) }
    var supportsDualConnection: Bool { multiConnectLevel >= 1 }
    var supportsMultiConnectManager: Bool { multiConnectLevel >= 2 }
    var isPro3: Bool { id == "064014" }
    var isPro4: Bool { id == "067814" }
    var isRealme: Bool { brand.lowercased() == "realme" || brand.lowercased() == "dizo" }
    /// Models whose firmware supports Golden Sound ear-canal scanning (0x040D 04).
    var supportsHearingScan: Bool { supportsGoldenSound && !isRealme }
    /// realme models with 3-band Dynamic Sound (0x012C / 0x041B with band byte).
    var supportsDynamicSound3Band: Bool {
        ["063C12", "066452", "064C12", "063012", "061C12", "066C12", "051412"].contains(id.uppercased())
    }
    var supportsWindNoise: Bool {
        ["064C12", "063C12", "066452", "066C12", "063012", "050812"].contains(id.uppercased())
    }
    var supportsFallDetection: Bool {
        // Only open-ear clip models (OPPO Enco Clip2, OnePlus Buds Clip) implement switch 0x16 fall detection
        ["06E010", "06E410"].contains(id.uppercased())
    }

    var hasSmartFeatures: Bool {
        supportsGameMode || supportsHiResAudio || supportsWearDetection || supportsGoldenSound
            || supportsPersonalAnc || supportsAutoVolume || supportsPromptVolume || supportsFindEarbuds
            || supportsZenMode || supportsSpeechPerception || supportsHeadMotion
            || supportsSleepDetection || supportsVoiceCommand || supportsSwiftPair
    }

    var hasPro4Extras: Bool {
        supportsSpeechPerception || supportsHeadMotion || supportsSleepDetection
            || supportsVoiceCommand || supportsZenMode || supportsSwiftPair
    }

    /// Feature switch IDs to batch-query on connect (cmd 0x010D, matching HeyMelody PollCommandManager).
    var switchIdsToQuery: [UInt8] {
        var ids: [UInt8] = [0x05]
        if supportsWearDetection    { ids.append(Proto.FeatureID.wearDetection) }
        if supportsGameMode         { ids.append(Proto.FeatureID.gameMode) }
        if supportsGoldenSound      { ids.append(Proto.FeatureID.goldenSound) }
        if supportsPersonalAnc      { ids.append(Proto.FeatureID.personalAnc) }
        if supportsZenMode          { ids.append(Proto.FeatureID.zenMode) }
        if supportsDualConnection   { ids.append(Proto.FeatureID.dualConnection) }
        if supportsHiResAudio       { ids.append(Proto.FeatureID.hiResAudio) }
        if supportsVoiceCommand     { ids.append(Proto.FeatureID.voiceCommand) }
        if supportsSpatialAudio     { ids.append(Proto.FeatureID.spatialSwitch) }
        if supportsAutoVolume       { ids.append(Proto.FeatureID.autoVolume) }
        if supportsBassWave         { ids.append(Proto.FeatureID.bassWave) }
        if supportsSpeechPerception { ids.append(Proto.FeatureID.speechPerception) }
        if supportsSwiftPair        { ids.append(Proto.FeatureID.swiftPair) }
        if supportsSleepDetection   { ids.append(Proto.FeatureID.sleepDetection) }
        if supportsHeadMotion       { ids.append(Proto.FeatureID.headMotion) }
        if supportsGmnVoiceAssist   { ids.append(Proto.FeatureID.gmnVoiceAssist) }
        if supportsFallDetection    { ids.append(Proto.FeatureID.lostReminder) }
        if supportsWindNoise        { ids.append(Proto.FeatureID.windNoise) }
        if isRealme                 { ids.append(Proto.FeatureID.vocalEnhance) }
        return ids
    }
}

/// Complete 85-model catalog generated from HeyMelody 17.6.5 compatibility whitelist.
enum ModelCatalog {
    static let all: [EarbudProfile] = [
        EarbudProfile(
            id: "06EC10", name: "OPPO Enco X4", aliases: ["OPPO Enco Bohr"], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0800, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [NoiseMaskOption("Less noise", 0x1000), NoiseMaskOption("Standard", 0x2000), NoiseMaskOption("More noise", 0x4000)], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Dynaudio Original"), ActionItem(id: 0x07, label: "Dynaudio Hi-Res"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Crisp Highs"), ActionItem(id: 0x03, label: "Thundering Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1, 2],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: true, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: true, supportsHeadMotion: true, supportsSleepDetection: true,
            supportsVoiceCommand: true, supportsSwiftPair: true, supportsGmnVoiceAssist: true
        ),
        EarbudProfile(
            id: "067410", name: "OPPO Enco X3", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0200, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x01, label: "Hi-Res Detail"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Thundering Bass"), ActionItem(id: 0x07, label: "Dynaudio")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1, 2],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063C10", name: "OPPO Enco X2", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0200, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x03, label: "Joe Hisaishi"), ActionItem(id: 0x00, label: "Dynaudio Original"), ActionItem(id: 0x01, label: "Dynaudio Simple"), ActionItem(id: 0x02, label: "Dynaudio Punchy")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: true, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061410", name: "OPPO Enco X", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Low", 0x0004)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Default"), ActionItem(id: 0x01, label: "Dynaudio Simple"), ActionItem(id: 0x02, label: "Dynaudio Warm")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 0, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06E010", name: "OPPO Enco Clip2", aliases: ["OPPO Enco Nobel"], brand: "oppo", formFactor: .ows, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x03, label: "Vibrant"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x04, label: "Dynaudio")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: true, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06B810", name: "OPPO Enco Clip", aliases: [], brand: "oppo", formFactor: .ows, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Default"), ActionItem(id: 0x01, label: "Vibrant"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06BC10", name: "OPPO Enco X3s", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0800, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x01, label: "Clear Vocals"), ActionItem(id: 0x02, label: "Thundering Bass"), ActionItem(id: 0x03, label: "Dynaudio")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066810", name: "OPPO Enco X3i", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "068C10", name: "OPPO Enco Free4", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0800, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x01, label: "Clear Vocals"), ActionItem(id: 0x02, label: "Thundering Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06C010", name: "OPPO Enco Free4（丹拿版）", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0800, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x01, label: "Clear Vocals"), ActionItem(id: 0x02, label: "Thundering Bass"), ActionItem(id: 0x03, label: "Dynaudio")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066010", name: "OPPO Enco Free3", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Natural Inspiration")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062010", name: "OPPO Enco Free2", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0008, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Classic"), ActionItem(id: 0x01, label: "Dynamic bass"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Bright & clear")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064010", name: "OPPO Enco Free2i", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0008, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Classic"), ActionItem(id: 0x01, label: "Dynamic bass"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Bright & clear")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "060410", name: "OPPO Enco Free", aliases: [], brand: "oppo", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06C410", name: "OPPO Enco Air5 Pro", aliases: ["OPPO Enco Einstein 1", "OPPO Enco Einstein 3"], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Thundering Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06C810", name: "OPPO Enco Air5s", aliases: ["OPPO Enco Laplace 1", "OPPO Enco Laplace 2"], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Thundering Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06E810", name: "OPPO Enco Air5s（星光版）", aliases: ["OPPO Enco Laplace 3"], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Thundering Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06D810", name: "OPPO Enco Air5", aliases: ["OPPO Enco ohm DO", "OPPO Enco ohm EX", "OPPO Enco ohm"], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x01, label: "Clear Vocals"), ActionItem(id: 0x02, label: "Thundering Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "067C10", name: "OPPO Enco Air4 Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06F010", name: "OPPO Enco Air4s", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06B050", name: "OPPO Enco Air4（新声版）", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bass boost"), ActionItem(id: 0x01, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "069010", name: "OPPO Enco Air4", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065C10", name: "OPPO Enco Air3 Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Natural Inspiration")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064C10", name: "OPPO Enco Air3", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "067010", name: "OPPO Enco Air3i", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "067810", name: "OPPO Enco Air3s", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063810", name: "OPPO Enco Air2 Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0008, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066C10", name: "OPPO Enco Air2（新声版）", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063410", name: "OPPO Enco Air2", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "069850", name: "OPPO Enco Air4i", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bass boost"), ActionItem(id: 0x01, label: "Clear Vocals")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "068810", name: "OPPO Enco Air 3i", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064410", name: "OPPO Enco Air2i", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061810", name: "OPPO Enco Air", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062810", name: "OPPO Enco Air Lite", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06B450", name: "OPPO Enco R5", aliases: ["OPPO Enco xiapu OF"], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bass boost"), ActionItem(id: 0x01, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06AC50", name: "OPPO Enco R4", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bass boost"), ActionItem(id: 0x01, label: "Clear Vocals")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "069C10", name: "OPPO Enco R3 Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Galactic Monologue"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "068410", name: "OPPO Enco R3", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Reno Galaxy"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065010", name: "OPPO Enco R Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0008, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Reno Dawn"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065810", name: "OPPO Enco R2", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Reno Sunrise"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063010", name: "OPPO Enco R", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Gentle")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "060C10", name: "OPPO Enco W51", aliases: [], brand: "oppo", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "060810", name: "OPPO Enco W31", aliases: [], brand: "oppo", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: false,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061C10", name: "OPPO Enco Play", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06F450", name: "OPPO Enco Buds3s", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Pure Sound"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Thundering Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06A010", name: "OPPO Enco Buds3 Pro+", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06A850", name: "OPPO Enco Buds3 Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bass boost"), ActionItem(id: 0x01, label: "Clear Vocals")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "068010", name: "OPPO Enco Buds2 Pro", aliases: [], brand: "oppo", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Bass"), ActionItem(id: 0x01, label: "Bold")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06A450", name: "OPPO Enco Buds3", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bass boost"), ActionItem(id: 0x01, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064810", name: "OPPO Enco Buds2", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062410", name: "OPPO Enco Buds", aliases: [], brand: "oppo", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "050C10", name: "OPPO Enco M33", aliases: [], brand: "oppo", formFactor: .neck, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x02, label: "Bold"), ActionItem(id: 0x03, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass boost")], customEqBands: [], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "050410", name: "OPPO Enco M31", aliases: [], brand: "oppo", formFactor: .neck, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: false,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "067414", name: "OnePlus Flow Buds", aliases: ["OnePlus Nord Buds Laplace 4"], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "067814", name: "OnePlus Buds Pro 4", aliases: ["OnePlus Buds Bohr"], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0800, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [NoiseMaskOption("Less noise", 0x1000), NoiseMaskOption("Standard", 0x2000), NoiseMaskOption("More noise", 0x4000)], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x01, label: "Bold"), ActionItem(id: 0x02, label: "Serenade"), ActionItem(id: 0x03, label: "Bass"), ActionItem(id: 0x07, label: "Dynaudio")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1, 2],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: true, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: true, supportsHeadMotion: true, supportsSleepDetection: true,
            supportsVoiceCommand: true, supportsSwiftPair: true, supportsGmnVoiceAssist: true
        ),
        EarbudProfile(
            id: "064014", name: "OnePlus Buds Pro 3", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x01, label: "Bold"), ActionItem(id: 0x02, label: "Serenade"), ActionItem(id: 0x03, label: "Bass"), ActionItem(id: 0x07, label: "Dynaudio")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1, 2],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "06E410", name: "OnePlus Buds Clip", aliases: ["OnePlus Open Nobel"], brand: "OnePlus", formFactor: .ows, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Vibrant"), ActionItem(id: 0x02, label: "Serenade"), ActionItem(id: 0x04, label: "Dynaudio")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: true, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065C14", name: "OnePlus Open Buds", aliases: [], brand: "OnePlus", formFactor: .ows, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Default"), ActionItem(id: 0x01, label: "Vibrant"), ActionItem(id: 0x02, label: "Clear Vocals")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062014", name: "OnePlus Buds Pro 2", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Bold"), ActionItem(id: 0x02, label: "Serenade"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: true, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063414", name: "OnePlus Buds Pro 2R", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Bold"), ActionItem(id: 0x02, label: "Serenade"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: true, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063014", name: "OnePlus Buds Pro 2（轻享版）", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Bold"), ActionItem(id: 0x02, label: "Serenade"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: true, supportsPinch: true, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "060C14", name: "OnePlus Buds Pro", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0010, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Low", 0x0004), NoiseMaskOption("Auto", 0x0010)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Bold"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: true, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065414", name: "OnePlus Buds 4", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0800, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x01, label: "Clear Vocals"), ActionItem(id: 0x02, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063C14", name: "OnePlus Buds 3", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: true,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066414", name: "OnePlus Buds Ace 3", aliases: ["OnePlus Nord Buds Einstein 1"], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064C14", name: "OnePlus Buds Ace 2", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x03, label: "Balanced"), ActionItem(id: 0x04, label: "Clear Vocals"), ActionItem(id: 0x05, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061014", name: "OnePlus Buds Z2", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Low", 0x0004)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Bold"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "060814", name: "OnePlus Buds Z", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "068814", name: "OnePlus Buds Z", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062814", name: "OnePlus Buds Ace", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Bold"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066814", name: "OnePlus Nord Buds 4 Pro", aliases: ["OnePlus Nord Buds Einstein 2"], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "067014", name: "OnePlus Nord Buds 4", aliases: ["OnePlus Nord Buds ohm EX"], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x01, label: "Clear Vocals"), ActionItem(id: 0x02, label: "Bass")], customEqBands: [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: false,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: true, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064414", name: "OnePlus Nord Buds 3 Pro", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0002, offSend: 0x0001, offReply: 0x0008, transSend: 0x0004, transReply: 0x0100, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0010), NoiseMaskOption("Moderate", 0x0020), NoiseMaskOption("Low", 0x0040), NoiseMaskOption("Auto", 0x0080)], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x03, label: "Balanced"), ActionItem(id: 0x04, label: "Clear Vocals"), ActionItem(id: 0x05, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: true, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065014", name: "OnePlus Nord Buds 3", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x03, label: "Balanced"), ActionItem(id: 0x04, label: "Clear Vocals"), ActionItem(id: 0x05, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062414", name: "OnePlus Nord Buds 2", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Bold"), ActionItem(id: 0x03, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066054", name: "OnePlus Buds 3V", aliases: ["OnePlus Nord Curie DO"], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064814", name: "OnePlus Buds V", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Bass"), ActionItem(id: 0x01, label: "Bold")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061414", name: "OnePlus Buds N", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Bold"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065854", name: "OnePlus Nord Buds 3r", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: true, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "062C14", name: "OnePlus Nord Buds 2r", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Bass"), ActionItem(id: 0x01, label: "Bold")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061C14", name: "OnePlus Nord Buds CE", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "0000079A-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x01, label: "Bass"), ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Gentle")], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "060414", name: "OnePlus Buds", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "068414", name: "OnePlus Buds", aliases: [], brand: "OnePlus", formFactor: .tws, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [], customEqBands: [], spatialTypes: [],
            supportsBassWave: false, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "051014", name: "OnePlus Bullets Wireless Z3", aliases: [], brand: "OnePlus", formFactor: .neck, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0000, offSend: 0x0000, offReply: 0x0000, transSend: 0x0000, transReply: 0x0000, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x03, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass"), ActionItem(id: 0x02, label: "Bold")], customEqBands: [], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "050C14", name: "OnePlus BulletsWireless Z2 ANC", aliases: [], brand: "OnePlus", formFactor: .neck, uuid: "00001107-D102-11E1-9B23-00025B00A5A5",
            noise: NoiseProfile(ancSend: 0x0001, offSend: 0x0002, offReply: 0x0002, transSend: 0x0004, transReply: 0x0004, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: false),
            eqPresets: [ActionItem(id: 0x00, label: "Balanced"), ActionItem(id: 0x02, label: "Bold"), ActionItem(id: 0x03, label: "Clear Vocals"), ActionItem(id: 0x01, label: "Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: false, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 0, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        // MARK: realme & DIZO (same OPPO/HeyMelody RFCOMM protocol)
        EarbudProfile(
            id: "066C12", name: "realme Buds Air 8 Pro", aliases: ["realme Buds Air8 Pro"], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004), NoiseMaskOption("Auto", 0x0020)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "064C12", name: "realme Buds Air 7 Pro", aliases: ["realme Buds Air7 Pro"], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004), NoiseMaskOption("Auto", 0x0020)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063012", name: "realme Buds Air 6 Pro", aliases: ["realme Buds Air6 Pro"], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004), NoiseMaskOption("Auto", 0x0020)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "061C12", name: "realme Buds Air 5 Pro", aliases: ["realme Buds Air5 Pro"], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004), NoiseMaskOption("Auto", 0x0020)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: true, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: true, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "066452", name: "realme Buds T500 Pro", aliases: [], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004), NoiseMaskOption("Auto", 0x0020)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: true,
            multiConnectLevel: 2, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "063C12", name: "realme Buds T310", aliases: [], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 2, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: true, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "065452", name: "realme Buds T200", aliases: ["realme Buds T200x", "realme Buds T200 Lite", "realme Buds T300"], brand: "realme", formFactor: .tws, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: false,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        ),
        EarbudProfile(
            id: "051412", name: "realme Buds Wireless 5 ANC", aliases: ["realme Buds Wireless 3", "realme Buds Wireless 3 Neo"], brand: "realme", formFactor: .neck, uuid: "00001101-0000-1000-8000-00805F9B34FB",
            noise: NoiseProfile(ancSend: 0x0008, offSend: 0x0001, offReply: 0x0001, transSend: 0x0002, transReply: 0x0002, adaptiveMask: 0x0000, vocalTransMask: 0x0000, levels: [NoiseMaskOption("High", 0x0008), NoiseMaskOption("Moderate", 0x0010), NoiseMaskOption("Low", 0x0004)], adaptiveScopes: [], isLegacy: true),
            eqPresets: [ActionItem(id: 0x00, label: "Nature Balance"), ActionItem(id: 0x01, label: "Bass boost"), ActionItem(id: 0x02, label: "Clear Vocals"), ActionItem(id: 0x03, label: "Clear Bass")], customEqBands: [62, 250, 1000, 4000, 8000, 16000], spatialTypes: [0, 1],
            supportsBassWave: true, supportsGameMode: true, supportsWearDetection: false, supportsHiResAudio: true,
            multiConnectLevel: 1, supportsGoldenSound: false, supportsPersonalAnc: false, supportsAutoVolume: false,
            supportsPromptVolume: false, supportsFindEarbuds: false, supportsZenMode: false, supportsPinch: false, supportsGestures: true,
            supportsSpeechPerception: false, supportsHeadMotion: false, supportsSleepDetection: false,
            supportsVoiceCommand: false, supportsSwiftPair: false, supportsGmnVoiceAssist: false
        )
    ]

    static let byId: [String: EarbudProfile] = Dictionary(
        all.map { ($0.id.uppercased(), $0) },
        uniquingKeysWith: { first, _ in first }
    )

    static let defaultProfile: EarbudProfile = byId["065414"]! // OnePlus Buds 4 default fallback

    /// Normalize legacy 3-byte PID aliases (matches HeyMelody PollCommandManager.I).
    static func normalizeProductId(_ raw: Int) -> Int {
        switch raw {
        case 1048832, 1048833, 1048834: return 394260 // 060414
        case 1049088, 1049089, 1049090: return 395284 // 060814
        case 1081600, 1081601, 1081602: return 427028 // 068414
        case 1081856, 1081857, 1081858: return 428052 // 068814
        default: return raw
        }
    }

    static func formatProductId(_ raw: Int) -> String {
        String(format: "%06X", normalizeProductId(raw))
    }

    /// Resolve the best EarbudProfile from live hardware PID (exact) or Bluetooth name (fallback).
    static func resolve(productId: String?, deviceName: String?) -> EarbudProfile {
        if let pid = productId?.uppercased(), let exact = byId[pid] {
            return exact
        }
        guard let rawName = deviceName, !rawName.isEmpty else { return defaultProfile }
        let n = normalizeName(rawName)

        // Special colloquial aliases (exclude "Nord" so Nord Buds 3 Pro keeps its own Nord profile)
        if !n.contains("nord") {
            if n.contains("buds 4 pro") || n.contains("buds pro 4") || n.contains("buds bohr") {
                if let p = byId["067814"] { return p }
            }
            if n.contains("buds 3 pro") || n.contains("buds pro 3") {
                if let p = byId["064014"] { return p }
            }
            if n.contains("buds 2 pro") || n.contains("buds pro 2r") {
                if n.contains("2r"), let p = byId["063414"] { return p }
                if let p = byId["062014"] { return p }
            }
        }

        // Exact match on official name or alias first
        for m in all {
            if normalizeName(m.name) == n { return m }
            if m.aliases.contains(where: { normalizeName($0) == n }) { return m }
        }

        // Longest substring match (so "OnePlus Nord Buds 4 Pro" matches before "OnePlus Nord Buds 4")
        var best: EarbudProfile? = nil
        var bestLen = 0
        for m in all {
            let candidates = [m.name] + m.aliases
            for c in candidates {
                let cn = normalizeName(c)
                if cn.count >= 5 && (n.contains(cn) || cn.contains(n)) && cn.count > bestLen {
                    best = m
                    bestLen = cn.count
                }
            }
        }
        return best ?? defaultProfile
    }

    static func isSupportedName(_ name: String) -> Bool {
        let n = normalizeName(name)
        if n.contains("oneplus") && (n.contains("buds") || n.contains("bullets")) { return true }
        if n.contains("nord buds") || n.contains("flow buds") || n.contains("open buds") { return true }
        if n.contains("oppo") && n.contains("enco") { return true }
        if n.hasPrefix("enco ") { return true }
        if n.contains("realme") && (n.contains("buds") || n.contains("techlife")) { return true }
        if n.contains("dizo") && (n.contains("buds") || n.contains("gopods") || n.contains("wireless")) { return true }
        return all.contains { m in
            let mn = normalizeName(m.name)
            return n == mn || m.aliases.contains(where: { normalizeName($0) == n })
        }
    }

    private static func normalizeName(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: "™", with: "")
            .replacingOccurrences(of: "®", with: "")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
