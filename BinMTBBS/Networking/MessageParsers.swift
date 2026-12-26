import Foundation

// MARK: - Private message list

enum MessageParser {
    private static let noiseClasses: Set<String> = ["xg1", "p_pop", "pm_o", "o", "pc", "newpm_avt"]

    private static func isNoise(_ node: HTMLNode) -> Bool {
        if node.tag == "script" || node.tag == "style" || node.tag == "input" || node.tag == "button" { return true }
        if node.attr("style").lowercased().replacingOccurrences(of: " ", with: "").contains("display:none") { return true }
        if node.hasClass("xg1") || node.hasClass("p_pop") || node.hasClass("pm_o") || node.hasClass("pm_o_box") { return true }
        if node.tag == "a" && node.hasClass("o") { return true }
        if node.attr("id").contains("_menu") { return true }
        return false
    }

    private static func visibleText(_ node: HTMLNode, allowImages: Bool = true) -> String {
        if node.tag == "script" || node.tag == "style" || node.tag == "input" { return "" }
        if node.attr("style").lowercased().replacingOccurrences(of: " ", with: "").contains("display:none") { return "" }
        if node.hasClass("p_pop") || node.hasClass("pm_o") { return "" }
        if node.tag == "a" && node.hasClass("o") { return "" }
        if node.tag == "img" {
            guard allowImages else { return "" }
            let src = node.attr("src").lowercased()
            if src.contains("smiley") || src.contains("smilie") { return "[表情]" }
            if !src.isEmpty && !src.contains("avatar") { return "[图片]" }
            return ""
        }
        var out = ""
        for child in node.children {
            switch child {
            case .text(let value): out += value
            case .node(let n): out += visibleText(n, allowImages: allowImages)
            }
        }
        return out
    }

    /// 桌面私信正文位于第一个 <br> 之后，之前是「昵称 时间」或「您 对 X 说：」。
    private static func pmBodyParts(_ body: HTMLNode) -> (text: String, html: String) {
        var afterBreak = false
        var sawBreak = false
        var text = ""
        var html = ""
        for child in body.children {
            switch child {
            case .text(let value):
                if !afterBreak { continue }
                text += value
                html += value.replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;")
                    .replacingOccurrences(of: ">", with: "&gt;")
            case .node(let node):
                if node.tag == "br" {
                    if sawBreak && afterBreak {
                        text += "\n"
                        html += "<br>"
                    }
                    sawBreak = true
                    afterBreak = true
                    continue
                }
                guard afterBreak else { continue }
                if isNoise(node) { continue }
                if node.tag == "img" {
                    let src = node.attr("src").lowercased()
                    text += (src.contains("smiley") || src.contains("smilie")) ? "[表情]" : "[图片]"
                    html += node.outerHTML()
                } else {
                    text += visibleText(node)
                    html += node.outerHTML()
                }
            }
        }
        if !sawBreak {
            // 有些模板没有 <br>，直接取非噪声内容
            text = visibleText(body)
            html = body.outerHTML()
        }
        text = cleanForumText(text).replacingOccurrences(of: "[\\t ]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        html = html.replacingOccurrences(of: "(?:\\s*<br\\s*/?>)+\\s*$", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (text, html)
    }

    private static func authorInfo(from dl: HTMLNode, excludePeer: Int) -> (uid: Int, name: String) {
        for anchor in dl.findAll("a") {
            let href = anchor.attr("href")
            if href.contains("do=pm") || href.contains("ac=pm") { continue }
            let uid = ForumHTML.uidFromHref(href)
            if uid > 0 && uid != excludePeer {
                let name = anchor.text
                if !name.isEmpty { return (uid, name) }
            }
        }
        for anchor in dl.findAll("a") {
            let href = anchor.attr("href")
            if href.contains("do=pm") || href.contains("ac=pm") { continue }
            let uid = ForumHTML.uidFromHref(href)
            if uid > 0 { return (uid, anchor.text) }
        }
        return (0, "")
    }

    private static func selfMarker(in dl: HTMLNode) -> Bool {
        let body = dl.first(where: { $0.hasClass("ptm") }) ?? dl
        // 只看第一个 <br> 之前的内容
        for child in body.children {
            if case .node(let node) = child, node.tag == "br" { break }
            let texts: [String]
            if case .node(let node) = child {
                texts = [node.text] + node.findAll("span").map { $0.text }
            } else if case .text(let value) = child {
                texts = [value]
            } else { texts = [] }
            if texts.contains(where: { let t = normalizedSpace($0); return t == "您" || t == "我" || t == "自己" }) { return true }
        }
        return false
    }

    static func parseConversations(_ html: String) -> [PmConversation] {
        let root = HTMLParser.parse(html)
        var items: [PmConversation] = []
        var seen = Set<Int>()
        for dl in root.findAll("dl") where dl.attr("id").hasPrefix("pmlist_") {
            var uid = 0
            for anchor in dl.findAll("a") {
                if let groups = regexGroups("touid=(\\d+)", in: anchor.attr("href")), let value = Int(groups[1]), value > 0 { uid = value; break }
            }
            if uid == 0 {
                for anchor in dl.findAll("a") {
                    let href = anchor.attr("href")
                    if href.contains("do=pm") || href.contains("ac=pm") { continue }
                    let value = ForumHTML.uidFromHref(href)
                    if value > 0 { uid = value; break }
                }
            }
            guard uid > 0, seen.insert(uid).inserted else { continue }
            let body = dl.first(where: { $0.hasClass("ptm") }) ?? dl
            var name = ""
            for anchor in body.findAll("a") {
                let href = anchor.attr("href")
                if href.contains("do=pm") || href.contains("ac=pm") { continue }
                if ForumHTML.uidFromHref(href) == uid, !anchor.text.isEmpty { name = anchor.text; break }
            }
            if name.isEmpty {
                for cls in ["xw1", "xi2", "name"] {
                    if let node = body.first(where: { $0.hasClass(cls) }), !node.text.isEmpty, node.text != "您" {
                        name = node.text; break
                    }
                }
            }
            if name.isEmpty { name = body.find("dt")?.text ?? "" }
            if name.isEmpty { name = "用户 \(uid)" }
            let time = body.findAll("span").first(where: { node in
                let t = node.text
                return t.contains(":") && (t.contains("-") || t.contains("/")) || t.contains("前")
            })?.text ?? ""
            let parts = pmBodyParts(body)
            var preview = parts.text
            if preview.isEmpty {
                preview = normalizedSpace(body.text.replacingOccurrences(of: name, with: "").replacingOccurrences(of: time, with: ""))
            }
            let avatar = dl.first(where: { $0.hasClass("avt") })?.find("img").map { node -> String in
                let src = ForumHTML.absolute(pickImageSource(node) ?? node.attr("src"))
                return src.lowercased().contains("noavatar") ? "" : src
            } ?? ""
            items.append(PmConversation(uid: uid, name: normalizedSpace(name), avatar: avatar, preview: String(preview.prefix(120)), time: normalizedSpace(time), unread: dl.hasClass("newpm")))
            if items.count >= 50 { break }
        }
        if items.isEmpty {
            // 移动模板：a[href*="subop=view"][href*="touid="]
            for anchor in root.findAll("a") {
                let href = anchor.attr("href")
                guard href.contains("subop=view"), let groups = regexGroups("touid=(\\d+)", in: href), let uid = Int(groups[1]), seen.insert(uid).inserted else { continue }
                let heading = anchor.find("h2")
                let date = heading?.find("span", class: "f_d")?.text ?? anchor.find("span", class: "f_d")?.text ?? ""
                var name = heading?.text ?? anchor.find("h3")?.text ?? ""
                if !date.isEmpty { name = name.replacingOccurrences(of: date, with: "") }
                if name.isEmpty { name = "用户 \(uid)" }
                let preview = anchor.find("p", class: "f_c")?.text ?? anchor.find("p")?.text ?? ""
                let avatar = anchor.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
                items.append(PmConversation(uid: uid, name: normalizedSpace(name), avatar: avatar, preview: String(preview.prefix(120)), time: normalizedSpace(date), unread: anchor.hasClass("newpm") || (anchor.parent?.hasClass("newpm") ?? false)))
            }
        }
        return items
    }

    static func parseConversation(_ html: String, peerUid: Int, myUid: Int) -> PmChatPage {
        let root = HTMLParser.parse(html)
        var messages: [PmMessage] = []
        var peerName = ""
        var peerAvatar = ""
        var index = 0

        for dl in root.findAll("dl") where dl.attr("id").hasPrefix("pmlist_") {
            let info = authorInfo(from: dl, excludePeer: 0)
            let mine: Bool
            if info.uid > 0 {
                mine = myUid > 0 ? info.uid == myUid : info.uid != peerUid
            } else {
                mine = selfMarker(in: dl)
            }
            let body = dl.first(where: { $0.hasClass("ptm") }) ?? dl
            let parts = pmBodyParts(body)
            if parts.text.isEmpty && parts.html.isEmpty { continue }
            let time = body.findAll("span").first(where: { node in
                let t = node.text
                return t.contains(":") && (t.contains("-") || t.contains("/")) || t.contains("前")
            })?.text ?? ""
            var author = info.name
            if author.isEmpty { author = mine ? "我" : "对方" }
            if !mine && peerName.isEmpty && !info.name.isEmpty { peerName = info.name }
            if !mine && peerAvatar.isEmpty, let img = dl.first(where: { $0.hasClass("avt") })?.find("img") {
                let src = ForumHTML.absolute(pickImageSource(img) ?? img.attr("src"))
                if !src.lowercased().contains("noavatar") { peerAvatar = src }
            }
            let msgId = dl.attr("id").isEmpty ? "pm-\(index)" : dl.attr("id")
            messages.append(PmMessage(id: msgId, author: author, uid: info.uid, time: normalizedSpace(time), text: parts.text, html: parts.html, isMine: mine))
            index += 1
        }

        if messages.isEmpty, let box = root.first(where: { $0.hasClass("comiis_msgbox") }) {
            for node in box.childNodes {
                let isFriend = node.hasClass("comiis_friend_msg")
                let isSelf = node.hasClass("comiis_self_msg")
                if !isFriend && !isSelf { continue }
                let content = node.first(where: { $0.hasClass("msg_mes") }) ?? node
                let rawHTML = content.outerHTML()
                let text = content.multilineText()
                if text.isEmpty && rawHTML.isEmpty { continue }
                let time = node.first(where: { $0.hasClass("msg_time") })?.text ?? ""
                messages.append(PmMessage(id: "m-\(index)", author: isSelf ? "我" : "对方", uid: isSelf ? myUid : peerUid, time: normalizedSpace(time), text: text, html: rawHTML, isMine: isSelf))
                index += 1
            }
        }

        // 标题兜底：与 XXX 的短消息
        if peerName.isEmpty, let title = root.find("title")?.text, let groups = regexGroups("与\\s*(.+?)\\s*的短消息", in: title) {
            peerName = groups[1]
        }
        if peerName.isEmpty { peerName = "用户 \(peerUid)" }
        if peerAvatar.isEmpty { peerAvatar = Author.avatarURL(for: peerUid)?.absoluteString ?? "" }

        var pmid = ""
        if let form = root.byId("pmform") ?? root.first(where: { $0.tag == "form" && $0.attr("action").contains("ac=pm") }) {
            if let groups = regexGroups("pmid=(\\d+)", in: form.attr("action")) { pmid = groups[1] }
            if pmid.isEmpty, let input = form.findAll("input").first(where: { $0.attr("name") == "pmid" }) { pmid = input.attr("value") }
        }
        if pmid.isEmpty, let groups = regexGroups("name=[\"']pmid[\"'][^>]*value=[\"'](\\d+)[\"']", in: html) { pmid = groups[1] }
        let formhash = ForumHTML.formhash(in: html)
        return PmChatPage(peerUid: peerUid, peerName: normalizedSpace(peerName), peerAvatar: peerAvatar, messages: messages, formhash: formhash, pmid: pmid)
    }
}

// MARK: - Notifications

enum NoticeParser {
    static func parse(_ html: String, view: NoticeView) -> [NoticeItem] {
        let root = HTMLParser.parse(html)
        var rows: [HTMLNode] = []
        if let list = root.first(where: { $0.hasClass("comiis_notice_list") }) {
            rows.append(contentsOf: list.findAll("li").filter { !$0.hasClass("dhnv") && !$0.text.isEmpty })
        }
        if rows.isEmpty, let box = root.first(where: { $0.hasClass("comiis_notices_box") }) {
            rows.append(contentsOf: box.findAll("li").filter { !$0.text.isEmpty })
        }
        if rows.isEmpty {
            rows.append(contentsOf: root.findAll("li", class: "comiis_notice_item").filter { !$0.text.isEmpty })
            rows.append(contentsOf: root.findAll("div", class: "notice-list-item").filter { !$0.text.isEmpty })
        }
        if rows.isEmpty {
            rows.append(contentsOf: root.findAll("dl").filter { dl in dl.first(where: { $0.hasClass("ntc_body") }) != nil })
        }
        // 去重（嵌套容器可能被多次选中）
        var uniqueRows: [HTMLNode] = []
        for row in rows {
            if !uniqueRows.contains(where: { $0 === row }) { uniqueRows.append(row) }
        }

        var items: [NoticeItem] = []
        var index = 0
        for row in uniqueRows {
            let body = row.first(where: { $0.hasClass("ntc_body") }) ?? row.first(where: { $0.hasClass("comiis_notice_content") }) ?? row.first(where: { $0.hasClass("notice-list-body") }) ?? row
            var title = normalizedSpace(body.text)
            title = title.replacingOccurrences(of: "屏蔽", with: "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            while title.hasSuffix("查看") { title = String(title.dropLast(2)).trimmingCharacters(in: .whitespaces) }
            while title.hasSuffix("屏蔽") { title = String(title.dropLast(2)).trimmingCharacters(in: .whitespaces) }
            if title.isEmpty { continue }

            let timeNode = row.first(where: { $0.hasClass("comiis_notice_time") })
                ?? row.first(where: { $0.tag == "h2" && $0.hasClass("f_d") })
                ?? row.first(where: { $0.hasClass("ntc_time") })
                ?? row.first(where: { $0.hasClass("notice-list-time") })
                ?? row.first(where: { $0.hasClass("top_time") })
                ?? row.first(where: { $0.hasClass("ftime") })
                ?? row.first(where: { $0.hasClass("f_d") && $0 !== body && !$0.text.isEmpty })
            let time = normalizedSpace(timeNode?.text ?? "").replacingOccurrences(of: "屏蔽", with: "").trimmingCharacters(in: .whitespaces)
            let avatar = row.find("img").map { ForumHTML.absolute(pickImageSource($0) ?? $0.attr("src")) } ?? ""
            var target: NoticeTarget = .none
            for anchor in body.findAll("a") + row.findAll("a") {
                let href = anchor.attr("href")
                if let tid = ForumHTML.tidFromHref(href), href.contains("ptid=") || href.contains("tid=") || href.contains("thread-") {
                    let pid = regexGroups("pid=(\\d+)", in: href).flatMap { Int($0[1]) }
                    target = .thread(tid: tid, pid: pid)
                    break
                }
            }
            if case .none = target {
                for anchor in body.findAll("a") + row.findAll("a") {
                    let href = anchor.attr("href")
                    if href.contains("do=pm") && href.contains("touid="), let groups = regexGroups("touid=(\\d+)", in: href), let uid = Int(groups[1]) {
                        target = .pm(uid: uid); break
                    }
                    if href.contains("uid=") || href.contains("space-uid-") {
                        let uid = ForumHTML.uidFromHref(href)
                        if uid > 0 { target = .user(uid: uid); break }
                    }
                }
            }
            let lower = title
            let kind: String
            if title.contains("回复") || title.contains("提到") || title.contains("点评") { kind = "reply" }
            else if title.contains("关注") || title.contains("好友") || title.contains("留言") { kind = "follow" }
            else if title.contains("短消息") || title.contains("私信") || title.contains("消息") { kind = "pm" }
            else { kind = "system" }
            _ = lower
            items.append(NoticeItem(id: "\(view.rawValue)-\(index)-\(title.hashValue)", title: title, time: time, avatar: avatar, target: target, kind: kind))
            index += 1
        }
        return items
    }
}
