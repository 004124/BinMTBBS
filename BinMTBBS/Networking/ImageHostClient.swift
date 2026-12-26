import Foundation
import UIKit

struct UploadedImage: Hashable {
    let url: String
    let bbcode: String
    let thumbnail: String
}

enum ImageHostError: LocalizedError {
    case invalidImage
    case tokenMissing
    case server(String)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "无法读取这张图片"
        case .tokenMissing: return "图床令牌获取失败，请稍后重试"
        case .server(let message): return message
        case .http(let code): return "图床返回 HTTP \(code)"
        }
    }
}

final class ImageHostClient {
    static let shared = ImageHostClient()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 40
        config.timeoutIntervalForResource = 120
        session = URLSession(configuration: config)
    }

    private let base = "https://img.binmt.cc/"
    private let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

    /// 把相册取到的 Data 统一转成 JPEG：纠正 HEIC 兼容问题、限制最长边、减小上传体积。
    static func prepareJPEG(_ data: Data, maxDimension: CGFloat = 2560, quality: CGFloat = 0.88) throws -> Data {
        guard let image = UIImage(data: data) else { throw ImageHostError.invalidImage }
        let width = image.size.width * image.scale
        let height = image.size.height * image.scale
        guard width > 0, height > 0 else { throw ImageHostError.invalidImage }
        let longest = max(width, height)
        let ratio = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(width: max(1, (width * ratio).rounded()), height: max(1, (height * ratio).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let redrawn = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = redrawn.jpegData(compressionQuality: quality) else { throw ImageHostError.invalidImage }
        return jpeg
    }

    private func fetchToken() async throws -> String {
        var request = URLRequest(url: URL(string: base)!)
        request.setValue(ua, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ImageHostError.http((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        let patterns = [
            "<meta[^>]*name=[\"']csrf-token[\"'][^>]*content=[\"']([^\"']+)[\"']",
            "<meta[^>]*content=[\"']([^\"']+)[\"'][^>]*name=[\"']csrf-token[\"']"
        ]
        for pattern in patterns {
            if let groups = regexGroups(pattern, in: html), !groups[1].isEmpty { return groups[1] }
        }
        throw ImageHostError.tokenMissing
    }

    private func multipart(fileData: Data, filename: String, boundary: String) -> Data {
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n")
        append("Content-Type: image/jpeg\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")
        return body
    }

    private struct UploadResponse: Decodable {
        struct Payload: Decodable {
            struct Links: Decodable {
                let url: String?
                let bbcode: String?
                let thumbnail_url: String?
            }
            let links: Links?
        }
        let status: Bool?
        let message: String?
        let data: Payload?
    }

    func upload(imageData: Data, filename: String = "", progress: ((Double) -> Void)? = nil) async throws -> UploadedImage {
        progress?(0.05)
        let jpeg = try Self.prepareJPEG(imageData)
        progress?(0.2)
        var token = try await fetchToken()
        progress?(0.3)
        var retried = false

        while true {
            let boundary = "----MTBBSImage\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
            let safeName = "mtbbs-\(Int(Date().timeIntervalSince1970))-\(Int.random(in: 1000...9999)).jpg"
            var request = URLRequest(url: URL(string: base + "upload")!)
            request.httpMethod = "POST"
            request.setValue(ua, forHTTPHeaderField: "User-Agent")
            request.setValue(token, forHTTPHeaderField: "X-CSRF-TOKEN")
            request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
            request.setValue(base, forHTTPHeaderField: "Referer")
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.httpBody = multipart(fileData: jpeg, filename: safeName, boundary: boundary)
            progress?(0.45)

            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ImageHostError.http(0) }
            progress?(0.9)
            if http.statusCode == 419 && !retried {
                retried = true
                token = try await fetchToken()
                continue
            }
            guard (200..<300).contains(http.statusCode) else { throw ImageHostError.http(http.statusCode) }
            guard let decoded = try? JSONDecoder().decode(UploadResponse.self, from: data) else {
                throw ImageHostError.server("图床返回了无法识别的内容，请稍后重试")
            }
            if decoded.status == false { throw ImageHostError.server(decoded.message ?? "图片上传被拒绝") }
            guard let links = decoded.data?.links, let url = links.url, let bbcode = links.bbcode, !url.isEmpty else {
                throw ImageHostError.server(decoded.message ?? "图床没有返回图片地址")
            }
            progress?(1.0)
            return UploadedImage(url: url, bbcode: bbcode, thumbnail: links.thumbnail_url ?? url)
        }
    }
}
