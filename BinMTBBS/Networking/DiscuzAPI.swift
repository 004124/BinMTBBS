import Foundation

final class DiscuzAPI {
    static let shared = DiscuzAPI()

    let http = HTTPClient()
    let session = SessionManager.shared
    private let defaults = UserDefaults.standard
    private let ajaxHeaders = ["X-Requested-With": "XMLHttpRequest"]
    private let uidKey = "mtbbs.uid"
    private let nameKey = "mtbbs.username"

    var currentUid: Int {
        get { defaults.integer(forKey: uidKey) }
        set { defaults.set(newValue, forKey: uidKey) }
    }
    var currentUsername: String {
        get { defaults.string(forKey: nameKey) ?? "" }
        set { defaults.set(newValue, forKey: nameKey) }
    }

    // MARK: - Shared helpers

    private func threadReferer(_ tid: Int) -> String {
        "https://bbs.binmt.cc/forum.php?mod=viewthread&tid=\(tid)&mobile=2"
    }

    private func throwIfLoginRequired(_ result: HTTPResult) throws {
        if result.url.absoluteString.contains("action=login") || ForumHTML.isLoginRequired(result.text) {
            throw APIError.notLoggedIn("")
        }
    }

    private func ensureOK(_ result: HTTPResult, action: String = "操作") throws {
        if result.status >= 400 { throw APIError.server("\(action)失败（HTTP \(result.status)）") }
        try throwIfLoginRequired(result)
    }

    private func looksLikeError(_ text: String) -> Bool {
        if text.isEmpty { return false }
        let successWords = ["成功", "已提交", "已保存", "需要审核", "审核通过", "已关注", "已取消", "已收藏", "已签到"]
        if successWords.contains(where: { text.contains($0) }) { return false }
        let words = ["抱歉", "错误", "失败", "不能", "无法", "无权", "权限", "不允许", "非法", "来路", "禁止", "不存在", "未定义", "太快", "间隔", "请先登录", "未登录"]
        return words.contains(where: { text.contains($0) })
    }

    private func pageNotice(_ result: HTTPResult) -> String {
        let root = HTMLParser.parse(result.text)
        let message = ForumHTML.pageMessage(root)
        if !message.isEmpty { return message }
        return ForumHTML.extractAjaxMessage(result.text)
    }

    func currentFormhash() async throws -> String {
        let page = try await http.get("home.php", query: ["mod": "space", "do": "profile", "mobile": "2"])
        try throwIfLoginRequired(page)
        let hash = ForumHTML.formhash(in: page.text)
        if hash.isEmpty { throw APIError.server("无法获取操作凭证，请下拉刷新后重试") }
        return hash
    }

    // MARK: - Auth

    func fetchMyProfile() async throws -> UserProfile {
        let page = try await http.get("home.php", query: ["mod": "space", "do": "profile", "mobile": "2"])
        try throwIfLoginRequired(page)
        let profile = ProfileParser.parse(page.text)
        guard profile.uid > 0, !profile.username.isEmpty else {
            let message = ForumHTML.pageMessage(HTMLParser.parse(page.text))
            if !message.isEmpty { throw APIError.server(message) }
            throw APIError.notLoggedIn("")
        }
        currentUid = profile.uid
        currentUsername = profile.username
        return profile
    }

    func fetchLoginForm() async throws -> LoginFormInfo {
        let page = try await http.get("member.php", query: ["mod": "logging", "action": "login", "mobile": "2"])
        guard let form = AuthFormParser.parseLoginForm(page.text) else {
            throw APIError.parse("登录页面解析失败，请稍后重试")
        }
        return form
    }

    func login(username: String, password: String, questionId: Int = 0, answer: String = "") async throws -> UserProfile {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else { throw APIError.server("请输入用户名和密码") }
        session.clearForumCookies()
        let loginURL = "https://bbs.binmt.cc/member.php?mod=logging&action=login&mobile=2"
        let page = try await http.get("member.php", query: ["mod": "logging", "action": "login", "mobile": "2"])
        guard let form = AuthFormParser.parseLoginForm(page.text) else {
            throw APIError.parse("登录页面解析失败，请稍后重试")
        }
        if form.hasCaptcha {
            throw APIError.server("登录需要图形验证码，请使用「Cookie 登录」从浏览器导入 Cookie")
        }
        var fields = form.hiddenFields
        fields["formhash"] = fields["formhash"]?.isEmpty == false ? fields["formhash"] : ForumHTML.formhash(in: page.text)
        fields["referer"] = SessionManager.baseURL.absoluteString
        fields["fastloginfield"] = "username"
        fields["cookietime"] = "31104000"
        fields["username"] = name
        fields["password"] = password
        fields["questionid"] = "\(questionId)"
        fields["answer"] = answer
        fields["submit"] = "true"
        let result = try await http.post(form.action, form: fields, referer: loginURL)
        if result.status >= 400 { throw APIError.server("登录请求失败（HTTP \(result.status)）") }
        let text = result.text
        let success = session.hasAuthCookie() || text.contains("欢迎您回来") || text.contains("登录成功") || text.contains("您已登录")
        guard success else {
            let message = pageNotice(result)
            if message.contains("验证码") { throw APIError.server("\(message)（可改用 Cookie 登录）") }
            throw APIError.server(message.isEmpty ? "登录失败，请检查用户名或密码" : message)
        }
        return try await fetchMyProfile()
    }

    func loginWithCookie(_ rawCookie: String) async throws -> UserProfile {
        let count = session.importCookieHeader(rawCookie)
        guard count > 0 else { throw APIError.server("Cookie 格式不正确，请粘贴完整的 name=value; … 内容") }
        do {
            return try await fetchMyProfile()
        } catch {
            session.clearForumCookies()
            session.persistCookies()
            throw error
        }
    }

    func logout() async {
        // 尽力通知服务端退出，失败也清理本地会话
        if let profile = try? await fetchMyProfile(), !profile.formhash.isEmpty {
            let page = try? await http.get("member.php", query: ["mod": "logging", "action": "logout", "formhash": profile.formhash, "mobile": "2"])
            if let page = page {
                let root = HTMLParser.parse(page.text)
                if let form = root.first(where: { $0.tag == "form" }) {
                    let action = form.attr("action")
                    if !action.isEmpty {
                        var fields: [String: String] = [:]
                        for input in form.findAll("input") where !input.attr("name").isEmpty {
                            fields[input.attr("name")] = input.attr("value").isEmpty ? "true" : input.attr("value")
                        }
                        fields["formhash"] = profile.formhash
                        fields["loginsubmit"] = "yes"
                        _ = try? await http.post(ForumHTML.absolute(action), form: fields, referer: "https://bbs.binmt.cc/")
                    }
                }
                // 有些版本退出链接本身就是确认提交
                if page.text.contains("退出") {
                    _ = try? await http.get("member.php", query: ["mod": "logging", "action": "logout", "loginsubmit": "yes", "formhash": profile.formhash, "mobile": "2"])
                }
            }
        }
        session.clearAll()
        currentUid = 0
        currentUsername = ""
    }

    func register(username: String, password: String, password2: String, email: String, inviteCode: String) async throws -> String {
        let page = try await http.get("member.php", query: ["mod": "register213", "mobile": "2"])
        guard let form = AuthFormParser.parseRegisterForm(page.text) else {
            let message = pageNotice(page)
            throw APIError.server(message.isEmpty ? "当前无法打开注册页面" : message)
        }
        var fields = form.hiddenFields
        for field in form.fields {
            switch field.kind {
            case "username": fields[field.name] = username
            case "password": fields[field.name] = password
            case "password2": fields[field.name] = password2
            case "email": fields[field.name] = email
            case "invite": fields[field.name] = inviteCode
            default:
                if !field.value.isEmpty { fields[field.name] = field.value }
            }
        }
        let hash = ForumHTML.formhash(in: page.text)
        fields["formhash"] = hash
        fields["regsubmit"] = "yes"
        if fields["agreebbrule"] != nil || page.text.contains("agreebbrule") {
            fields["agreebbrule"] = fields["agreebbrule"]?.isEmpty == false ? fields["agreebbrule"] : (hash.isEmpty ? "agree" : hash)
        }
        let result = try await http.post(form.action, form: fields, referer: "https://bbs.binmt.cc/member.php?mod=register213&mobile=2")
        let message = pageNotice(result)
        let success = result.text.contains("注册成功") || result.text.contains("感谢您注册") || session.hasAuthCookie() || result.text.contains("欢迎您回来")
        if success {
            if session.hasAuthCookie(), let profile = try? await fetchMyProfile() {
                return "注册成功，已自动登录：\(profile.username)"
            }
            return message.isEmpty ? "注册成功，请登录" : message
        }
        if message.contains("邀请码") || message.contains("验证码") || message.contains("错误") || message.contains("抱歉") || message.contains("已存在") || message.contains("不符") {
            throw APIError.server(message)
        }
        throw APIError.server(message.isEmpty ? "注册未完成，请检查填写内容或邀请码" : message)
    }

    // MARK: - Home, forums, thread lists

    func fetchHomePortal() async throws -> HomePortal {
        let page = try await http.get("forum.php", query: ["mod": "guide", "view": "hot", "mobile": "2"])
        if isChallengeText(page.text) { throw APIError.blocked(page.status) }
        return ForumListParser.parseHomePortal(page.text)
    }

    private func isChallengeText(_ text: String) -> Bool {
        text.contains("acw_sc__v2") && text.contains("arg1")
    }

    func fetchHotFeed(page: Int) async throws -> ThreadListPage {
        // 热帖列表走 Comiis 门户插件，依赖论坛会话（saltkey/sid）与 WAF Cookie。
        // 冷启动若先并发请求插件，可能因为还没有会话而返回空列表；这里先预热门户页。
        let hasSession = session.cookies().contains { $0.name.lowercased().contains("saltkey") && !$0.value.isEmpty }
        if page == 1 && !hasSession {
            _ = try? await http.get("forum.php", query: ["mod": "guide", "view": "hot", "mobile": "2"])
        }
        var result = try await http.get(
            "plugin.php",
            query: ["id": "comiis_app_portal", "pid": "1", "page": "\(page)", "comiis_list": "yes", "inajax": "1"],
            headers: ajaxHeaders,
            referer: "https://bbs.binmt.cc/forum.php?mod=guide&view=hot&mobile=2"
        )
        var root = HTMLParser.parse(result.text)
        var threads = ForumListParser.parseThreads(root)
        if threads.isEmpty && page == 1 {
            // 会话刚建立时偶尔仍会拿到空 CDATA，重新取一次门户后重试
            _ = try? await http.get("forum.php", query: ["mod": "guide", "view": "hot", "mobile": "2"])
            result = try await http.get(
                "plugin.php",
                query: ["id": "comiis_app_portal", "pid": "1", "page": "\(page)", "comiis_list": "yes", "inajax": "1"],
                headers: ajaxHeaders,
                referer: "https://bbs.binmt.cc/forum.php?mod=guide&view=hot&mobile=2"
            )
            root = HTMLParser.parse(result.text)
            threads = ForumListParser.parseThreads(root)
        }
        var pageData = ThreadListPage()
        pageData.page = page
        pageData.threads = threads
        pageData.totalPages = pageData.threads.count >= 15 ? page + 1 : page
        return pageData
    }

    func fetchGuideFeed(_ tab: HomeFeedTab, page: Int) async throws -> ThreadListPage {
        var query: [String: String] = ["mod": "guide", "view": tab.rawValue, "mobile": "2", "page": "\(page)"]
        if tab == .newest { query["index"] = "1" }
        let result = try await http.get("forum.php", query: query)
        return ForumListParser.parseThreadListPage(result.text, page: page)
    }

    func fetchForumGroups() async throws -> (groups: [ForumGroup], stats: [String]) {
        let result = try await http.get("forum.php", query: ["forumlist": "1", "mobile": "2"])
        return ForumListParser.parseForumGroups(result.text)
    }

    func fetchForumThreads(fid: Int, page: Int, sort: ForumSort = .all) async throws -> ThreadListPage {
        var query: [String: String] = ["mod": "forumdisplay", "fid": "\(fid)", "mobile": "2", "page": "\(page)"]
        switch sort {
        case .all: break
        case .latest: query["filter"] = "lastpost"; query["orderby"] = "lastpost"
        case .hot: query["filter"] = "heat"; query["orderby"] = "heats"
        case .digest: query["filter"] = "digest"; query["digest"] = "1"
        case .newest: query["filter"] = "author"; query["orderby"] = "dateline"
        case .replies: query["filter"] = "reply"; query["orderby"] = "replies"
        case .views: query["filter"] = "views"; query["orderby"] = "views"
        }
        let result = try await http.get("forum.php", query: query)
        return ForumListParser.parseThreadListPage(result.text, page: page, defaultForumId: fid)
    }

    func fetchThread(tid: Int, page: Int = 1, orderDesc: Bool = false) async throws -> ThreadDetail {
        var query: [String: String] = ["mod": "viewthread", "tid": "\(tid)", "page": "\(page)", "mobile": "2"]
        if orderDesc { query["ordertype"] = "1" }
        let result = try await http.get("forum.php", query: query)
        try throwIfLoginRequired(result)
        let detail = ThreadParser.parseThreadDetail(result.text, requestedTid: tid, page: page)
        if detail.posts.isEmpty {
            let message = ForumHTML.pageMessage(HTMLParser.parse(result.text))
            if message.contains("不存在") || message.contains("删除") || message.contains("审核") || message.contains("关闭") {
                throw APIError.server(message)
            }
            if message.contains("登录") { throw APIError.notLoggedIn(message) }
            throw APIError.server(message.isEmpty ? "主题不存在或已被删除" : message)
        }
        return detail
    }

    func fetchReplyContext(tid: Int, fid: Int, pid: Int) async throws -> ReplyContext {
        var query: [String: String] = ["mod": "post", "action": "reply", "fid": "\(fid)", "tid": "\(tid)", "mobile": "2"]
        if pid > 0 { query["repquote"] = "\(pid)" }
        let page = try await http.get("forum.php", query: query, referer: threadReferer(tid))
        try throwIfLoginRequired(page)
        return ThreadParser.parseReplyContext(page.text)
    }

    /// 通过 findpost 跳转到某个回复所在的页，用于通知/提醒直达指定楼层。
    func fetchThreadAtPost(tid: Int, pid: Int) async throws -> ThreadDetail {
        let result = try await http.get(
            "forum.php",
            query: ["mod": "redirect", "goto": "findpost", "ptid": "\(tid)", "pid": "\(pid)", "mobile": "2"],
            referer: threadReferer(tid)
        )
        try throwIfLoginRequired(result)
        var page = 1
        let finalURL = result.url.absoluteString
        if let groups = regexGroups("thread-\\d+-(\\d+)-", in: finalURL), let value = Int(groups[1]) { page = value }
        else if let groups = regexGroups("[?&]page=(\\d+)", in: finalURL), let value = Int(groups[1]) { page = value }
        let detail = ThreadParser.parseThreadDetail(result.text, requestedTid: tid, page: page)
        if detail.posts.isEmpty { return try await fetchThread(tid: tid, page: 1) }
        return detail
    }

    // MARK: - Replies, comments, likes, favorites, follows

    private func landedOnThread(_ result: HTTPResult, tid: Int) -> Bool {
        let url = result.url.absoluteString
        return url.contains("thread-\(tid)-") || url.contains("mod=viewthread") && url.contains("tid=\(tid)")
    }

    func reply(tid: Int, fid: Int, formhash: String, message: String, replyToPid: Int?, context: ReplyContext, useSignature: Bool = true) async throws -> String {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server("回复内容不能为空") }
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        var query: [String: String] = ["mod": "post", "action": "reply", "fid": "\(fid)", "tid": "\(tid)", "replysubmit": "yes", "mobile": "2"]
        if let pid = replyToPid, pid > 0 { query["repquote"] = "\(pid)" }
        var fields: [String: String] = [
            "formhash": hash,
            "message": text,
            "posttime": "\(Int(Date().timeIntervalSince1970))",
            "usesig": useSignature ? "1" : "0",
            "save": ""
        ]
        if !context.noticeTrim.isEmpty { fields["noticetrimstr"] = context.noticeTrim }
        if !context.noticeAuthor.isEmpty { fields["noticeauthor"] = context.noticeAuthor }
        if !context.noticeAuthorMsg.isEmpty { fields["noticetrnoticemsg"] = context.noticeAuthorMsg; fields["noticeauthormsg"] = context.noticeAuthorMsg }
        let result = try await http.post("forum.php", query: query, form: fields, referer: threadReferer(tid))
        try throwIfLoginRequired(result)
        if result.text.contains("需要审核") || result.text.contains("审核通过") { return "回复已提交，等待审核通过" }
        let message = pageNotice(result)
        if looksLikeError(message) && !landedOnThread(result, tid: tid) { throw APIError.server(message) }
        if message.contains("间隔") || message.contains("太快") { throw APIError.server(message) }
        return "回复成功"
    }

    func addComment(tid: Int, pid: Int, fid: Int = 0, replyToName: String = "", message: String, formhash: String) async throws -> String {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server("评论内容不能为空") }
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        // Discuz 点评接口：forum.php?mod=post&action=reply&comment=yes&...&commentsubmit=yes
        // （post_newreply.php 中由 $_GET['comment'] + submitcheck('commentsubmit') 处理）
        let form: [String: String] = [
            "formhash": hash,
            "message": text,
            "handlekey": "comment",
            "commentsubmit": "yes",
            "posttime": "\(Int(Date().timeIntervalSince1970))"
        ]
        let result = try await http.post(
            "forum.php",
            query: [
                "mod": "post", "action": "reply", "comment": "yes",
                "tid": "\(tid)", "pid": "\(pid)", "commentsubmit": "yes",
                "infloat": "yes", "handlekey": "comment", "mobile": "2"
            ],
            form: form,
            referer: threadReferer(tid)
        )
        try throwIfLoginRequired(result)
        let message = pageNotice(result)
        if looksLikeError(message) {
            // 论坛可能关闭了某些楼层/用户组的“点评”权限（allowcommentpost），
            // 或该楼层已删除；此时自动改为引用该楼层的帖子回复，保证“回复他人评论”可用。
            if message.contains("不能点评") || message.contains("帖子尚未找到") || message.contains("点评此帖") {
                return try await replyForCommentFallback(
                    tid: tid, pid: pid, fid: fid, formhash: hash,
                    message: text, replyToName: replyToName
                )
            }
            throw APIError.server(message)
        }
        return message.contains("成功") ? message : "评论成功"
    }

    /// 点评被禁止时的回退：用帖子回复（repquote 引用该楼层）发送，正文保留 @对方。
    private func replyForCommentFallback(tid: Int, pid: Int, fid: Int, formhash: String, message: String, replyToName: String) async throws -> String {
        var targetFid = fid
        if targetFid <= 0 {
            targetFid = (try? await fetchThread(tid: tid, page: 1))?.fid ?? 0
        }
        guard targetFid > 0 else { throw APIError.server("该楼层不允许点评，且无法获取版块信息") }
        let name = replyToName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalMessage: String
        if name.isEmpty {
            finalMessage = message
        } else if message.hasPrefix("回复 @\(name)") {
            finalMessage = message
        } else {
            finalMessage = "回复 @\(name)：\(message)"
        }
        let context = (try? await fetchReplyContext(tid: tid, fid: targetFid, pid: pid)) ?? ReplyContext()
        do {
            _ = try await reply(tid: tid, fid: targetFid, formhash: formhash, message: finalMessage, replyToPid: pid, context: context)
        } catch let APIError.server(errorMessage) {
            // 某些设置禁止引用自己/主题帖，退化为不带引用的普通回复，正文已带 @对方。
            if errorMessage.contains("引用") || errorMessage.contains("回复") {
                _ = try await reply(tid: tid, fid: targetFid, formhash: formhash, message: finalMessage, replyToPid: nil, context: ReplyContext())
            } else {
                throw APIError.server(errorMessage)
            }
        }
        return name.isEmpty ? "回复成功（该楼层不支持点评，已发布为帖子回复）" : "回复 @\(name) 成功（该楼层不支持点评，已发布为帖子回复）"
    }

    private func likeFailureMessage(_ message: String) -> String? {
        if message.isEmpty { return nil }
        let mapping: [(String, String)] = [
            ("不能评价自己", "不能点赞自己的帖子"),
            ("自己的帖子", "不能点赞自己的帖子"),
            ("不能对自己的回帖", "不能点赞自己的回帖"),
            ("评价机会已用完", "今天的点赞次数已用完"),
            ("已关闭", "该主题已关闭，无法点赞"),
            ("关闭的主题", "该主题已关闭，无法点赞"),
            ("没有权限", "没有权限执行该操作"),
            ("无权", "没有权限执行该操作"),
            ("非法操作", "操作被站点拒绝，请稍后重试"),
            ("来路不正确", "站点校验未通过，请重试"),
            ("表单无法提交", "站点校验未通过，请重试"),
            ("未定义操作", "站点暂不支持该操作"),
            ("未登录", "登录状态已失效，请重新登录"),
            ("请先登录", "登录状态已失效，请重新登录"),
            ("主题不存在", "主题不存在或已被删除"),
            ("帖子不存在", "帖子不存在或已被删除")
        ]
        for (key, value) in mapping where message.contains(key) { return value }
        return nil
    }

    func toggleLikeThread(tid: Int, formhash: String, currentlyLiked: Bool) async throws -> String {
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        if !currentlyLiked {
            let result = try await http.get(
                "forum.php",
                query: ["mod": "misc", "action": "recommend", "do": "add", "tid": "\(tid)", "hash": hash, "inajax": "1", "mobile": "2"],
                headers: ajaxHeaders,
                referer: threadReferer(tid)
            )
            try throwIfLoginRequired(result)
            let message = ForumHTML.extractAjaxMessage(result.text)
            if message.contains("已评价过") || message.contains("已经评价") || message.contains("已经赞过") { return "已经赞过" }
            if let failure = likeFailureMessage(message) { throw APIError.server(failure) }
            return message.isEmpty || message.contains("成功") ? "点赞成功" : message
        }
        // 取消点赞：模板使用插件动作，执行后重新拉取帖子页确认状态
        _ = try? await http.get(
            "plugin.php",
            query: ["id": "comiis_app", "comiis": "re_recommend", "tid": "\(tid)", "inajax": "1"],
            headers: ajaxHeaders,
            referer: threadReferer(tid)
        )
        if let latest = try? await fetchThread(tid: tid, page: 1), !latest.isLiked { return "已取消点赞" }
        _ = try? await http.post(
            "forum.php",
            query: ["mod": "misc", "action": "recommend", "do": "cancel", "tid": "\(tid)", "hash": hash, "inajax": "1", "mobile": "2"],
            form: ["formhash": hash, "tid": "\(tid)", "handlekey": "recommend", "inajax": "1"],
            headers: ajaxHeaders,
            referer: threadReferer(tid)
        )
        if let latest = try? await fetchThread(tid: tid, page: 1), !latest.isLiked { return "已取消点赞" }
        throw APIError.server("取消失败：站点没有移除这条赞，请稍后重试")
    }

    func toggleLikePost(tid: Int, pid: Int, formhash: String, currentlyLiked: Bool) async throws -> String {
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        if !currentlyLiked {
            let result = try await http.get(
                "forum.php",
                query: ["mod": "misc", "action": "postreview", "do": "support", "tid": "\(tid)", "pid": "\(pid)", "hash": hash, "inajax": "1", "mobile": "2"],
                headers: ajaxHeaders,
                referer: threadReferer(tid)
            )
            try throwIfLoginRequired(result)
            let message = ForumHTML.extractAjaxMessage(result.text)
            if message.contains("投过票") || message.contains("已经赞过") || message.contains("已经评价") { return "已经赞过" }
            if let failure = likeFailureMessage(message) { throw APIError.server(failure) }
            return "点赞成功"
        }
        let result = try await http.get(
            "plugin.php",
            query: ["id": "comiis_app", "comiis": "re_hotreply", "tid": "\(tid)", "pid": "\(pid)", "inajax": "1"],
            headers: ajaxHeaders,
            referer: threadReferer(tid)
        )
        try throwIfLoginRequired(result)
        let message = ForumHTML.extractAjaxMessage(result.text)
        if let failure = likeFailureMessage(message) { throw APIError.server(failure) }
        return "已取消点赞"
    }

    func addFavorite(tid: Int, formhash: String) async throws -> String {
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        let result = try await http.post(
            "home.php",
            query: ["mod": "spacecp", "ac": "favorite", "type": "thread", "id": "\(tid)", "favoritesubmit": "yes", "formhash": hash, "handlekey": "favorite", "mobile": "2"],
            form: ["formhash": hash, "description": ""],
            referer: threadReferer(tid)
        )
        try throwIfLoginRequired(result)
        let message = pageNotice(result)
        if message.contains("重复收藏") || message.contains("已经收藏") || message.contains("收藏过") { return "该主题已在收藏中" }
        if looksLikeError(message) { throw APIError.server(message) }
        return "已加入收藏"
    }

    func removeFavorite(tid: Int, formhash: String) async throws -> String {
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        let result = try await http.post(
            "home.php",
            query: ["mod": "spacecp", "ac": "favorite", "op": "delete", "type": "thread", "id": "\(tid)", "formhash": hash, "deletesubmit": "yes", "handlekey": "favorite", "mobile": "2"],
            form: ["formhash": hash, "deletesubmit": "yes", "id": "\(tid)"],
            referer: "https://bbs.binmt.cc/home.php?mod=space&do=favorite&view=me"
        )
        try throwIfLoginRequired(result)
        let message = pageNotice(result)
        if looksLikeError(message) && !message.contains("不存在") { throw APIError.server(message) }
        return "已取消收藏"
    }

    func removeFavorite(favid: String, formhash: String) async throws -> String {
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        let result = try await http.post(
            "home.php",
            query: ["mod": "spacecp", "ac": "favorite", "op": "delete", "favid": favid, "type": "all", "formhash": hash, "deletesubmit": "yes", "handlekey": "favorite", "mobile": "2"],
            form: ["formhash": hash, "deletesubmit": "yes", "favid": favid],
            referer: "https://bbs.binmt.cc/home.php?mod=space&do=favorite&view=me"
        )
        try throwIfLoginRequired(result)
        let message = pageNotice(result)
        if looksLikeError(message) && !message.contains("不存在") { throw APIError.server(message) }
        return "已取消收藏"
    }

    func followUser(uid: Int, follow: Bool, hash: String) async throws -> String {
        guard uid > 0 else { throw APIError.server("用户不存在") }
        let formhash = hash.isEmpty ? try await currentFormhash() : hash
        let result = try await http.get(
            "home.php",
            query: ["mod": "spacecp", "ac": "follow", "op": follow ? "add" : "del", "hash": formhash, "fuid": "\(uid)", "from": "space", "mobile": "2"],
            referer: "https://bbs.binmt.cc/home.php?mod=space&uid=\(uid)&do=profile&mobile=2"
        )
        try throwIfLoginRequired(result)
        let message = pageNotice(result)
        if looksLikeError(message) || message.contains("来路") { throw APIError.server(message) }
        return follow ? "已关注" : "已取消关注"
    }

    // MARK: - New thread

    func fetchComposeInfo(fid: Int, forumName: String = "") async throws -> ComposeInfo {
        let page = try await http.get("forum.php", query: ["mod": "post", "action": "newthread", "fid": "\(fid)", "mobile": "2"])
        try throwIfLoginRequired(page)
        let info = ThreadParser.parseComposeInfo(page.text, fid: fid, forumName: forumName)
        if info.formhash.isEmpty {
            let root = HTMLParser.parse(page.text)
            let message = ForumHTML.pageMessage(root)
            throw APIError.server(message.isEmpty ? "当前账号暂时无法在此版块发帖" : message)
        }
        if info.requiresCaptcha { throw APIError.server("该版块发帖需要验证码，请稍后重试或使用网页发帖") }
        return info
    }

    func createThread(fid: Int, subject: String, message: String, tags: String, useSignature: Bool = true, formhash: String = "", saveDraft: Bool = false, forumName: String = "") async throws -> (message: String, tid: Int?) {
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSubject.isEmpty else { throw APIError.server("标题不能为空") }
        guard !cleanMessage.isEmpty else { throw APIError.server("正文不能为空") }
        let info: ComposeInfo
        if formhash.isEmpty {
            info = try await fetchComposeInfo(fid: fid, forumName: forumName)
        } else {
            info = ComposeInfo(fid: fid, forumName: forumName, formhash: formhash, uploadHash: "", uid: currentUid, requiresCaptcha: false, notice: "")
        }
        var fields = info.hiddenFields
        fields["formhash"] = info.formhash
        fields["posttime"] = "\(Int(Date().timeIntervalSince1970))"
        fields["subject"] = cleanSubject
        fields["message"] = cleanMessage
        fields["tags"] = tags.trimmingCharacters(in: .whitespacesAndNewlines)
        fields["usesig"] = useSignature ? "1" : "0"
        fields["allownoticeauthor"] = "1"
        fields["htmlon"] = fields["htmlon"] ?? "0"
        fields["save"] = saveDraft ? "1" : ""
        // 隐藏字段里的 fid/tid 由表单生成，保留即可；手动兜底 fid
        if fields["fid"] == nil { fields["fid"] = "\(fid)" }
        let referer = "https://bbs.binmt.cc/forum.php?mod=post&action=newthread&fid=\(fid)&mobile=2"
        let result = try await http.post(
            "forum.php",
            query: ["mod": "post", "action": "newthread", "fid": "\(fid)", "topicsubmit": "yes", "mobile": "2"],
            form: fields,
            referer: referer
        )
        try throwIfLoginRequired(result)
        let text = result.text
        let message = pageNotice(result)
        let url = result.url.absoluteString
        var tid: Int?
        if let groups = regexGroups("thread-(\\d+)-", in: url) { tid = Int(groups[1]) }
        if tid == nil, let groups = regexGroups("thread-(\\d+)-", in: text) { tid = Int(groups[1]) }
        if tid != nil && !text.contains("需要审核") {
            return (saveDraft ? "已保存到论坛草稿箱" : "发布成功", tid)
        }
        if text.contains("需要审核") || text.contains("审核通过") { return ("主题已提交，等待审核通过", nil) }
        if looksLikeError(message) { throw APIError.server(message) }
        if saveDraft && (message.contains("草稿") || message.contains("成功")) { return ("已保存到论坛草稿箱", nil) }
        if message.contains("成功") { return (message, tid) }
        throw APIError.server(message.isEmpty ? "发布失败，请稍后重试" : message)
    }

    // MARK: - Search

    func startSearch(keyword: String, fid: Int? = nil) async throws -> SearchState {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server("请输入搜索关键词") }
        let landing = try await http.get("search.php", query: ["mod": "forum", "mobile": "2"])
        try throwIfLoginRequired(landing)
        let hash = ForumHTML.formhash(in: landing.text)
        guard !hash.isEmpty else {
            let message = pageNotice(landing)
            if message.contains("登录") || message.contains("游客") { throw APIError.notLoggedIn(message) }
            throw APIError.server(message.isEmpty ? "搜索需要登录" : message)
        }
        var form: [String: String] = ["formhash": hash, "srchtxt": text, "searchsubmit": "yes", "mod": "forum", "mobile": "2"]
        if let fid = fid, fid > 0 { form["srchfid[]"] = "\(fid)" }
        let result = try await http.post("search.php", query: ["mod": "forum", "mobile": "2"], form: form, referer: "https://bbs.binmt.cc/search.php?mod=forum&mobile=2")
        try throwIfLoginRequired(result)
        var searchId: String?
        if let groups = regexGroups("searchid=(\\d+)", in: result.url.absoluteString + " " + result.text) { searchId = groups[1] }
        if let sid = searchId {
            let page = try await fetchSearchPage(keyword: text, searchId: sid, page: 1)
            return SearchState(keyword: text, fid: fid, searchId: sid, items: page.items)
        }
        let items = ForumListParser.parseThreads(HTMLParser.parse(result.text))
        if items.isEmpty {
            let message = pageNotice(result)
            throw APIError.server(message.isEmpty ? "没有找到相关帖子" : message)
        }
        return SearchState(keyword: text, fid: fid, searchId: nil, items: items)
    }

    func fetchSearchPage(keyword: String, searchId: String, page: Int) async throws -> SearchPage {
        let result = try await http.get(
            "search.php",
            query: ["mod": "forum", "searchid": searchId, "orderby": "lastpost", "ascdesc": "desc", "searchsubmit": "yes", "kw": keyword, "mobile": "2", "page": "\(page)"],
            referer: "https://bbs.binmt.cc/search.php?mod=forum&mobile=2"
        )
        try throwIfLoginRequired(result)
        let root = HTMLParser.parse(result.text)
        let items = ForumListParser.parseThreads(root)
        let total = max(ForumListParser.totalPages(root), items.count >= 10 ? page + 1 : page)
        var notice = ""
        if items.isEmpty { notice = ForumHTML.pageMessage(root) }
        if notice.isEmpty && page == 1 && items.isEmpty { notice = "没有找到相关帖子" }
        return SearchPage(items: items, page: page, totalPages: total, notice: notice)
    }

    // MARK: - Notifications

    func fetchNotices(_ view: NoticeView, page: Int = 1) async throws -> [NoticeItem] {
        let result = try await http.get("home.php", query: ["mod": "space", "do": "notice", "view": view.rawValue, "mobile": "2", "page": "\(page)"])
        try throwIfLoginRequired(result)
        return NoticeParser.parse(result.text, view: view)
    }

    // MARK: - Private messages (desktop template is more stable)

    func fetchPmConversations(page: Int = 1) async throws -> [PmConversation] {
        let result = try await http.get(
            "home.php",
            query: ["mod": "space", "do": "pm", "filter": "privatepm", "page": "\(page)", "mobile": "no"],
            referer: "https://bbs.binmt.cc/home.php?mod=space&do=pm",
            desktop: true
        )
        try throwIfLoginRequired(result)
        return MessageParser.parseConversations(result.text)
    }

    func fetchPmChat(uid: Int, myUid: Int) async throws -> PmChatPage {
        let result = try await http.get(
            "home.php",
            query: ["mod": "space", "do": "pm", "subop": "view", "touid": "\(uid)", "mobile": "no"],
            referer: "https://bbs.binmt.cc/home.php?mod=space&do=pm",
            desktop: true
        )
        try throwIfLoginRequired(result)
        var page = MessageParser.parseConversation(result.text, peerUid: uid, myUid: myUid)
        if page.formhash.isEmpty { page.formhash = (try? await currentFormhash()) ?? "" }
        return page
    }

    func sendPm(uid: Int, message: String, formhash: String, pmid: String = "") async throws -> String {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server("私信内容不能为空") }
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        var query: [String: String] = ["mod": "spacecp", "ac": "pm", "op": "send", "touid": "\(uid)", "pmsubmit": "yes", "inajax": "1", "mobile": "2"]
        if !pmid.isEmpty { query["pmid"] = pmid; query["daterange"] = "2" }
        let result = try await http.post(
            "home.php",
            query: query,
            form: ["formhash": hash, "touid": "\(uid)", "message": text],
            headers: ajaxHeaders,
            referer: "https://bbs.binmt.cc/home.php?mod=space&do=pm&mobile=2"
        )
        try throwIfLoginRequired(result)
        let cdata = regexGroups("<!\\[CDATA\\[(.*?)\\]\\]>", in: result.text, caseInsensitive: false)?.last ?? result.text
        let messageText = ForumHTML.extractAjaxMessage(result.text)
        let failed = cdata.contains("errorhandle") || messageText.contains("发送失败") || messageText.contains("抱歉") || messageText.contains("不能") || messageText.contains("无权") || messageText.contains("禁止") || messageText.contains("超出") || messageText.contains("太频繁") || messageText.contains("非法") || messageText.contains("未登录")
        if failed { throw APIError.server(messageText.isEmpty ? "私信发送失败，请稍后重试" : messageText) }
        return "私信已发送"
    }

    // MARK: - User space

    func fetchUserProfile(uid: Int) async throws -> UserProfile {
        let result = try await http.get("home.php", query: ["mod": "space", "uid": "\(uid)", "do": "profile", "mobile": "2"])
        if result.url.absoluteString.contains("action=login") { throw APIError.notLoggedIn("") }
        let profile = ProfileParser.parse(result.text, expectedUid: uid)
        if profile.uid == 0 && profile.username.isEmpty {
            let message = ForumHTML.pageMessage(HTMLParser.parse(result.text))
            throw APIError.server(message.isEmpty ? "无法加载用户资料" : message)
        }
        return profile
    }

    func fetchWall(uid: Int, page: Int = 1) async throws -> [CommentItem] {
        let result = try await http.get("home.php", query: ["mod": "space", "uid": "\(uid)", "do": "wall", "view": "me", "from": "space", "mobile": "2", "page": "\(page)"])
        try throwIfLoginRequired(result)
        let root = HTMLParser.parse(result.text)
        var items: [CommentItem] = []
        for dl in root.findAll("dl") where dl.attr("id").hasPrefix("comment_") {
            let author = dl.first(where: { $0.tag == "a" && $0.hasClass("top_user") })
            let text = dl.first(where: { $0.hasClass("plface") })?.multilineText() ?? ""
            let time = dl.first(where: { $0.hasClass("top_time") })?.text ?? ""
            if text.isEmpty { continue }
            items.append(CommentItem(id: dl.attr("id"), author: author?.text ?? "", uid: ForumHTML.uidFromHref(author?.attr("href") ?? ""), text: text, time: time))
        }
        return items
    }

    func postWall(uid: Int, message: String, formhash: String) async throws -> String {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server("留言内容不能为空") }
        let hash = formhash.isEmpty ? try await currentFormhash() : formhash
        let fields: [String: String] = [
            "formhash": hash,
            "referer": "home.php?mod=space&uid=\(uid)&do=wall",
            "id": "\(uid)", "idtype": "uid", "handlekey": "qcwall_\(uid)",
            "commentsubmit": "true", "quickcomment": "true", "message": text
        ]
        let result = try await http.post("home.php", query: ["mod": "spacecp", "ac": "comment", "mobile": "2"], form: fields, headers: ajaxHeaders, referer: "https://bbs.binmt.cc/home.php?mod=space&uid=\(uid)&do=wall&mobile=2")
        try throwIfLoginRequired(result)
        let message = pageNotice(result)
        if looksLikeError(message) { throw APIError.server(message) }
        return "留言成功"
    }

    func fetchUserThreads(uid: Int, page: Int = 1) async throws -> ThreadListPage {
        let result = try await http.get("home.php", query: ["mod": "space", "uid": "\(uid)", "do": "thread", "view": "me", "type": "thread", "from": "space", "mobile": "2", "page": "\(page)"])
        try throwIfLoginRequired(result)
        var pageData = ForumListParser.parseThreadListPage(result.text, page: page)
        if pageData.threads.isEmpty {
            let desktop = try await http.get("home.php", query: ["mod": "space", "uid": "\(uid)", "do": "thread", "view": "me", "type": "thread", "from": "space", "page": "\(page)", "mobile": "no"], desktop: true)
            pageData = ForumListParser.parseThreadListPage(desktop.text, page: page)
        }
        return pageData
    }

    func fetchFavorites() async throws -> [FavoriteItem] {
        let result = try await http.get("home.php", query: ["mod": "space", "do": "favorite", "view": "me", "type": "thread", "mobile": "2"])
        try throwIfLoginRequired(result)
        var items = MiscParser.parseFavorites(result.text)
        if items.isEmpty {
            let root = HTMLParser.parse(result.text)
            let threads = ForumListParser.parseThreads(root)
            items = threads.map { FavoriteItem(id: "\($0.tid)", tid: $0.tid, favid: "", title: $0.title, excerpt: $0.excerpt, forumName: $0.forumName, timeText: $0.timeText) }
        }
        if items.isEmpty {
            let desktop = try await http.get("home.php", query: ["mod": "space", "do": "favorite", "view": "me", "type": "thread", "mobile": "no"], desktop: true)
            items = MiscParser.parseFavorites(desktop.text)
            if items.isEmpty {
                let threads = ForumListParser.parseThreads(HTMLParser.parse(desktop.text))
                items = threads.map { FavoriteItem(id: "\($0.tid)", tid: $0.tid, favid: "", title: $0.title, excerpt: $0.excerpt, forumName: $0.forumName, timeText: $0.timeText) }
            }
        }
        return items
    }

    func fetchMyThreads(page: Int = 1, drafts: Bool = false) async throws -> ThreadListPage {
        var query: [String: String] = ["mod": "guide", "view": "my", "type": "thread", "page": "\(page)", "mobile": "2"]
        if drafts { query["filter"] = "save"; query["fid"] = "0" }
        let result = try await http.get("forum.php", query: query)
        try throwIfLoginRequired(result)
        var pageData = ForumListParser.parseThreadListPage(result.text, page: page)
        if pageData.threads.isEmpty && !drafts {
            let fallback = try await http.get("home.php", query: ["mod": "space", "do": "thread", "view": "me", "type": "thread", "mobile": "2", "page": "\(page)"])
            try throwIfLoginRequired(fallback)
            pageData = ForumListParser.parseThreadListPage(fallback.text, page: page)
        }
        return pageData
    }

    func searchUsers(_ keyword: String) async throws -> [UserProfile] {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        let result = try await http.get("home.php", query: ["mod": "spacecp", "ac": "search", "searchsubmit": "true", "type": "base", "username": text, "mobile": "2"])
        try throwIfLoginRequired(result)
        let items = MiscParser.parseUserSearch(result.text)
        if items.isEmpty {
            let message = pageNotice(result)
            if message.contains("登录") || message.contains("权限") || message.contains("禁止") { throw APIError.server(message) }
        }
        return items
    }

    // MARK: - Sign in

    func fetchSignState() async throws -> SignState {
        let result = try await http.get("k_misign-sign.html", query: ["mobile": "2"])
        try throwIfLoginRequired(result)
        var state = SignInParser.parseState(result.text)
        if state.formhash.isEmpty { state.formhash = (try? await currentFormhash()) ?? "" }
        return state
    }

    func signIn() async throws -> SignResult {
        let state = try await fetchSignState()
        guard !state.formhash.isEmpty else { throw APIError.server("无法获取签到凭证，请重新登录") }
        let result = try await http.get(
            "plugin.php",
            query: ["id": "k_misign:sign", "operation": "qiandao", "format": "text", "formhash": state.formhash, "mobile": "2"],
            headers: ajaxHeaders,
            referer: "https://bbs.binmt.cc/k_misign-sign.html"
        )
        try throwIfLoginRequired(result)
        var message = regexGroups("<!\\[CDATA\\[(.*?)\\]\\]>", in: result.text, caseInsensitive: false)?.last ?? result.text
        message = normalizedSpace(HTMLParser.parse(message).text)
        if message.isEmpty { message = "签到成功" }
        let already = message.contains("已签到") || message.contains("今日已签") || message.contains("已经签到")
        let failureWords = ["抱歉", "失败", "不能", "无法", "权限", "登录", "间隔", "太快", "禁止", "非法", "未定义"]
        if !already && failureWords.contains(where: { message.contains($0) }) {
            throw APIError.server(message)
        }
        var fresh = try? await fetchSignState()
        // 签到请求成功时立即把本地状态置为已签，避免签到页模板缺少“已签到”标记时按钮仍可重复点击
        if fresh == nil {
            var fallback = SignState()
            fallback.formhash = state.formhash
            fallback.signedToday = true
            fresh = fallback
        } else {
            fresh?.signedToday = true
        }
        return SignResult(alreadySigned: already, message: message, state: fresh)
    }

    // MARK: - Rankings, tags

    func fetchRankings(_ kind: RankKind) async throws -> [RankEntry] {
        var query = kind.query
        query["mod"] = "ranklist"
        query["mobile"] = "2"
        let result = try await http.get("misc.php", query: query)
        return MiscParser.parseRankings(result.text)
    }

    func fetchTags() async throws -> [TagItem] {
        let result = try await http.get("misc.php", query: ["mod": "tag", "mobile": "2"])
        return MiscParser.parseTags(result.text)
    }

    func fetchTagThreads(id: Int, page: Int = 1) async throws -> ThreadListPage {
        let result = try await http.get("misc.php", query: ["mod": "tag", "id": "\(id)", "type": "thread", "page": "\(page)", "mobile": "2"])
        return ForumListParser.parseThreadListPage(result.text, page: page)
    }

    // MARK: - Attachments

    func downloadAttachment(urlString: String, referer: String, filename: String) async throws -> URL {
        let url = ForumHTML.absolute(urlString)
        guard !url.isEmpty else { throw APIError.server("附件地址无效") }
        var result = try await http.request(url, referer: referer)
        if result.url.absoluteString.contains("action=login") || ForumHTML.isLoginRequired(result.text) { throw APIError.notLoggedIn("下载附件需要登录") }
        let isHTML: Bool = {
            let mime = result.mimeType.lowercased()
            if mime.contains("text/html") || mime.contains("application/xhtml") { return true }
            let head = result.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200).lowercased()
            return head.hasPrefix("<!doctype") || head.hasPrefix("<html") || head.hasPrefix("<?xml")
        }()
        if isHTML {
            let root = HTMLParser.parse(result.text)
            let message = ForumHTML.pageMessage(root)
            if message.contains("金币不足") || message.contains("抱歉") || message.contains("无法下载") || message.contains("请先登录") || message.contains("权限") || message.contains("不存在") || message.contains("已失效") || message.contains("购买") || message.contains("余额不足") {
                throw APIError.server(message)
            }
            let continueLink = root.first(where: { $0.tag == "a" && ($0.text.contains("点击此链接进行跳转") || ($0.attr("href").contains("mod=attachment") && $0.attr("href").contains("ck="))) })
            guard let link = continueLink else {
                throw APIError.server(message.isEmpty ? "下载失败：需要登录、权限或金币不足" : message)
            }
            let next = ForumHTML.absolute(link.attr("href"))
            result = try await http.request(next, referer: referer)
            let stillHTML: Bool = {
                let mime = result.mimeType.lowercased()
                if mime.contains("text/html") || mime.contains("application/xhtml") { return true }
                let head = result.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200).lowercased()
                return head.hasPrefix("<!doctype") || head.hasPrefix("<html")
            }()
            if stillHTML {
                let msg = ForumHTML.pageMessage(HTMLParser.parse(result.text))
                if result.url.absoluteString.contains("action=login") || ForumHTML.isLoginRequired(result.text) { throw APIError.notLoggedIn("下载附件需要登录") }
                throw APIError.server(msg.isEmpty ? "下载未完成，站点返回了网页而不是文件" : msg)
            }
        }
        guard !result.data.isEmpty else { throw APIError.server("下载到的文件为空") }
        var name = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let disposition = result.header("Content-Disposition")
        if let groups = regexGroups("filename\\*=UTF-8''([^;\\r\\n]+)", in: disposition) { name = groups[1].removingPercentEncoding ?? name }
        else if let groups = regexGroups("filename=\"?([^\";\\r\\n]+)\"?", in: disposition) { name = groups[1] }
        if name.isEmpty { name = "attachment-\(Int(Date().timeIntervalSince1970))" }
        name = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_").replacingOccurrences(of: ":", with: "_")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MTBBSDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) { try? FileManager.default.removeItem(at: target) }
        try result.data.write(to: target, options: .atomic)
        return target
    }
}
