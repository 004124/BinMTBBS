import Foundation

var failures = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if condition() {
        print("PASS  \(message)")
    } else {
        failures += 1
        print("FAIL  \(message)")
    }
}
func fixture(_ name: String) -> String {
    let path = "Fixtures/\(name)"
    guard let data = FileManager.default.contents(atPath: path), let text = String(data: data, encoding: .utf8) else {
        print("FAIL  missing fixture \(name)")
        failures += 1
        return ""
    }
    return text
}

// 1. ACW 离线求解
let acw = AcwSolver.solve(html: "var arg1='869FFF0AC850365D4EE2426F8AD32F565DB5E29B';")
check(acw == "6b2f4ae28c60dd2085e09f795469060f6813dd70", "ACW 求解结果与浏览器执行一致")

// 2. 首页 portal
let portal = ForumListParser.parseHomePortal(fixture("home_hot.html"))
check(portal.hotForums.count >= 8, "首页热版推荐数量 \(portal.hotForums.count)")
check(portal.topThreads.count == 10, "首页热帖排行 10 条 (实际 \(portal.topThreads.count))")
check(portal.ticker.count == 5, "首页新帖滚动 5 条 (实际 \(portal.ticker.count))")

// 3. 首页热帖 AJAX 列表
let hotPage = ForumListParser.parseThreadListPage(fixture("hot_ajax.xml"), page: 1)
check(hotPage.threads.count == 15, "热帖第一页 15 条 (实际 \(hotPage.threads.count))")
if let first = hotPage.threads.first {
    check(first.tid == 179036, "热帖 tid=179036 (实际 \(first.tid))")
    check(first.authorName == "G∞G", "热帖作者 G∞G (实际 \(first.authorName))")
    check(first.forumName == "休闲灌水", "热帖来源 休闲灌水 (实际 \(first.forumName))")
    check(first.views == 22, "热帖阅读 22 (实际 \(first.views))")
    check(first.replies == 1, "热帖评论 1 (实际 \(first.replies))")
    check(first.images.count == 3, "热帖缩略图 3 张 (实际 \(first.images.count))")
    check(first.title == "Tibo发红包了gpt今天重置了", "热帖标题 (实际 \(first.title))")
}

// 4. 版块列表页
let forumPage = ForumListParser.parseThreadListPage(fixture("forum_display.html"), page: 1, defaultForumId: 2)
check(forumPage.threads.count == 10, "版块第一页 10 条 (实际 \(forumPage.threads.count))")
check(forumPage.pinned.count == 4, "版块置顶 4 条 (实际 \(forumPage.pinned.count))")
check(forumPage.totalPages == 16, "版块总页数 16 (实际 \(forumPage.totalPages))")
check(forumPage.forum?.name == "版本发布", "版块标题 版本发布 (实际 \(forumPage.forum?.name ?? "nil"))")
check(forumPage.forumDescription.contains("592479528"), "版块简介")
if let first = forumPage.threads.first {
    check(first.title == "MT管理器2.26.13正式版", "版块首帖标题 (实际 \(first.title))")
    check(first.likes == 18, "版块首帖赞 18 (实际 \(first.likes))")
    check(first.replies == 40, "版块首帖回复 40 (实际 \(first.replies))")
    check(first.views == 1868, "版块首帖查看 1868 (实际 \(first.views))")
    check(first.authorName == "Bin", "版块首帖作者 Bin (实际 \(first.authorName))")
    check(first.isHot, "版块首帖带热度标记")
    check(first.level.contains("Lv.9"), "作者等级 Lv.9 (实际 \(first.level))")
}

// 5. 版块分组
let groups = ForumListParser.parseForumGroups(fixture("forum_list.html"))
check(groups.groups.count == 3, "版块分组 3 个 (实际 \(groups.groups.count))")
check(groups.groups.flatMap { $0.forums }.count == 12, "版块总数 12 (实际 \(groups.groups.flatMap { $0.forums }.count))")
check(groups.stats.count == 4, "站点统计 4 项 (实际 \(groups.stats.count))")

// 6. 帖子详情
let thread = ThreadParser.parseThreadDetail(fixture("thread_178699.html"), requestedTid: 178699, page: 1)
check(thread.title == "Yjpatch2.1.0", "帖子标题 (实际 \(thread.title))")
check(thread.forumName == "逆向交流", "帖子版块 (实际 \(thread.forumName))")
check(thread.fid == 41, "帖子 fid=41 (实际 \(thread.fid))")
check(thread.totalPages == 22, "帖子总页数 22 (实际 \(thread.totalPages))")
check(thread.replyCount == 319, "全部评论 319 (实际 \(thread.replyCount))")
check(thread.likeCount == 17, "点赞 17 (实际 \(thread.likeCount))")
check(thread.author.uid == 145345 && thread.author.name == "岩浆怕", "楼主 岩浆怕 uid 145345")
check(thread.posts.count == 15, "第一页楼层数 15 (实际 \(thread.posts.count))")
check(thread.posts.first?.isFirst == true, "第一楼标记为楼主")
check(thread.formhash == "7fdce7b3", "formhash (实际 \(thread.formhash))")
if let first = thread.posts.first {
    let notices = first.blocks.filter { if case .notice = $0 { return true } else { return false } }
    check(!notices.isEmpty, "隐藏回复内容提示块")
    let texts = first.blocks.compactMap { block -> String? in
        if case .paragraph(let runs) = block { return runs.map { $0.text }.joined() }
        return nil
    }.joined()
    check(texts.contains("YJpatch2.1.0更新日志"), "正文文本")
}

// 7. 富文本页面：表格 / 代码 / 引用
let rich = ThreadParser.parseThreadDetail(fixture("thread_rich.html"), requestedTid: 156696, page: 1)
check(rich.posts.count > 0, "富文本主题解析楼层 \(rich.posts.count)")
if let first = rich.posts.first {
    var tableCount = 0
    for block in first.blocks { if case .table = block { tableCount += 1 } }
    check(tableCount >= 2, "富文本主题至少 2 张表格 (实际 \(tableCount))")
}
let album = ThreadParser.parseThreadDetail(fixture("thread_album.html"), requestedTid: 177269, page: 1)
check(album.posts.count >= 1, "相册主题（游客受限样本）可正常解析")
let galleryFragment = """
<div class="comiis_messages"><div class="comiis_a comiis_message_table">正文…</div>
<ul class="comiis_img_list cl">
<li><img src="https://cdn.binmt.cc/template/comiis_app/pic/none.png" comiis_loadimages="https://oos.binmt.cc/a.jpg" class="comiis_loadimages" /></li>
<li><img src="https://cdn.binmt.cc/template/comiis_app/pic/none.png" comiis_loadimages="https://oos.binmt.cc/b.jpg" class="comiis_loadimages" /></li>
<li><img src="https://cdn.binmt.cc/template/comiis_app/pic/none.png" comiis_loadimages="https://oos.binmt.cc/c.jpg" class="comiis_loadimages" /></li>
<li><img src="https://cdn.binmt.cc/template/comiis_app/pic/none.png" comiis_loadimages="https://oos.binmt.cc/d.jpg" class="comiis_loadimages" /></li>
</ul></div>
"""
let galleryBlocks = ContentParser.parseFragment(galleryFragment)
var galleryImages: [ImageItem] = []
for block in galleryBlocks { if case .image(let items) = block { galleryImages.append(contentsOf: items) } }
check(galleryImages.count == 4, "相册图片列表解析 4 张 (实际 \(galleryImages.count))")

// 8. 个人资料
let profile = ProfileParser.parse(fixture("profile_145345.html"), expectedUid: 145345)
check(profile.uid == 145345, "资料 uid")
check(profile.username == "岩浆怕", "资料昵称 (实际 \(profile.username))")
check(profile.level.contains("Lv.5"), "资料等级 (实际 \(profile.level))")
check(profile.groupTitle == "大学生", "资料用户组 (实际 \(profile.groupTitle))")
check(profile.popularity == 3566, "人气 3566 (实际 \(profile.popularity))")
check(profile.followingCount == 47, "关注 47 (实际 \(profile.followingCount ?? -1))")
check(profile.followerCount == 330, "粉丝 330 (实际 \(profile.followerCount ?? -1))")
check(profile.posts == 147, "帖子 147 (实际 \(profile.posts ?? -1))")
check(profile.replies == 910, "回复 910 (实际 \(profile.replies ?? -1))")
check(profile.friends == 22, "好友 22 (实际 \(profile.friends ?? -1))")
check(profile.credits == "4889", "积分 4889 (实际 \(profile.credits))")
check(profile.coins == "1192", "金币 1192 (实际 \(profile.coins))")
check(profile.prestige == "110", "信誉 110 (实际 \(profile.prestige))")
check(profile.goodRating == "49", "好评 49 (实际 \(profile.goodRating))")
check(profile.regTime == "2024-10-6 06:43", "注册时间 (实际 \(profile.regTime))")
check(profile.gender == "男", "性别 (实际 \(profile.gender))")
check(profile.onlineHours.contains("583"), "在线时间 (实际 \(profile.onlineHours))")

// 9. 登录 / 注册表单
let loginForm = AuthFormParser.parseLoginForm(fixture("login.html"))
check(loginForm?.action.contains("loginsubmit") == true, "登录表单 action")
check(loginForm?.hiddenFields["formhash"] == "7fdce7b3", "登录表单 formhash")
let registerForm = AuthFormParser.parseRegisterForm(fixture("register.html"))
check(registerForm?.action.contains("register213") == true, "注册表单 action")
check(registerForm?.fields.contains(where: { $0.kind == "username" }) == true, "注册用户名字段")
check(registerForm?.fields.contains(where: { $0.kind == "password2" }) == true, "注册确认密码字段")
check(registerForm?.fields.contains(where: { $0.kind == "email" }) == true, "注册邮箱字段")
check(registerForm?.fields.contains(where: { $0.kind == "invite" }) == true, "注册邀请码字段")

// 10. 排行榜 / 标签
let ranks = MiscParser.parseRankings(fixture("rank.html"))
check(ranks.count >= 20, "排行榜 >= 20 (实际 \(ranks.count))")
check(ranks.first?.name == "Bin" && ranks.first?.uid == 2, "榜首 Bin uid=2")
check(ranks.first?.valueText.contains("85055") == true, "榜首积分 85055")
let tags = MiscParser.parseTags(fixture("tags.html"))
check(tags.count > 50, "标签数量 > 50 (实际 \(tags.count))")
check(tags.first?.name == "AI" && tags.first?.id == 418, "首个标签 AI id=418")

// 11. 留言
let wallRoot = HTMLParser.parse(fixture("wall.html"))
let wallRows = wallRoot.findAll("dl").filter { $0.attr("id").hasPrefix("comment_") }
check(wallRows.count == 12, "留言 12 条 (实际 \(wallRows.count))")
if let first = wallRows.first {
    check(first.first(where: { $0.hasClass("top_user") })?.text == "1061662726", "留言作者")
    check(first.first(where: { $0.hasClass("plface") })?.text.contains("大佬还得更新") == true, "留言正文")
}

// 12. 私信解析（桌面模板 fixture）
let pmListHTML = """
<dl id="pmlist_0" class="cl">
  <dd class="avt"><a href="space-uid-119603.html"><img src="uc_server/avatar.php?uid=119603"></a></dd>
  <dd class="ptm">
    <a href="space-uid-119603.html" class="xg1">大佬</a>
    <span class="xg1">2026-7-25 18:33</span><br>
    <a href="home.php?mod=space&amp;do=pm&amp;subop=view&amp;touid=119603">大佬ai弄好了么</a>
  </dd>
</dl>
<dl id="pmlist_1" class="cl">
  <dd class="avt"><a href="home.php?mod=space&amp;uid=109717"><img src="uc_server/avatar.php?uid=109717"></a></dd>
  <dd class="ptm">
    <a href="home.php?mod=space&amp;uid=109717" class="xg1">老王</a>
    <span class="xg1">2025-5-24 22:33</span><br>
    <a href="home.php?mod=space&amp;do=pm&amp;subop=view&amp;touid=109717">轻云听书最新版</a>
  </dd>
</dl>
"""
let conversations = MessageParser.parseConversations(pmListHTML)
check(conversations.count == 2, "私信会话 2 条 (实际 \(conversations.count))")
check(conversations.first?.uid == 119603 && conversations.first?.name == "大佬", "私信会话 1 昵称")
check(conversations.first?.preview == "大佬ai弄好了么", "私信会话 1 摘要 (实际 \(conversations.first?.preview ?? ""))")
check(conversations.first?.time == "2026-7-25 18:33", "私信会话 1 时间")
check(conversations.last?.name == "老王", "私信会话 2 昵称")

let pmChatHTML = """
<dl id="pmlist_101" class="bbda cl">
  <dd class="y mtm pm_o"><a href="javascript:;" id="pm_o_101" class="o">菜单</a></dd>
  <dd class="m avt"><a href="home.php?mod=space&amp;uid=2002"><img src="uc_server/avatar.php?uid=2002"></a></dd>
  <dd class="ptm">
    <a href="home.php?mod=space&amp;uid=2002" class="xw1">李四</a> &nbsp; <br />
    你好<b>加粗</b><img src="https://bbs.binmt.cc/static/image/smiley/qq/qq001.gif" border="0" alt="" /><a href="https://bbs.binmt.cc/thread-1-1-1.html">看这个帖子</a><br />
    <span class="xg1">2026-11-01 10:15</span>
  </dd>
</dl>
<dl id="pmlist_102" class="bbda cl">
  <dd class="m avt"><a href="home.php?mod=space&amp;uid=1"><img src="uc_server/avatar.php?uid=1"></a></dd>
  <dd class="ptm">
    <span class="xi2 xw1">您</span> &nbsp; <br />
    在的<br />
    <span class="xg1">2026-11-01 10:16</span>
  </dd>
</dl>
"""
let chat = MessageParser.parseConversation(pmChatHTML, peerUid: 2002, myUid: 1)
check(chat.messages.count == 2, "私信正文 2 条 (实际 \(chat.messages.count))")
check(chat.peerName == "李四", "私信对方昵称 李四 (实际 \(chat.peerName))")
check(chat.messages.first?.isMine == false, "第一条是对方消息")
check(chat.messages.last?.isMine == true, "第二条是自己消息")
check(chat.messages.first?.text.contains("你好加粗") == true, "私信正文文本 (实际 \(chat.messages.first?.text ?? ""))")
check(chat.messages.first?.text.contains("2026") == false, "私信正文不含时间")
check(chat.messages.first?.html.contains("<b>加粗</b>") == true, "私信 HTML 保留加粗")
check(chat.messages.first?.html.contains("smiley/qq/qq001.gif") == true, "私信 HTML 保留表情")
check(chat.messages.first?.html.contains("xg1") == false, "私信 HTML 不含时间样式")
check(chat.messages.last?.text == "在的", "自己的私信文本 (实际 \(chat.messages.last?.text ?? ""))")

// 13. 提醒解析
let desktopNoticeHTML = """
<div class="nts">
  <dl class="cl">
    <dt class="avt"><a href="home.php?mod=space&amp;uid=1001"><img src="uc_server/avatar.php?uid=1001"></a></dt>
    <dd class="ntc_body">
      <a href="home.php?mod=space&amp;uid=1001">张三</a> 回复了您的帖子
      <a href="forum.php?mod=redirect&amp;goto=findpost&amp;ptid=8888&amp;pid=77777">关于 MT 管理器的问题</a>
      <a href="forum.php?mod=redirect&amp;goto=findpost&amp;ptid=8888&amp;pid=77777">查看</a>
    </dd>
    <dd class="ntc_time xg1">2026-10-29 09:00</dd>
  </dl>
  <dl class="cl">
    <dd class="ntc_body">
      <a href="home.php?mod=space&amp;uid=2002">李四</a> 关注了您
      <a href="home.php?mod=space&amp;uid=2002">查看</a>
    </dd>
    <dd class="ntc_time xg1">2026-10-29 08:30</dd>
  </dl>
  <dl class="cl">
    <dd class="ntc_body">您的账号已通过审核</dd>
    <dd class="ntc_time xg1">2026-10-29 08:00</dd>
  </dl>
</div>
"""
let notices = NoticeParser.parse(desktopNoticeHTML, view: .interactive)
check(notices.count == 3, "提醒 3 条 (实际 \(notices.count))")
if notices.count == 3 {
    if case .thread(let tid, let pid) = notices[0].target {
        check(tid == 8888 && pid == 77777, "回复提醒定位 tid/pid")
    } else { check(false, "回复提醒目标类型") }
    if case .user(let uid) = notices[1].target { check(uid == 2002, "关注提醒 uid") } else { check(false, "关注提醒目标类型") }
    check(!notices[0].title.contains("查看"), "提醒标题去掉查看")
    check(notices[2].title == "您的账号已通过审核", "系统提醒标题")
}

// 14. 签到状态解析：未签到时不能因为没有按钮就默认“已签到”
let unsignedSignHTML = """
<div class="comiis_k_misign"><div class="comiis_btnbox"><button id="signresult">立即签到</button></div></div>
"""
let unsignedSign = SignInParser.parseState(unsignedSignHTML)
check(!unsignedSign.signedToday, "签到页“立即签到”按钮解析为未签到")
let signedSignHTML = """
<div class="comiis_k_misign"><div class="comiis_btnbox"><button id="signresult">今日已签到</button></div></div>
"""
let signedSign = SignInParser.parseState(signedSignHTML)
check(signedSign.signedToday, "签到页“今日已签到”按钮解析为已签到")
let noButtonSignHTML = """
<div class="comiis_k_misign"><div class="comiis_qdinfo"><ul><li><span class="comiis_tm">今日排名</span> 12</li></ul></div></div>
"""
let noButtonSign = SignInParser.parseState(noButtonSignHTML)
check(!noButtonSign.signedToday, "签到页缺少按钮且无已签文案时默认未签到")

print("\nRESULT failures=\(failures)")
exit(failures == 0 ? 0 : 1)
