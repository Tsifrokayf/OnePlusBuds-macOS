import Foundation

/// Extended OPPO / OnePlus / realme RFCOMM protocol commands & decoders:
/// - Push subscriptions (0x0200 / 0x0205 / 0x0201) & bud-initiated replies (0x0500..0x051D, F2, F4)
/// - Batch query (0x012F), Color ID (0x010B), Active & Offered Codecs (0x0114 / 0x0123)
/// - ANC Hold Cycle (0x010C 02 / 0x0404 02), Fit Test (0x0405 / push 0x04)
/// - Golden Sound ear scan, 12-step hearing test, biquad filter radar & profile apply
/// - Personalized ANC test (0x011A / 0x0412 / push 0x0B)
/// - Tap sensitivity (0x0133 / 0x042D), Game Sound effects (0x012B / 0x0423)
/// - Preferred dual-connect device (0x0132 / 0x0429 04) & auto-switch companion (0x0413)
/// - realme 3-band Dynamic Sound (0x012C / 0x041B) & device action (0x040B)
extension Proto {

    // MARK: Push subscriptions & Bud-initiated replies
    static let getBroadcastCodes: [UInt8] = build(cmd: 0x0200)
    static let getColorId: [UInt8]        = build(cmd: 0x010B)
    static let getOfferedCodecs: [UInt8]  = build(cmd: 0x0123)
    static let getPersonalAncStored: [UInt8] = build(cmd: 0x011A)
    static let getTapSensitivity: [UInt8] = build(cmd: 0x0133)
    static let getGameSound: [UInt8]      = build(cmd: 0x012B)
    static let getPreferredDevice: [UInt8] = build(cmd: 0x0132, payload: [0x02])
    static let getGoldenActive: [UInt8]   = build(cmd: 0x0115)
    static let getGoldenScan: [UInt8]     = build(cmd: 0x011E)
    static let getRealmeDynamicSound: [UInt8] = build(cmd: 0x012C)

    static func subscribeEvents(_ codes: [UInt8]) -> [UInt8] {
        build(cmd: 0x0205, payload: [UInt8(codes.count)] + codes)
    }

    static func subscribeSingleEvent(_ code: UInt8) -> [UInt8] {
        build(cmd: 0x0201, payload: [code])
    }

    /// Build a batch query frame (0x012F, bitmap bit 56). Each entry is `(cmd, payload)`.
    static func batchQuery(_ queries: [(UInt16, [UInt8])]) -> [UInt8] {
        var pl: [UInt8] = [UInt8(min(255, queries.count))]
        for (cmd, p) in queries.prefix(255) {
            pl.append(UInt8(cmd & 0xFF))
            pl.append(UInt8((cmd >> 8) & 0xFF))
            pl.append(UInt8(p.count & 0xFF))
            pl.append(UInt8((p.count >> 8) & 0xFF))
            pl.append(contentsOf: p)
        }
        return build(cmd: 0x012F, payload: pl)
    }

    /// Expand a `0x812F` batch reply into individual normalized reply frames (`cmd | 0x8000`).
    static func decodeBatchReplies(_ d: [UInt8]) -> [[UInt8]] {
        guard d.count >= 11, d[4] == 0x2F, d[5] == 0x81 else { return [] }
        guard let data = extractReply(d, cmdLo: 0x2F), !data.isEmpty else { return [] }
        let seq = d[6]
        let count = Int(data[0])
        var pos = 1
        var frames: [[UInt8]] = []
        for _ in 0..<count {
            guard pos + 4 <= data.count else { break }
            let cmdLo = data[pos]
            let cmdHi = data[pos + 1] | 0x80
            let len = Int(data[pos + 2]) | (Int(data[pos + 3]) << 8)
            pos += 4
            guard pos + len <= data.count else { break }
            let payload = Array(data[pos..<(pos + len)])
            pos += len
            if let first = payload.first, first != 0 { continue }
            var msg: [UInt8] = [
                cmdLo, cmdHi, seq,
                UInt8(len & 0xFF), UInt8((len >> 8) & 0xFF)
            ]
            msg.append(contentsOf: payload)
            frames.append([0xAA, UInt8(min(255, msg.count + 2)), 0x00, 0x00] + msg)
        }
        return frames
    }

    /// Generate required replies to bud-initiated requests so firmware (e.g. Nord Buds 3 Pro)
    /// does not reset the RFCOMM link after 3-5 s.
    static func replyToBudRequest(_ d: [UInt8]) -> [UInt8]? {
        guard d.count >= 9 else { return nil }
        let cmdLo = d[4], cmdHi = d[5], seq = d[6]
        let cmd = UInt16(cmdLo) | (UInt16(cmdHi) << 8)

        switch cmd {
        case 0x0500: // Unix timestamp request -> reply 0x8500 [00, unixSec u32 LE]
            let now = UInt32(max(0, Int64(Date().timeIntervalSince1970)))
            return build(cmd: 0x8500, payload: [
                0x00,
                UInt8(now & 0xFF), UInt8((now >> 8) & 0xFF),
                UInt8((now >> 16) & 0xFF), UInt8((now >> 24) & 0xFF)
            ], seq: seq)
        case 0x050C: // Foreground app check -> no
            return build(cmd: 0x850C, payload: [0x00, 0x01, 0x00], seq: seq)
        case 0x051C: // Host capability / fast discovery -> off
            return build(cmd: 0x851C, payload: [0x00, 0x00, 0x00], seq: seq)
        case 0x051D: // Phone spatial mode -> 01
            return build(cmd: 0x851D, payload: [0x01], seq: seq)
        case 0x0204 where d.count >= 10 && d[9] == 0xF2:
            return build(cmd: 0x8204, payload: [0x00, 0xF2], seq: seq)
        case 0x0204 where d.count >= 10 && d[9] == 0xF4:
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            if plen <= 1 {
                return build(cmd: 0x8204, payload: [0x00, 0xF4], seq: seq)
            }
            let jsonSlice = d[10..<min(d.count, 9 + plen)]
            if let obj = try? JSONSerialization.jsonObject(with: Data(jsonSlice)) as? [String: Any],
               let cmdVal = obj["cmd"] {
                let ackStr = "{\"cmd\":\(cmdVal)}"
                return build(cmd: 0x8204, payload: [0x00, 0xF4] + Array(ackStr.utf8), seq: seq)
            }
            return build(cmd: 0x8204, payload: [0x01, 0xF4], seq: seq)
        default:
            return nil
        }
    }

    static func decodeBroadcastCodes(_ d: [UInt8]) -> [UInt8]? {
        guard d.count >= 11, d[4] == 0x00, d[5] == 0x82 else { return nil }
        let plen = Int(d[7]) | (Int(d[8]) << 8)
        guard plen >= 2, d.count >= 11, d[9] == 0x00 else { return nil }
        let count = Int(d[10])
        let end = min(d.count, 11 + count)
        guard end >= 11 else { return nil }
        return Array(d[11..<end])
    }

    // MARK: Color ID & Codecs
    static func decodeColorId(_ d: [UInt8]) -> Int? {
        guard let data = extractReply(d, cmdLo: 0x0B), !data.isEmpty else { return nil }
        return Int(data[0])
    }

    static func codecName(_ code: UInt8) -> String {
        switch code {
        case 1: return "SBC"
        case 2: return "AAC"
        case 3: return "LDAC"
        case 4: return "aptX"
        case 5: return "aptX HD"
        case 6: return "aptX Adaptive"
        case 7: return "LHDC"
        case 8: return "LHDC V5"
        case 9: return "LC3"
        default: return String(format: "Codec %d", code)
        }
    }

    static func decodeCurrentCodec(_ d: [UInt8]) -> UInt8? {
        guard let data = extractReply(d, cmdLo: 0x14), !data.isEmpty else { return nil }
        return data[0] > 0 ? data[0] : nil
    }

    /// Decode `0x8123` offered codec bitmask (supports both legacy 0-based and newer 1-based Buds Pro 4 firmware masks).
    static func decodeOfferedCodecs(_ d: [UInt8]) -> [UInt8]? {
        guard let data = extractReply(d, cmdLo: 0x23), data.count >= 2 else { return nil }
        let mask = UInt16(data[0]) | (UInt16(data[1]) << 8)
        var out: [UInt8] = []
        if (mask & 0x0001) == 0 && (mask & 0x0100) != 0 {
            if (mask & (1 << 1)) != 0 { out.append(1) } // SBC
            if (mask & (1 << 2)) != 0 { out.append(2) } // AAC
            if (mask & (1 << 3)) != 0 { out.append(3) } // LDAC
            if (mask & (1 << 4)) != 0 { out.append(4) } // aptX
            if (mask & (1 << 5)) != 0 { out.append(5) } // aptX HD
            if (mask & (1 << 6)) != 0 { out.append(((mask & ((1 << 4) | (1 << 5))) != 0) ? 6 : 9) } // aptX Adaptive or LC3
            if (mask & (1 << 7)) != 0 { out.append(7) } // LHDC
            if (mask & (1 << 8)) != 0 { out.append(8) } // LHDC V5
            if (mask & (1 << 9)) != 0 && !out.contains(9) { out.append(9) } // LC3
        } else {
            for bit in 0..<8 {
                if (mask & (1 << bit)) != 0 { out.append(UInt8(bit + 1)) }
            }
            if (mask & (1 << 8)) != 0 { out.append(9) } // LC3
        }
        if out.contains(8) { out.removeAll { $0 == 7 } } // prefer LHDC V5 over legacy LHDC
        return out
    }

    // MARK: ANC Hold Cycle (0x010C 02 <kind> / 0x0404 02 <kind> <mask>)
    static func getAncHoldCycle(kind: UInt8 = 0x01) -> [UInt8] {
        build(cmd: 0x010C, payload: [0x02, kind])
    }

    static func setAncHoldCycle(kind: UInt8 = 0x01, mask: UInt16) -> [UInt8] {
        var pl: [UInt8] = [0x02, kind, UInt8(mask & 0xFF)]
        if mask > 0xFF { pl.append(UInt8((mask >> 8) & 0xFF)) }
        return build(cmd: 0x0404, payload: pl)
    }

    static func decodeAncHoldCycle(_ d: [UInt8]) -> (kind: UInt8, mask: UInt16)? {
        if let data = extractReply(d, cmdLo: 0x0C), data.count >= 3, data[0] == 0x02 {
            let mask: UInt16 = data.count >= 4
                ? (UInt16(data[2]) | (UInt16(data[3]) << 8))
                : UInt16(data[2])
            return (data[1], mask)
        }
        // Push 0x0204 03 02 <kind> <mask>
        if d.count >= 13 && d[4] == 0x04 && d[5] == 0x02 && d[9] == 0x03 && d[10] == 0x02 {
            let plen = Int(d[7]) | (Int(d[8]) << 8)
            let mask: UInt16 = (plen >= 5 && d.count >= 14)
                ? (UInt16(d[12]) | (UInt16(d[13]) << 8))
                : UInt16(d[12])
            return (d[11], mask)
        }
        return nil
    }

    // MARK: Fit Test (0x0405 + push 0x04)
    static func setFitTest(start: Bool) -> [UInt8] {
        build(cmd: 0x0405, payload: [start ? 0x01 : 0x00])
    }

    enum FitRating: Int, Equatable {
        case average = 0
        case good = 1
        case poor = 6
        case unknown = -1

        var labelKey: String {
            switch self {
            case .good:    return "Good fit"
            case .average: return "Adjust earbud"
            case .poor:    return "Poor fit — try another ear tip"
            case .unknown: return "Test inconclusive"
            }
        }
    }

    struct FitTestResult: Equatable {
        let left: FitRating?
        let right: FitRating?
    }

    static func decodeFitTest(_ d: [UInt8]) -> FitTestResult? {
        guard d.count >= 12, d[4] == 0x04, d[5] == 0x02, d[9] == 0x04 else { return nil }
        let plen = Int(d[7]) | (Int(d[8]) << 8)
        let end = min(d.count, 9 + plen)
        var left: FitRating? = nil, right: FitRating? = nil
        var pos = 10
        while pos + 1 < end {
            let dev = d[pos], val = Int(d[pos + 1])
            pos += 2
            let rating = FitRating(rawValue: val) ?? .unknown
            if dev == 1 { left = rating }
            else if dev == 2 { right = rating }
        }
        return (left != nil || right != nil) ? FitTestResult(left: left, right: right) : nil
    }

    // MARK: Personalized ANC Test (0x011A / 0x0412 / push 0x0B)
    /// op: 1 = run test, 2 = apply stored result, 3 = cancel test
    static func setPersonalAnc(op: UInt8) -> [UInt8] {
        build(cmd: 0x0412, payload: [op])
    }

    static func decodePersonalAncStored(_ d: [UInt8]) -> Bool? {
        guard let data = extractReply(d, cmdLo: 0x1A), !data.isEmpty else { return nil }
        return data[0] != 0
    }

    static func decodePersonalAncResult(_ d: [UInt8]) -> Int? {
        guard d.count >= 11, d[4] == 0x04, d[5] == 0x02, d[9] == 0x0B else { return nil }
        return Int(d[10])
    }

    // MARK: Tap Sensitivity (0x0133 / 0x042D) & Game Sound Effects (0x012B / 0x0423)
    static func setTapSensitivity(_ level: Int) -> [UInt8] {
        build(cmd: 0x042D, payload: [UInt8(max(1, min(5, level)))])
    }

    static func decodeTapSensitivity(_ d: [UInt8]) -> (level: Int, defaultLevel: Int)? {
        guard let data = extractReply(d, cmdLo: 0x33), data.count >= 2 else { return nil }
        let lvl = Int(data[0]), def = Int(data[1])
        return (1...5).contains(lvl) ? (lvl, (1...5).contains(def) ? def : 3) : nil
    }

    static func setGameSound(_ type: UInt8) -> [UInt8] {
        build(cmd: 0x0423, payload: [type, 0x01])
    }

    struct GameSoundState: Equatable {
        let selected: UInt8
        let available: [UInt8]
    }

    static func decodeGameSound(_ d: [UInt8]) -> GameSoundState? {
        guard let data = extractReply(d, cmdLo: 0x2B), data.count >= 2 else { return nil }
        let sel = data[0]
        let count = Int(data[1])
        let end = min(data.count, 2 + count)
        var types = Array(data[2..<end])
        if !types.contains(0) { types.insert(0, at: 0) }
        return GameSoundState(selected: sel, available: types)
    }

    // MARK: Preferred Dual-Connect Device (0x0132 / 0x0429 04) & Auto-Switch (0x0413) & realme 0x040B
    static func setPreferredDevice(mac: String?) -> [UInt8] {
        guard let mac, !mac.isEmpty else {
            return build(cmd: 0x0429, payload: [0x04, 0x00]) // Automatic
        }
        let parts = mac.replacingOccurrences(of: "-", with: ":").split(separator: ":")
        guard parts.count == 6 else { return build(cmd: 0x0429, payload: [0x04, 0x00]) }
        var pl: [UInt8] = [0x04, 0x01]
        for p in parts {
            guard let b = UInt8(p, radix: 16) else { return build(cmd: 0x0429, payload: [0x04, 0x00]) }
            pl.append(b)
        }
        return build(cmd: 0x0429, payload: pl)
    }

    static func decodePreferredDevice(_ d: [UInt8]) -> String?? {
        guard let data = extractReply(d, cmdLo: 0x32), data.count >= 2, data[0] == 0x02 else { return nil }
        if data[1] == 0x00 { return .some(nil) } // Automatic
        if data[1] == 0x01, data.count >= 8 {
            let mac = data[2..<8].map { String(format: "%02X", $0) }.joined(separator: ":")
            return .some(mac)
        }
        return nil
    }

    static func setDualAutoSwitch(on: Bool) -> [UInt8] {
        build(cmd: 0x0413, payload: [0x08, 0x00, on ? 0x01 : 0x00])
    }

    /// realme Link dual-connect device action (`0x040B 01 <MAC reversed> <00 disconnect | 01 connect | 02 forget>`).
    static func setRealmeDeviceAction(op: UInt8, mac: String) -> [UInt8]? {
        let parts = mac.replacingOccurrences(of: "-", with: ":").split(separator: ":")
        guard parts.count == 6 else { return nil }
        var bytes: [UInt8] = [0x01]
        for p in parts.reversed() {
            guard let b = UInt8(p, radix: 16) else { return nil }
            bytes.append(b)
        }
        bytes.append(op)
        return build(cmd: 0x040B, payload: bytes)
    }

    // MARK: realme 3-band Dynamic Sound (0x012C / 0x041B)
    static func setRealmeDynamicBand(band: UInt8, level: Int) -> [UInt8] {
        let v = max(-5, min(5, level))
        return build(cmd: 0x041B, payload: [0xFB, 0x05, UInt8(bitPattern: Int8(v)), band])
    }

    static func decodeRealmeDynamicSound(_ d: [UInt8]) -> [UInt8: Int]? {
        if let data = extractReply(d, cmdLo: 0x2C), !data.isEmpty {
            let count = Int(data[0])
            var out: [UInt8: Int] = [:]
            var pos = 1
            for _ in 0..<count {
                guard pos + 3 < data.count else { break }
                if data[pos] == 0xFB && data[pos + 1] == 0x05 {
                    out[data[pos + 3]] = Int(Int8(bitPattern: data[pos + 2]))
                }
                pos += 4
            }
            return out.isEmpty ? nil : out
        }
        // Push 0x0508 FB 05 <level> <band>
        if d.count >= 13 && d[4] == 0x08 && d[5] == 0x05 && d[9] == 0xFB && d[10] == 0x05 {
            return [d[12]: Int(Int8(bitPattern: d[11]))]
        }
        return nil
    }

    // MARK: Push 0x05 (Game Mode) & Push 0x0F (Public Event)
    static func decodeGameModePush(_ d: [UInt8], productId: String?) -> Bool? {
        guard d.count >= 11, d[4] == 0x04, d[5] == 0x02, d[9] == 0x05 else { return nil }
        let specialPids: Set<String> = ["062410", "062810", "063010", "063410"]
        if let pid = productId?.uppercased(), specialPids.contains(pid), d.count >= 13 {
            return d[12] == 1
        }
        return d[10] == 1
    }

    enum PublicEvent {
        case promptVolume(Int)
        case preferredDevice(String?)
        case tapSensitivity(Int)
    }

    static func decodePublicEvent(_ d: [UInt8]) -> PublicEvent? {
        guard d.count >= 13, d[4] == 0x04, d[5] == 0x02, d[9] == 0x0F else { return nil }
        let flags = UInt16(d[10]) | (UInt16(d[11]) << 8)
        if (flags & 0x0001) != 0 {
            let v = Int(d[12])
            if (1...10).contains(v) { return .promptVolume(v) }
        }
        if (flags & 0x0004) != 0 {
            if d[12] == 0 { return .preferredDevice(nil) }
            if d.count >= 19 {
                let mac = (0..<6).reversed().map { String(format: "%02X", d[13 + $0]) }.joined(separator: ":")
                return .preferredDevice(mac)
            }
        }
        if (flags & 0x0010) != 0 {
            let v = Int(d[12])
            if (1...5).contains(v) { return .tapSensitivity(v) }
        }
        return nil
    }

    // MARK: Golden Sound Calibration & Radar (0x040D, 0x040E, 0x0411, 0x0415, 0x0115, 0x0116, 0x011E, 0x011F)
    static let goldenSliderStops: [Int8] = [
        -120, -88, -55, -52, -49, -45, -41, -38, -35, -30, -25, -22, -19, -15, -11, -8, -5, -1, 3, 5, 7, 10, 13, 15, 17
    ]
    static let goldenSnapStops: [Int8] = [-55, -49, -41, -35, -25, -19, -11, -5, 3, 7, 13, 17]
    static let goldenStartIndex = 9   // -30 dB
    static let goldenLoudIndex = 21   // +10 dB warning threshold
    static let goldenRadarFreqs: [Double] = [80, 10000, 4800, 2400, 1200, 250]
    static let goldenRadarScales: [Double] = [7.5, 15, 15, 12.5, 12.5, 7.5]

    static func snapGoldenValue(_ raw: Int8) -> Int8 {
        goldenSnapStops.min(by: { abs(Int($0) - Int(raw)) < abs(Int($1) - Int(raw)) }) ?? -25
    }

    private static func uidBE(_ uid: UInt32) -> [UInt8] {
        [UInt8((uid >> 24) & 0xFF), UInt8((uid >> 16) & 0xFF), UInt8((uid >> 8) & 0xFF), UInt8(uid & 0xFF)]
    }

    private static func encodeGoldenValues(_ values: [Int8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(36)
        for i in 0..<12 {
            let side: UInt8 = i < 6 ? 1 : 2
            let freq: UInt8 = UInt8((i % 6) + 1)
            let val: Int8 = i < values.count ? values[i] : -25
            out.append(side)
            out.append(freq)
            out.append(UInt8(bitPattern: val))
        }
        return out
    }

    static func goldenEarScan(start: Bool, uid: UInt32) -> [UInt8] {
        build(cmd: 0x040D, payload: [0x04, start ? 0x01 : 0x00] + uidBE(uid))
    }

    static func goldenHearingTest(start: Bool) -> [UInt8] {
        build(cmd: 0x040D, payload: [0x02, start ? 0x01 : 0x00])
    }

    static func goldenTone(side: UInt8, freqIndex: UInt8, level: Int8) -> [UInt8] {
        build(cmd: 0x040E, payload: [0x03, 0x01, side, freqIndex, UInt8(bitPattern: level)])
    }

    static let goldenToneStop: [UInt8] = build(cmd: 0x040E, payload: [0x04])

    static func goldenFilterQuery(uid: UInt32, values: [Int8]) -> [UInt8] {
        build(cmd: 0x0116, payload: [0x0C] + encodeGoldenValues(values) + uidBE(uid))
    }

    static func goldenScanFilterQuery(uid: UInt32, scan: [UInt8]) -> [UInt8] {
        let len = UInt16(scan.count)
        return build(cmd: 0x011F, payload: [UInt8(len & 0xFF), UInt8((len >> 8) & 0xFF)] + scan + uidBE(uid))
    }

    static func goldenApplyPackets(uid: UInt32, name: String, values: [Int8], scan: [UInt8], desc: UInt8) -> [[UInt8]] {
        var pkts: [[UInt8]] = []
        if desc != 0 {
            pkts.append(build(cmd: 0x0411, payload: [0x01, 0x01, 0x01, 0x00, desc]))
        }
        let nameBytes = Array(name.utf8.prefix(24))
        pkts.append(build(cmd: 0x040E, payload: [0x03, 0x0C] + encodeGoldenValues(values) + uidBE(uid) + nameBytes))
        if !scan.isEmpty {
            let len = UInt16(scan.count)
            pkts.append(build(cmd: 0x0415, payload: [0x03, UInt8(len & 0xFF), UInt8((len >> 8) & 0xFF)] + scan + uidBE(uid)))
        }
        pkts.append(featureSwitch(FeatureID.goldenSound, on: true))
        return pkts
    }

    struct GoldenRecord: Codable, Equatable, Identifiable {
        let uid: UInt32
        var name: String
        var values: [Int8]   // 12 entries: L 1..6, R 1..6
        var scan: [UInt8]    // 168-byte ear scan if supported
        var desc: UInt8
        var id: UInt32 { uid }
    }

    struct GoldenFilterReply {
        let uid: UInt32
        let sampleRate: Double
        let enhanceType: UInt8
        let leftBiquads: [Double]   // groups of 6: a0, a1, a2, b0, b1, b2
        let rightBiquads: [Double]
    }

    static func decodeGoldenActive(_ d: [UInt8]) -> GoldenRecord? {
        // 0x8115 -> 00 03 0C <36B values> <uid u32 BE> <name ASCII>
        guard let data = extractReply(d, cmdLo: 0x15), data.count >= 42, data[0] == 0x03, data[1] == 0x0C else { return nil }
        var vals = [Int8](repeating: -25, count: 12)
        for i in 0..<12 {
            let p = 2 + i * 3
            vals[i] = Int8(bitPattern: data[p + 2])
        }
        let uid = (UInt32(data[38]) << 24) | (UInt32(data[39]) << 16) | (UInt32(data[40]) << 8) | UInt32(data[41])
        let name = data.count > 42 ? String(decoding: data[42...], as: UTF8.self).trimmingCharacters(in: .controlCharacters) : ""
        return GoldenRecord(uid: uid, name: name.isEmpty ? "Golden Sound" : name, values: vals, scan: [], desc: 0)
    }

    static func decodeGoldenActiveScan(_ d: [UInt8]) -> (uid: UInt32, scan: [UInt8])? {
        // 0x811E -> 00 03 <len u16 LE> <scan> <uid u32 BE>
        guard let data = extractReply(d, cmdLo: 0x1E), data.count >= 8, data[0] == 0x03 else { return nil }
        let len = Int(data[1]) | (Int(data[2]) << 8)
        guard len > 0, data.count >= 3 + len + 4 else { return nil }
        let scan = Array(data[3..<(3 + len)])
        let u = 3 + len
        let uid = (UInt32(data[u]) << 24) | (UInt32(data[u + 1]) << 16) | (UInt32(data[u + 2]) << 8) | UInt32(data[u + 3])
        return (uid, scan)
    }

    static func decodeGoldenStatusPush(_ d: [UInt8]) -> (kind: UInt8, status: UInt8)? {
        guard d.count >= 12, d[4] == 0x04, d[5] == 0x02, d[9] == 0x08 else { return nil }
        return (d[10], d[11])
    }

    static func decodeGoldenEarScanPush(_ d: [UInt8]) -> (uid: UInt32, scan: [UInt8])? {
        // push 0x0E <kind> <len u16 LE> <scan> <uid u32 BE>
        guard d.count >= 18, d[4] == 0x04, d[5] == 0x02, d[9] == 0x0E else { return nil }
        let len = Int(d[11]) | (Int(d[12]) << 8)
        guard len > 0, d.count >= 13 + len + 4 else { return nil }
        let scan = Array(d[13..<(13 + len)])
        let u = 13 + len
        let uid = (UInt32(d[u]) << 24) | (UInt32(d[u + 1]) << 16) | (UInt32(d[u + 2]) << 8) | UInt32(d[u + 3])
        return (uid, scan)
    }

    static func decodeGoldenFilter(_ d: [UInt8]) -> GoldenFilterReply? {
        let isScan = (d.count >= 6 && d[4] == 0x1F && d[5] == 0x81)
        let isHear = (d.count >= 6 && d[4] == 0x16 && d[5] == 0x81)
        guard isScan || isHear, let data = extractReply(d, cmdLo: isScan ? 0x1F : 0x16) else { return nil }
        guard data.count >= 10 else { return nil }
        let uid = (UInt32(data[0]) << 24) | (UInt32(data[1]) << 16) | (UInt32(data[2]) << 8) | UInt32(data[3])
        var pos = 5 // skip uid (4) + tag 0x04 (1)
        var rate: Double = 44100.0
        var enhance: UInt8 = 0
        if isScan {
            guard data.count >= 13 else { return nil }
            rate = Double(UInt16(data[pos]) | (UInt16(data[pos + 1]) << 8))
            if rate < 8000 { rate = 44100.0 }
            pos += 2
        }
        guard pos + 3 <= data.count else { return nil }
        let count = Int(UInt16(data[pos]) | (UInt16(data[pos + 1]) << 8))
        pos += 3 // count(2) + packetIdx(1)
        if isHear {
            guard pos < data.count else { return nil }
            enhance = data[pos]
            pos += 1
        }
        guard count > 0, count % 12 == 0, pos + count * 4 <= data.count else { return nil }
        var floats: [Double] = []
        floats.reserveCapacity(count)
        for i in 0..<count {
            let p = pos + i * 4
            let bits = UInt32(data[p]) | (UInt32(data[p + 1]) << 8) | (UInt32(data[p + 2]) << 16) | (UInt32(data[p + 3]) << 24)
            floats.append(Double(Float(bitPattern: bits)))
        }
        let half = count / 2
        return GoldenFilterReply(
            uid: uid, sampleRate: rate, enhanceType: enhance,
            leftBiquads: Array(floats[0..<half]),
            rightBiquads: Array(floats[half..<count])
        )
    }

    /// Evaluate cascaded biquad frequency response in dB at `freq` Hz (`a0, a1, a2, b0, b1, b2` per section).
    static func biquadDb(coeffs: [Double], freq: Double, sampleRate: Double) -> Double {
        guard !coeffs.isEmpty, sampleRate > 0 else { return 0 }
        let w = 2.0 * Double.pi * freq / sampleRate
        let cw = cos(w), sw = sin(w)
        let c2 = cos(2 * w), s2 = sin(2 * w)
        var totalDb = 0.0
        var i = 0
        while i + 5 < coeffs.count {
            let a0 = coeffs[i], a1 = coeffs[i + 1], a2 = coeffs[i + 2]
            let b0 = coeffs[i + 3], b1 = coeffs[i + 4], b2 = coeffs[i + 5]
            let numRe = b0 + b1 * cw + b2 * c2
            let numIm = -(b1 * sw + b2 * s2)
            let denRe = a0 + a1 * cw + a2 * c2
            let denIm = -(a1 * sw + a2 * s2)
            let numMag = hypot(numRe, numIm)
            let denMag = max(1e-9, hypot(denRe, denIm))
            totalDb += 20.0 * log10(max(1e-9, numMag / denMag))
            i += 6
        }
        return totalDb
    }

    /// Compute 6-axis Golden Sound radar radii (2..10, 10 = neutral) from hearing + optional ear-scan filters.
    static func goldenRadarRadii(hearing: GoldenFilterReply, scan: GoldenFilterReply? = nil) -> (left: [Double], right: [Double]) {
        var left: [Double] = [], right: [Double] = []
        for idx in 0..<goldenRadarFreqs.count {
            let f = goldenRadarFreqs[idx]
            let sc = goldenRadarScales[idx]
            var dbL = biquadDb(coeffs: hearing.leftBiquads, freq: f, sampleRate: hearing.sampleRate)
            var dbR = biquadDb(coeffs: hearing.rightBiquads, freq: f, sampleRate: hearing.sampleRate)
            if let s = scan {
                dbL += biquadDb(coeffs: s.leftBiquads, freq: f, sampleRate: s.sampleRate)
                dbR += biquadDb(coeffs: s.rightBiquads, freq: f, sampleRate: s.sampleRate)
            }
            left.append(max(2.0, min(10.0, 10.0 - abs(dbL) * 10.0 / sc)))
            right.append(max(2.0, min(10.0, 10.0 - abs(dbR) * 10.0 / sc)))
        }
        return (left, right)
    }

    /// Fallback radar estimate directly from the 12 hearing values when biquads aren't cached yet.
    static func goldenRadarFallback(values: [Int8]) -> (left: [Double], right: [Double]) {
        var left: [Double] = [], right: [Double] = []
        for idx in 0..<6 {
            let lv = idx < values.count ? Double(values[idx]) : -25
            let rv = (idx + 6) < values.count ? Double(values[idx + 6]) : -25
            // Map -55 (excellent hearing) -> ~9.5, +17 (strong boost) -> ~3.0
            left.append(max(2.0, min(10.0, 10.0 - max(0, (lv + 55.0) / 72.0) * 7.5)))
            right.append(max(2.0, min(10.0, 10.0 - max(0, (rv + 55.0) / 72.0) * 7.5)))
        }
        return (left, right)
    }
}
