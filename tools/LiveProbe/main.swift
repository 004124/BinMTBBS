import Foundation

let semaphore = DispatchSemaphore(value: 0)
Task {
    // 1) 冷启动直接取热帖：内部会先预热门户建立会话，再取 Comiis 热帖 AJAX
    do {
        let feed = try await DiscuzAPI.shared.fetchHotFeed(page: 1)
        print("FRESH HOT FEED:", feed.threads.count, "|", feed.threads.first?.title ?? "", "|", feed.threads.first?.forumName ?? "")
        let portal = try await DiscuzAPI.shared.fetchHomePortal()
        print("PORTAL:", portal.hotForums.count, "forums,", portal.topThreads.count, "top threads")
        let feed2 = try await DiscuzAPI.shared.fetchHotFeed(page: 1)
        print("AFTER PORTAL FEED:", feed2.threads.count)
    } catch {
        print("FEED ERROR:", error.localizedDescription)
    }
    // 2) 游客提交点评：应走到登录校验（notLoggedIn）或业务提示，而不是 "站点安全校验未通过（HTTP 200）"
    do {
        let detail = try await DiscuzAPI.shared.fetchThread(tid: 178699, page: 1)
        let pid = detail.posts.first?.pid ?? 12329222
        print("THREAD:", detail.title, "posts", detail.posts.count, "formhash", detail.formhash)
        let result = try await DiscuzAPI.shared.addComment(tid: 178699, pid: pid, message: "probe", formhash: detail.formhash)
        print("COMMENT guest unexpected success:", result)
    } catch {
        print("COMMENT guest error:", error.localizedDescription)
    }
    semaphore.signal()
}
semaphore.wait()
