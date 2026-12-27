import SwiftUI

// MARK: - Feed cache

enum FeedCache {
    private static let directoryName = "MTBBSCache"

    private static var directory: URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent(directoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        guard let directory = directory else { return }
        let url = directory.appendingPathComponent(key + ".json")
        if let data = try? JSONEncoder().encode(value) { try? data.write(to: url, options: .atomic) }
    }

    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let directory = directory else { return nil }
        let url = directory.appendingPathComponent(key + ".json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func clear() {
        guard let directory = directory else { return }
        try? FileManager.default.removeItem(at: directory)
    }
}

// MARK: - Home view model

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var portal = HomePortal()
    @Published var tab: HomeFeedTab = .hot
    @Published var threads: [ThreadSummary] = []
    @Published var isLoading: Bool = false
    @Published var isRefreshing: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var error: String?
    @Published var page: Int = 1
    @Published var totalPages: Int = 1
    @Published var hasLoaded: Bool = false

    private var cache: [HomeFeedTab: (threads: [ThreadSummary], page: Int, total: Int)] = [:]
    private var loadTask: Task<Void, Never>?
    private let api = DiscuzAPI.shared

    init() {
        if let cachedPortal = FeedCache.load(HomePortal.self, key: "portal") { portal = cachedPortal }
        for tab in HomeFeedTab.allCases {
            if let cached = FeedCache.load([ThreadSummary].self, key: "feed-\(tab.rawValue)"), !cached.isEmpty {
                cache[tab] = (cached, 1, 1)
            }
        }
        if let cached = cache[.hot] {
            threads = cached.threads
            page = 1
        }
    }

    func initialLoad() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        if !threads.isEmpty || !portal.topThreads.isEmpty {
            // 先展示磁盘缓存，再静默刷新
            await refresh(showLoading: false)
        } else {
            await refresh(showLoading: true)
        }
    }

    func switchTab(_ newTab: HomeFeedTab) async {
        guard tab != newTab else { return }
        tab = newTab
        error = nil
        if let cached = cache[newTab] {
            threads = cached.threads
            page = cached.page
            totalPages = cached.total
            if cached.threads.isEmpty || cached.total <= 1 {
                await loadFirstPage(for: newTab, showLoading: false)
            }
        } else {
            threads = []
            page = 1
            totalPages = 1
            await loadFirstPage(for: newTab, showLoading: true)
        }
    }

    private func fetchPage(tab: HomeFeedTab, page: Int) async throws -> ThreadListPage {
        switch tab {
        case .hot: return try await api.fetchHotFeed(page: page)
        case .newest, .digest: return try await api.fetchGuideFeed(tab, page: page)
        }
    }

    private func loadFirstPage(for target: HomeFeedTab, showLoading: Bool) async {
        let token = UUID()
        loadTask?.cancel()
        let task = Task { [weak self] in
            guard let self = self else { return }
            if showLoading && self.threads.isEmpty { self.isLoading = true }
            do {
                let result = try await self.fetchPage(tab: target, page: 1)
                guard !Task.isCancelled else { return }
                if self.tab == target {
                    self.threads = result.threads
                    self.page = result.page
                    self.totalPages = result.totalPages
                    self.error = nil
                }
                self.cache[target] = (result.threads, result.page, result.totalPages)
                FeedCache.save(result.threads, key: "feed-\(target.rawValue)")
            } catch {
                if !Task.isCancelled, self.tab == target, self.threads.isEmpty {
                    self.error = error.localizedDescription
                }
            }
            if self.tab == target { self.isLoading = false }
        }
        loadTask = task
        _ = token
        await task.value
    }

    func refresh(showLoading: Bool = true) async {
        if showLoading && threads.isEmpty { isLoading = true }
        isRefreshing = true
        error = nil
        // 先请求首页门户建立会话（saltkey/sid + WAF Cookie），再请求热帖 AJAX。
        // 之前两者并发，冷启动时热帖插件可能因尚无会话返回空列表，需要手动刷新一次才出现帖子。
        await refreshPortal()
        await loadFirstPage(for: tab, showLoading: showLoading)
        if threads.isEmpty && !Task.isCancelled {
            // 弱网 / 会话刚建立时自动再试一次，避免首屏停在空状态
            error = nil
            await loadFirstPage(for: tab, showLoading: false)
        }
        isLoading = false
        isRefreshing = false
    }

    private func refreshPortal() async {
        do {
            let value = try await api.fetchHomePortal()
            if !value.topThreads.isEmpty || !value.hotForums.isEmpty {
                portal = value
                FeedCache.save(value, key: "portal")
            }
        } catch {
            // 门户模块失败不影响帖子流
        }
    }

    func loadMoreIfNeeded(current: ThreadSummary) async {
        guard current.tid == threads.last?.tid else { return }
        await loadMore()
    }

    func loadMore() async {
        guard !isLoadingMore, !isLoading, page < totalPages else { return }
        isLoadingMore = true
        let target = tab
        let nextPage = page + 1
        do {
            let result = try await fetchPage(tab: target, page: nextPage)
            guard tab == target else { isLoadingMore = false; return }
            if result.threads.isEmpty {
                totalPages = page
            } else {
                var seen = Set(threads.map { $0.tid })
                let fresh = result.threads.filter { seen.insert($0.tid).inserted }
                threads.append(contentsOf: fresh)
                page = nextPage
                totalPages = result.threads.count >= 15 && result.totalPages <= nextPage ? nextPage + 1 : result.totalPages
                cache[target] = (threads, page, totalPages)
            }
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingMore = false
    }

    func retry() async {
        if threads.isEmpty { await loadFirstPage(for: tab, showLoading: true) } else { await loadMore() }
    }
}

// MARK: - Home view

struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = HomeViewModel()
    @State private var showComposePicker = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    HeroHeaderView(showComposePicker: $showComposePicker)

                    quickActions

                    if !vm.portal.ticker.isEmpty {
                        tickerStrip
                    }
                    if !vm.portal.hotForums.isEmpty {
                        hotForumsStrip
                    }
                    if !vm.portal.topThreads.isEmpty {
                        topThreadsCard
                    }

                    feedTabs
                        .padding(.top, 2)
                        .id("home-feed")

                    feedContent
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .background(Color.mtBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await vm.refresh(showLoading: false) }
            .task {
                await vm.initialLoad()
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-smokeHomeFeed") {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    proxy.scrollTo("home-feed", anchor: .top)
                }
                #endif
            }
            .sheet(isPresented: $showComposePicker) {
                NavigationStack {
                    ForumPickerView()
                        .withAppDestinations()
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("关闭") { showComposePicker = false }
                            }
                        }
                }
                .environmentObject(app)
            }
        }
    }

    // MARK: Header

    private var quickActions: some View {
        HStack(spacing: 8) {
            NavigationLink(value: Route.signIn) {
                QuickActionTile(title: "签到", subtitle: "赚金币", systemImage: "checkmark.seal.fill", colors: [Color(hex: "#FFB347"), Color(hex: "#FF7A45")])
            }
            .buttonStyle(PressableCardButtonStyle())

            Button {
                Haptics.tap()
                guard app.requireLogin(reason: "登录后即可发帖") else { return }
                showComposePicker = true
            } label: {
                QuickActionTile(title: "发帖", subtitle: "分享交流", systemImage: "square.and.pencil", colors: [Color(hex: "#3B9BFF"), Color(hex: "#5B6CFF")])
            }
            .buttonStyle(PressableCardButtonStyle())

            NavigationLink(value: Route.search) {
                QuickActionTile(title: "搜索", subtitle: "找内容", systemImage: "magnifyingglass", colors: [Color(hex: "#9B7BFF"), Color(hex: "#7C5CFF")])
            }
            .buttonStyle(PressableCardButtonStyle())

            NavigationLink(value: Route.rankings) {
                QuickActionTile(title: "排行", subtitle: "看大神", systemImage: "trophy.fill", colors: [Color(hex: "#34D399"), Color(hex: "#10B981")])
            }
            .buttonStyle(PressableCardButtonStyle())
        }
    }

    // MARK: Portal strips

    private var tickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.mtOrange)
                    Text("新帖").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mtOrange)
                }
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(Color.mtOrange.opacity(0.12), in: Capsule())

                ForEach(vm.portal.ticker.prefix(5)) { item in
                    NavigationLink(value: Route.thread(tid: item.tid, pid: nil)) {
                        Text(item.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Color.mtText)
                            .lineLimit(1)
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .background(Color.mtCard, in: Capsule())
                            .overlay(Capsule().stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var hotForumsStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionTitle(title: "热版推荐", systemImage: "square.grid.2x2.fill")
                NavigationLink(value: Route.tags) {
                    Text("全部标签").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.mtAccent)
                }
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(vm.portal.hotForums) { forum in
                        NavigationLink(value: Route.forum(fid: forum.id, name: forum.name)) {
                            VStack(spacing: 7) {
                                RemoteImage(url: forum.icon, contentMode: .fill, placeholderColor: Color.mtCardAlt)
                                    .frame(width: 46, height: 46)
                                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                Text(forum.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color.mtText)
                                    .lineLimit(1)
                                    .frame(width: 64)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .cardStyle(padding: 14)
    }

    private var topThreadsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "热帖排行", subtitle: "大家都在看", systemImage: "chart.bar.fill")
            VStack(spacing: 0) {
                ForEach(Array(vm.portal.topThreads.prefix(5).enumerated()), id: \.element.id) { index, thread in
                    NavigationLink(value: Route.thread(tid: thread.tid, pid: nil)) {
                        HStack(spacing: 10) {
                            Text("\(index + 1)")
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(index < 3 ? Color.white : Color.mtSecondary)
                                .frame(width: 22, height: 22)
                                .background(index < 3 ? AnyShapeStyle(rankGradient(index)) : AnyShapeStyle(Color.mtCardAlt), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            Text(thread.title)
                                .font(.system(size: 14, weight: index < 3 ? .semibold : .regular))
                                .foregroundStyle(Color.mtText)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.mtTertiary)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < min(4, vm.portal.topThreads.count - 1) { DividerLine() }
                }
            }
        }
        .cardStyle(padding: 14)
    }

    private func rankGradient(_ index: Int) -> LinearGradient {
        switch index {
        case 0: return LinearGradient(colors: [Color(hex: "#FFB347"), Color(hex: "#FF7A45")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case 1: return LinearGradient(colors: [Color(hex: "#A8B3C4"), Color(hex: "#7B8798")], startPoint: .topLeading, endPoint: .bottomTrailing)
        default: return LinearGradient(colors: [Color(hex: "#E3A36B"), Color(hex: "#C47B46")], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var feedTabs: some View {
        let binding = Binding<HomeFeedTab>(
            get: { vm.tab },
            set: { newValue in Task { await vm.switchTab(newValue) } }
        )
        return PillTabBar(items: [(HomeFeedTab.hot, "热门"), (.newest, "最新"), (.digest, "精华")], selection: binding)
    }

    @ViewBuilder
    private var feedContent: some View {
        if vm.isLoading && vm.threads.isEmpty {
            LoadingStateView(text: "正在加载帖子…")
        } else if let error = vm.error, vm.threads.isEmpty {
            ErrorStateView(message: error) { Task { await vm.retry() } }
        } else if vm.threads.isEmpty {
            EmptyStateView(systemImage: "tray", title: "暂时没有内容", message: "下拉刷新，或切换到其他频道看看。")
        } else {
            ForEach(vm.threads) { thread in
                ThreadCardView(thread: thread)
                    .onAppear {
                        if thread.tid == vm.threads.last?.tid {
                            Task { await vm.loadMoreIfNeeded(current: thread) }
                        }
                    }
            }
            if vm.isLoadingMore {
                HStack(spacing: 8) {
                    ProgressView().tint(.mtAccent)
                    Text("加载更多…").font(.system(size: 12)).foregroundStyle(Color.mtSecondary)
                }
                .padding(.vertical, 12)
            } else if let error = vm.error {
                Button {
                    Task { await vm.retry() }
                } label: {
                    Label(error, systemImage: "arrow.clockwise")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.mtSecondary)
                        .lineLimit(2)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 10)
            } else if vm.page >= vm.totalPages {
                Text("— 已经到底了 —")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.mtTertiary)
                    .padding(.vertical, 10)
            }
        }
    }
}

// MARK: - Header & action tiles

struct HeroHeaderView: View {
    @EnvironmentObject private var app: AppState
    @Binding var showComposePicker: Bool

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<11: return "早上好"
        case 11..<14: return "中午好"
        case 14..<18: return "下午好"
        default: return "晚上好"
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.mtAccentGradient)
            Circle().fill(Color.white.opacity(0.10)).frame(width: 150, height: 150).offset(x: 48, y: -62)
            Circle().fill(Color.white.opacity(0.08)).frame(width: 90, height: 90).offset(x: -36, y: 74)
            Circle().stroke(Color.white.opacity(0.14), lineWidth: 18).frame(width: 180, height: 180).offset(x: 80, y: 40)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(greeting)，\(app.isLoggedIn ? (app.user?.username ?? "坛友") : "游客")")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(app.isLoggedIn ? "MT论坛 · 今天也要有好心情" : "登录后发帖、回复、签到并接收私信")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if app.isLoggedIn {
                        Button {
                            Haptics.tap()
                            app.selectedTab = .profile
                        } label: {
                            AvatarView(url: app.user?.avatar, uid: app.user?.uid ?? 0, name: app.user?.username ?? "M", size: 42)
                                .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            Haptics.tap()
                            app.openLogin(reason: "登录后体验完整功能")
                        } label: {
                            Text("登录")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color.mtAccent)
                                .padding(.horizontal, 16).padding(.vertical, 8)
                                .background(Color.white, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 8) {
                    NavigationLink(value: Route.search) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .semibold))
                            Text("搜索帖子、教程、资源…").font(.system(size: 13))
                            Spacer()
                        }
                        .foregroundStyle(Color.white.opacity(0.9))
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: Color.mtAccent.opacity(0.25), radius: 16, x: 0, y: 8)
    }
}

struct QuickActionTile: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let colors: [Color]

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 38, height: 38)
                Image(systemName: systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtText)
            Text(subtitle).font(.system(size: 10.5)).foregroundStyle(Color.mtSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }
}

// MARK: - Thread card

struct ThreadCardView: View {
    let thread: ThreadSummary
    var showForum: Bool = true

    var body: some View {
        NavigationLink(value: Route.thread(tid: thread.tid, pid: nil)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 9) {
                    if !thread.authorName.isEmpty {
                        AvatarView(url: thread.avatar, uid: thread.authorId, name: thread.authorName, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(thread.authorName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.mtText)
                                    .lineLimit(1)
                                LevelBadge(text: thread.level, compact: true)
                            }
                            HStack(spacing: 5) {
                                Text(thread.timeText)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.mtSecondary)
                                if showForum && !thread.forumName.isEmpty {
                                    Text("·").foregroundStyle(Color.mtTertiary)
                                    Text(thread.forumName)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(Color.mtSecondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    } else {
                        Image(systemName: "pin.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtRed)
                        Text("置顶主题")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.mtSecondary)
                    }
                    Spacer(minLength: 4)
                    if thread.isPinned { TagChip(text: "置顶", tint: .mtRed) }
                    if thread.isDigest { TagChip(text: "精华", tint: .mtOrange) }
                    if thread.isHot { TagChip(text: "热议", systemImage: "flame.fill", tint: .mtRed) }
                }

                Text(thread.title)
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(Color.mtText)
                    .lineSpacing(3)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !thread.excerpt.isEmpty {
                    Text(thread.excerpt)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.mtSecondary)
                        .lineSpacing(3.5)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !thread.images.isEmpty {
                    imageRow
                }

                HStack(spacing: 14) {
                    stat(icon: "hand.thumbsup", value: thread.likes, active: thread.likes > 0)
                    stat(icon: "bubble.left", value: thread.replies, active: thread.replies > 0)
                    stat(icon: "eye", value: thread.views, active: false)
                    Spacer()
                    if thread.isLocked { TagChip(text: "已关闭", tint: .mtSecondary) }
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.mtTertiary)
                }
            }
            .cardStyle(padding: 14, radius: 18)
            .subtleShadow()
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressableCardButtonStyle())
    }

    private var imageRow: some View {
        HStack(spacing: 6) {
            ForEach(Array(thread.images.prefix(3).enumerated()), id: \.offset) { index, url in
                ZStack(alignment: .bottomTrailing) {
                    RemoteImage(url: url, contentMode: .fill, placeholderColor: Color.mtCardAlt)
                        .frame(maxWidth: .infinity)
                        .frame(height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.black.opacity(0.04), lineWidth: 0.5))
                    if index == 2 && thread.images.count > 3 {
                        Text("+\(thread.images.count - 3)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.black.opacity(0.55), in: Capsule())
                            .padding(6)
                    }
                }
            }
        }
    }

    private func stat(icon: String, value: Int, active: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 11.5, weight: .medium))
            Text("\(value)").font(.system(size: 12, weight: .medium)).monospacedDigit()
        }
        .foregroundStyle(active ? Color.mtAccent : Color.mtSecondary)
    }
}
