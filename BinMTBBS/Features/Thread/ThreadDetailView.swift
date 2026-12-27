import SwiftUI
import PhotosUI
import UIKit

// MARK: - Reply target

enum ReplyTarget: Identifiable, Hashable {
    case thread
    case post(pid: Int, author: String, floor: String)

    var id: String {
        switch self {
        case .thread: return "thread"
        case .post(let pid, _, _): return "pid-\(pid)"
        }
    }

    var pid: Int? {
        if case .post(let pid, _, _) = self { return pid }
        return nil
    }

    var title: String {
        switch self {
        case .thread: return "回复主题"
        case .post(_, let author, let floor):
            let suffix = floor.isEmpty ? "" : "（\(floor)）"
            return "回复 @\(author)\(suffix)"
        }
    }
}

struct CommentTarget: Identifiable {
    let post: Post
    let replyTo: CommentItem?

    var id: String { "\(post.pid)-\(replyTo?.id ?? "floor")" }
}

// MARK: - Thread view model

@MainActor
final class ThreadViewModel: ObservableObject {
    let tid: Int
    let initialPid: Int?
    @Published var detail: ThreadDetail?
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var isRefreshing: Bool = false
    @Published var error: String?
    @Published var orderDesc: Bool = false
    @Published var scrollTargetPid: Int?

    private let api = DiscuzAPI.shared
    private var hasLoaded = false

    init(tid: Int, initialPid: Int?) {
        self.tid = tid
        self.initialPid = initialPid
    }

    var opPost: Post? {
        guard let detail = detail else { return nil }
        if let first = detail.posts.first(where: { $0.isFirst }) { return first }
        return detail.page == 1 ? detail.posts.first : nil
    }

    var replyPosts: [Post] {
        guard let detail = detail else { return [] }
        let opPid = opPost?.pid
        return detail.posts.filter { !$0.isFirst && $0.pid != opPid }
    }

    var shareURL: URL { URL(string: "https://bbs.binmt.cc/thread-\(tid)-1-1.html")! }
    var refererURL: String { "https://bbs.binmt.cc/forum.php?mod=viewthread&tid=\(tid)&mobile=2" }

    func loadInitial(force: Bool = false) async {
        if hasLoaded && !force { return }
        hasLoaded = true
        await loadFirstPage(showLoading: true)
        if let pid = initialPid, let loadedDetail = detail, !loadedDetail.posts.contains(where: { $0.pid == pid }) {
            if let target = try? await api.fetchThreadAtPost(tid: tid, pid: pid) {
                var d = loadedDetail
                let op = d.posts.first(where: { $0.isFirst })
                var merged = target.posts
                if let op = op, !merged.contains(where: { $0.pid == op.pid }) { merged.insert(op, at: 0) }
                d.posts = merged
                d.page = target.page
                d.totalPages = max(target.totalPages, d.totalPages)
                d.replyCount = max(target.replyCount, d.replyCount)
                self.detail = d
            }
        }
        if let pid = initialPid { scrollTargetPid = pid }
    }

    private func loadFirstPage(showLoading: Bool) async {
        if showLoading { isLoading = true }
        error = nil
        do {
            let fresh = try await api.fetchThread(tid: tid, page: 1, orderDesc: orderDesc)
            detail = fresh
            if fresh.posts.isEmpty { error = "主题不存在或已被删除" }
        } catch {
            if detail == nil { self.error = error.localizedDescription }
        }
        isLoading = false
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        if detail == nil {
            await loadFirstPage(showLoading: true)
        } else {
            do {
                let fresh = try await api.fetchThread(tid: tid, page: 1, orderDesc: orderDesc)
                var merged = fresh
                if let old = detail {
                    let extra = old.posts.filter { p in !fresh.posts.contains(where: { $0.pid == p.pid }) }
                    if old.page > 1 && !extra.isEmpty {
                        merged.posts.append(contentsOf: extra)
                        merged.page = old.page
                        merged.totalPages = max(fresh.totalPages, old.totalPages)
                    }
                }
                detail = merged
                error = nil
            } catch {
                appErrorMessage = error.localizedDescription
            }
        }
        isRefreshing = false
    }

    @Published var appErrorMessage: String?

    func toggleOrder() async {
        guard let detail = detail else { return }
        orderDesc.toggle()
        self.detail = nil
        isLoading = true
        error = nil
        do {
            let fresh = try await api.fetchThread(tid: tid, page: 1, orderDesc: orderDesc)
            self.detail = fresh
        } catch {
            self.orderDesc.toggle()
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    func loadMoreIfNeeded(current: Post) async {
        guard current.pid == replyPosts.last?.pid else { return }
        await loadMore()
    }

    func loadMore() async {
        guard let detail = detail, !isLoadingMore, detail.page < detail.totalPages, detail.page > 0 else { return }
        isLoadingMore = true
        let nextPage = detail.page + 1
        do {
            let next = try await api.fetchThread(tid: tid, page: nextPage, orderDesc: orderDesc)
            guard var current = self.detail else { isLoadingMore = false; return }
            var seen = Set(current.posts.map { $0.pid })
            let fresh = next.posts.filter { seen.insert($0.pid).inserted }
            if fresh.isEmpty { current.totalPages = current.page }
            current.posts.append(contentsOf: fresh)
            current.page = nextPage
            current.totalPages = max(current.totalPages, next.totalPages)
            current.replyCount = max(current.replyCount, next.replyCount)
            self.detail = current
        } catch {
            appErrorMessage = error.localizedDescription
        }
        isLoadingMore = false
    }

    /// 操作之后只刷新状态与首页楼层数据，保留已经加载的后续页。
    private func syncFirstPage(keepExtras: Bool = true) async {
        do {
            let fresh = try await api.fetchThread(tid: tid, page: 1, orderDesc: orderDesc)
            guard var current = detail else { detail = fresh; return }
            if !keepExtras {
                detail = fresh
                return
            }
            current.title = fresh.title
            current.forumName = fresh.forumName
            current.isLiked = fresh.isLiked
            current.likeCount = fresh.likeCount
            current.isFavorited = fresh.isFavorited
            current.isFollowingAuthor = fresh.isFollowingAuthor
            current.formhash = fresh.formhash
            current.replyCount = max(fresh.replyCount, current.replyCount)
            current.totalPages = max(current.totalPages, fresh.totalPages)
            for post in fresh.posts {
                if let index = current.posts.firstIndex(where: { $0.pid == post.pid }) {
                    current.posts[index] = post
                } else if post.isFirst {
                    current.posts.insert(post, at: 0)
                }
            }
            detail = current
        } catch {
            // 同步失败不覆盖本地，仅提示
        }
    }

    func toggleThreadLike() async throws -> String {
        guard var current = detail else { throw APIError.server("主题尚未加载") }
        let original = current.isLiked
        let oldCount = current.likeCount
        current.isLiked = !original
        current.likeCount = max(0, oldCount + (original ? -1 : 1))
        detail = current
        do {
            let message = try await api.toggleLikeThread(tid: tid, formhash: current.formhash, currentlyLiked: original)
            await syncFirstPage()
            return message
        } catch {
            if var rollback = detail {
                rollback.isLiked = original
                rollback.likeCount = oldCount
                detail = rollback
            }
            throw error
        }
    }

    func togglePostLike(pid: Int) async throws -> String {
        guard var current = detail, let index = current.posts.firstIndex(where: { $0.pid == pid }) else { throw APIError.server("楼层不存在") }
        let original = current.posts[index].isLiked
        let oldLikes = current.posts[index].likes
        current.posts[index].isLiked = !original
        current.posts[index].likes = max(0, oldLikes + (original ? -1 : 1))
        detail = current
        do {
            let message = try await api.toggleLikePost(tid: tid, pid: pid, formhash: current.formhash, currentlyLiked: original)
            await syncFirstPage()
            return message
        } catch {
            if var rollback = detail, let idx = rollback.posts.firstIndex(where: { $0.pid == pid }) {
                rollback.posts[idx].isLiked = original
                rollback.posts[idx].likes = oldLikes
                detail = rollback
            }
            throw error
        }
    }

    func toggleFavorite() async throws -> String {
        guard var current = detail else { throw APIError.server("主题尚未加载") }
        let original = current.isFavorited
        current.isFavorited = !original
        detail = current
        do {
            let message: String
            if original {
                message = try await api.removeFavorite(tid: tid, formhash: current.formhash)
            } else {
                message = try await api.addFavorite(tid: tid, formhash: current.formhash)
            }
            await syncFirstPage()
            return message
        } catch {
            if var rollback = detail {
                rollback.isFavorited = original
                detail = rollback
            }
            throw error
        }
    }

    func toggleFollowAuthor() async throws -> String {
        guard var current = detail, current.author.uid > 0 else { throw APIError.server("无法关注该用户") }
        let original = current.isFollowingAuthor
        current.isFollowingAuthor = !original
        detail = current
        do {
            let message = try await api.followUser(uid: current.author.uid, follow: !original, hash: current.formhash)
            await syncFirstPage()
            return message
        } catch {
            if var rollback = detail {
                rollback.isFollowingAuthor = original
                detail = rollback
            }
            throw error
        }
    }

    func afterOwnAction() async {
        await syncFirstPage()
    }
}

// MARK: - Thread detail view

struct ThreadDetailView: View {
    let tid: Int
    let initialPid: Int?
    @EnvironmentObject private var app: AppState
    @StateObject private var vm: ThreadViewModel
    @State private var replyTarget: ReplyTarget?
    @State private var commentTarget: CommentTarget?

    init(tid: Int, initialPid: Int? = nil) {
        self.tid = tid
        self.initialPid = initialPid
        _vm = StateObject(wrappedValue: ThreadViewModel(tid: tid, initialPid: initialPid))
    }

    var body: some View {
        Group {
            if vm.isLoading && vm.detail == nil {
                LoadingStateView(text: "正在加载主题…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = vm.error, vm.detail == nil {
                ErrorStateView(message: error) { Task { await vm.loadInitial(force: true) } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let detail = vm.detail {
                content(detail)
            } else {
                EmptyStateView(systemImage: "doc.text", title: "无法加载主题")
            }
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle(vm.detail?.title ?? "帖子")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: vm.shareURL, subject: Text(vm.detail?.title ?? "MT论坛")) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .task { await vm.loadInitial() }
        .sheet(item: $replyTarget) { target in
            ReplyComposerView(
                tid: vm.tid,
                fid: vm.detail?.fid ?? 0,
                formhash: vm.detail?.formhash ?? "",
                threadTitle: vm.detail?.title ?? "",
                target: target,
                onSuccess: { Task { await vm.afterOwnAction() } }
            )
            .environmentObject(app)
        }
        .sheet(item: $commentTarget) { target in
            CommentSheetView(
                tid: vm.tid,
                fid: vm.detail?.fid ?? 0,
                pid: target.post.pid,
                formhash: vm.detail?.formhash ?? "",
                author: target.post.author.name,
                floor: target.post.floor,
                replyToName: target.replyTo?.author,
                onSuccess: { Task { await vm.afterOwnAction() } }
            )
            .environmentObject(app)
        }
    }

    private func content(_ detail: ThreadDetail) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ThreadHeaderCard(detail: detail, following: detail.isFollowingAuthor) {
                        perform {
                            let message = try await vm.toggleFollowAuthor()
                            return message
                        }
                    }

                    if let op = vm.opPost {
                        PostCardView(
                            post: op,
                            detail: detail,
                            isOP: true,
                            showAuthorHeader: false,
                            onLike: { perform { try await vm.togglePostLike(pid: op.pid) } },
                            onComment: { openComment(op) },
                            onReplyComment: { comment in openComment(op, replyTo: comment) },
                            onReply: { openReply(op) }
                        )
                        .id(op.pid)
                    }

                    repliesHeader(detail)

                    ForEach(vm.replyPosts) { post in
                        PostCardView(
                            post: post,
                            detail: detail,
                            isOP: false,
                            showAuthorHeader: true,
                            onLike: { perform { try await vm.togglePostLike(pid: post.pid) } },
                            onComment: { openComment(post) },
                            onReplyComment: { comment in openComment(post, replyTo: comment) },
                            onReply: { openReply(post) }
                        )
                        .id(post.pid)
                        .onAppear {
                            if post.pid == vm.replyPosts.last?.pid {
                                Task { await vm.loadMoreIfNeeded(current: post) }
                            }
                        }
                    }

                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .refreshable { await vm.refresh() }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(detail) }
            .onChange(of: vm.scrollTargetPid) { pid in
                guard let pid = pid else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo(pid, anchor: .top)
                    }
                }
            }
            .onChange(of: vm.appErrorMessage) { message in
                if let message = message {
                    app.showToast(message, style: .error)
                    vm.appErrorMessage = nil
                }
            }
        }
    }

    private func repliesHeader(_ detail: ThreadDetail) -> some View {
        HStack(spacing: 8) {
            Text("全部评论").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.mtText)
            Text("\(detail.replyCount)").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Color.mtSecondary)
                .padding(.horizontal, 7).padding(.vertical, 2).background(Color.mtCardAlt, in: Capsule())
            Spacer()
            Button {
                Haptics.selection()
                Task { await vm.toggleOrder() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: vm.orderDesc ? "arrow.up" : "arrow.down").font(.system(size: 10, weight: .bold))
                    Text(vm.orderDesc ? "倒序" : "正序").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Color.mtAccent)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.mtAccent.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var footer: some View {
        if vm.isLoadingMore {
            HStack(spacing: 8) {
                ProgressView().tint(.mtAccent)
                Text("加载更多评论…").font(.system(size: 12)).foregroundStyle(Color.mtSecondary)
            }
            .padding(.vertical, 12)
        } else if let detail = vm.detail, detail.page < detail.totalPages {
            Button {
                Task { await vm.loadMore() }
            } label: {
                Text("加载更多评论").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtAccent)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Color.mtCard, in: Capsule())
                    .overlay(Capsule().stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)
        } else {
            Text("— 已经到底了 —").font(.system(size: 11.5)).foregroundStyle(Color.mtTertiary).padding(.vertical, 10)
        }
    }

    private func bottomBar(_ detail: ThreadDetail) -> some View {
        HStack(spacing: 8) {
            Button {
                Haptics.tap()
                guard app.requireLogin(reason: "登录后即可回复") else { return }
                replyTarget = .thread
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "square.and.pencil").font(.system(size: 14, weight: .semibold))
                    Text("写回复…").font(.system(size: 13.5)).foregroundStyle(Color.mtText.opacity(0.72))
                    Spacer()
                }
                .padding(.leading, 10)
                .frame(height: 38)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Haptics.tap()
                perform { try await vm.toggleThreadLike() }
            } label: {
                bottomIcon("hand.thumbsup" + (detail.isLiked ? ".fill" : ""), detail.likeCount, active: detail.isLiked)
            }
            .buttonStyle(.plain)

            Button {
                Haptics.tap()
                perform { try await vm.toggleFavorite() }
            } label: {
                bottomIcon(detail.isFavorited ? "star.fill" : "star", nil, active: detail.isFavorited)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .systemGlassBar()
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private func bottomIcon(_ name: String, _ count: Int?, active: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: name).font(.system(size: 16, weight: .semibold))
            if let count = count, count > 0 {
                Text("\(count)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
            }
        }
        .foregroundStyle(active ? Color.mtAccent : Color.mtSecondary)
        .frame(minWidth: 40, minHeight: 40)
        .padding(.horizontal, 4)
        .background(active ? Color.mtAccent.opacity(0.10) : Color.clear, in: Capsule())
    }

    private func openReply(_ post: Post) {
        guard app.requireLogin(reason: "登录后即可回复") else { return }
        replyTarget = .post(pid: post.pid, author: post.author.name, floor: post.floor)
    }

    private func openComment(_ post: Post, replyTo: CommentItem? = nil) {
        guard app.requireLogin(reason: "登录后即可评论") else { return }
        commentTarget = CommentTarget(post: post, replyTo: replyTo)
    }

    private func perform(_ operation: @escaping () async throws -> String) {
        Task {
            do {
                let message = try await operation()
                app.showToast(message)
                Haptics.success()
            } catch {
                if let apiError = error as? APIError, case .notLoggedIn = apiError {
                    app.openLogin(reason: "登录状态已失效，请重新登录")
                } else {
                    app.errorToast(error)
                }
            }
        }
    }
}

// MARK: - Thread header card

struct ThreadHeaderCard: View {
    let detail: ThreadDetail
    let following: Bool
    let onFollow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(detail.title)
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(Color.mtText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            HStack(spacing: 7) {
                if detail.fid > 0 {
                    NavigationLink(value: Route.forum(fid: detail.fid, name: detail.forumName)) {
                        TagChip(text: detail.forumName.isEmpty ? "版块" : detail.forumName, systemImage: "square.grid.2x2.fill", tint: .mtAccent)
                    }
                    .buttonStyle(.plain)
                }
                if detail.isDigest { TagChip(text: "精华", tint: .mtOrange) }
                if detail.isLocked { TagChip(text: "已关闭", systemImage: "lock.fill", tint: .mtSecondary) }
                Spacer()
            }

            HStack(spacing: 9) {
                NavigationLink(value: Route.user(uid: detail.author.uid)) {
                    HStack(spacing: 9) {
                        AvatarView(url: detail.author.avatar, uid: detail.author.uid, name: detail.author.name, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(detail.author.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(1)
                                LevelBadge(text: detail.author.level, compact: true)
                            }
                            Text(detail.timeText.isEmpty ? "楼主" : detail.timeText)
                                .font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                if detail.author.uid > 0 {
                    Button {
                        Haptics.tap()
                        onFollow()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: following ? "checkmark" : "plus").font(.system(size: 10, weight: .bold))
                            Text(following ? "已关注" : "关注").font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(following ? Color.mtSecondary : Color.white)
                        .padding(.horizontal, 11).padding(.vertical, 6.5)
                        .background(following ? AnyShapeStyle(Color.mtCardAlt) : AnyShapeStyle(Color.mtAccentGradient), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 16) {
                headerStat(icon: "bubble.left.fill", text: "\(detail.replyCount) 回复")
                headerStat(icon: "hand.thumbsup.fill", text: "\(detail.likeCount) 赞")
                if !detail.viewsText.isEmpty { headerStat(icon: "eye.fill", text: "\(detail.viewsText) 浏览") }
                Spacer()
            }

            if !detail.tags.isEmpty {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(detail.tags, id: \.self) { tag in
                        TagChip(text: "# \(tag)", tint: .mtPurple)
                    }
                }
            }
        }
        .cardStyle(padding: 15, radius: 20)
        .subtleShadow()
    }

    private func headerStat(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.mtAccent)
            Text(text).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.mtSecondary)
        }
    }
}

// MARK: - Post card

struct PostCardView: View {
    let post: Post
    let detail: ThreadDetail
    let isOP: Bool
    let showAuthorHeader: Bool
    let onLike: () -> Void
    let onComment: () -> Void
    let onReplyComment: (CommentItem) -> Void
    let onReply: () -> Void

    private var isThreadAuthor: Bool {
        post.author.uid > 0 && post.author.uid == detail.author.uid
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if showAuthorHeader {
                authorHeader
            } else {
                HStack(spacing: 6) {
                    TagChip(text: "楼主", systemImage: "crown.fill", tint: .mtAccent)
                    if !post.time.isEmpty {
                        Text(post.time).font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                    }
                    Spacer()
                    if let floor = nonEmptyFloor { Text(floor).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.mtSecondary) }
                }
            }

            if !post.blocks.isEmpty {
                PostContentView(blocks: post.blocks, referer: "https://bbs.binmt.cc/forum.php?mod=viewthread&tid=\(post.tid)&mobile=2")
            } else {
                Text("（该楼层没有可显示的正文）").font(.system(size: 13)).foregroundStyle(Color.mtSecondary)
            }

            if !post.comments.isEmpty {
                commentsView
            }

            DividerLine()

            HStack(spacing: 8) {
                Button {
                    Haptics.tap()
                    onLike()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: post.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup").font(.system(size: 12, weight: .semibold))
                        Text(post.likes > 0 ? "\(post.likes)" : "赞").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    }
                    .foregroundStyle(post.isLiked ? Color.mtAccent : Color.mtSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(post.isLiked ? Color.mtAccent.opacity(0.11) : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.tap()
                    onComment()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.bubble").font(.system(size: 12, weight: .semibold))
                        Text(post.comments.isEmpty ? "评论" : "评论 \(post.comments.count)").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.mtSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.tap()
                    onReply()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrowshape.turn.up.left").font(.system(size: 12, weight: .semibold))
                        Text("回复").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.mtSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                }
                .buttonStyle(.plain)

                Spacer()
                if !post.location.isEmpty {
                    Text(post.location).font(.system(size: 11)).foregroundStyle(Color.mtTertiary).lineLimit(1)
                }
            }
        }
        .cardStyle(padding: 14, radius: 18)
    }

    private var nonEmptyFloor: String? {
        let value = post.floor.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty || value == "楼主" { return nil }
        return value
    }

    private var authorHeader: some View {
        HStack(alignment: .center, spacing: 9) {
            NavigationLink(value: Route.user(uid: post.author.uid)) {
                AvatarView(url: post.author.avatar, uid: post.author.uid, name: post.author.name, size: 38)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    NavigationLink(value: Route.user(uid: post.author.uid)) {
                        Text(post.author.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.mtText)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    LevelBadge(text: post.author.level, compact: true)
                    if isThreadAuthor { TagChip(text: "楼主", tint: .mtAccent) }
                    if post.isPinned { TagChip(text: "置顶", tint: .mtRed) }
                }
                HStack(spacing: 5) {
                    if !post.time.isEmpty { Text(post.time).font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary).lineLimit(1) }
                    if !post.location.isEmpty {
                        Text("·").foregroundStyle(Color.mtTertiary)
                        Text(post.location).font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 4)
            if let floor = nonEmptyFloor {
                Text(floor)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.mtSecondary)
                    .padding(.horizontal, 8).padding(.vertical, 3.5)
                    .background(Color.mtCardAlt, in: Capsule())
            }
        }
    }

    private var commentsView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "text.bubble.fill").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.mtAccent)
                Text("评论 \(post.comments.count)").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color.mtSecondary)
                Spacer()
                if post.comments.count > 0 {
                    Text("点击评论可回复").font(.system(size: 10.5)).foregroundStyle(Color.mtTertiary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(post.comments) { comment in
                    let combined: Text = {
                        var author = Text(comment.author.isEmpty ? "坛友" : comment.author + "：")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.mtAccent)
                        if !comment.time.isEmpty {
                            author = author + Text(" \(comment.time) ").font(.system(size: 10.5)).foregroundColor(.mtTertiary)
                        }
                        return author + Text(comment.text).font(.system(size: 12.5)).foregroundColor(.mtText)
                    }()
                    Button {
                        Haptics.tap()
                        onReplyComment(comment)
                    } label: {
                        HStack(alignment: .top, spacing: 6) {
                            combined
                                .lineSpacing(2.5)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrowshape.turn.up.left")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.mtTertiary)
                                .padding(.top, 2)
                        }
                        .padding(.horizontal, 9).padding(.vertical, 7)
                        .background(Color.mtCardAlt.opacity(0.75), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .background(Color.mtCardAlt.opacity(0.45), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

// MARK: - Reply composer

struct DraftImage: Identifiable {
    let id = UUID()
    let data: Data
    let preview: UIImage
}

struct ReplyComposerView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let tid: Int
    let fid: Int
    let formhash: String
    let threadTitle: String
    let target: ReplyTarget
    let onSuccess: () -> Void

    @State private var text: String = ""
    @State private var images: [DraftImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var useSignature = true
    @State private var context = ReplyContext()
    @State private var isSending = false
    @State private var progressText = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    targetHeader
                    ZStack(alignment: .topLeading) {
                        if text.isEmpty {
                            Text(target.pid == nil ? "说说你的看法…（支持 BBCode）" : "回复 @\(targetAuthor)…")
                                .font(.system(size: 14.5))
                                .foregroundStyle(Color.mtTertiary)
                                .padding(.top, 10).padding(.leading, 5)
                        }
                        TextEditor(text: $text)
                            .font(.system(size: 15))
                            .lineSpacing(4)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 190)
                    }
                    .padding(8)
                    .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

                    if !images.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(images) { draft in
                                    ZStack(alignment: .topTrailing) {
                                        Image(uiImage: draft.preview)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 84, height: 84)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        Button {
                                            images.removeAll { $0.id == draft.id }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 19))
                                                .foregroundStyle(.white, Color.black.opacity(0.62))
                                        }
                                        .buttonStyle(.plain)
                                        .offset(x: 4, y: -4)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                    }

                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickerItems, maxSelectionCount: 4, matching: .images) {
                            Label("添加图片", systemImage: "photo.on.rectangle.angled")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.mtAccent)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.mtAccent.opacity(0.11), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .onChange(of: pickerItems) { items in loadPickerItems(items) }

                        Toggle(isOn: $useSignature) {
                            Text("使用签名").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.mtSecondary)
                        }
                        .toggleStyle(SwitchToggleStyle(tint: .mtAccent))
                        .fixedSize()
                    }

                    if let errorMessage = errorMessage {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12.5)).foregroundStyle(Color.mtRed)
                            Text(errorMessage).font(.system(size: 12.5)).foregroundStyle(Color.mtRed).lineSpacing(2)
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.mtRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    Text("图片会上传到论坛图床并自动插入正文；回复内容由服务器审核规则处理。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.mtTertiary)
                        .lineSpacing(2)
                }
                .padding(16)
            }
            .background(Color.mtBackground.ignoresSafeArea())
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }.disabled(isSending)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isSending {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small).tint(.mtAccent)
                            Text(progressText.isEmpty ? "发送中…" : progressText).font(.system(size: 12)).foregroundStyle(Color.mtSecondary)
                        }
                    } else {
                        Button {
                            Task { await send() }
                        } label: {
                            Text("发送").font(.system(size: 14.5, weight: .semibold))
                        }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .task { await loadContext() }
            .interactiveDismissDisabled(isSending)
        }
    }

    private var targetAuthor: String {
        if case .post(_, let author, _) = target { return author }
        return ""
    }

    private var targetHeader: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: target.pid == nil ? "text.bubble.fill" : "arrowshape.turn.up.left.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.mtAccent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(target.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(2)
                if !threadTitle.isEmpty {
                    Text(threadTitle).font(.system(size: 12)).foregroundStyle(Color.mtSecondary).lineLimit(2)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }

    private func loadContext() async {
        guard let pid = target.pid, pid > 0 else { return }
        if let value = try? await app.api.fetchReplyContext(tid: tid, fid: fid, pid: pid) {
            context = value
        }
    }

    private func loadPickerItems(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        pickerItems = []
        Task {
            var loaded: [DraftImage] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    loaded.append(DraftImage(data: data, preview: image))
                }
            }
            await MainActor.run {
                let capacity = max(0, 6 - images.count)
                images.append(contentsOf: loaded.prefix(capacity))
            }
        }
    }

    @MainActor
    private func send() async {
        guard !isSending else { return }
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty || !images.isEmpty else { return }
        isSending = true
        errorMessage = nil
        var fullMessage = raw
        do {
            for (index, draft) in images.enumerated() {
                progressText = "上传图片 \(index + 1)/\(images.count)"
                let uploaded = try await ImageHostClient.shared.upload(imageData: draft.data)
                if !fullMessage.isEmpty { fullMessage += "\n" }
                fullMessage += uploaded.bbcode
            }
            progressText = "发送中…"
            let result = try await app.api.reply(
                tid: tid, fid: fid, formhash: formhash, message: fullMessage,
                replyToPid: target.pid, context: context, useSignature: useSignature
            )
            Haptics.success()
            app.showToast(result)
            onSuccess()
            dismiss()
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                errorMessage = "登录状态已失效，请关闭后重新登录再发送"
            } else {
                errorMessage = error.localizedDescription
            }
        }
        isSending = false
    }
}

// MARK: - Comment sheet

struct CommentSheetView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let tid: Int
    let fid: Int
    let pid: Int
    let formhash: String
    let author: String
    let floor: String
    let replyToName: String?
    let onSuccess: () -> Void

    @State private var text: String
    @State private var isSending = false
    @State private var errorMessage: String?

    init(tid: Int, fid: Int = 0, pid: Int, formhash: String, author: String, floor: String, replyToName: String? = nil, onSuccess: @escaping () -> Void) {
        self.tid = tid
        self.fid = fid
        self.pid = pid
        self.formhash = formhash
        self.author = author
        self.floor = floor
        self.replyToName = replyToName
        self.onSuccess = onSuccess
        _text = State(initialValue: replyToName.map { "回复 @\($0)：" } ?? "")
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: replyToName == nil ? "text.bubble.fill" : "arrowshape.turn.up.left.fill").foregroundStyle(Color.mtAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        if let replyToName = replyToName {
                            Text("回复 @\(replyToName) 的评论")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.mtText)
                                .lineLimit(2)
                            Text("评论对象：@\(author)\(floor.isEmpty ? "" : "（\(floor)）")")
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color.mtSecondary)
                                .lineLimit(1)
                        } else {
                            Text("评论 @\(author)\(floor.isEmpty ? "" : "（\(floor)）")")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.mtText)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(replyToName == nil ? "写几句评论…" : "写几句回复…").font(.system(size: 14.5)).foregroundStyle(Color.mtTertiary).padding(.top, 10).padding(.leading, 5)
                    }
                    TextEditor(text: $text)
                        .font(.system(size: 15))
                        .lineSpacing(4)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 160)
                }
                .padding(8)
                .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

                if let errorMessage = errorMessage {
                    Text(errorMessage).font(.system(size: 12.5)).foregroundStyle(Color.mtRed)
                        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.mtRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Spacer()
            }
            .padding(16)
            .background(Color.mtBackground.ignoresSafeArea())
            .navigationTitle(replyToName == nil ? "评论" : "回复评论")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }.disabled(isSending)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isSending {
                        ProgressView().controlSize(.small).tint(.mtAccent)
                    } else {
                        Button("发送") { Task { await submit() } }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .interactiveDismissDisabled(isSending)
        }
        .presentationDetents([.medium, .large])
    }

    @MainActor
    private func submit() async {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !isSending else { return }
        isSending = true
        errorMessage = nil
        do {
            let message = try await app.api.addComment(
                tid: tid, pid: pid, fid: fid,
                replyToName: replyToName ?? "",
                message: value, formhash: formhash
            )
            Haptics.success()
            app.showToast(message)
            onSuccess()
            dismiss()
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                errorMessage = "登录状态已失效，请关闭后重新登录"
            } else {
                errorMessage = error.localizedDescription
            }
        }
        isSending = false
    }
}
