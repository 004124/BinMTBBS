import Foundation

let semaphore = DispatchSemaphore(value: 0)
Task {
    let http = HTTPClient()
    do {
        let raw = try await http.get("misc.php", query: ["mod": "ranklist", "type": "member", "view": "credit", "mobile": "2"])
        let root = HTMLParser.parse(raw.text)
        let boxes = root.all { $0.hasClass("comiis_ranklist_box") }
        print("RANK boxes", boxes.count)
        for (i, b) in boxes.enumerated() {
            let anchors = b.findAll("a").filter { $0.attr("href").contains("uid=") }
            print("RANK box", i, b.tag, b.attr("class"), "allA", b.findAll("a").count, "uidA", anchors.count, "text", b.text.prefix(40))
            if let a = anchors.first { print("RANK first href", a.attr("href")) }
        }
        let all = root.findAll("a").filter { $0.attr("href").contains("uid=") }
        print("RANK all anchors", all.count, "first", all.first?.attr("href") ?? "none", "uid", all.first.map { ForumHTML.uidFromHref($0.attr("href")) } ?? -1, "containsDo", all.first?.attr("href").contains("do=profile") ?? false)
        let parsed = MiscParser.parseRankings(raw.text)
        print("RANK parsed", parsed.count)
    } catch { print("PROBE ERROR", error.localizedDescription) }
    semaphore.signal()
}
semaphore.wait()
