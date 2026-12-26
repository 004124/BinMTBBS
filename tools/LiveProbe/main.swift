import Foundation

func hexPreview(_ data: Data, around needle: String) -> String {
    guard let text = String(data: data, encoding: .isoLatin1), let range = text.range(of: needle) else { return "needle not found" }
    let start = text.index(range.lowerBound, offsetBy: -24, limitedBy: text.startIndex) ?? text.startIndex
    let end = text.index(range.upperBound, offsetBy: 48, limitedBy: text.endIndex) ?? text.endIndex
    let slice = String(text[start..<end])
    return slice.unicodeScalars.map { String(format: "%02x", $0.value) }.joined(separator: " ")
}

let semaphore = DispatchSemaphore(value: 0)
Task {
    do {
        let http = HTTPClient()
        let raw = try await http.get("forum.php", query: ["mod": "guide", "view": "hot", "mobile": "2"])
        print("RAW status", raw.status, "url", raw.url.absoluteString, "mime", raw.mimeType)
        print("RAW headers", raw.headers)
        print("RAW text prefix:", raw.text.prefix(200).replacingOccurrences(of: "\n", with: " "))
        print("RAW data hex around mobile:", hexPreview(raw.data, around: "mobile"))
        print("RAW utf8 title:", regexGroups("<title>([^<]*)</title>", in: raw.text)?.first ?? "none")
        if let latin = String(data: raw.data, encoding: .isoLatin1), let bytes = latin.data(using: .isoLatin1), let fixed = String(data: bytes, encoding: .utf8) {
            print("RAW latin1->utf8 title:", regexGroups("<title>([^<]*)</title>", in: fixed)?.first ?? "none")
        }
        let portal = try await DiscuzAPI.shared.fetchHomePortal()
        print("PORTAL forums:", portal.hotForums.prefix(4).map { $0.name })
        let feed = try await DiscuzAPI.shared.fetchHotFeed(page: 1)
        print("FEED count:", feed.threads.count, "first:", feed.threads.first?.title ?? "")
        if let firstRaw = feed.threads.first { print("FEED first forum:", firstRaw.forumName, "author:", firstRaw.authorName) }
    } catch {
        print("LIVE ERROR:", error.localizedDescription)
    }
    semaphore.signal()
}
semaphore.wait()
