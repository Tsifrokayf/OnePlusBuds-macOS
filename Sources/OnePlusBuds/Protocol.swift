import Foundation

/// Packet builders / decoders for the OnePlus Buds / OPPO Enco RFCOMM protocol
/// (verified against HeyMelody 17.6.5 protocol definitions & live Buds 4 / Pro 3 captures).
enum Proto {
    static let channel: UInt8 = 15

    static func isSupportedName(_ name: String) -> Bool {
        ModelCatalog.isSupportedName(name)
    }

    /// Models where the fixed channel 15 is known to work directly if SDP has no cached record yet.
    /// Excludes Nord models (e.g. Nord Buds 4 Pro advertises RFCOMM channel 7 via SDP).
    static func usesFixedChannel(_ name: String) -> Bool {
        let n = name.lowercased()
        if n.contains("nord") { return false }
        return n.contains("buds 4") || n.contains("buds pro 4") || n.contains("buds 4 pro")
            || n.contains("3 pro") || n.contains("pro 3") || n.contains("buds bohr")
    }

    /// Fallback RFCOMM channels probed automatically if SDP yields no working HeyMelody service.
    static let fallbackChannels: [UInt8] = [15, 7, 16, 14, 6, 8, 9, 10, 12, 13]

    /// Service UUIDs the mobile app uses for models (looked up via SDP for the RFCOMM channel).
    static let serviceUUIDs = [
        "0000079A-D102-11E1-9B23-00025B00A5A5", "0100079A-D102-11E1-9B23-00025B00A5A5",
        "0200079A-D102-11E1-9B23-00025B00A5A5", "0000079C-D102-11E1-9B23-00025B00A5A5",
        "0100079C-D102-11E1-9B23-00025B00A5A5", "00001107-D102-11E1-9B23-00025B00A5A5",
        "5ce76944-230f-4694-bad6-a24d3038665c", "00001101-0000-1000-8000-00805F9B34FB"
    ]

    // MARK: Feature Switch IDs (cmd 0x010D GET / 0x0403 SET — from HeyMelody PollCommandManager)
    enum FeatureID {
        static let wearDetection: UInt8    = 0x04 // 4  In-ear detection
        static let gameMode: UInt8         = 0x06 // 6  Low-latency Game Mode
        static let vocalEnhance: UInt8     = 0x09 // 9  Vocal enhancement
        static let goldenSound: UInt8      = 0x0B // 11 Golden Sound / Hearing enhancement
        static let personalAnc: UInt8      = 0x0C // 12 Personalized noise cancellation
        static let doubleTapCamera: UInt8  = 0x0D // 13 Double-tap camera shutter
        static let zenMode: UInt8          = 0x0F // 15 Zen Mode Air
        static let dualConnection: UInt8   = 0x11 // 17 Dual connection (multipoint)
        static let lostReminder: UInt8     = 0x16 // 22 Earbud fall / lost detection
        static let hiResAudio: UInt8       = 0x18 // 24 Hi-Res Audio / LHDC
        static let voiceCommand: UInt8     = 0x19 // 25 Voice commands (Buds Pro 4)
        static let windNoise: UInt8        = 0x1A // 26 Wind noise reduction (realme)
        static let spatialSwitch: UInt8    = 0x1B // 27 Spatial audio switch
        static let autoVolume: UInt8       = 0x1C // 28 Auto volume / adaptive volume control
        static let bassWave: UInt8         = 0x1D // 29 BassWave™ / Dynamic sound
        static let gameSoundSwitch: UInt8  = 0x27 // 39 Game sound effects switch
        static let gameModeMain: UInt8     = 0x28 // 40 Game mode main switch (models with 0x0423)
        static let speechPerception: UInt8 = 0x32 // 50 Conversation awareness / Speak-to-chat (Buds Pro 4)
        static let virtualBass: UInt8      = 0x36 // 54 Virtual bass (realme Buds Clip)
        static let swiftPair: UInt8        = 0x37 // 55 Swift Pair (Buds Pro 4 / Nord Buds 4)
        static let sleepDetection: UInt8   = 0x3A // 58 Sleep detection (Buds Pro 4)
        static let headMotion: UInt8       = 0x3B // 59 Head motion control (Buds Pro 4)
        static let gmnVoiceAssist: UInt8   = 0x3D // 61 AI / Gemini voice assist (Buds Pro 4)

        static func name(_ id: UInt8) -> String {
            switch id {
            case wearDetection:    return "In-ear detection"
            case gameMode, gameModeMain: return "Game Mode"
            case vocalEnhance:     return "Vocal enhance"
            case goldenSound:      return "Golden Sound"
            case personalAnc:      return "Personalized ANC"
            case doubleTapCamera:  return "Camera control"
            case zenMode:          return "Zen Mode Air"
            case dualConnection:   return "Dual connection"
            case lostReminder:     return "Fall detection"
            case hiResAudio:       return "Hi-Res Audio"
            case voiceCommand:     return "Voice commands"
            case windNoise:        return "Wind noise reduction"
            case spatialSwitch:    return "Spatial Audio"
            case autoVolume:       return "Auto volume"
            case bassWave:         return "BassWave"
            case gameSoundSwitch:  return "Game sound effects"
            case speechPerception: return "Conversation awareness"
            case virtualBass:      return "Virtual bass"
            case swiftPair:        return "Swift Pair"
            case sleepDetection:   return "Sleep detection"
            case headMotion:       return "Head motion"
            case gmnVoiceAssist:   return "AI Voice Assistant"
            default:               return String(format: "Switch 0x%02X", id)
            }
        }
    }

    // MARK: Generic AA-frame builder (with LEB128 body length for >=128-byte packets)
    /// Frame format: [0xAA][bodyLen (LEB128)][0x00][0x00][cmdLo][cmdHi][seq][plenLo][plenHi][payload...]
    static func build(cmd: UInt16, payload: [UInt8] = [], seq: UInt8 = 0) -> [UInt8] {
        let plen = payload.count
        var body: [UInt8] = [
            0x00, 0x00,
            UInt8(cmd & 0xFF), UInt8((cmd >> 8) & 0xFF),
            seq,
            UInt8(plen & 0xFF), UInt8((plen >> 8) & 0xFF)
        ]
        body += payload
        var header: [UInt8] = [0xAA]
        var len = body.count
        repeat {
            var b = UInt8(len & 0x7F)
            len >>= 7
            if len != 0 { b |= 0x80 }
            header.append(b)
        } while len != 0
        return header + body
    }

    // MARK: Fixed handshake & query packets
    static let hello: [UInt8]       = [0xAA, 0x07, 0x00, 0x00, 0x00, 0x01, 0x23, 0x00, 0x00, 0x12]
    static let register: [UInt8]    = [0xAA, 0x0C, 0x00, 0x00, 0x00, 0x85, 0x41, 0x05, 0x00, 0x00, 0xB5, 0x50, 0xA0, 0x69]

    static let getProductId: [UInt8]       = build(cmd: 0x0103) // 259 -> reply 03 81
    static let getCapabilities: [UInt8]    = build(cmd: 0x0100) // 256 -> reply 00 81 (HeyMelody PollCommandManager.w & BlueCaster)
    static let getFirmwareVersion: [UInt8] = build(cmd: 0x0105) // 261 -> reply 05 81
    static let battery: [UInt8]            = [0xAA, 0x07, 0x00, 0x00, 0x06, 0x01, 0x25, 0x00, 0x00]
    static let getGestures: [UInt8]        = build(cmd: 0x0108) // 264 -> reply 08 81
    static let getWear: [UInt8]            = build(cmd: 0x0109) // 265 -> reply 09 81
    static let getAncNow: [UInt8]          = build(cmd: 0x010C, payload: [0x01, 0x01])
    static let getAncAuto: [UInt8]         = build(cmd: 0x010C, payload: [0x04, 0x01])
    static let getBwSwitch: [UInt8]        = getFeatureSwitches([FeatureID.bassWave])
    static let getEq: [UInt8]              = build(cmd: 0x010F) // 271 -> reply 0F 81
    static let getMultiConnect: [UInt8]    = build(cmd: 0x0112) // 274 -> reply 12 81
    static let getHighAudioCodec: [UInt8]  = build(cmd: 0x0114) // 276 -> reply 14 81
    static let getCustomEq: [UInt8]        = build(cmd: 0x0122) // 290 -> reply 22 81
    static let getBwValue: [UInt8]         = build(cmd: 0x0124) // 292 -> reply 24 81
    static let getSpatialAudio: [UInt8]    = build(cmd: 0x012A) // 298 -> reply 2A 81
    static let getPromptVolume: [UInt8]    = build(cmd: 0x0130) // 304 -> reply 30 81
    static let getHeadMotionType: [UInt8]  = build(cmd: 0x0134) // 308 -> reply 34 81

    // MARK: Builders
    static func getFeatureSwitches(_ ids: [UInt8]) -> [UInt8] {
        guard !ids.isEmpty else { return getBwSwitch }
        return build(cmd: 0x010D, payload: [UInt8(ids.count)] + ids)
    }

    /// mode: 0x02 = ANC on, 0x01 = off, 0x04 = transparency (standard 1-byte mask)
    static func anc(_ mode: UInt8) -> [UInt8] {
        [0xAA, 0x0A, 0x00, 0x00, 0x04, 0x04, 0x42, 0x03, 0x00, 0x01, 0x01, mode]
    }

    /// 16-bit noise mask (matches HeyMelody NoiseReductionInfo.getData()).
    static func ancMask(_ mask: UInt16) -> [UInt8] {
        if mask <= 0x00FF && (mask == 0x01 || mask == 0x02 || mask == 0x04 || mask == 0x08) {
            return anc(UInt8(mask & 0xFF))
        }
        return [0xAA, 0x0B, 0x00, 0x00, 0x04, 0x04, 0x42, 0x04, 0x00, 0x01, 0x01, UInt8(mask & 0xFF), UInt8(mask >> 8)]
    }

    /// hi: 0x10 High, 0x20 Moderate, 0x40 Low, 0x80 Auto
    static func ancLevel(_ hi: UInt8) -> [UInt8] { ancMask(UInt16(hi)) }
    static func ancAdaptive() -> [UInt8] { ancMask(0x0800) }
    /// Buds Pro 4 / Enco X4 Adaptive Scope: 0x1000 Less noise, 0x2000 Standard, 0x4000 More noise
    static func ancAdaptiveScope(_ mask: UInt16) -> [UInt8] { ancMask(mask) }

    static func eq(_ preset: UInt8) -> [UInt8] {
        build(cmd: 0x0406, payload: [preset])
    }

    static func bassWave(_ value: Int) -> [UInt8] {
        let v = max(-5, min(5, value))
        return build(cmd: 0x041B, payload: [0xFB, 0x05, UInt8(bitPattern: Int8(v))])
    }

    static func featureSwitch(_ feature: UInt8, on: Bool) -> [UInt8] {
        build(cmd: 0x0403, payload: [feature, on ? 1 : 0])
    }

    /// Proven Buds 4 tap gesture command (0x0408).
    static func setGesture(side: UInt8, category: UInt8, gesture: UInt8, action: UInt8) -> [UInt8] {
        build(cmd: 0x0408, payload: [side, category, gesture, action])
    }

    /// Standard HeyMelody KeyFunctionInfo setter (cmd 1025 = 0x0401, used for Pinch & HeyMelody models).
    static func setKeyFunction(side: UInt8, category: UInt8, gesture: UInt8, action: UInt8) -> [UInt8] {
        let effectiveSide: UInt8 = category == 6 ? 4 : side
        return build(cmd: 0x0401, payload: [0x01, effectiveSide, category, gesture, action])
    }

    /// High-res codec selection (cmd 1050 = 0x041A): [codecType, hiResOpened, allCapability].
    /// Verified from HeyMelody HeadsetCoreService.V0 and BlueCaster vendor::oppo ([8, 1, 0] = LHDC Hi-Res).
    static func setHighAudioCodec(codecType: UInt8 = 8, hiRes: Bool = true, allCapability: UInt8 = 0) -> [UInt8] {
        build(cmd: 0x041A, payload: [codecType, hiRes ? 1 : 0, allCapability])
    }

    /// Spatial Audio mode (cmd 1058 = 0x0422): 0 = Off, 1 = Fixed, 2 = Head-tracking.
    static func setSpatialAudio(_ mode: UInt8) -> [UInt8] {
        build(cmd: 0x0422, payload: [mode])
    }

    /// Prompt / notification tone volume (cmd 1063 = 0x0427): 1...10 (10%...100%).
    static func setPromptVolume(_ level: Int) -> [UInt8] {
        let clamped = UInt8(max(1, min(10, level)))
        return build(cmd: 0x0427, payload: [clamped])
    }

    /// Buds Pro 4 Head Motion call mapping (cmd 1073 = 0x0431): 0 = Nod answer / Shake reject, 1 = Shake answer / Nod reject.
    static func setHeadMotionType(_ type: Int) -> [UInt8] {
        build(cmd: 0x0431, payload: [UInt8(type == 1 ? 1 : 0)])
    }

    /// Find My Earbuds ring mode (cmd 1024 = 0x0400): true = start ringing, false = stop.
    static func setFindMode(on: Bool) -> [UInt8] {
        build(cmd: 0x0400, payload: [on ? 1 : 0])
    }

    /// Multi-connect handheld device op (cmd 1065 = 0x0429): op 1 = connect, 2 = disconnect, 3 = unpair.
    static func setMultiConnectOp(_ op: UInt8, mac: String) -> [UInt8]? {
        let parts = mac.replacingOccurrences(of: "-", with: ":").split(separator: ":")
        guard parts.count == 6 else { return nil }
        var bytes: [UInt8] = [op]
        for p in parts {
            guard let b = UInt8(p, radix: 16) else { return nil }
            bytes.append(b)
        }
        return build(cmd: 0x0429, payload: bytes)
    }

    static let eqBands: [Int] = [62, 250, 1000, 4000, 8000, 16000]
    static let eqBands10: [Int] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

    /// op: 1 = create/save, 2 = select, 3 = delete. Supports both 6-band and 10-band (Buds Pro 4 / Enco X4 / Nord 4)!
    static func customEq(name: String, db: [Int], bands: [Int] = eqBands, op: UInt8 = 1, eqId: UInt8 = 0) -> [UInt8] {
        let activeBands = bands.isEmpty ? eqBands : bands
        let nameB = Array(name.utf8.prefix(24))
        var pl: [UInt8] = [op, 0xFA /* -6 */, 6, eqId, UInt8(nameB.count)]
        pl += nameB
        pl.append(UInt8(activeBands.count))
        for i in 0..<activeBands.count {
            let f = activeBands[i]
            pl.append(UInt8(f & 0xFF))
            pl.append(UInt8((f >> 8) & 0xFF))
            let g = max(-6, min(6, i < db.count ? db[i] : 0))
            pl.append(UInt8(bitPattern: Int8(g)))
        }
        return build(cmd: 0x0418, payload: pl)
    }

    // MARK: Helpers
    static func hex(_ d: [UInt8]) -> String { d.map { String(format: "%02X", $0) }.joined(separator: " ") }

    static func indexOf(_ hay: [UInt8], _ needle: [UInt8]) -> Int {
        if needle.isEmpty || hay.count < needle.count { return -1 }
        var i = 0
        while i + needle.count <= hay.count {
            var ok = true
            for j in 0..<needle.count where hay[i + j] != needle[j] { ok = false; break }
            if ok { return i }
            i += 1
        }
        return -1
    }

    static func hasMarker(_ d: [UInt8], _ a: UInt8, _ b: UInt8) -> Bool { indexOf(d, [a, b]) >= 0 }

    /// Extracts payload bytes AFTER the status byte (requiring status == 0) for a 0x81XX GET reply.
    static func extractReply(_ d: [UInt8], cmdLo: UInt8) -> [UInt8]? {
        let i = indexOf(d, [cmdLo, 0x81])
        guard i >= 0, i + 6 <= d.count else { return nil }
        let plen = Int(d[i + 3]) | (Int(d[i + 4]) << 8)
        guard plen >= 1 else { return nil }
        let statusIdx = i + 5
        guard statusIdx < d.count, d[statusIdx] == 0 else { return nil }
        let dataStart = statusIdx + 1
        let dataEnd = min(statusIdx + plen, d.count)
        guard dataStart <= dataEnd else { return nil }
        return Array(d[dataStart..<dataEnd])
    }

    // MARK: Capability bitmask table (HeyMelody Protocol.java f28914a — 69 entries)
    private static let capabilityTable: [[UInt16]] = [
        [261], [262], [263], [264, 1025, 1046], [265], [1024], [1026], [1027],
        [268, 1028], [1029], [1030, 271], [1031], [], [1032], [1033], [],
        [], [276], [], [1038, 1037, 277, 278], [1039], [1040, 281], [517], [3840],
        [], [280, 1041], [282, 1042], [284, 1043], [], [274, 1035], [286, 287, 1045], [1037],
        [], [289, 1047], [290, 1048], [1049], [285, 1044], [291, 1050], [292, 1051], [293, 1052, 295, 1053, 1055],
        [1057, 35, 36, 34, 294, 297], [61185], [61186], [61187, 1054], [1056], [28], [], [1058, 298],
        [61188], [1059, 299], [], [1060], [61190], [], [], [1061, 302, 1062],
        [303], [1063, 304], [305, 1064], [1065, 306], [20], [1069, 307], [1070], [61191],
        [61192, 310, 1075], [61193], [1073, 308], [1074, 309, 1077], [279]
    ]

    // MARK: Packet annotation (for the log window)
    static func annotate(_ d: [UInt8], incoming: Bool) -> String {
        guard d.count >= 6 else { return "" }
        let cmdLo = d[4], cmdHi = d[5]
        let cmd16 = Int(cmdLo) | (Int(cmdHi) << 8)
        let last = d[d.count - 1]

        if !incoming {
            switch cmd16 {
            case 0x0100: return "Hello / Query Capabilities"
            case 0x8500: return "Register / Time Reply"
            case 0x850C: return "Reply Foreground Check"
            case 0x851C: return "Reply Host Capability"
            case 0x851D: return "Reply Phone Spatial"
            case 0x8204: return "Ack Push Event"
            case 0x0103: return "Query Product ID"
            case 0x0104: return "Query Upgrade Capability"
            case 0x0105: return "Query Firmware Version"
            case 0x0106: return "Query Battery"
            case 0x0108: return "Query Gestures"
            case 0x0109: return "Query Wear"
            case 0x010B: return "Query Color ID"
            case 0x010C: return (d.count >= 10 && d[9] == 0x02) ? "Query ANC Hold Cycle" : "Query ANC State"
            case 0x010D: return "Query Feature Switches"
            case 0x010F: return "Query EQ Preset"
            case 0x0112: return "Query Multi-Connect Devices"
            case 0x0114: return "Query Active Codec"
            case 0x0115: return "Query Golden Sound Active"
            case 0x0116: return "Query Golden Sound Filter"
            case 0x011A: return "Query Personalized ANC Stored"
            case 0x011E: return "Query Golden Sound Scan"
            case 0x011F: return "Query Golden Scan Filter"
            case 0x0122: return "Query Custom EQ"
            case 0x0123: return "Query Offered Codecs"
            case 0x0124: return "Query BassWave Value"
            case 0x012A: return "Query Spatial Audio"
            case 0x012B: return "Query Game Sound"
            case 0x012C: return "Query Dynamic Sound (3-band)"
            case 0x012F: return "Batch Query"
            case 0x0130: return "Query Prompt Volume"
            case 0x0132: return "Query Preferred Device"
            case 0x0133: return "Query Tap Sensitivity"
            case 0x0134: return "Query Head Motion Type"
            case 0x0200: return "Query Push Broadcast Codes"
            case 0x0201: return String(format: "Subscribe Push 0x%02X", last)
            case 0x0205: return "Subscribe Push Events (\(d.count >= 10 ? Int(d[9]) : 0))"
            case 0x0400: return "Find My Earbuds (\(last == 1 ? "ring" : "stop"))"
            case 0x0401 where d.count >= 5:
                return "Set KeyFunc (side \(d[d.count-4]), cat \(d[d.count-3]), gid \(d[d.count-2]) -> act \(last))"
            case 0x0403 where d.count >= 2:
                return "Set \(FeatureID.name(d[d.count-2]))=\(last == 1 ? "on" : "off")"
            case 0x0404: return (d.count >= 10 && d[9] == 0x02) ? "Set ANC Hold Cycle" : "Set ANC (cmd 0x0404)"
            case 0x0405: return "Fit Test (\(last == 1 ? "start" : "stop"))"
            case 0x0406: return "Set EQ preset \(last)"
            case 0x0408 where d.count >= 4:
                return "Set Gesture (side \(d[d.count-4]), cat \(d[d.count-3]), gid \(d[d.count-2]) -> act \(last))"
            case 0x040B: return "realme Device Action"
            case 0x040D: return "Golden Sound Control"
            case 0x040E: return "Golden Sound Tone / Commit"
            case 0x0411: return "Golden Sound Descriptor"
            case 0x0412: return "Personalized ANC (op=\(last))"
            case 0x0413: return "Dual Auto-Switch Sync"
            case 0x0415: return "Golden Sound Scan Commit"
            case 0x0418: return "Set Custom EQ"
            case 0x041A where d.count >= 12:
                return "Set High-Res Codec (type=\(d[9]), hiRes=\(d[10]))"
            case 0x041B: return "Set BassWave \(Int8(bitPattern: last))"
            case 0x0422: return "Set Spatial Audio (\(last == 0 ? "Off" : last == 1 ? "Fixed" : "Head-tracking"))"
            case 0x0423: return "Set Game Sound (\(d.count >= 10 ? Int(d[9]) : 0))"
            case 0x0427: return "Set Prompt Volume (\(Int(last) * 10)%)"
            case 0x0429 where d.count >= 10: return "Multi-Connect Op \(d[9])"
            case 0x042D: return "Set Tap Sensitivity (\(last))"
            case 0x0431: return "Set Head Motion Type (\(last == 0 ? "Nod=Answer" : "Shake=Answer"))"
            default: return String(format: "Cmd 0x%04X", cmd16)
            }
        }

        if cmdHi == 0x84 && d.count >= 10 {
            return String(format: "Ack for cmd 0x%02X (status=%d%@)", cmdLo, Int(d[9]), d[9] == 0 ? " OK" : " ERR")
        }
        if cmdHi == 0x82 && d.count >= 10 {
            if cmdLo == 0x00, let codes = decodeBroadcastCodes(d) {
                return "Reply Push Codes (\(codes.count): \(codes.map { String(format: "%02X", $0) }.joined(separator: " ")))"
            }
            return String(format: "Ack Push 0x%02X82 (status=%d)", cmdLo, Int(d[9]))
        }
        if cmdHi == 0x05 {
            switch cmdLo {
            case 0x00: return "Bud Request: Unix Time (0x0500)"
            case 0x03: return "Push Switches (\(decodeFeatureSwitches(d).count))"
            case 0x04: return "Push EQ Preset (\(decodeEqPreset(d).map(String.init) ?? "?"))"
            case 0x06: return "Push Custom EQ List"
            case 0x08: return "Push BassWave / Dynamic Sound"
            case 0x0C: return "Bud Request: Foreground App (0x050C)"
            case 0x10: return "Push Spatial Audio (\(decodeSpatialAudio(d).map(String.init) ?? "?"))"
            case 0x1C: return "Bud Request: Host Capability (0x051C)"
            case 0x1D: return "Bud Request: Phone Spatial (0x051D)"
            default:
                if let st = decodeStatus(d) { return "Change Notification: \(st)" }
                return String(format: "Change Notification (0x05%02X)", cmdLo)
            }
        }
        if cmdHi == 0x02 && cmdLo == 0x04 && d.count >= 10 {
            switch d[9] {
            case 0x01:
                if let b = decodeBattery(d) {
                    let s = b.map { "\($0.name):\($0.percent)%\($0.charging ? "⚡" : "")" }.joined(separator: " ")
                    return "Push Battery (\(s))"
                }
                return "Push Battery"
            case 0x02:
                if let w = decodeWear(d) {
                    return "Push Wear (L=\(w.leftState.map(String.init) ?? "-") R=\(w.rightState.map(String.init) ?? "-") C=\(w.caseState.map(String.init) ?? "-"))"
                }
                return "Push Wear State"
            case 0x03:
                if d.count >= 13 && d[10] == 0x02 { return "Push ANC Hold Cycle" }
                if d.count >= 14 && (Int(d[7]) | (Int(d[8]) << 8)) == 5 && d[10] == 0x01 {
                    let v = Int(d[12]) | (Int(d[13]) << 8)
                    return "Live ANC Mode: \(describeNoiseMask(v))"
                }
                if d.count >= 14 && (Int(d[7]) | (Int(d[8]) << 8)) == 5 && d[10] == 0x04 {
                    let v = Int(d[12]) | (Int(d[13]) << 8)
                    return "Live Auto Level: \(describeNoiseMask(v))"
                }
                return "Push ANC Event"
            case 0x04: return "Push Fit Test Result"
            case 0x05: return "Push Game Mode"
            case 0x06: return "Push Multi-Connect List"
            case 0x08: return "Push Golden Sound Status"
            case 0x0B: return "Push Personalized ANC Result"
            case 0x0E: return "Push Golden Ear Scan Data"
            case 0x0F: return "Push Public Event"
            case 0xF1:
                let side = d.count > 10 ? (d[10] == 1 ? "Left" : (d[10] == 2 ? "Right" : "")) : ""
                return "Gesture Event (\(side)): \(hex(Array(d[9...])))"
            case 0xF2: return "Push Ring/F2 (needs ack)"
            case 0xF4: return "Push AI/F4 (needs ack)"
            case 0xF5: return "Push Head Motion Type"
            default: return String(format: "Live Push 0x%02X", d[9])
            }
        }
        if cmdHi == 0x81 {
            switch cmdLo {
            case 0x00: return "Reply Capabilities (\(decodeCapabilities(d)?.count ?? 0) cmds)"
            case 0x03:
                if let pid = decodeProductId(d) { return "Reply Product ID (\(pid) · \(ModelCatalog.byId[pid]?.name ?? "Unknown"))" }
                return "Reply Product ID"
            case 0x04: return "Reply Upgrade Capability"
            case 0x05: return "Reply Firmware (\(decodeFirmwareVersion(d) ?? "?"))"
            case 0x06:
                if let b = decodeBattery(d) {
                    let s = b.map { "\($0.name):\($0.percent)%\($0.charging ? "⚡" : "")" }.joined(separator: " ")
                    return "Reply Battery (\(s))"
                }
                return "Reply Battery"
            case 0x08: return "Reply Gestures"
            case 0x09:
                if let w = decodeWear(d) {
                    return "Reply Wear (L=\(w.leftState.map(String.init) ?? "-") R=\(w.rightState.map(String.init) ?? "-") C=\(w.caseState.map(String.init) ?? "-"))"
                }
                return "Reply Wear"
            case 0x0B: return "Reply Color ID (\(decodeColorId(d).map(String.init) ?? "?"))"
            case 0x0C: return (d.count >= 11 && d[10] == 0x02) ? "Reply ANC Hold Cycle" : "Reply ANC State"
            case 0x0D: return "Reply Switch Status (\(decodeFeatureSwitches(d).count) switches)"
            case 0x0F: return "Reply EQ Preset (\(last))"
            case 0x12: return "Reply Multi-Connect (\(decodeMultiConnect(d)?.count ?? 0) devices)"
            case 0x14: return "Reply Active Codec (\(decodeCurrentCodec(d).map(codecName) ?? "?"))"
            case 0x15: return "Reply Golden Sound Active"
            case 0x16: return "Reply Golden Sound Filter"
            case 0x1A: return "Reply Personalized ANC Stored (\(decodePersonalAncStored(d).map { $0 ? "yes" : "no" } ?? "?"))"
            case 0x1E: return "Reply Golden Ear Scan"
            case 0x1F: return "Reply Golden Scan Filter"
            case 0x22: return "Reply Custom EQ"
            case 0x23: return "Reply Offered Codecs (\(decodeOfferedCodecs(d)?.map(codecName).joined(separator: ", ") ?? "?"))"
            case 0x24: return "Reply BassWave Value (\(Int8(bitPattern: last)))"
            case 0x2A: return "Reply Spatial Audio (\(decodeSpatialAudio(d).map(String.init) ?? "?"))"
            case 0x2B: return "Reply Game Sound"
            case 0x2C: return "Reply Dynamic Sound (3-band)"
            case 0x2F: return "Reply Batch (\(decodeBatchReplies(d).count) sub-replies)"
            case 0x30: return "Reply Prompt Volume (\(decodePromptVolume(d).map { "\($0 * 10)%" } ?? "?"))"
            case 0x32: return "Reply Preferred Device"
            case 0x33: return "Reply Tap Sensitivity (\(decodeTapSensitivity(d).map { "\($0.level)" } ?? "?"))"
            case 0x34: return "Reply Head Motion Type (\(decodeHeadMotionType(d).map(String.init) ?? "?"))"
            default: return String(format: "Reply 0x%02X81", cmdLo)
            }
        }
        if cmdHi == 0x25 && cmdLo == 0x81 { return "Reply Battery (0x8125)" }
        return String(format: "Packet 0x%04X", cmd16)
    }

    private static func describeNoiseMask(_ v: Int) -> String {
        switch v {
        case 0x0008: return "Off"
        case 0x0100: return "Transparency"
        case 0x0200: return "Vocal Transparency"
        case 0x0800: return "Adaptive"
        case 0x1000: return "Adaptive · Less noise"
        case 0x2000: return "Adaptive · Standard"
        case 0x4000: return "Adaptive · More noise"
        case 0x0010: return "ANC High"
        case 0x0020: return "ANC Moderate"
        case 0x0040: return "ANC Low"
        case 0x0080: return "ANC Auto"
        default: return String(format: "0x%04X", v)
        }
    }

    // MARK: Decoders
    static func decodeProductId(_ d: [UInt8]) -> String? {
        guard let data = extractReply(d, cmdLo: 0x03), data.count >= 3 else { return nil }
        let raw = Int(data[0]) | (Int(data[1]) << 8) | (Int(data[2]) << 16)
        return ModelCatalog.formatProductId(raw)
    }

    static func decodeCapabilities(_ d: [UInt8]) -> Set<UInt16>? {
        guard let data = extractReply(d, cmdLo: 0x00), !data.isEmpty else { return nil }
        var cmds = Set<UInt16>()
        let maxBits = min(data.count * 8, capabilityTable.count)
        for bit in 0..<maxBits {
            if (data[bit / 8] & (1 << (bit % 8))) != 0 {
                for cmd in capabilityTable[bit] { cmds.insert(cmd) }
            }
        }
        return cmds
    }

    static func decodeFirmwareVersion(_ d: [UInt8]) -> String? {
        guard let data = extractReply(d, cmdLo: 0x05), data.count >= 2 else { return nil }
        let raw = String(decoding: data[1...], as: UTF8.self)
        let parts = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        // HeyMelody CommandUtil.m triplets: (deviceType, versionType, versionString)
        // Collect all versionType == "2" (SW) entries in order -> e.g. "116.116.105" (L.R.Case).
        var swVersions: [String] = []
        var fallback: String? = nil
        var i = 0
        while i + 2 < parts.count {
            let vType = parts[i + 1]
            let ver = parts[i + 2]
            if !ver.isEmpty {
                if vType == "2" { swVersions.append(ver) }
                if fallback == nil { fallback = ver }
            }
            i += 3
        }
        if !swVersions.isEmpty { return swVersions.joined(separator: ".") }
        return fallback ?? (raw.isEmpty ? nil : raw)
    }

    static func decodeFeatureSwitches(_ d: [UInt8]) -> [UInt8: Bool] {
        // Handle both 0x810D reply and 0x0503 unsolicited switch push
        let bytes: [UInt8]
        if let data = extractReply(d, cmdLo: 0x0D), !data.isEmpty {
            bytes = data
        } else if d.count >= 10 && d[4] == 0x03 && d[5] == 0x05 {
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            bytes = Array(d[9..<min(d.count, 9 + plen)])
        } else {
            return [:]
        }
        guard !bytes.isEmpty else { return [:] }
        let count = Int(bytes[0])
        var map: [UInt8: Bool] = [:]
        var pos = 1
        for _ in 0..<count {
            guard pos + 1 < bytes.count else { break }
            map[bytes[pos]] = bytes[pos + 1] == 1
            pos += 2
        }
        return map
    }

    static func decodeSpatialAudio(_ d: [UInt8]) -> UInt8? {
        if let data = extractReply(d, cmdLo: 0x2A), !data.isEmpty { return data[0] }
        if d.count >= 10 && d[4] == 0x10 && d[5] == 0x05 { return d[9] }
        return nil
    }

    static func decodePromptVolume(_ d: [UInt8]) -> Int? {
        guard let data = extractReply(d, cmdLo: 0x30), !data.isEmpty else { return nil }
        let v = Int(data[0])
        return (1...10).contains(v) ? v : nil
    }

    static func decodeHeadMotionType(_ d: [UInt8]) -> Int? {
        if let data = extractReply(d, cmdLo: 0x34), !data.isEmpty {
            let v = Int(data[0])
            return (v == 0 || v == 1) ? v : nil
        }
        // Unsolicited push 0x0204 F5 <type>
        if d.count >= 11 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0xF5 {
            let v = Int(d[10])
            return (v == 0 || v == 1) ? v : nil
        }
        return nil
    }

    struct MultiConnectDevice: Equatable, Identifiable {
        let mac: String
        let name: String
        let connectionState: Int // 0 = disconnected, 1 = connecting, 2 = connected, 4 = disconnecting
        let isCurrentDevice: Bool
        let isMainAudio: Bool
        let isAudioActive: Bool
        let deviceType: Int
        var id: String { mac }
        var isConnected: Bool { connectionState == 2 }
    }

    /// Exact port of HeyMelody CommandUtil.h (0x8112 reply & 0x0402 notification tag 6).
    static func decodeMultiConnect(_ d: [UInt8]) -> [MultiConnectDevice]? {
        if let data = extractReply(d, cmdLo: 0x12) {
            return parseMultiConnectPayload(data)
        }
        if d.count >= 12 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0x06 {
            return parseMultiConnectPayload(Array(d[10...]))
        }
        return nil
    }

    private static func parseMultiConnectPayload(_ data: [UInt8]) -> [MultiConnectDevice]? {
        guard !data.isEmpty else { return nil }
        let count = Int(data[0])
        guard count > 0 else { return [] }
        var pos = 1
        var out: [MultiConnectDevice] = []
        for _ in 0..<count {
            guard pos + 10 <= data.count else { break }
            // 6-byte MAC stored LSB-first (HeyMelody J.d(..., reverse=true, ":"))
            let mac = (0..<6).reversed().map { String(format: "%02X", data[pos + $0]) }.joined(separator: ":")
            let itemLen = Int(data[pos + 6])
            let connState = Int(data[pos + 7])
            let flags = data[pos + 8]
            let isCurrent = (flags & 1) != 0
            let isMain = (flags & 2) != 0
            let isActive = (flags & 4) != 0
            let devType = Int((flags >> 3) & 0x07)
            let nameLen = Int(data[pos + 9])
            let nameStart = pos + 10
            let nameEnd = nameStart + nameLen
            guard nameEnd <= data.count else { break }
            let name = String(decoding: data[nameStart..<nameEnd], as: UTF8.self)
            let nextPos = nameEnd + max(0, itemLen - nameLen - 3)
            pos = nextPos
            if mac != "00:00:00:00:00:00" {
                out.append(MultiConnectDevice(
                    mac: mac,
                    name: name.isEmpty ? mac : name,
                    connectionState: connState,
                    isCurrentDevice: isCurrent,
                    isMainAudio: isMain,
                    isAudioActive: isActive,
                    deviceType: devType
                ))
            }
        }
        return out
    }

    static func decodeStatus(_ d: [UInt8]) -> String? {
        var level: String? = nil, onoff: String? = nil
        var i = 0
        while i + 7 <= d.count {
            defer { i += 1 }
            if d[i] != 0x05 || d[i+1] != 0x00 || d[i+2] != 0x03 { continue }
            let key = d[i+3]
            let tail = (Int(d[i+5]) << 8) | Int(d[i+6])
            let name: String
            switch tail {
            case 0x0800: name = "OFF"
            case 0x0001: name = "Transparency"
            case 0x1000: name = "ANC High"
            case 0x2000: name = "ANC Moderate"
            case 0x4000: name = "ANC Low"
            case 0x8000: name = "ANC (Auto)"
            default: name = String(format: "0x%04X", tail)
            }
            if key == 0x04 { level = "Auto → " + name }
            else if key == 0x01 { level = name }
            else if key == 0x02 { onoff = (tail == 0x0200) ? "ANC on" : "ANC off" }
        }
        return level ?? onoff
    }

    struct BatteryEntry: Equatable { let name: String; let percent: Int; let charging: Bool }

    static func decodeBattery(_ d: [UInt8]) -> [BatteryEntry]? {
        let names = ["", "Left", "Right", "Case"]
        func parsePairs(_ slice: ArraySlice<UInt8>) -> [BatteryEntry]? {
            guard let countByte = slice.first else { return nil }
            let count = Int(countByte)
            guard count > 0, slice.count >= 1 + count * 2 else { return nil }
            var out: [BatteryEntry] = []
            var pos = slice.startIndex + 1
            for _ in 0..<count {
                let id = Int(slice[pos]), raw = Int(slice[pos + 1])
                pos += 2
                let pct = raw & 0x7F
                if pct == 0 || pct > 100 { continue } // 0 = unknown/lid-closed on newer models
                out.append(BatteryEntry(name: id < names.count ? names[id] : "id\(id)",
                                        percent: pct, charging: (raw & 0x80) != 0))
            }
            return out.isEmpty ? nil : out
        }
        // Push 0x0204 code 0x01: [0x01, count, part, raw, ...]
        if d.count >= 12 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0x01 {
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            let end = min(d.count, 9 + plen)
            return parsePairs(d[10..<end])
        }
        // Standard 0x8106 reply (including seq=0x25)
        if let data = extractReply(d, cmdLo: 0x06), !data.isEmpty {
            return parsePairs(data[...])
        }
        let i = indexOf(d, [0x81, 0x25])
        if i >= 0 && i + 4 <= d.count {
            let plen = Int(d[i+2]) | (Int(d[i+3]) << 8)
            let start = i + 4
            if start + plen <= d.count && plen >= 2 {
                return parsePairs(d[(start + 1)..<(start + plen)])
            }
        }
        return nil
    }

    struct EqEntry: Equatable {
        let id: UInt8
        let name: String
        let isSelected: Bool
        let freqs: [Int]
        let db: [Int]
    }

    static func decodeCustomEqList(_ d: [UInt8]) -> [EqEntry] {
        if let data = extractReply(d, cmdLo: 0x22), !data.isEmpty {
            return parseCustomEqBytes(data)
        }
        // Unsolicited push 0x0506 <count> <presets...>
        if d.count >= 10 && d[4] == 0x06 && d[5] == 0x05 {
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            return parseCustomEqBytes(Array(d[9..<min(d.count, 9 + plen)]))
        }
        let i = indexOf(d, [0x22, 0x81, 0x00])
        if i >= 0 && i + 6 <= d.count {
            return parseCustomEqBytes(Array(d[(i + 6)...]))
        }
        return []
    }

    private static func parseCustomEqBytes(_ data: [UInt8]) -> [EqEntry] {
        var result: [EqEntry] = []
        guard !data.isEmpty else { return result }
        var pos = 0
        let count = Int(data[pos]); pos += 1
        var k = 0
        while k < count && pos < data.count {
            k += 1
            if pos + 4 > data.count { break }
            let isSel = data[pos]; pos += 1
            pos += 2 // min / max
            let eqId = data[pos]; pos += 1
            if pos >= data.count { break }
            let nameLen = Int(data[pos]); pos += 1
            var name = ""
            if nameLen > 0 && pos + nameLen <= data.count {
                name = String(decoding: data[pos..<(pos + nameLen)], as: UTF8.self)
            }
            pos += nameLen
            if pos >= data.count { break }
            let freqCount = Int(data[pos]); pos += 1
            var freqs = [Int](repeating: 0, count: freqCount)
            var db = [Int](repeating: 0, count: freqCount)
            for f in 0..<freqCount {
                if pos + 2 >= data.count { break }
                freqs[f] = Int(data[pos]) | (Int(data[pos + 1]) << 8)
                pos += 2
                db[f] = Int(Int8(bitPattern: data[pos])); pos += 1
            }
            result.append(EqEntry(id: eqId, name: name.isEmpty ? "Slot \(eqId)" : name,
                                  isSelected: isSel == 1, freqs: freqs, db: db))
        }
        return result
    }

    static func decodeBassWaveValue(_ d: [UInt8]) -> Int? {
        if let data = extractReply(d, cmdLo: 0x24), data.count >= 3 {
            return Int(Int8(bitPattern: data[2]))
        }
        // Unsolicited push 0x0508 FB 05 <level> [<band>]
        if d.count >= 12 && d[4] == 0x08 && d[5] == 0x05 && d[9] == 0xFB && d[10] == 0x05 {
            return Int(Int8(bitPattern: d[11]))
        }
        let i = indexOf(d, [0x24, 0x81])
        if i >= 0 && i + 9 <= d.count { return Int(Int8(bitPattern: d[i + 8])) }
        return nil
    }

    static func decodeBassWaveOn(_ d: [UInt8]) -> Bool? {
        decodeFeatureSwitches(d)[FeatureID.bassWave]
    }

    static func decodeEqPreset(_ d: [UInt8]) -> UInt8? {
        if let data = extractReply(d, cmdLo: 0x0F), !data.isEmpty { return data[0] }
        if d.count >= 10 && d[4] == 0x04 && d[5] == 0x05 { return d[9] }
        let i = indexOf(d, [0x0F, 0x81])
        if i >= 0 && i + 7 <= d.count { return d[i + 6] }
        return nil
    }

    struct AncState {
        var off = false, trans = false, vocalTrans = false, anc = false, auto = false, adaptive = false
        var level = ""
        var adaptiveScope = "" // "Less noise" / "Standard" / "More noise" (Buds Pro 4 / Enco X4)
    }

    private static func isAncMask(_ d: [UInt8], field: UInt8) -> Bool {
        d.count >= 13 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0x03 && d[10] == field
    }

    private static func readAncMaskValue(_ d: [UInt8], at idx: Int) -> Int {
        if idx + 1 < d.count {
            return Int(d[idx]) | (Int(d[idx + 1]) << 8)
        }
        return idx < d.count ? Int(d[idx]) : 0
    }

    static func mapAnc(_ v: Int, profile: EarbudProfile? = nil) -> AncState? {
        // Legacy models with alternate bit layouts (e.g., Enco X / Buds Pro / Buds Z2 / Nord Buds 2)
        if let p = profile, p.noise.isLegacy || p.noise.offSend != 0x0001 {
            if v == Int(p.noise.offReply) || v == Int(p.noise.offSend) { return AncState(off: true) }
            if v == Int(p.noise.transReply) || v == Int(p.noise.transSend) { return AncState(trans: true) }
            if p.noise.vocalTransMask != 0 && v == Int(p.noise.vocalTransMask) { return AncState(trans: true, vocalTrans: true) }
            if let lvl = p.noise.levels.first(where: { Int($0.mask) == v }) {
                return AncState(anc: true, auto: lvl.label == "Auto", level: lvl.label)
            }
            if v == Int(p.noise.ancSend) { return AncState(anc: true) }
        }
        // Standard modern HeyMelody mask table (Buds 3/4, Pro 2/3/4, Nord 3/4, Enco X2/X3/X4/Free4)
        switch v {
        case 0x0008: return AncState(off: true)
        case 0x0100: return AncState(trans: true)
        case 0x0200: return AncState(trans: true, vocalTrans: true)
        case 0x0800: return AncState(adaptive: true, level: "Adaptive")
        case 0x1000: return AncState(adaptive: true, level: "Adaptive", adaptiveScope: "Less noise")
        case 0x2000: return AncState(adaptive: true, level: "Adaptive", adaptiveScope: "Standard")
        case 0x4000: return AncState(adaptive: true, level: "Adaptive", adaptiveScope: "More noise")
        case 0x0010: return AncState(anc: true, level: "High")
        case 0x0020: return AncState(anc: true, level: "Moderate")
        case 0x0040: return AncState(anc: true, level: "Low")
        case 0x0080: return AncState(anc: true, auto: true, level: "Auto")
        default: return nil
        }
    }

    private static func levelName(_ v: Int) -> String? {
        switch v { case 0x10: return "High"; case 0x20: return "Moderate"; case 0x40: return "Low"; default: return nil }
    }

    static func decodeAncMode(_ d: [UInt8], profile: EarbudProfile? = nil) -> AncState? {
        guard isAncMask(d, field: 0x01) else { return nil }
        let plen = Int(d[7]) | (Int(d[8]) << 8)
        let v = plen >= 5 ? readAncMaskValue(d, at: 12) : Int(d[12])
        return mapAnc(v, profile: profile)
    }

    static func decodeAncReply(_ d: [UInt8], profile: EarbudProfile? = nil) -> AncState? {
        let i = indexOf(d, [0x0C, 0x81])
        if i < 0 || i + 9 > d.count || d[i+6] != 0x01 { return nil }
        let v = (i + 10 <= d.count) ? (Int(d[i+8]) | (Int(d[i+9]) << 8)) : Int(d[i+8])
        return mapAnc(v, profile: profile)
    }

    static func decodeAncReplyAutoLevel(_ d: [UInt8]) -> String? {
        let i = indexOf(d, [0x0C, 0x81])
        if i < 0 || i + 10 > d.count || d[i+6] != 0x04 { return nil }
        return levelName(Int(d[i+8]) | (Int(d[i+9]) << 8))
    }

    static func decodeAncAutoLevel(_ d: [UInt8]) -> String? {
        guard isAncMask(d, field: 0x04), d.count >= 14 else { return nil }
        return levelName(Int(d[12]) | (Int(d[13]) << 8))
    }

    struct WearState {
        let bothInCase: Bool
        let anyInEar: Bool
        let leftState: UInt8?
        let rightState: UInt8?
        let caseState: UInt8?
        let lidJustClosed: Bool
        let fallDetected: Bool
        let bothInEar: Bool
    }

    private static func parseWearPairs(_ slice: ArraySlice<UInt8>) -> WearState? {
        guard let countByte = slice.first else { return nil }
        let count = Int(countByte)
        guard count > 0, count <= 4, slice.count >= 1 + count * 2 else { return nil }
        var l: UInt8? = nil, r: UInt8? = nil, c: UInt8? = nil
        var fall = false
        var pos = slice.startIndex + 1
        for _ in 0..<count {
            let part = slice[pos]
            let raw = slice[pos + 1]
            pos += 2
            guard (1...3).contains(part) else { return nil }
            if (raw & 0x08) != 0 { fall = true }
            let clean = raw & 0x07
            if part == 1 { l = clean }
            else if part == 2 { r = clean }
            else if part == 3 { c = clean }
        }
        let lVal = l ?? 0, rVal = r ?? 0
        let bothInCase = (lVal & 1) == 0 && (rVal & 1) == 0
        let anyInEar = (lVal & 2) != 0 || (rVal & 2) != 0
        let bothInEar = (lVal & 2) != 0 && (rVal & 2) != 0
        // Lid closed sequence right before socket drops: left=0, right=0, case=0
        let lidClosed = (l == 0 && r == 0 && c == 0)
        return WearState(bothInCase: bothInCase, anyInEar: anyInEar, leftState: l, rightState: r,
                         caseState: c, lidJustClosed: lidClosed, fallDetected: fall, bothInEar: bothInEar)
    }

    static func decodeWear(_ d: [UInt8]) -> WearState? {
        // Push 0x0204 code 0x02: [0x02, count, part, state, ...]
        if d.count >= 12 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0x02 {
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            let end = min(d.count, 9 + plen)
            return parseWearPairs(d[10..<end])
        }
        // Standard 0x8109 reply (status 0x00 then count, or count directly)
        if let data = extractReply(d, cmdLo: 0x09), !data.isEmpty {
            return parseWearPairs(data[...])
        }
        if d.count >= 12 && d[4] == 0x09 && d[5] == 0x81 {
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            let end = min(d.count, 9 + plen)
            if end > 9, let w = parseWearPairs(d[9..<end]) { return w }
        }
        return nil
    }

    struct GestureEntry { let side: UInt8, category: UInt8, gesture: UInt8, action: UInt8 }

    static func decodeGestures(_ d: [UInt8]) -> [GestureEntry] {
        var list: [GestureEntry] = []
        let i = indexOf(d, [0x08, 0x81])
        if i < 0 || i + 7 > d.count { return list }
        let count = Int(d[i + 6])
        let start = i + 7
        for k in 0..<count {
            let p = start + k * 4
            if p + 3 >= d.count { break }
            list.append(GestureEntry(side: d[p], category: d[p+1], gesture: d[p+2], action: d[p+3]))
        }
        return list
    }

    /// Stateful AA-protocol stream framer supporting LEB128 body lengths (>127 bytes)
    /// and multi-part fragmented replies (body[0] = 0x01 first, 0x02 middle, 0x03 last),
    /// matching HeyMelody and BlueCaster's verified OPPO/OnePlus parser.
    /// Emits normalized frames `[0xAA, lenByte, 0x00, 0x00, cmdLo, cmdHi, seq, plenLo, plenHi, payload...]`.
    struct FrameAssembler {
        private var buf: [UInt8] = []
        private var pieces: [UInt8] = []
        private let maxLength = 4096

        mutating func reset() {
            buf.removeAll(keepingCapacity: false)
            pieces.removeAll(keepingCapacity: false)
        }

        mutating func feed(_ data: [UInt8]) -> [[UInt8]] {
            buf.append(contentsOf: data)
            var out: [[UInt8]] = []
            while true {
                guard let start = buf.firstIndex(of: 0xAA) else {
                    buf.removeAll(keepingCapacity: true)
                    return out
                }
                if start > 0 { buf.removeFirst(start) }
                guard let (length, headerLen) = readLeb128Length(buf) else { return out }
                if length < 2 || length > maxLength {
                    buf.removeFirst()
                    continue
                }
                let total = headerLen + length
                if buf.count < total { return out }
                let body = Array(buf[headerLen..<total])
                buf.removeFirst(total)

                if body[0] == 0x00 {
                    if body.count >= 2 {
                        let msg = Array(body[2...])
                        out.append([0xAA, UInt8(min(255, msg.count + 2)), 0x00, 0x00] + msg)
                    }
                } else if body[0] == 0x01 || body[0] == 0x02 || body[0] == 0x03 {
                    if body[0] == 0x01 { pieces.removeAll(keepingCapacity: true) }
                    if body.count > 3 { pieces.append(contentsOf: body[3...]) }
                    if body[0] == 0x03 && !pieces.isEmpty {
                        let msg = pieces
                        pieces.removeAll(keepingCapacity: true)
                        out.append([0xAA, UInt8(min(255, msg.count + 2)), 0x00, 0x00] + msg)
                    }
                } else {
                    // Preserve raw frame if an unknown flag byte is encountered
                    out.append([0xAA, UInt8(min(255, body.count))] + body)
                }
            }
        }

        private func readLeb128Length(_ bytes: [UInt8]) -> (Int, Int)? {
            var length = 0
            let limit = min(bytes.count, 4) // 1 start byte + up to 3 LEB128 bytes
            if limit < 2 { return nil }
            for i in 1..<limit {
                let b = bytes[i]
                length |= Int(b & 0x7F) << (7 * (i - 1))
                if (b & 0x80) == 0 {
                    return (length, i + 1)
                }
            }
            return bytes.count >= 4 ? (Int.max, 0) : nil
        }
    }

    /// Convenience stateless splitter for simple unfragmented buffers.
    static func extractFrames(_ acc: inout [UInt8]) -> [[UInt8]] {
        var assembler = FrameAssembler()
        let frames = assembler.feed(acc)
        acc.removeAll()
        return frames
    }
}
