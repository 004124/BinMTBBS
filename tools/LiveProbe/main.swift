import Foundation

let semaphore = DispatchSemaphore(value: 0)
Task {
    let http = HTTPClient()
    do {
        let raw = try await http.get("misc.php", query: ["mod": "ranklist", "type": "member", "view": "credit", "mobile": "2"])
        print("RANK raw", raw.status, raw.url.absoluteString, raw.mimeType, "len", raw.text.count)
        print("RANK has box", raw.text.contains("comiis_ranklist_box"), "has profile", raw.text.contains("do=profile"), "has logins", raw.text.contains("loginform"))
        let root = HTMLParser.parse(raw.text)
        print("RANK title", root.find("title")?.text ?? "none")
        print("RANK text prefix", root.first(where: { $0.hasClass("comiis_bodybox") })?.text.prefix(240) ?? "no body")
        let anchors = root.findAll("a").filter { $0.attr("href").contains("uid=") }
        print("RANK anchors", anchors.count, anchors.prefix(3).map { $0.attr("href") + " :: " + $0.text.prefix(30) })
        let parsed = try await DiscuzAPI.shared.fetchRankings(.credit)
        print("RANK parsed", parsed.count, parsed.prefix(2).map { "\($0.rank) \($0.name) \($0.valueText)" })
        let tags = try await DiscuzAPI.shared.fetchTags()
        print("TAGS parsed", tags.count, tags.prefix(2).map { $0.name })
        let profile = try await DiscuzAPI.shared.fetchUserProfile(uid: 145345)
        print("PROFILE", profile.username, profile.level, profile.credits, profile.gender, "threads?")
        let threads = try await DiscuzAPI.shared.fetchUserThreads(uid: 145345)
        print("USER THREADS", threads.threads.count)
    } catch { print("PROBE ERROR", error.localizedDescription) }
    semaphore.signal()
}
semaphore.wait()
