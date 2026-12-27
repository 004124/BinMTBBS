import Foundation

// MARK: - Regex helpers

func regexGroups(_ pattern: String, in text: String, caseInsensitive: Bool = true) -> [String]? {
    guard let expression = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : []) else { return nil }
    let ns = text as NSString
    guard let match = expression.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
    return (0..<match.numberOfRanges).map { index in
        let range = match.range(at: index)
        return range.location == NSNotFound ? "" : ns.substring(with: range)
    }
}

func regexAllGroups(_ pattern: String, in text: String, caseInsensitive: Bool = true) -> [[String]] {
    guard let expression = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : []) else { return [] }
    let ns = text as NSString
    return expression.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
        (0..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            return range.location == NSNotFound ? "" : ns.substring(with: range)
        }
    }
}

func firstInt(_ text: String) -> Int? {
    guard let groups = regexGroups("(\\d[\\d,]*)", in: text) else { return nil }
    return Int(groups[1].replacingOccurrences(of: ",", with: ""))
}

func digitsOnly(_ text: String) -> Int {
    let digits = text.filter { $0.isNumber }
    return Int(digits) ?? 0
}

func normalizedSpace(_ text: String) -> String {
    cleanForumText(text)
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - Shared forum helpers

enum ForumHTML {
    static let base = "https://bbs.binmt.cc/"

    static func absolute(_ raw: String) -> String {
        let value = decodeHTMLEntities(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        if value.isEmpty { return "" }
        if value.hasPrefix("//") { return "https:" + value }
        if value.lowercased().hasPrefix("http://") || value.lowercased().hasPrefix("https://") { return value }
        if value.hasPrefix("/") { return "https://bbs.binmt.cc" + value }
        if value.hasPrefix("./") { return base + String(value.dropFirst(2)) }
        if value.hasPrefix("mailto:") || value.hasPrefix("tel:") { return value }
        if let url = URL(string: value, relativeTo: URL(string: base)!)?.absoluteURL { return url.absoluteString }
        return value
    }

    static func uidFromHref(_ href: String) -> Int {
        guard let groups = regexGroups("(?:[?&](?:amp;)?(?:uid|fuid|touid)=|space-uid-)(\\d+)", in: href) else { return 0 }
        return Int(groups[1]) ?? 0
    }

    static func tidFromHref(_ href: String) -> Int? {
        guard let groups = regexGroups("(?:thread-|(?:[?&]|&amp;)?(?:ptid|tid)=)(\\d+)", in: href) else { return nil }
        return Int(groups[1])
    }

    static func forumIdFromHref(_ href: String) -> Int? {
        guard let groups = regexGroups("forum-(\\d+)-|fid=(\\d+)", in: href) else { return nil }
        let value = groups.count > 1 && !groups[1].isEmpty ? groups[1] : (groups.count > 2 ? groups[2] : "")
        return Int(value)
    }

    static func formhash(in html: String) -> String {
        let patterns = [
            "name=[\"']formhash[\"'][^>]*value=[\"']([a-f0-9]{8})[\"']",
            "value=[\"']([a-f0-9]{8})[\"'][^>]*name=[\"']formhash[\"']",
            "formhash\\s*=\\s*'([a-f0-9]{8})'",
            "formhash=([a-f0-9]{8})"
        ]
        for pattern in patterns {
            if let groups = regexGroups(pattern, in: html, caseInsensitive: true), groups[1].count == 8 {
                return groups[1].lowercased()
            }
        }
        return ""
    }

    static func discuzUid(in html: String) -> Int {
        if let groups = regexGroups("discuz_uid\\s*=\\s*'([0-9]+)'", in: html), let uid = Int(groups[1]) { return uid }
        if let groups = regexGroups("discuz_uid\\s*=\\s*[\"']?([0-9]+)", in: html), let uid = Int(groups[1]) { return uid }
        return 0
    }

    static func isLoginRequired(_ html: String) -> Bool {
        if regexGroups("id=[\"']loginform[\"']", in: html) != nil { return true }
        if html.contains("您需要先登录才能继续本操作") { return true }
        return false
    }

    static func isLoginRequired(root: HTMLNode) -> Bool {
        root.byId("loginform") != nil
    }

    static func pageMessage(_ root: HTMLNode) -> String {
        let selectors: [(String?, String?)] = [
            (nil, "comiis_password_top"),
            (nil, "comiis_msgbox"),
            ("div", "messagetext"),
            ("div", "alert_error"),
            ("div", "alert_info"),
            ("p", "alert"),
            (nil, "comiis_tip"),
            (nil, "tip")
        ]
        for (tag, cls) in selectors {
            if let node = root.find(tag, class: cls) {
                let text = node.text
                if !text.isEmpty { return text }
            }
        }
        if let node = root.byId("messagetext") {
            let text = node.text
            if !text.isEmpty { return text }
        }
        return ""
    }

    static func extractNotice(_ html: String) -> String {
        let root = HTMLParser.parse(html)
        let message = pageMessage(root)
        if !message.isEmpty { return message }
        if let cdata = regexGroups("<!\\[CDATA\\[(.*?)\\]\\]>", in: html, caseInsensitive: false)?.dropFirst().first {
            let cleaned = normalizedSpace(HTMLParser.parse(cdata).text)
            if !cleaned.isEmpty { return cleaned }
        }
        return ""
    }

    static func extractAjaxMessage(_ body: String) -> String {
        let cdata = regexGroups("<!\\[CDATA\\[(.*?)\\]\\]>", in: body, caseInsensitive: false)?.last ?? body
        if let groups = regexGroups("(?:succeedhandle|errorhandle|showmessage|showDialog)_?[a-zA-Z0-9_]*\\(\\s*['\"]([^'\"]*)['\"]", in: cdata) {
            let text = normalizedSpace(groups[1])
            if !text.isEmpty { return text }
        }
        let stripped = cdata.replacingOccurrences(of: "<script[^>]*>.*?</script>", with: " ", options: [.regularExpression, .caseInsensitive])
        let text = normalizedSpace(HTMLParser.parse(stripped).text)
        return text.isEmpty ? normalizedSpace(cdata.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)) : text
    }
}

// MARK: - Lists & forums

enum ForumListParser {
    static func totalPages(_ root: HTMLNode) -> Int {
        guard let pg = root.first(where: { $0.hasClass("pg") }) else { return 1 }
        let text = pg.text
        if let groups = regexGroups("(\\d+)\\s*/\\s*(\\d+)\\s*页", in: text), let total = Int(groups[2]) { return max(1, total) }
        let numbers = regexAllGroups("(?:page=|forum-\\d+-|thread-\\d+-)(\\d+)(?:\\.html|&|#|$)", in: pg.outerHTML()).compactMap { Int($0[1]) }
        return max(1, numbers.max() ?? 1)
    }

    static func parseThreadCard(_ li: HTMLNode, defaultForumId: Int, defaultForumName: String) -> ThreadSummary? {
        let box = li.first(where: { $0.hasClass("mmlist_li_box") }) ?? li
        let titleAnchor = box.first(where: { node in
            guard node.tag == "a" else { return false }
            let href = node.attr("href")
            return href.contains("thread-") || href.contains("tid=")
        }) ?? li.first(where: { node in
            node.tag == "a" && (node.attr("href").contains("thread-") || node.attr("href").contains("tid="))
        })
        guard let titleNode = titleAnchor, let tid = ForumHTML.tidFromHref(titleNode.attr("href")) else { return nil }
        var title = titleNode.text
        if let badgeText = titleNode.first(where: { ["em", "span", "i"].contains($0.tag) && $0.hasClass("comiis_xifont") })?.text {
            if title.hasPrefix(badgeText) { title = String(title.dropFirst(badgeText.count)).trimmingCharacters(in: .whitespaces) }
        }
        let hasEmPinned = titleNode.first(where: { $0.tag == "em" && $0.text.contains("置顶") }) != nil
        if title.hasPrefix("置顶") { title = String(title.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
        if title.isEmpty { title = titleNode.attr("title") }
        let href = titleNode.attr("href")

        let authorLink = li.first(where: { $0.tag == "a" && $0.hasClass("top_user") })
        let authorName = authorLink?.text ?? ""
        let authorId = ForumHTML.uidFromHref(authorLink?.attr("href") ?? "")
        var avatar = ""
        if let img = li.first(where: { $0.hasClass("wblist_tximg") })?.find("img") ?? li.first(where: { $0.tag == "img" && $0.hasClass("top_tximg") }) {
            avatar = ForumHTML.absolute(pickImageSource(img) ?? "")
        }
        let level = li.first(where: { $0.hasClass("top_lev") })?.text ?? ""

        let timeBox = li.first(where: { $0.hasClass("forumlist_li_time") })
        var timeText = timeBox?.find("span", class: "f_d")?.text ?? ""
        if timeText.isEmpty { timeText = timeBox?.text ?? "" }

        var forumId = defaultForumId
        var forumName = defaultForumName
        if let forumLink = timeBox?.first(where: { $0.tag == "a" && $0.attr("href").contains("forum-") }) {
            forumName = forumLink.text.replacingOccurrences(of: "^来自\\s*", with: "", options: .regularExpression)
            if let id = ForumHTML.forumIdFromHref(forumLink.attr("href")) { forumId = id }
        } else if let forumLink = li.first(where: { $0.hasClass("comiis_xznalist_bk") && $0.tag == "a" && $0.attr("href").contains("forum-") }) {
            forumName = forumLink.text.replacingOccurrences(of: "^来自\\s*", with: "", options: .regularExpression)
            if let id = ForumHTML.forumIdFromHref(forumLink.attr("href")) { forumId = id }
        } else if let block = li.first(where: { $0.hasClass("comiis_xznalist_bk") }) {
            let blockText = block.text.replacingOccurrences(of: "^来自\\s*", with: "", options: .regularExpression)
            if !blockText.isEmpty { forumName = blockText }
            if forumId == 0, let id = ForumHTML.forumIdFromHref(block.outerHTML()) { forumId = id }
        }

        var excerpt = li.first(where: { $0.hasClass("list_body") })?.text ?? ""
        if excerpt.isEmpty { excerpt = box.first(where: { $0.tag == "a" && $0 !== titleNode && $0.text.count > title.count })?.text ?? "" }
        if excerpt.hasSuffix("...") { excerpt = String(excerpt.dropLast(3)).trimmingCharacters(in: .whitespaces) }

        var images: [String] = []
        let imageBox = li.first(where: { $0.hasClass("comiis_pyqlist_imgs") }) ?? li.first(where: { $0.hasClass("comiis_list_readimgs") })
        if let imageBox = imageBox {
            for img in imageBox.findAll("img") {
                if let src = pickImageSource(img) {
                    let url = ForumHTML.absolute(src)
                    if !url.isEmpty && !images.contains(url) { images.append(url) }
                }
            }
        }

        var likes = 0
        var replies = 0
        var views = 0
        let bottom = li.first(where: { $0.hasClass("comiis_xznalist_bottom") || $0.hasClass("comiis_znalist_bottom") })
        if let bottom = bottom {
            for item in bottom.findAll("li") {
                let text = item.text
                let id = item.attr("id")
                let value = firstInt(text) ?? 0
                if id.hasPrefix("comiis_listzhan_") || text.contains("赞") {
                    likes = value
                } else if text.contains("评论") || text.contains("回复") {
                    replies = value
                } else if text.contains("阅读") || text.contains("查看") {
                    views = value
                } else if item.first(where: { $0.tag == "a" && $0.attr("href").contains("thread-") }) != nil {
                    if replies == 0 { replies = value }
                } else if views == 0 {
                    views = value
                }
            }
        }

        var isDigest = false
        var isHot = false
        var isLocked = false
        if let heading = box.first(where: { $0.tag == "h2" }) {
            for child in heading.first(where: { $0.tag == "a" })?.childNodes ?? heading.childNodes {
                let cls = child.classes.map { $0.lowercased() }.joined(separator: " ")
                if child.tag == "i" && (cls.contains("hot") || child.hasClass("kmhotico")) { isHot = true }
                if cls.contains("digest") || cls.contains("jing") { isDigest = true }
                if cls.contains("lock") || cls.contains("suo") { isLocked = true }
                if child.tag == "em" && child.text.contains("精华") { isDigest = true }
                if child.tag == "span", let titleAttr = child.attrs["title"], titleAttr.contains("热度") { isHot = true }
            }
            if heading.text.contains("精华") && heading.text.count < 12 { isDigest = true }
        }
        if li.text.contains("本帖仅作者可见") { isLocked = true }

        let isPinned = hasEmPinned || li.hasClass("comiis_thread_pinned") || href.contains("sticky")
        _ = title
        _ = isPinned
        return ThreadSummary(
            tid: tid,
            title: normalizedSpace(title),
            excerpt: normalizedSpace(excerpt),
            authorName: normalizedSpace(authorName),
            authorId: authorId,
            avatar: avatar,
            level: normalizedSpace(level),
            timeText: normalizedSpace(timeText),
            forumName: normalizedSpace(forumName),
            forumId: forumId,
            views: views,
            replies: replies,
            likes: likes,
            images: images,
            isPinned: isPinned,
            isDigest: isDigest,
            isHot: isHot,
            isLocked: isLocked
        )
    }

    static func parseThreads(_ root: HTMLNode, defaultForumId: Int = 0, defaultForumName: String = "") -> [ThreadSummary] {
        var result: [ThreadSummary] = []
        var seen = Set<Int>()
        for li in root.findAll("li", class: "forumlist_li") {
            if let item = parseThreadCard(li, defaultForumId: defaultForumId, defaultForumName: defaultForumName), seen.insert(item.tid).inserted {
                result.append(item)
            }
        }
        return result
    }

    static func parsePinned(_ root: HTMLNode, defaultForumId: Int, defaultForumName: String) -> [ThreadSummary] {
        guard let box = root.first(where: { $0.hasClass("comiis_forumlist_top") }) else { return [] }
        var result: [ThreadSummary] = []
        var seen = Set<Int>()
        for link in box.findAll("a") {
            let href = link.attr("href")
            guard let tid = ForumHTML.tidFromHref(href), seen.insert(tid).inserted else { continue }
            var title = link.text
            if title.hasPrefix("置顶") { title = String(title.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
            if title.isEmpty { title = link.attr("title") }
            result.append(ThreadSummary(tid: tid, title: normalizedSpace(title), forumName: defaultForumName, forumId: defaultForumId, isPinned: true))
        }
        return result
    }

    static func parseForumHeader(_ root: HTMLNode, fid: Int) -> Forum? {
        guard let head = root.first(where: { $0.hasClass("comiis_forumlist_heads") }) else { return nil }
        let top = head.first(where: { $0.hasClass("top_left") })
        let name = top?.find("h2")?.text ?? ""
        let icon = top?.first(where: { $0.hasClass("top_ico") })?.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
        let paragraphs = top?.findAll("p") ?? []
        let stats = paragraphs.first(where: { $0.text.contains("帖子") || $0.text.contains("今日") })?.text ?? ""
        return Forum(id: fid, name: name, icon: icon, group: "", todayText: stats.isEmpty ? nil : stats)
    }

    static func parseForumDescription(_ root: HTMLNode, fid: Int) -> String {
        guard let head = root.first(where: { $0.hasClass("comiis_forumlist_heads") }), let top = head.first(where: { $0.hasClass("top_left") }) else { return "" }
        for p in top.findAll("p") {
            let text = p.text
            if text.contains("帖子") || text.contains("今日") { continue }
            if !text.isEmpty { return text }
        }
        return ""
    }

    static func parseThreadListPage(_ html: String, page: Int, defaultForumId: Int = 0, defaultForumName: String = "") -> ThreadListPage {
        let root = HTMLParser.parse(html)
        var result = ThreadListPage()
        result.page = page
        result.totalPages = totalPages(root)
        result.pinned = parsePinned(root, defaultForumId: defaultForumId, defaultForumName: defaultForumName)
        result.threads = parseThreads(root, defaultForumId: defaultForumId, defaultForumName: defaultForumName)
        result.pageTitle = root.find("title")?.text ?? ""
        if defaultForumId > 0 {
            result.forum = parseForumHeader(root, fid: defaultForumId)
            result.forumDescription = parseForumDescription(root, fid: defaultForumId)
            result.forumStatsText = result.forum?.todayText ?? ""
        }
        return result
    }

    static func parseHomePortal(_ html: String) -> HomePortal {
        let root = HTMLParser.parse(html)
        var portal = HomePortal()
        if let hotForumsBox = root.first(where: { $0.hasClass("comiis_mh_hotbk") }) {
            var seen = Set<Int>()
            for li in hotForumsBox.findAll("li") {
                guard let link = li.find("a"), let fid = ForumHTML.forumIdFromHref(link.attr("href")), seen.insert(fid).inserted else { continue }
                let name = li.find("p")?.text ?? ""
                let img = li.find("img")
                let icon = img.map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
                portal.hotForums.append(Forum(id: fid, name: name, icon: icon))
            }
        }
        if let topBox = root.first(where: { $0.hasClass("comiis_mh_txtlist_phb") }) {
            var seen = Set<Int>()
            for link in topBox.findAll("a") {
                guard let tid = ForumHTML.tidFromHref(link.attr("href")), seen.insert(tid).inserted else { continue }
                var title = link.text
                if let number = link.find("em")?.text, title.hasPrefix(number) { title = String(title.dropFirst(number.count)).trimmingCharacters(in: .whitespaces) }
                if title.isEmpty { title = link.attr("title") }
                portal.topThreads.append(ThreadSummary(tid: tid, title: normalizedSpace(title)))
            }
        }
        if let tickerBox = root.first(where: { $0.hasClass("comiis_mh_kxtxt") }) {
            var seen = Set<Int>()
            for link in tickerBox.findAll("a") {
                guard let tid = ForumHTML.tidFromHref(link.attr("href")), seen.insert(tid).inserted else { continue }
                portal.ticker.append(ThreadSummary(tid: tid, title: normalizedSpace(link.text.isEmpty ? link.attr("title") : link.text)))
            }
        }
        // 顺手抓站点统计（有的首页模板会显示）
        if let stats = root.first(where: { $0.hasClass("comiis_forum_tj") }) {
            portal.statsItems = stats.findAll("li").map { $0.text }.filter { !$0.isEmpty }
        }
        return portal
    }

    static func parseForumGroups(_ html: String) -> (groups: [ForumGroup], stats: [String]) {
        let root = HTMLParser.parse(html)
        var groups: [ForumGroup] = []
        if let statsBox = root.first(where: { $0.hasClass("comiis_forum_tj") }) {
            let stats = statsBox.findAll("li").map { $0.text }.filter { !$0.isEmpty }
            let blocks = root.findAll("div", class: "comiis_forumlist")
            for block in blocks {
                let groupName = block.first(where: { $0.hasClass("comiis_bbs_show") })?.find("h2")?.text ?? "版块"
                let box = block.first(where: { $0.hasClass("comiis_forum_nbox") }) ?? block
                var forums: [Forum] = []
                var seen = Set<Int>()
                for link in box.findAll("a") {
                    let href = link.attr("href")
                    guard let fid = ForumHTML.forumIdFromHref(href), href.contains("forum-"), !href.contains("mod=post"), seen.insert(fid).inserted else { continue }
                    var name = link.find("p")?.text ?? ""
                    let img = link.find("img")
                    if name.isEmpty { name = img?.attr("alt") ?? link.text }
                    let icon = img.map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
                    let badge = link.find("span")?.text ?? ""
                    forums.append(Forum(id: fid, name: normalizedSpace(name), icon: icon, group: groupName, todayText: badge.isEmpty ? nil : badge))
                }
                if !forums.isEmpty { groups.append(ForumGroup(name: normalizedSpace(groupName), forums: forums)) }
            }
            return (groups, stats)
        }
        // 兼容没有统计条的简单版块列表
        let blocks = root.findAll("div", class: "comiis_forumlist")
        for block in blocks {
            let groupName = block.first(where: { $0.hasClass("comiis_bbs_show") })?.find("h2")?.text ?? "版块"
            var forums: [Forum] = []
            var seen = Set<Int>()
            for link in block.findAll("a") {
                guard link.attr("href").contains("forum-"), let fid = ForumHTML.forumIdFromHref(link.attr("href")), seen.insert(fid).inserted else { continue }
                let name = link.find("p")?.text ?? link.find("img")?.attr("alt") ?? link.text
                let icon = link.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
                forums.append(Forum(id: fid, name: normalizedSpace(name), icon: icon, group: groupName))
            }
            if !forums.isEmpty { groups.append(ForumGroup(name: normalizedSpace(groupName), forums: forums)) }
        }
        return (groups, [])
    }
}

// MARK: - Thread detail

enum ThreadParser {
    static func isPostNode(_ node: HTMLNode) -> Bool {
        guard node.hasClass("comiis_postli") else { return false }
        let id = node.attr("id")
        guard id.hasPrefix("pid") else { return false }
        return id.dropFirst(3).allSatisfy { $0.isNumber }
    }

    static func pid(from node: HTMLNode) -> Int? {
        Int(node.attr("id").dropFirst(3))
    }

    static func parseThreadDetail(_ html: String, requestedTid: Int, page: Int) -> ThreadDetail {
        let root = HTMLParser.parse(html)
        let header = root.first(where: { $0.hasClass("comiis_viewtit") })
        var title = header?.first(where: { $0.hasClass("km_tits") })?.text ?? ""
        if title.isEmpty { title = header?.find("h2")?.text ?? "" }
        if title.isEmpty { title = root.find("title")?.text.replacingOccurrences(of: " - MT论坛", with: "") ?? "" }
        title = normalizedSpace(title)
        let forumLink = root.first(where: { $0.tag == "a" && $0.hasClass("kmtit") })
        let forumName = forumLink?.text ?? ""
        let fid = forumLink.flatMap { ForumHTML.forumIdFromHref($0.attr("href")) } ?? 0
        let totalPages = ForumListParser.totalPages(root)
        let formhash = ForumHTML.formhash(in: html)

        let postNodes = root.all { isPostNode($0) }
        var posts: [Post] = []
        for (index, node) in postNodes.enumerated() {
            if let post = parsePost(node, index: index, page: page, tid: requestedTid) {
                posts.append(post)
            }
        }

        let firstPost = posts.first
        let author = firstPost?.author ?? Author()
        let likeCount = firstPost?.likes ?? 0
        let isLiked = firstPost?.isLiked ?? false

        var replyCount = 0
        if let countText = root.first(where: { $0.hasClass("comiis_pltit") })?.find("h2")?.find("span", class: "f_d")?.text, let n = firstInt(countText) {
            replyCount = n
        }
        if replyCount == 0, let groups = regexGroups("全部评论\\s*(\\d+)", in: root.text) { replyCount = Int(groups[1]) ?? 0 }
        if replyCount == 0 && page == 1 && posts.count > 1 { replyCount = posts.count - 1 }

        var isFavorited = false
        for groups in regexAllGroups("href=[\"']([^\"']*ac=favorite[^\"']*)[\"']", in: html) {
            if groups[1].contains("op=delete") || groups[1].contains("op=del") { isFavorited = true; break }
        }
        if !isFavorited {
            let favButton = root.first(where: { $0.hasClass("comiis_favorite_a_color") })
            if favButton?.hasClass("f_a") == true { isFavorited = true }
        }

        var isFollowingAuthor = false
        if author.uid > 0 {
            for node in root.findAll("a") where node.hasClass("followmod") {
                let href = node.attr("href")
                if href.contains("op=del") && (href.contains("fuid=\(author.uid)") || node.text.contains("已关注")) {
                    isFollowingAuthor = true
                    break
                }
            }
        }

        var tags: [String] = []
        if let tagBox = root.first(where: { $0.hasClass("comiis_tags") }) {
            for a in tagBox.findAll("a") {
                let value = a.text
                if !value.isEmpty && !tags.contains(value) { tags.append(value) }
            }
        }
        var rewards: [String] = []
        for box in root.all({ $0.attr("id").hasPrefix("ratelog_") }) {
            for li in box.findAll("li") {
                let text = li.text
                if !text.isEmpty { rewards.append(text) }
            }
        }
        let viewsText: String = {
            if let groups = regexGroups("(\\d[\\d,]*)\\s*(?:阅读|查看)", in: root.text) { return groups[1] }
            return ""
        }()
        let isDigest = root.first(where: { $0.tag == "span" && $0.text.contains("精华") }) != nil
        let isLocked = root.first(where: { $0.tag == "span" && ($0.text.contains("已关闭") || $0.text.contains("锁定")) }) != nil
        if formhash.isEmpty && posts.isEmpty { return ThreadDetail(tid: requestedTid, fid: fid, title: title, forumName: forumName, author: author, timeText: "", viewsText: "", replyCount: 0, likeCount: 0, isLiked: false, isFavorited: false, isFollowingAuthor: false, isLocked: false, isDigest: false, formhash: formhash, page: page, totalPages: totalPages, posts: [], tags: [], rewards: []) }

        return ThreadDetail(
            tid: requestedTid, fid: fid, title: title, forumName: forumName, author: author,
            timeText: firstPost?.time ?? "", viewsText: viewsText, replyCount: replyCount,
            likeCount: likeCount, isLiked: isLiked, isFavorited: isFavorited,
            isFollowingAuthor: isFollowingAuthor, isLocked: isLocked, isDigest: isDigest,
            formhash: formhash, page: page, totalPages: totalPages, posts: posts, tags: tags, rewards: rewards
        )
    }

    static func parsePost(_ node: HTMLNode, index: Int, page: Int, tid: Int) -> Post? {
        guard let pid = pid(from: node) else { return nil }
        let top = node.first(where: { $0.hasClass("comiis_postli_top") })
        let authorLink = top?.first(where: { $0.tag == "a" && $0.hasClass("top_user") }) ?? node.first(where: { $0.tag == "a" && $0.hasClass("top_user") })
        let uid = ForumHTML.uidFromHref(authorLink?.attr("href") ?? "")
        let name = authorLink?.text ?? ""
        var avatar = ""
        if let img = top?.first(where: { $0.tag == "img" && $0.hasClass("top_tximg") }) ?? node.first(where: { $0.tag == "img" && $0.hasClass("top_tximg") }) {
            let src = ForumHTML.absolute(pickImageSource(img) ?? "")
            avatar = src.lowercased().contains("noavatar") ? "" : src
        }
        if avatar.isEmpty, uid > 0 { avatar = Author.avatarURL(for: uid)?.absoluteString ?? "" }
        let level = top?.first(where: { $0.hasClass("top_lev") })?.text ?? ""
        var gender: String?
        if let g = top?.first(where: { $0.hasClass("top_gender") }) {
            if g.hasClass("bg_boy") { gender = "男" } else if g.hasClass("bg_girl") { gender = "女" }
        }
        let location = node.first(where: { $0.hasClass("comiis_iplocality") })?.text.replacingOccurrences(of: "^来自\\s*", with: "", options: .regularExpression) ?? ""
        var time = ""
        if let t = node.first(where: { $0.hasClass("comiis_postli_time") })?.text, !t.isEmpty {
            time = t
        } else if let times = node.first(where: { $0.hasClass("comiis_postli_times") }) {
            let tm = times.first(where: { $0.hasClass("comiis_tm") })?.text ?? times.text
            time = tm
        } else if let tm = node.first(where: { $0.hasClass("kmtime") })?.text {
            time = tm
        }
        if !location.isEmpty { time = time.replacingOccurrences(of: location, with: "") }
        time = time.replacingOccurrences(of: "(?:\\s*来自)?\\s*" + NSRegularExpression.escapedPattern(for: location) + "\\s*$", with: "", options: .regularExpression)
        time = time.replacingOccurrences(of: "\\s*来自\\s*\\S*$", with: "", options: .regularExpression)
        time = normalizedSpace(time)
        let timeOnly = time.replacingOccurrences(of: "关注", with: "").trimmingCharacters(in: .whitespaces)

        var floor = ""
        if let f = top?.first(where: { $0.tag == "span" && $0.hasClass("y") }) { floor = f.text }
        if floor.contains("来自") { floor = "" }

        let contentNode = node.first(where: { $0.hasClass("comiis_messages") })
            ?? node.first(where: { $0.hasClass("comiis_message_table") })
            ?? node.first(where: { $0.hasClass("comiis_message") })
        var blocks: [ContentBlock] = contentNode.map { ContentParser.parse($0) } ?? []
        if blocks.isEmpty, let fallback = contentNode?.multilineText(), !fallback.isEmpty {
            blocks = [.paragraph([InlineRun(text: fallback)])]
        }

        var likes = 0
        if let recommend = node.first(where: { $0.hasClass("comiis_recommend_num") }), let v = firstInt(recommend.text) { likes = v }
        if likes == 0, let v = node.first(where: { $0.attr("id") == "comiis_recommend\(pid)" }).flatMap({ firstInt($0.text) }) { likes = v }

        var isLiked = false
        if let recolor = node.first(where: { $0.hasClass("comiis_recommend_color") }) {
            if recolor.hasClass("f_a") || recolor.hasClass("f_wb") { isLiked = true }
        }
        if let hot = node.first(where: { $0.attr("id") == "comiis_hotreply\(pid)" }), hot.hasClass("f_wb") { isLiked = true }
        for a in node.findAll("a") {
            let href = a.attr("href")
            if href.contains("action=recommend") && (href.contains("do=cancel") || href.contains("do=del") || href.contains("cancel=1")) { isLiked = true }
            if href.contains("postreview") && (href.contains("do=cancel") || href.contains("do=del")) { isLiked = true }
        }

        let isFirst = page == 1 && index == 0
        if isFirst { floor = "" }
        let topIsV1 = top?.hasClass("comiis_postli_topv1") ?? false
        let isOP = isFirst || topIsV1
        let topText = top?.text ?? ""
        let isPinned = topText.contains("置顶") || node.first(where: { $0.hasClass("top_jg") && $0.text.contains("置顶") }) != nil

        let comments = parseComments(node, pid: pid)
        return Post(
            pid: pid, tid: tid,
            author: Author(uid: uid, name: normalizedSpace(name), avatar: avatar, level: normalizedSpace(level), gender: gender),
            time: timeOnly.isEmpty ? normalizedSpace(time) : timeOnly,
            location: normalizedSpace(location),
            floor: normalizedSpace(floor),
            isOP: isOP, isPinned: isPinned, isFirst: isFirst,
            blocks: blocks, likes: likes, isLiked: isLiked, comments: comments
        )
    }

    static func parseComments(_ postNode: HTMLNode, pid: Int) -> [CommentItem] {
        var items: [HTMLNode] = postNode.findAll("div", class: "cm_item") + postNode.findAll("li", class: "cm_item")
        if items.isEmpty {
            for container in postNode.all({ $0.hasClass("cm") || $0.hasClass("comiis_comment") || $0.hasClass("comiis_commentlist") || $0.hasClass("commentlist") || $0.attr("id") == "comment_\(pid)" || $0.attr("id") == "commentlist_\(pid)" }) {
                let children = container.childNodes.filter { node in
                    let t = node.text
                    return !t.isEmpty && t.count < 600 && (node.tag == "div" || node.tag == "li" || node.tag == "dl" || node.tag == "p" || node.tag == "dd")
                }
                items.append(contentsOf: children)
            }
        }
        var comments: [CommentItem] = []
        var seen = Set<String>()
        for (index, item) in items.enumerated() {
            let authorLink = item.first(where: { $0.tag == "a" && ($0.hasClass("cm_name") || $0.attr("href").contains("uid=") || $0.attr("href").contains("space-uid-")) })
            let author = authorLink?.text ?? ""
            let uid = ForumHTML.uidFromHref(authorLink?.attr("href") ?? "")
            let time = item.first(where: { $0.hasClass("cm_time") || $0.hasClass("xg1") || $0.hasClass("f_d") })?.text ?? ""
            var text = item.first(where: { $0.hasClass("cm_text") })?.text ?? ""
            if text.isEmpty {
                let clone = HTMLParser.parse(item.outerHTML())
                // 去掉作者、时间和操作链接后剩下的就是点评正文
                var buffer = clone.multilineText()
                for noise in [author, time, "回复", "点评", "举报"] where !noise.isEmpty {
                    buffer = buffer.replacingOccurrences(of: noise, with: " ")
                }
                text = normalizedSpace(buffer)
            } else {
                text = normalizedSpace(text)
            }
            if text.isEmpty || text.count > 600 { continue }
            if !seen.insert(text).inserted { continue }
            comments.append(CommentItem(id: "\(pid)-\(index)", author: normalizedSpace(author), uid: uid, text: text, time: normalizedSpace(time)))
            if comments.count >= 40 { break }
        }
        return comments
    }

    static func parseReplyContext(_ html: String) -> ReplyContext {
        let root = HTMLParser.parse(html)
        var context = ReplyContext()
        for input in root.findAll("input") + root.findAll("textarea") {
            switch input.attr("name") {
            case "noticeauthor": context.noticeAuthor = input.attr("value")
            case "noticetrimstr": context.noticeTrim = input.tag == "textarea" ? input.text : input.attr("value")
            case "noticeauthormsg": context.noticeAuthorMsg = input.attr("value")
            default: break
            }
        }
        return context
    }

    static func parseComposeInfo(_ html: String, fid: Int, forumName: String) -> ComposeInfo {
        let root = HTMLParser.parse(html)
        let hash = ForumHTML.formhash(in: html)
        let uploadHash = regexGroups("\"hash\"\\s*:\\s*\"([^\"]+)\"", in: html)?.last { !$0.isEmpty } ?? regexGroups("hash=([a-f0-9]{32})", in: html)?.last ?? ""
        let uid = ForumHTML.discuzUid(in: html)
        let hasCaptcha = root.findAll("input").contains { input in
            let name = input.attr("name").lowercased()
            return name.contains("seccode") || name.contains("secqaa")
        }
        var name = forumName
        if name.isEmpty { name = root.first(where: { $0.tag == "a" && $0.hasClass("kmtit") })?.text ?? "" }
        var hidden: [String: String] = [:]
        var formAction = ""
        if let form = root.first(where: { $0.tag == "form" && ($0.attr("id") == "postform" || $0.attr("action").contains("mod=post") || $0.attr("action").contains("action=newthread")) }) {
            formAction = ForumHTML.absolute(form.attr("action"))
            for input in form.findAll("input") where input.attr("type").lowercased() == "hidden" {
                let fieldName = input.attr("name")
                if !fieldName.isEmpty { hidden[fieldName] = input.attr("value") }
            }
        }
        return ComposeInfo(fid: fid, forumName: name, formhash: hash, uploadHash: uploadHash, uid: uid, requiresCaptcha: hasCaptcha, notice: ForumHTML.pageMessage(root), formAction: formAction, hiddenFields: hidden)
    }
}

// MARK: - Profile

enum ProfileParser {
    static func parse(_ html: String, expectedUid: Int = 0) -> UserProfile {
        let root = HTMLParser.parse(html)
        let discuzUid = ForumHTML.discuzUid(in: html)
        let uid = expectedUid > 0 ? expectedUid : discuzUid
        let info = root.first(where: { $0.hasClass("comiis_space_info") })
            ?? root.first(where: { $0.hasClass("comiis_space_tx") })
            ?? root.first(where: { $0.hasClass("comiis_space_box") })
        var username = info?.find("h2")?.text ?? ""
        if username.isEmpty { username = root.first(where: { $0.hasClass("myinfo_user") })?.text ?? "" }
        if username.isEmpty { username = root.first(where: { $0.tag == "h1" || $0.tag == "h2" })?.text ?? "" }
        username = normalizedSpace(username)

        var avatar = ""
        if let img = root.first(where: { $0.hasClass("comiis_space_tx") })?.find("img") ?? root.first(where: { $0.hasClass("user_img") })?.find("img") {
            let src = ForumHTML.absolute(pickImageSource(img) ?? img.attr("src"))
            if src.lowercased().contains("noavatar") || src.contains("/avatar/\(String(format: "%09d", uid))") || src.contains("uid=\(uid)") || expectedUid == 0 && uid == discuzUid {
                avatar = src
            } else if src.isEmpty {
                avatar = Author.avatarURL(for: uid)?.absoluteString ?? ""
            } else {
                avatar = Author.avatarURL(for: uid)?.absoluteString ?? src
            }
        }
        if avatar.isEmpty, uid > 0 { avatar = Author.avatarURL(for: uid)?.absoluteString ?? "" }

        let level = info?.all({ $0.hasClass("kmlevs") }).compactMap({ $0.text.isEmpty ? nil : $0.text }).first
            ?? root.all({ $0.hasClass("kmlevs") }).compactMap({ $0.text.isEmpty ? nil : $0.text }).first
            ?? regexGroups("Lv\\.\\s*\\d+", in: root.text)?.first ?? ""
        var groupTitle = info?.first(where: { $0.hasClass("kmlev") && !$0.hasClass("kmlevs") })?.text ?? ""
        if groupTitle == level { groupTitle = "" }

        // 头部文本："3566 人气 | 47 关注 | 330 粉丝"
        let headerText = info?.text ?? ""
        let popularity = regexGroups("(\\d[\\d,]*)\\s*人气", in: headerText).flatMap { Int($0[1].replacingOccurrences(of: ",", with: "")) } ?? 0
        var followingCount: Int? = regexGroups("(\\d[\\d,]*)\\s*关注", in: headerText).flatMap { Int($0[1].replacingOccurrences(of: ",", with: "")) }
        var followerCount: Int? = regexGroups("(\\d[\\d,]*)\\s*粉丝", in: headerText).flatMap { Int($0[1].replacingOccurrences(of: ",", with: "")) }
        var posts: Int?
        var replies: Int?
        var friends: Int?

        if let statBox = root.first(where: { $0.hasClass("comiis_space_profileico") }) {
            for li in statBox.findAll("li") {
                let label = li.find("span")?.text ?? ""
                let value = firstInt(li.text.replacingOccurrences(of: label, with: ""))
                if label.contains("帖子") || label.contains("主题") { posts = value }
                else if label.contains("回复") { replies = value }
                else if label.contains("好友") { friends = value }
                else if label.contains("粉丝") { followerCount = value }
                else if label.contains("人气") { /* popularity already parsed; fall back below */ if popularity == 0 { _ = value } }
                else if label.contains("关注") { followingCount = value }
            }
        }
        // 备用：文本中形如 "帖子 147"
        let bodyText = root.text
        if posts == nil, let groups = regexGroups("帖子\\s*(\\d[\\d,]*)", in: bodyText) { posts = Int(groups[1].replacingOccurrences(of: ",", with: "")) }
        if replies == nil, let groups = regexGroups("回复\\s*(\\d[\\d,]*)", in: bodyText) { replies = Int(groups[1].replacingOccurrences(of: ",", with: "")) }
        if friends == nil, let groups = regexGroups("好友\\s*(\\d[\\d,]*)", in: bodyText) { friends = Int(groups[1].replacingOccurrences(of: ",", with: "")) }
        if followerCount == nil, let groups = regexGroups("粉丝\\s*(\\d[\\d,]*)", in: bodyText) { followerCount = Int(groups[1].replacingOccurrences(of: ",", with: "")) }

        var credits = ""
        var coins = ""
        var prestige = ""
        var goodRating = ""
        if let jfBox = root.first(where: { $0.hasClass("comiis_space_profilejf") }) {
            for li in jfBox.findAll("li") {
                let number = firstInt(li.text) ?? 0
                var label = li.text.replacingOccurrences(of: "\\d|,|\\s", with: "", options: .regularExpression)
                label = label.replacingOccurrences(of: "积分", with: "积分")
                if label.contains("积分") { credits = "\(number)" }
                else if label.contains("金币") { coins = "\(number)" }
                else if label.contains("信誉") || label.contains("威望") { prestige = "\(number)" }
                else if label.contains("好评") || label.contains("贡献") { goodRating = "\(number)" }
            }
        }
        if credits.isEmpty, let groups = regexGroups("(\\d[\\d,]*)\\s*积分", in: root.text) { credits = groups[1].replacingOccurrences(of: ",", with: "") }

        var gender = ""
        var onlineHours = ""
        var regTime = ""
        var lastVisit = ""
        for detailBox in root.all({ $0.hasClass("comiis_space_profile") }) {
            for li in detailBox.findAll("li") {
                let label = (li.find("span")?.text ?? "").replacingOccurrences(of: "[:：\\s]", with: "", options: .regularExpression)
                guard let valueNode = li.first(where: { $0.hasClass("profile_rs") }) else { continue }
                let value = valueNode.text
                switch label {
                case "性别": gender = normalizedSpace(value)
                case "在线时间": onlineHours = normalizedSpace(value)
                case "注册时间", "注册于", "注册日期": regTime = normalizedSpace(value)
                case "最后访问", "最后活动": lastVisit = normalizedSpace(value)
                default: break
                }
            }
        }
        if regTime.isEmpty { regTime = regexGroups("(\\d{4}-\\d{1,2}-\\d{1,2}(?:\\s+\\d{1,2}:\\d{2}(?::\\d{2})?)?)\\s*注册时间", in: root.text)?.last ?? "" }
        if lastVisit.isEmpty { lastVisit = regexGroups("(\\d{4}-\\d{1,2}-\\d{1,2}(?:\\s+\\d{1,2}:\\d{2}(?::\\d{2})?)?)\\s*最后访问", in: root.text)?.last ?? "" }
        if gender.isEmpty { gender = regexGroups("性别\\s*(男|女)", in: root.text)?.last ?? "" }
        if onlineHours.isEmpty { onlineHours = regexGroups("(\\d[\\d,]*\\s*小时)\\s*在线时间", in: root.text)?.last ?? "" }

        var signature = root.first(where: { $0.hasClass("profile_face") })?.multilineText() ?? ""
        if signature.contains("这家伙很懒") || signature.contains("什么都没有留下") { signature = "" }

        let formhash = ForumHTML.formhash(in: html)
        var isFollowing = false
        for a in root.findAll("a") {
            let href = a.attr("href")
            if href.contains("ac=follow") && (href.contains("op=del") || href.contains("op=delete")) {
                if uid == 0 || href.contains("fuid=\(uid)") || a.attr("id") == "followmod" { isFollowing = true; break }
            }
        }
        if !isFollowing, let follow = root.first(where: { $0.attr("id") == "followmod" }), follow.text.contains("已关注") || follow.text.contains("取消关注") { isFollowing = true }
        let isSelf = uid > 0 && uid == discuzUid

        return UserProfile(
            uid: uid, username: username, avatar: avatar, level: normalizedSpace(level), groupTitle: normalizedSpace(groupTitle),
            gender: normalizedSpace(gender), popularity: popularity, followingCount: followingCount, followerCount: followerCount,
            posts: posts, replies: replies, friends: friends, credits: credits, coins: coins, prestige: prestige,
            goodRating: goodRating, onlineHours: normalizedSpace(onlineHours), regTime: normalizedSpace(regTime),
            lastVisit: normalizedSpace(lastVisit), signature: signature, bio: "", isFollowing: isFollowing,
            isBlocked: false, isSelf: isSelf, formhash: formhash
        )
    }
}

// MARK: - Auth forms

enum AuthFormParser {
    static func parseLoginForm(_ html: String) -> LoginFormInfo? {
        let root = HTMLParser.parse(html)
        guard let form = root.byId("loginform") ?? root.first(where: { $0.tag == "form" && $0.attr("action").contains("loginsubmit") }) else { return nil }
        var hidden: [String: String] = [:]
        for input in form.findAll("input") {
            let type = input.attr("type").lowercased()
            let name = input.attr("name")
            if name.isEmpty { continue }
            if type == "hidden" { hidden[name] = input.attr("value") }
            else if type == "checkbox" && input.attrs["checked"] != nil { hidden[name] = input.attr("value").isEmpty ? "on" : input.attr("value") }
        }
        let hasCaptcha = form.findAll("input").contains { input in
            let name = input.attr("name").lowercased()
            return name.contains("seccode") && !name.contains("hash")
        }
        let action = ForumHTML.absolute(form.attr("action"))
        return LoginFormInfo(action: action, hiddenFields: hidden, hasCaptcha: hasCaptcha, questionPrompt: "安全提问")
    }

    static func parseRegisterForm(_ html: String) -> RegisterFormInfo? {
        let root = HTMLParser.parse(html)
        guard let form = root.byId("registerform") ?? root.first(where: { $0.tag == "form" && $0.attr("action").contains("register") }) else { return nil }
        var hidden: [String: String] = [:]
        var fields: [RegisterField] = []
        for input in form.findAll("input") + form.findAll("textarea") {
            let name = input.attr("name")
            if name.isEmpty { continue }
            let type = input.tag == "textarea" ? "textarea" : input.attr("type").lowercased()
            if type == "hidden" {
                hidden[name] = input.attr("value")
                continue
            }
            if type == "submit" || type == "button" || type == "file" || type == "checkbox" || type == "radio" { continue }
            let placeholder = input.attr("placeholder")
            let label = placeholder.isEmpty ? name : placeholder
            let lower = label.lowercased()
            var kind = "other"
            if lower.contains("用户名") || lower.contains("帐号") || lower.contains("账号") { kind = "username" }
            else if lower.contains("再次") || lower.contains("确认") || lower.contains("重复") { kind = "password2" }
            else if lower.contains("密码") { kind = "password" }
            else if lower.contains("邮箱") || type == "email" { kind = "email" }
            else if lower.contains("邀请") { kind = "invite" }
            fields.append(RegisterField(name: name, placeholder: label, kind: kind, value: input.attr("value")))
        }
        return RegisterFormInfo(action: ForumHTML.absolute(form.attr("action")), hiddenFields: hidden, fields: fields)
    }
}

// MARK: - Sign in, rankings, tags, favorites, users

enum SignInParser {
    static func parseState(_ html: String) -> SignState {
        let root = HTMLParser.parse(html)
        var state = SignState()
        state.formhash = ForumHTML.formhash(in: html)
        let info = root.first(where: { $0.hasClass("comiis_space_info") }) ?? root.first(where: { $0.hasClass("comiis_space_tx") }) ?? root.first(where: { $0.hasClass("comiis_k_misign") })
        state.username = info?.find("h2")?.text ?? root.first(where: { $0.hasClass("comiis_k_misign") })?.find("h2")?.text ?? ""
        state.avatar = info?.first(where: { $0.hasClass("user_img") })?.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
        let allText = info?.text ?? ""
        if let groups = regexGroups("签到等级\\s*(Lv\\.\\d+)", in: allText) {
            state.levelTitle = "签到等级 \(groups[1])"
        } else if let groups = regexGroups("(Lv\\.\\d+)", in: allText) {
            state.levelTitle = groups[1]
        }
        let qdBox = root.first(where: { $0.hasClass("comiis_qdinfo") }) ?? root
        for li in qdBox.findAll("li") {
            let full = li.text
            let label = li.find("span", class: "comiis_tm")?.text ?? ""
            let value = normalizedSpace(full.replacingOccurrences(of: label, with: ""))
            if label.contains("今日排名") || full.contains("今日排名") { state.todayRank = value.isEmpty ? "0" : value }
            else if label.contains("连续") || full.contains("连续签到") { state.consecutiveDays = value.isEmpty ? "0" : value }
            else if label.contains("累计") || full.contains("累计签到") { state.totalDays = value.isEmpty ? "0" : value }
        }
        let button = root.byId("signresult")
        let buttonBox = root.first(where: { $0.hasClass("comiis_btnbox") })
        // 注意：没有 "立即签到" 按钮并不代表已签到（移动版可能把按钮渲染在其他容器），
        // 之前 button == nil 时默认 true，导致按钮直接置灰显示“今日已签到”，签到功能无法点击。
        let buttonText = button?.text ?? buttonBox?.text ?? ""
        let pageText = normalizedSpace(root.text)
        let signedByText = pageText.contains("今日已签到") || pageText.contains("今天已签到") || pageText.contains("今日已签")
            || pageText.contains("已经签到") || pageText.contains("已连续签到")
        if !buttonText.isEmpty {
            // 以实际签到按钮文案为准：按钮写“立即签到/签到”就是未签，写“已签到”才是已签。
            state.signedToday = buttonText.contains("已签到") || buttonText.contains("已签") || buttonText.contains("明天再来")
        } else {
            state.signedToday = signedByText
        }
        if let rules = root.first(where: { $0.hasClass("comiis_qdinfo") })?.parent?.text, rules.count < 2000 { state.rulesText = "" }
        return state
    }
}

enum MiscParser {
    static func parseRankings(_ html: String) -> [RankEntry] {
        let root = HTMLParser.parse(html)
        let box = root.first(where: { $0.hasClass("comiis_ranklist_box") }) ?? root
        var result: [RankEntry] = []
        var seen = Set<Int>()
        var autoRank = 0
        for link in box.findAll("a") {
            let href = link.attr("href")
            guard href.contains("uid=") && href.contains("do=profile") else { continue }
            let uid = ForumHTML.uidFromHref(href)
            guard uid > 0, seen.insert(uid).inserted else { continue }
            autoRank += 1
            let name = link.first(where: { $0.hasClass("user_tit") })?.text ?? link.find("h2")?.text ?? link.text
            let value = link.first(where: { $0.hasClass("user_txt") })?.text ?? link.first(where: { $0.tag == "span" && $0.hasClass("y") })?.text ?? ""
            let rankText = link.first(where: { $0.hasClass("user_mun") })?.text ?? ""
            let rank = Int(rankText) ?? autoRank
            let avatar = link.first(where: { $0.hasClass("user_img") })?.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
            result.append(RankEntry(rank: rank, uid: uid, name: normalizedSpace(name), avatar: avatar, valueText: normalizedSpace(value), groupTitle: ""))
            if result.count >= 100 { break }
        }
        return result.sorted { $0.rank < $1.rank }
    }

    static func parseTags(_ html: String) -> [TagItem] {
        let root = HTMLParser.parse(html)
        var result: [TagItem] = []
        var seen = Set<Int>()
        for link in root.findAll("a") {
            let href = link.attr("href")
            guard href.contains("mod=tag") && href.contains("id="), !href.contains("javascript") else { continue }
            guard let id = regexGroups("[?&]id=(\\d+)", in: href).flatMap({ Int($0[1]) }), seen.insert(id).inserted else { continue }
            let name = link.text
            if name.isEmpty { continue }
            result.append(TagItem(id: id, name: name))
        }
        return result
    }

    static func parseFavorites(_ html: String) -> [FavoriteItem] {
        let root = HTMLParser.parse(html)
        var result: [FavoriteItem] = []
        var seen = Set<Int>()
        for li in root.findAll("li") {
            let cls = li.classes.joined(separator: " ").lowercased()
            guard cls.contains("mysclist") || cls.contains("favorite") || cls.contains("favlist") else { continue }
            var tid = 0
            var title = ""
            var excerpt = ""
            var forumName = ""
            var time = ""
            var favid = ""
            for a in li.findAll("a") {
                let href = a.attr("href")
                if href.contains("favid=") { favid = regexGroups("favid=(\\d+)", in: href)?.last ?? favid }
                if a.attr("href").contains("thread-") || a.attr("href").contains("tid=") {
                    if let id = ForumHTML.tidFromHref(href) {
                        if tid == 0 { tid = id }
                        let text = a.text
                        if text.count > title.count && !text.isEmpty { title = text }
                    }
                }
                if href.contains("forum-") && forumName.isEmpty { forumName = a.text }
            }
            guard tid > 0, seen.insert(tid).inserted else { continue }
            for node in li.findAll("p") { let t = node.text; if !t.isEmpty && t != title { excerpt = t; break } }
            if let timeNode = li.first(where: { $0.hasClass("f_d") || $0.hasClass("time") || $0.hasClass("xg1") }) { time = timeNode.text }
            if title.isEmpty { title = li.find("h2")?.text ?? "主题 \(tid)" }
            result.append(FavoriteItem(id: "\(tid)-\(favid)", tid: tid, favid: favid, title: normalizedSpace(title), excerpt: normalizedSpace(excerpt), forumName: normalizedSpace(forumName), timeText: normalizedSpace(time)))
        }
        return result
    }

    static func parseUserSearch(_ html: String) -> [UserProfile] {
        let root = HTMLParser.parse(html)
        var result: [UserProfile] = []
        var seen = Set<Int>()
        for li in root.findAll("li") {
            guard li.hasClass("comiis_userlist01") || li.parent?.hasClass("comiis_userlist01") == true || li.parent?.attr("id") == "friend_ul" || li.parent?.hasClass("buddy") == true else { continue }
            let nameLink = li.first(where: { $0.tag == "a" && ($0.parent?.hasClass("tit") == true || $0.parent?.tag == "h4") && ForumHTML.uidFromHref($0.attr("href")) > 0 })
                ?? li.first(where: { $0.tag == "a" && ForumHTML.uidFromHref($0.attr("href")) > 0 && !$0.attr("href").contains("mod=spacecp") })
            guard let nameNode = nameLink else { continue }
            let uid = ForumHTML.uidFromHref(nameNode.attr("href"))
            let name = nameNode.text
            guard uid > 0, !name.isEmpty, seen.insert(uid).inserted else { continue }
            let avatar = li.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
            let meta = li.first(where: { $0.hasClass("txt") || $0.hasClass("f_d") })?.text ?? ""
            var group = meta
            var credits = ""
            if let groups = regexGroups("积分\\s*[:：]\\s*(\\d+)", in: meta) {
                credits = groups[1]
                group = meta.replacingOccurrences(of: groups[0], with: "").trimmingCharacters(in: .whitespaces)
            }
            var profile = UserProfile.empty
            profile.uid = uid
            profile.username = normalizedSpace(name)
            profile.avatar = avatar
            profile.groupTitle = normalizedSpace(group)
            profile.credits = credits
            result.append(profile)
            if result.count >= 100 { break }
        }
        return result
    }
}
