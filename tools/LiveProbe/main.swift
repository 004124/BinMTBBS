import Foundation

let semaphore = DispatchSemaphore(value: 0)
Task {
    do {
        let portal = try await DiscuzAPI.shared.fetchHomePortal()
        print("PORTAL forums:", portal.hotForums.prefix(4).map { $0.name })
        print("PORTAL top:", portal.topThreads.prefix(2).map { $0.title })
        let feed = try await DiscuzAPI.shared.fetchHotFeed(page: 1)
        print("FEED count:", feed.threads.count)
        for item in feed.threads.prefix(3) {
            print("FEED item:", item.tid, item.title, "|", item.authorName, "|", item.forumName, "|", item.excerpt.prefix(30))
        }
        let forum = try await DiscuzAPI.shared.fetchForumThreads(fid: 2, page: 1, sort: .all)
        print("FORUM:", forum.forum?.name ?? "nil", "threads", forum.threads.count, "pinned", forum.pinned.count)
        let thread = try await DiscuzAPI.shared.fetchThread(tid: 178699, page: 1)
        print("THREAD:", thread.title, "|", thread.forumName, "|", thread.author.name, "posts", thread.posts.count)
        if let first = thread.posts.first {
            print("FIRST BLOCKS:", first.blocks.count, "TEXT:", first.blocks.prefix(2).map { "\($0)" }.joined(separator: " || ").prefix(260))
        }
    } catch {
        print("LIVE ERROR:", error.localizedDescription)
    }
    semaphore.signal()
}
semaphore.wait()
