import Foundation
import CryptoKit

// MARK: - HeyMelody private IoT API
//
// Reverse-engineered from HeyMelody 17.6.5 (com.heytap.headmod):
//
//   com.oplus.melody.model.net.F.a()      -> request headers, sign = HMAC-SHA1(body, secret) lowercase hex
//   com.oplus.melody.model.net.H          -> retrofit endpoints (POST v1/earphone/...)
//   com.heytap.headmod.localota.RegionConfig -> per-region host + AES-256-GCM wrapped secret
//   com.oplus.melody.common.util.T.b      -> static 32-byte AES key that unwraps those secrets
//
// The signature is computed over the exact bytes of the request body, so the
// body is serialized by hand here — whatever we send is what gets signed.

enum HeyMelodyRegion: Int, CaseIterable, Identifiable {
    case cn = 0
    case india = 1
    case sg = 2
    case eu = 3
    case us = 4

    var id: Int { rawValue }

    var code: String {
        switch self {
        case .cn: return "CN"
        case .india: return "IN"
        case .sg: return "SG"
        case .eu: return "EU"
        case .us: return "US"
        }
    }

    var host: String {
        switch self {
        case .cn: return "https://iot-earbuds-cn.heytapmobi.com/"
        case .india: return "https://iot-earbuds-in.allawnos.com/"
        case .sg: return "https://iot-earbuds-sg.allawnos.com/"
        case .eu: return "https://iot-earbuds-eu.allawnos.com/"
        case .us: return "https://iot-earbuds-us.allawnos.com/"
        }
    }

    /// HMAC-SHA1 request secret, unwrapped from RegionConfig at build time.
    var secret: String {
        switch self {
        case .cn: return "&*%earphone-OP7u3423**%$"
        case .india, .sg: return "&*%earphone-OP9U3544**%$"
        case .eu: return "&*%earphone-OP6r888s**%$"
        case .us: return "&*%earbuds-OP6rus-easts*%"
        }
    }

    static var `default`: HeyMelodyRegion { .cn }
}

enum HeyMelodyAPIError: LocalizedError {
    case transport(String)
    case http(Int, String)
    case api(code: Int, message: String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .transport(let s): return s
        case .http(let code, let body): return "HTTP \(code): \(body.prefix(200))"
        case .api(let code, let message): return "API \(code): \(message)"
        case .emptyResponse: return "Empty response"
        }
    }
}

// MARK: - Theme model
struct HeyMelodyAsset: Hashable {
    let url: URL
    let sha256: String?
    let bytes: Int

    var sizeText: String { ByteFormatter.string(bytes) }
}

struct HeyMelodyTheme: Identifiable, Hashable {
    let id: Int64              // material id (unique)
    let themeId: Int
    let productId: String
    let color: Int
    let title: String
    let summary: String
    let isStatic: Bool
    let previewImage: URL?
    let anim: HeyMelodyAsset?
    let darkAnim: HeyMelodyAsset?
    let preview: HeyMelodyAsset?
    let tone: HeyMelodyAsset?

    /// Localised title (the API returns Chinese for every locale).
    var displayName: String { title.isEmpty ? "Theme \(themeId)" : trTitle(title) }

    /// Folder name inside ~/Library/Application Support/OnePlusBuds/Themes.
    /// HeyMelodyThemePack.scan() matches packs by substring of the product id,
    /// so the folder must always start with the 6-hex pid.
    var folderName: String {
        var name = "\(productId)_c\(color)_t\(themeId)_"
        let slug = ThemeInstaller.slug(title)
        name += slug.isEmpty ? "theme" : slug
        return name
    }

    var totalBytes: Int {
        [anim, darkAnim, preview, tone].compactMap { $0?.bytes }.reduce(0, +)
    }
}

enum ByteFormatter {
    static func string(_ bytes: Int) -> String {
        let b = Double(bytes)
        if bytes >= 1_073_741_824 { return String(format: "%.2f GB", b / 1_073_741_824) }
        if bytes >= 1_048_576 { return String(format: "%.1f MB", b / 1_048_576) }
        if bytes >= 1024 { return String(format: "%.0f KB", b / 1024) }
        return "\(bytes) B"
    }
}

// MARK: - Client
enum HeyMelodyAPI {
    /// BuildConfig.FLAVOR_product = "pall"; S.u() matches com.heytap.headmod -> "2"
    static let channel = "2"
    /// RegionConfig.versionCode() = BuildConfig.VERSION_CODE for region CN
    static let versionCode = "117006005"

    /// F.a(): Mac("HmacSha1").doFinal(body UTF-8) -> lowercase hex (J.c()).
    static func sign(body: Data, secret: String) -> String {
        let key = SymmetricKey(data: Data(secret.utf8))
        let mac = HMAC<Insecure.SHA1>.authenticationCode(for: body, using: key)
        var hex = ""
        mac.withUnsafeBytes { buf in
            hex.reserveCapacity(buf.count * 2)
            for b in buf { hex += String(format: "%02x", b) }
        }
        return hex
    }

    /// F.t() builds platform/channel/versionCode first, then the endpoint params.
    static func bodyString(_ params: [(String, String)]) -> String {
        var s = "{\"platform\":\"android\",\"channel\":\"\(channel)\",\"versionCode\":\"\(versionCode)\""
        for (k, v) in params {
            s += ",\"\(escape(k))\":\"\(escape(v))\""
        }
        return s + "}"
    }

    private static func escape(_ s: String) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: out.append(ch)
            }
        }
        return out
    }

    static func post(path: String,
                     params: [(String, String)],
                     region: HeyMelodyRegion) async throws -> [String: Any] {
        let body = bodyString(params)
        let bodyData = Data(body.utf8)

        var req = URLRequest(url: URL(string: region.host + path)!)
        req.httpMethod = "POST"
        req.httpBody = bodyData
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("earphone", forHTTPHeaderField: "appid")
        req.setValue("\(Int(Date().timeIntervalSince1970 * 1000))", forHTTPHeaderField: "ts")
        req.setValue(UUID().uuidString.lowercased(), forHTTPHeaderField: "nonce")
        req.setValue("v1", forHTTPHeaderField: "sv")
        req.setValue(sign(body: bodyData, secret: region.secret), forHTTPHeaderField: "sign")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw HeyMelodyAPIError.transport(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw HeyMelodyAPIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        guard !data.isEmpty else { throw HeyMelodyAPIError.emptyResponse }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HeyMelodyAPIError.transport("Bad JSON")
        }
        let code = intValue(obj["code"]) ?? -1
        guard code == 0 || code == 200 else {
            throw HeyMelodyAPIError.api(code: code, message: obj["msg"] as? String ?? "")
        }
        return obj
    }

    // ------------------------------------------------------- endpoints ----

    /// F.l() -> H.g() -> v1/earphone/personalize/list_theme
    static func listThemes(productId: String, color: Int, language: String,
                           region: HeyMelodyRegion) async throws -> [HeyMelodyTheme] {
        let obj = try await post(path: "v1/earphone/personalize/list_theme",
                                 params: [("productId", productId),
                                          ("color", "\(color)"),
                                          ("language", language)],
                                 region: region)
        guard let arr = obj["data"] as? [Any] else { return [] }
        return arr.compactMap { parseTheme($0, productId: productId, color: color) }
    }

    /// F.h() -> H.e() -> v1/earphone/personalize/get_default_theme
    static func defaultTheme(productId: String, color: Int, language: String,
                             region: HeyMelodyRegion) async throws -> HeyMelodyTheme? {
        let obj = try await post(path: "v1/earphone/personalize/get_default_theme",
                                 params: [("productId", productId),
                                          ("color", "\(color)"),
                                          ("language", language)],
                                 region: region)
        guard let dict = obj["data"] as? [String: Any] else { return nil }
        return parseTheme(dict, productId: productId, color: color)
    }

    /// F.m() -> H.a() -> v1/earphone/personalize/list_series
    static func listSeries(productId: String, color: Int, language: String,
                           region: HeyMelodyRegion) async throws -> [[String: Any]] {
        let obj = try await post(path: "v1/earphone/personalize/list_series",
                                 params: [("productId", productId),
                                          ("color", "\(color)"),
                                          ("language", language)],
                                 region: region)
        return (obj["data"] as? [[String: Any]]) ?? []
    }

    /// F.k() -> H.l() -> v1/earphone/personalize/list_series_theme
    static func listSeriesThemes(productId: String, seriesId: Int, color: Int, language: String,
                                 region: HeyMelodyRegion) async throws -> [HeyMelodyTheme] {
        let obj = try await post(path: "v1/earphone/personalize/list_series_theme",
                                 params: [("productId", productId),
                                          ("seriesId", "\(seriesId)"),
                                          ("color", "\(color)"),
                                          ("language", language)],
                                 region: region)
        guard let arr = obj["data"] as? [Any] else { return [] }
        return arr.compactMap { parseTheme($0, productId: productId, color: color) }
    }

    // --------------------------------------------------------- parsing ----

    /// `color` is the colour that was queried: the payload often omits it
    /// entirely (the default theme record carries no colour at all).
    static func parseTheme(_ raw: Any, productId: String, color: Int) -> HeyMelodyTheme? {
        guard let d = raw as? [String: Any] else { return nil }
        guard let id = int64(d["id"]) else { return nil }

        func asset(_ urlKey: String, _ shaKey: String, _ sizeKey: String) -> HeyMelodyAsset? {
            guard let s = d[urlKey] as? String, !s.isEmpty, let url = URL(string: s) else { return nil }
            let sha = (d[shaKey] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let size = intValue(d[sizeKey]) ?? 0
            return HeyMelodyAsset(url: url, sha256: sha, bytes: size)
        }

        var previewURL: URL?
        if let s = d["previewListImgUrl"] as? String, !s.isEmpty { previewURL = URL(string: s) }

        return HeyMelodyTheme(
            id: id,
            themeId: intValue(d["themeId"]) ?? 0,
            productId: productId,
            color: intValue(d["color"]) ?? color,
            title: d["title"] as? String ?? "",
            summary: d["summary"] as? String ?? "",
            isStatic: (d["isStatic"] as? Bool) ?? false,
            previewImage: previewURL,
            anim: asset("animUrl", "animSHA256", "animSize"),
            darkAnim: asset("darkAnimUrl", "darkAnimSHA256", "darkAnimSize"),
            preview: asset("previewAnim", "previewAnimSHA256", "previewAnimSize"),
            tone: asset("toneUrl", "toneSHA256", "toneSize")
        )
    }

    static func intValue(_ v: Any?) -> Int? {
        switch v {
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s)
        default: return nil
        }
    }

    static func int64(_ v: Any?) -> Int64? {
        switch v {
        case let n as NSNumber: return n.int64Value
        case let s as String: return Int64(s)
        default: return nil
        }
    }
}
