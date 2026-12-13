import Foundation
import CoreBluetooth

/// Passive CoreBluetooth BLE advertisement reader for OPPO (0x079A), OnePlus (0x072F),
/// realme (0xA408), and Google Fast Pair (0xFE2C) packets.
/// Used to supplement closed-lid case battery & bud levels when RFCOMM doesn't report the case.
final class BLEBatteryMonitor: NSObject, CBCentralManagerDelegate {
    struct Reading: Equatable {
        let productId: String?
        let colorId: Int?
        let left: Int?
        let right: Int?
        let caseLevel: Int?
        let leftCharging: Bool
        let rightCharging: Bool
        let caseCharging: Bool
    }

    private var central: CBCentralManager?
    private var stopTimer: Timer?
    private var scanning = false
    private var desiredProductId: String?
    private var pendingBurst = false
    var onReading: ((Reading) -> Void)?

    static let oppoCompanyId: UInt16    = 0x079A
    static let onePlusCompanyId: UInt16 = 0x072F
    static let realmeCompanyId: UInt16  = 0xA408
    private static let fastPairUUID = CBUUID(string: "FE2C")

    func triggerBurst(productId: String?, duration: TimeInterval = 10.0) {
        desiredProductId = productId?.uppercased()
        if central == nil {
            // Avoid prompting/failing in headless CLI or unbundled test runs
            guard Bundle.main.bundleIdentifier != nil else { return }
            pendingBurst = true
            central = CBCentralManager(delegate: self, queue: .main, options: [
                CBCentralManagerOptionShowPowerAlertKey: false
            ])
            return
        }
        startScan(duration: duration)
    }

    func stop() {
        pendingBurst = false
        stopTimer?.invalidate()
        stopTimer = nil
        if scanning, let c = central, c.state == .poweredOn {
            c.stopScan()
        }
        scanning = false
    }

    private func startScan(duration: TimeInterval) {
        guard let c = central, c.state == .poweredOn else {
            pendingBurst = true
            return
        }
        pendingBurst = false
        if !scanning {
            scanning = true
            c.scanForPeripherals(withServices: nil, options: [
                CBCentralManagerScanOptionAllowDuplicatesKey: true
            ])
        }
        stopTimer?.invalidate()
        stopTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.stop()
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn && pendingBurst {
            startScan(duration: 10.0)
        } else if central.state != .poweredOn {
            scanning = false
            stopTimer?.invalidate()
            stopTimer = nil
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        // Ignore very distant advertisements to avoid picking up unrelated nearby earbuds
        let rssiVal = RSSI.intValue
        if rssiVal < -90 || rssiVal == 127 { return }

        if let mfg = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
           let reading = Self.parseManufacturerData(Array(mfg)) {
            if let wanted = desiredProductId, let got = reading.productId, wanted != got {
                return
            }
            onReading?(reading)
            if reading.caseLevel != nil { stop() }
            return
        }

        if let svcMap = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
           let fpData = svcMap[Self.fastPairUUID],
           let reading = Self.parseFastPairData(Array(fpData)) {
            // Only accept Fast Pair when peripheral name matches supported OnePlus/OPPO/realme buds
            let pName = (peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "")
            if !pName.isEmpty && !Proto.isSupportedName(pName) { return }
            if pName.isEmpty && desiredProductId != nil { return }
            onReading?(reading)
            if reading.caseLevel != nil { stop() }
        }
    }

    // MARK: Pure static decoders (unit-tested)

    /// Parse OPPO (0x079A), OnePlus (0x072F), or realme (0xA408) BLE manufacturer advertisement.
    static func parseManufacturerData(_ bytes: [UInt8]) -> Reading? {
        guard bytes.count >= 9 else { return nil }
        let company = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        guard company == oppoCompanyId || company == onePlusCompanyId || company == realmeCompanyId else {
            return nil
        }
        let p = Array(bytes[2...])
        guard p.count >= 7 else { return nil }
        let rawPid = Int(p[0]) | (Int(p[1]) << 8) | (Int(p[2]) << 16)
        let pid = ModelCatalog.formatProductId(rawPid)
        let flags = UInt16(p[3]) | (UInt16(p[4]) << 8)
        // Flag bit 0 must be set, and magic bytes at offset 5..6 must be (01|03, 98)
        guard (flags & 0x0001) != 0, p[6] == 0x98, (p[5] == 0x01 || p[5] == 0x03) else {
            return nil
        }
        var pos = 7
        if (flags & 0x0002) != 0 { pos += 1 } // pairing state
        if (flags & 0x0004) != 0 { pos += 6 } // secondary address
        if (flags & 0x0008) != 0 { pos += 1 } // earbud status

        var left: Int? = nil, right: Int? = nil, caseLvl: Int? = nil
        if (flags & 0x0010) != 0 {
            guard pos + 3 <= p.count else { return nil }
            let decodeLevel: (UInt8) -> Int? = { b in
                guard (b & 0x01) != 0 else { return nil }
                let v = Int((b >> 1) & 0x7F)
                return (1...100).contains(v) ? v : nil
            }
            left = decodeLevel(p[pos])
            right = decodeLevel(p[pos + 1])
            caseLvl = decodeLevel(p[pos + 2])
            pos += 3
        }
        var colorId: Int? = nil
        if (flags & 0x0020) != 0, pos < p.count {
            colorId = Int(p[pos])
        }
        guard left != nil || right != nil || caseLvl != nil else { return nil }
        return Reading(productId: pid, colorId: colorId,
                       left: left, right: right, caseLevel: caseLvl,
                       leftCharging: false, rightCharging: false, caseCharging: false)
    }

    /// Parse Google Fast Pair (0xFE2C) service data for battery field (type 3 or 4, len 3).
    static func parseFastPairData(_ bytes: [UInt8]) -> Reading? {
        guard bytes.count >= 5 else { return nil }
        let version = (bytes[0] >> 4) & 0x0F
        guard version == 0 else { return nil }
        var pos = 1
        while pos < bytes.count {
            let hdr = bytes[pos]
            pos += 1
            let len = Int((hdr >> 4) & 0x0F)
            let fieldType = hdr & 0x0F
            guard pos + len <= bytes.count else { break }
            if (fieldType == 3 || fieldType == 4) && len == 3 {
                let parseByte: (UInt8) -> (Int?, Bool) = { b in
                    let pct = Int(b & 0x7F)
                    let chg = (b & 0x80) != 0
                    return (pct <= 100 ? pct : nil, chg)
                }
                let (l, lc) = parseByte(bytes[pos])
                let (r, rc) = parseByte(bytes[pos + 1])
                let (c, cc) = parseByte(bytes[pos + 2])
                if l != nil || r != nil || c != nil {
                    return Reading(productId: nil, colorId: nil,
                                   left: l, right: r, caseLevel: c,
                                   leftCharging: lc, rightCharging: rc, caseCharging: cc)
                }
            }
            pos += len
        }
        return nil
    }
}
