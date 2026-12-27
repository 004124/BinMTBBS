import Foundation

// MARK: - Multipart

struct MultipartFile {
    let fieldName: String
    let filename: String
    let mimeType: String
    let data: Data
}

struct MultipartBody {
    var fields: [String: String] = [:]
    var files: [MultipartFile] = []
}

// MARK: - Result

struct HTTPResult {
    let status: Int
    let url: URL
    let headers: [AnyHashable: Any]
    let data: Data
    let text: String
    let mimeType: String

    var isHTML: Bool {
        let lower = mimeType.lowercased()
        if lower.contains("text/html") || lower.contains("application/xhtml") { return true }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.hasPrefix("<!doctype html") || trimmed.hasPrefix("<html") || trimmed.hasPrefix("<?xml")
    }

    func header(_ name: String) -> String {
        for (key, value) in headers {
            if let keyString = key as? String, keyString.lowercased() == name.lowercased() {
                return "\(value)"
            }
        }
        return ""
    }
}

// MARK: - ACW solver

enum AcwSolver {
    static let defaultPermutation = [0xf, 0x23, 0x1d, 0x18, 0x21, 0x10, 0x1, 0x26, 0xa, 0x9, 0x13, 0x1f, 0x28, 0x1b, 0x16, 0x17, 0x19, 0xd, 0x6, 0xb, 0x27, 0x12, 0x14, 0x8, 0xe, 0x15, 0x20, 0x1a, 0x2, 0x1e, 0x7, 0x4, 0x11, 0x5, 0x3, 0x1c, 0x22, 0x25, 0xc, 0x24]
    static let key = "3000176000856006061501533003690027800375"

    static func solve(html: String) -> String? {
        guard let groups = regexGroups("arg1\\s*=\\s*'([0-9A-Fa-f]+)'", in: html) else { return nil }
        let rawArg = groups[1].uppercased()
        guard !rawArg.isEmpty else { return nil }
        let argChars = Array(rawArg)
        var permutation = defaultPermutation
        if let pg = regexGroups("var\\s+m\\s*=\\s*\\[([^\\]]+)\\]", in: html) {
            let numbers: [Int] = pg[1].split(separator: ",").compactMap { token in
                let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if trimmed.hasPrefix("0x") { return Int(trimmed.dropFirst(2), radix: 16) }
                return Int(trimmed)
            }
            if numbers.count == argChars.count { permutation = numbers }
        }
        guard permutation.count == argChars.count else { return nil }
        var q = Array(repeating: Character("0"), count: argChars.count)
        for x in 0..<argChars.count {
            for z in 0..<permutation.count where permutation[z] == x + 1 {
                q[z] = argChars[x]
            }
        }
        let uChars = Array(String(q))
        let keyChars = Array(key)
        var output = ""
        var index = 0
        let limit = min(uChars.count, keyChars.count)
        while index + 2 <= limit {
            let a = Int(String(uChars[index..<(index + 2)]), radix: 16) ?? 0
            let b = Int(String(keyChars[index..<(index + 2)]), radix: 16) ?? 0
            output += String(format: "%02x", a ^ b)
            index += 2
        }
        return output.count == uChars.count ? output : nil
    }
}

// MARK: - HTTP client

final class HTTPClient {
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
    static let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

    private let session: URLSession
    private let baseURL = SessionManager.baseURL

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = HTTPCookieStorage.shared
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 90
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    // MARK: URL & encoding

    func buildURL(_ path: String, query: [String: String]? = nil) -> URL? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let absolute = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL,
              var components = URLComponents(url: absolute, resolvingAgainstBaseURL: true) else { return nil }
        if let query = query, !query.isEmpty {
            var items = components.queryItems ?? []
            for key in query.keys.sorted() {
                items.append(URLQueryItem(name: key, value: query[key]))
            }
            components.queryItems = items
        }
        return components.url
    }

    static func formEncode(_ fields: [String: String]) -> Data {
        var pairs: [String] = []
        for key in fields.keys.sorted() {
            pairs.append("\(escape(key))=\(escape(fields[key] ?? ""))")
        }
        return Data(pairs.joined(separator: "&").utf8)
    }

    static func escape(_ value: String) -> String {
        var out = ""
        for byte in value.utf8 {
            switch byte {
            case 48...57, 65...90, 97...122, 45, 46, 95, 42:
                out.append(Character(UnicodeScalar(byte)))
            case 32:
                out.append("+")
            default:
                out += String(format: "%%%02X", byte)
            }
        }
        return out
    }

    private func multipartData(_ body: MultipartBody, boundary: String) -> Data {
        var data = Data()
        func append(_ string: String) { data.append(Data(string.utf8)) }
        for key in body.fields.keys.sorted() {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n")
            append("\(body.fields[key] ?? "")\r\n")
        }
        for file in body.files {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(file.fieldName)\"; filename=\"\(file.filename)\"\r\n")
            append("Content-Type: \(file.mimeType)\r\n\r\n")
            data.append(file.data)
            append("\r\n")
        }
        append("--\(boundary)--\r\n")
        return data
    }

    // MARK: Core request

    private func rawRequest(
        path: String,
        method: String,
        query: [String: String]?,
        form: [String: String]?,
        multipart: MultipartBody?,
        headers: [String: String],
        referer: String?,
        desktop: Bool
    ) async throws -> HTTPResult {
        guard let url = buildURL(path, query: query) else { throw APIError.network("请求地址无效") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(desktop ? Self.desktopUA : Self.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9,en;q=0.5", forHTTPHeaderField: "Accept-Language")
        request.setValue(referer ?? baseURL.absoluteString, forHTTPHeaderField: "Referer")
        request.setValue("keep-alive", forHTTPHeaderField: "Connection")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }

        if let multipart = multipart {
            let boundary = "----MTBBSBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.httpBody = multipartData(multipart, boundary: boundary)
        } else if let form = form {
            request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = Self.formEncode(form)
        } else if method.uppercased() == "POST" {
            request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data()
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.network("服务器返回了无法识别的响应") }
            // 站点个别页面混有非法 UTF-8 字节（例如老头像/附件路径），
            // String(data:encoding:.utf8) 会整体失败并被迫回退成 Latin-1，
            // 导致整页中文变成乱码。这里使用容错解码：非法字节替换为 U+FFFD，
            // 其余合法 UTF-8 中文保持不变。
            let text = String(decoding: data, as: UTF8.self)
            return HTTPResult(
                status: http.statusCode,
                url: http.url ?? url,
                headers: http.allHeaderFields,
                data: data,
                text: text,
                mimeType: http.value(forHTTPHeaderField: "Content-Type") ?? ""
            )
        } catch let error as APIError {
            throw error
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw APIError.cancelled
            case .timedOut: throw APIError.network("请求超时，请检查网络后重试")
            case .notConnectedToInternet, .networkConnectionLost: throw APIError.network("网络不可用，请检查连接")
            default: throw APIError.network("网络请求失败：\(error.localizedDescription)")
            }
        } catch {
            throw APIError.network("网络请求失败：\(error.localizedDescription)")
        }
    }

    private func isChallenge(_ result: HTTPResult) -> Bool {
        guard result.status == 200, result.text.count < 12000 else { return false }
        return result.text.contains("acw_sc__v2") && result.text.contains("arg1")
    }

    func request(
        _ path: String,
        method: String = "GET",
        query: [String: String]? = nil,
        form: [String: String]? = nil,
        multipart: MultipartBody? = nil,
        headers: [String: String] = [:],
        referer: String? = nil,
        desktop: Bool = false,
        allowWAFRetry: Bool = true
    ) async throws -> HTTPResult {
        var result = try await rawRequest(path: path, method: method, query: query, form: form, multipart: multipart, headers: headers, referer: referer, desktop: desktop)
        var attempts = 0
        while isChallenge(result), attempts < 3 {
            guard let value = AcwSolver.solve(html: result.text) else { break }
            SessionManager.shared.setCookie(name: "acw_sc__v2", value: value, domain: SessionManager.host, path: "/", expires: Date().addingTimeInterval(3600))
            SessionManager.shared.persistCookies()
            attempts += 1
            result = try await rawRequest(path: path, method: method, query: query, form: form, multipart: multipart, headers: headers, referer: referer, desktop: desktop)
        }
        // 注意：部分 Discuz AJAX/表单接口成功时返回 HTTP 200 + 空响应体，
        // 不能把空 200 一律当成 WAF 拦截；只有挑战页、403、429 才判定为被拦截。
        if isChallenge(result) || result.status == 403 || result.status == 429 {
            throw APIError.blocked(result.status)
        }
        if desktop { SessionManager.shared.deleteCookie(named: "mobile") }
        SessionManager.shared.persistCookies()
        return result
    }

    func get(_ path: String, query: [String: String]? = nil, headers: [String: String] = [:], referer: String? = nil, desktop: Bool = false) async throws -> HTTPResult {
        try await request(path, method: "GET", query: query, headers: headers, referer: referer, desktop: desktop)
    }

    func post(_ path: String, query: [String: String]? = nil, form: [String: String], headers: [String: String] = [:], referer: String? = nil, desktop: Bool = false) async throws -> HTTPResult {
        try await request(path, method: "POST", query: query, form: form, headers: headers, referer: referer, desktop: desktop)
    }
}
