import Foundation

func title(_ text: String) -> String { regexGroups("<title>([^<]*)</title>", in: text)?.first ?? "none" }
func titleHex(_ data: Data) -> String {
    guard let range = data.range(of: Data("<title>".utf8)) else { return "not found" }
    let slice = data[range.upperBound..<min(data.endIndex, range.upperBound + 36)]
    return slice.map { String(format: "%02x", $0) }.joined(separator: " ")
}

let semaphore = DispatchSemaphore(value: 0)
Task {
    let http = HTTPClient()
    let variants: [(String, String, [String: String]?)] = [
        ("sorted", "forum.php", ["mod": "guide", "view": "hot", "mobile": "2"]),
        ("canonical", "forum.php?mod=guide&view=hot&mobile=2", nil),
        ("mobileFirst", "forum.php?mobile=2&mod=guide&view=hot", nil),
        ("forumNoMobile", "forum.php?mod=guide&view=hot", nil),
        ("mobileOnly", "forum.php?mobile=2", nil)
    ]
    for (label, path, query) in variants {
        do {
            let raw = try await http.get(path, query: query)
            print("VAR \(label) status", raw.status, "url", raw.url.absoluteString, "mime", raw.mimeType)
            print("VAR \(label) title:", title(raw.text))
            print("VAR \(label) hex:", titleHex(raw.data))
            if let latin = String(data: raw.data, encoding: .isoLatin1), let bytes = latin.data(using: .isoLatin1), let fixed = String(data: bytes, encoding: .utf8) {
                print("VAR \(label) repaired:", title(fixed))
            }
        } catch { print("VAR \(label) ERROR", error.localizedDescription) }
    }
    do {
        let feed = try await DiscuzAPI.shared.fetchHotFeed(page: 1)
        print("FEED:", feed.threads.first?.title ?? "", "|", feed.threads.first?.forumName ?? "")
    } catch { print("FEED ERROR", error.localizedDescription) }
    semaphore.signal()
}
semaphore.wait()
