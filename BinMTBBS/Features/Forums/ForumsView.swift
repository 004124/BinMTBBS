import SwiftUI

// MARK: - Forums view model

@MainActor
final class ForumsViewModel: ObservableObject {
    @Published var groups: [ForumGroup] = []
    @Published var stats: [String] = []
    @Published var isLoading: Bool = false
    @Published var error: String?

    private let api = DiscuzAPI.shared

    func load(force: Bool = false) async {
        if !force && !groups.isEmpty { return }
        if isLoading { return }
        isLoading = true
        error = nil
        do {
            let result = try await api.fetchForumGroups()
            groups = result.groups
            stats = result.stats
        } catch {
            if groups.isEmpty { self.error = error.localizedDescription }
        }
        isLoading = false
    }
}

// MARK: - Forums view

struct ForumsView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = ForumsViewModel()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                header
                quickLinks
                content
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await vm.load(force: true) }
        .task { await vm.load() }
    }

    private var header: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#1D7DFF"), Color(hex: "#3D6BFF")], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(Color.white.opacity(0.10)).frame(width: 150, height: 150).offset(x: 54, y: -64)
            Circle().stroke(Color.white.opacity(0.12), lineWidth: 16).frame(width: 130, height: 130).offset(x: -26, y: 62)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("版块导航").font(.system(size: 21, weight: .bold)).foregroundStyle(.white)
                        Text("按兴趣找到属于你的讨论区").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.white.opacity(0.84))
                    }
                    Spacer()
                    Image(systemName: "square.grid.2x2.fill").font(.system(size: 26, weight: .semibold)).foregroundStyle(Color.white.opacity(0.9))
                }
                if !vm.stats.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(Array(vm.stats.prefix(4).enumerated()), id: \.offset) { _, stat in
                            let pair = splitStat(stat)
                            VStack(spacing: 2) {
                                Text(pair.value).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                                Text(pair.label).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.white.opacity(0.76))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                }
            }
            .padding(18)
        }
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: Color.mtAccent.opacity(0.24), radius: 16, x: 0, y: 8)
    }

    private func splitStat(_ raw: String) -> (label: String, value: String) {
        let digits = raw.filter { $0.isNumber || $0 == "," }
        let label = cleanForumText(raw).replacingOccurrences(of: "[0-9,]", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return (label.isEmpty ? "统计" : label, digits.isEmpty ? raw : digits)
    }

    private var quickLinks: some View {
        HStack(spacing: 8) {
            NavigationLink(value: Route.rankings) {
                quickLink(icon: "trophy.fill", title: "排行榜", tint: .mtOrange)
            }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.tags) {
                quickLink(icon: "tag.fill", title: "标签汇", tint: .mtPurple)
            }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.search) {
                quickLink(icon: "magnifyingglass", title: "搜索", tint: .mtAccent)
            }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.signIn) {
                quickLink(icon: "checkmark.seal.fill", title: "签到", tint: .mtGreen)
            }.buttonStyle(PressableCardButtonStyle())
        }
    }

    private func quickLink(icon: String, title: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.groups.isEmpty {
            LoadingStateView(text: "正在加载版块…")
        } else if let error = vm.error, vm.groups.isEmpty {
            ErrorStateView(message: error) { Task { await vm.load(force: true) } }
        } else {
            ForEach(vm.groups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title: group.name, subtitle: "\(group.forums.count) 个版块", systemImage: groupIcon(group.name))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(group.forums) { forum in
                            NavigationLink(value: Route.forum(fid: forum.id, name: forum.name)) {
                                ForumGridCard(forum: forum)
                            }
                            .buttonStyle(PressableCardButtonStyle())
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private func groupIcon(_ name: String) -> String {
        if name.contains("MT") { return "app.badge.fill" }
        if name.contains("交流") { return "bubble.left.and.bubble.right.fill" }
        if name.contains("事务") { return "megaphone.fill" }
        return "square.grid.2x2.fill"
    }
}

struct ForumGridCard: View {
    let forum: Forum

    var body: some View {
        HStack(spacing: 10) {
            RemoteImage(url: forum.icon, contentMode: .fill, placeholderColor: Color.mtCardAlt)
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.mtSeparator.opacity(0.5), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 3) {
                Text(forum.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.mtText)
                    .lineLimit(1)
                if let today = forum.todayText, !today.isEmpty {
                    Text(today.contains("今日") || today.contains("帖子") ? today : "今日 \(today)")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.mtSecondary)
                        .lineLimit(1)
                } else {
                    Text("进入版块")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.mtSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }
}

// MARK: - Forum picker (发帖选择版块)

struct ForumPickerView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = ForumsViewModel()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text("选择发帖版块")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.mtText)
                    .padding(.top, 4)
                Text("发布前请确认内容符合对应版块规则")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.mtSecondary)

                if vm.isLoading && vm.groups.isEmpty {
                    LoadingStateView(text: "正在加载版块…")
                } else if let error = vm.error, vm.groups.isEmpty {
                    ErrorStateView(message: error) { Task { await vm.load(force: true) } }
                } else {
                    ForEach(vm.groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            SectionTitle(title: group.name, subtitle: nil, systemImage: "square.grid.2x2.fill")
                            VStack(spacing: 0) {
                                ForEach(Array(group.forums.enumerated()), id: \.element.id) { index, forum in
                                    NavigationLink(value: Route.compose(fid: forum.id, forumName: forum.name)) {
                                        HStack(spacing: 12) {
                                            RemoteImage(url: forum.icon, contentMode: .fill, placeholderColor: Color.mtCardAlt)
                                                .frame(width: 38, height: 38)
                                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(forum.name).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Color.mtText)
                                                Text(forum.todayText.map { $0.contains("今日") ? $0 : "今日 \($0)" } ?? "进入发帖")
                                                    .font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                                            }
                                            Spacer()
                                            Image(systemName: "square.and.pencil").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mtAccent)
                                        }
                                        .padding(.vertical, 10)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    if index < group.forums.count - 1 { DividerLine() }
                                }
                            }
                            .cardStyle(padding: 12)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("发帖")
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
    }
}

// MARK: - Thread list

enum ThreadListSource: Hashable {
    case forum(fid: Int, name: String)
    case tag(id: Int, name: String)
}

@MainActor
final class ThreadListViewModel: ObservableObject {
    let source: ThreadListSource
    @Published var pageData = ThreadListPage()
    @Published var threads: [ThreadSummary] = []
    @Published var pinned: [ThreadSummary] = []
    @Published var sort: ForumSort = .all
    @Published var isLoading: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var error: String?
    @Published var page: Int = 1
    @Published var totalPages: Int = 1
    @Published var hasLoaded: Bool = false

    private let api = DiscuzAPI.shared

    init(source: ThreadListSource) {
        self.source = source
    }

    var forum: Forum? { pageData.forum }

    private func fetch(page: Int, sort: ForumSort) async throws -> ThreadListPage {
        switch source {
        case .forum(let fid, _):
            return try await api.fetchForumThreads(fid: fid, page: page, sort: sort)
        case .tag(let id, _):
            return try await api.fetchTagThreads(id: id, page: page)
        }
    }

    func loadInitial() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await loadFirstPage(showLoading: true)
    }

    func loadFirstPage(showLoading: Bool) async {
        if showLoading { isLoading = true }
        error = nil
        do {
            let result = try await fetch(page: 1, sort: sort)
            pageData = result
            threads = result.threads
            pinned = result.pinned
            page = result.page
            totalPages = max(result.totalPages, 1)
            if result.threads.isEmpty && result.pinned.isEmpty && !result.forumDescription.isEmpty {
                error = nil
            }
        } catch {
            if threads.isEmpty { self.error = error.localizedDescription }
        }
        isLoading = false
    }

    func refresh() async {
        await loadFirstPage(showLoading: false)
    }

    func changeSort(_ newSort: ForumSort) async {
        guard sort != newSort else { return }
        sort = newSort
        threads = []
        pinned = []
        page = 1
        totalPages = 1
        await loadFirstPage(showLoading: true)
    }

    func loadMoreIfNeeded(current: ThreadSummary) async {
        guard current.tid == threads.last?.tid else { return }
        await loadMore()
    }

    func loadMore() async {
        guard !isLoadingMore, !isLoading, page < totalPages else { return }
        isLoadingMore = true
        let nextPage = page + 1
        do {
            let result = try await fetch(page: nextPage, sort: sort)
            var seen = Set(threads.map { $0.tid })
            threads.append(contentsOf: result.threads.filter { seen.insert($0.tid).inserted })
            page = nextPage
            totalPages = max(totalPages, result.totalPages)
            if result.threads.isEmpty { totalPages = page }
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingMore = false
    }
}

struct ForumThreadListView: View {
    @EnvironmentObject private var app: AppState
    let fid: Int
    let forumName: String
    @StateObject private var vm: ThreadListViewModel
    @State private var showCompose = false

    init(fid: Int, forumName: String) {
        self.fid = fid
        self.forumName = forumName
        _vm = StateObject(wrappedValue: ThreadListViewModel(source: .forum(fid: fid, name: forumName)))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                forumHeader
                sortBar
                if !vm.pinned.isEmpty && vm.sort == .all {
                    pinnedCard
                }
                listContent
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 96)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle(vm.forum?.name ?? forumName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.tap()
                    guard app.requireLogin(reason: "登录后即可发帖") else { return }
                    showCompose = true
                } label: {
                    Label("发帖", systemImage: "square.and.pencil")
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button {
                Haptics.tap()
                guard app.requireLogin(reason: "登录后即可发帖") else { return }
                showCompose = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.pencil").font(.system(size: 15, weight: .semibold))
                    Text("发帖").font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(height: 46)
                .background(Color.mtAccentGradient, in: Capsule())
                .shadow(color: Color.mtAccent.opacity(0.35), radius: 12, x: 0, y: 6)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 18)
            .padding(.bottom, 18)
        }
        .refreshable { await vm.refresh() }
        .task { await vm.loadInitial() }
        .sheet(isPresented: $showCompose, onDismiss: { Task { await vm.refresh() } }) {
            NavigationStack {
                ComposeView(fid: fid, forumName: vm.forum?.name ?? forumName)
            }
            .environmentObject(app)
        }
    }

    private var forumHeader: some View {
        HStack(spacing: 12) {
            RemoteImage(url: vm.forum?.icon, contentMode: .fill, placeholderColor: Color.mtCardAlt)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.mtSeparator.opacity(0.5), lineWidth: 0.5))
            VStack(alignment: .leading, spacing: 4) {
                Text(vm.forum?.name ?? forumName)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.mtText)
                if !vm.pageData.forumStatsText.isEmpty {
                    Text(vm.pageData.forumStatsText)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.mtAccent)
                        .lineLimit(1)
                }
                if !vm.pageData.forumDescription.isEmpty {
                    Text(vm.pageData.forumDescription)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.mtSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .cardStyle(padding: 13)
    }

    private var sortBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ForumSort.allCases) { item in
                    Button {
                        Haptics.selection()
                        Task { await vm.changeSort(item) }
                    } label: {
                        Text(item.title)
                            .font(.system(size: 13, weight: vm.sort == item ? .semibold : .medium))
                            .foregroundStyle(vm.sort == item ? Color.white : Color.mtSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(vm.sort == item ? AnyShapeStyle(Color.mtAccentGradient) : AnyShapeStyle(Color.mtCard), in: Capsule())
                            .overlay(Capsule().stroke(Color.mtSeparator.opacity(vm.sort == item ? 0 : 0.6), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var pinnedCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(vm.pinned.enumerated()), id: \.element.id) { index, thread in
                NavigationLink(value: Route.thread(tid: thread.tid, pid: nil)) {
                    HStack(spacing: 8) {
                        TagChip(text: "置顶", tint: .mtRed)
                        Text(thread.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Color.mtText)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.mtTertiary)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < vm.pinned.count - 1 { DividerLine() }
            }
        }
        .cardStyle(padding: 12)
    }

    @ViewBuilder
    private var listContent: some View {
        if vm.isLoading && vm.threads.isEmpty {
            LoadingStateView(text: "正在加载主题…")
        } else if let error = vm.error, vm.threads.isEmpty {
            ErrorStateView(message: error) { Task { await vm.loadFirstPage(showLoading: true) } }
        } else if vm.threads.isEmpty {
            EmptyStateView(systemImage: "text.bubble", title: "这个版块还没有主题", message: "刷新试试，或者来发第一帖。")
        } else {
            ForEach(vm.threads) { thread in
                ThreadCardView(thread: thread, showForum: false)
                    .onAppear {
                        if thread.tid == vm.threads.last?.tid {
                            Task { await vm.loadMoreIfNeeded(current: thread) }
                        }
                    }
            }
            if vm.isLoadingMore {
                ProgressView().tint(.mtAccent).padding(.vertical, 12)
            } else if let error = vm.error {
                Button(error) { Task { await vm.loadMore() } }
                    .font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary).lineLimit(2).buttonStyle(.plain).padding(.vertical, 8)
            } else if vm.page >= vm.totalPages {
                Text("— 已经到底了 —").font(.system(size: 11.5)).foregroundStyle(Color.mtTertiary).padding(.vertical, 10)
            }
        }
    }
}

struct TagThreadsView: View {
    let tagId: Int
    let tagName: String
    @StateObject private var vm: ThreadListViewModel

    init(tagId: Int, tagName: String) {
        self.tagId = tagId
        self.tagName = tagName
        _vm = StateObject(wrappedValue: ThreadListViewModel(source: .tag(id: tagId, name: tagName)))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "tag.fill").foregroundStyle(Color.mtAccent)
                    Text("# \(tagName)").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.mtText)
                    Spacer()
                }
                .cardStyle(padding: 13)

                if vm.isLoading && vm.threads.isEmpty {
                    LoadingStateView(text: "正在加载标签主题…")
                } else if let error = vm.error, vm.threads.isEmpty {
                    ErrorStateView(message: error) { Task { await vm.loadFirstPage(showLoading: true) } }
                } else if vm.threads.isEmpty {
                    EmptyStateView(systemImage: "tag", title: "没有找到相关主题", message: "换一个标签看看吧。")
                } else {
                    ForEach(vm.threads) { thread in
                        ThreadCardView(thread: thread)
                            .onAppear {
                                if thread.tid == vm.threads.last?.tid { Task { await vm.loadMoreIfNeeded(current: thread) } }
                            }
                    }
                    if vm.isLoadingMore {
                        ProgressView().tint(.mtAccent).padding(.vertical, 12)
                    } else if vm.page >= vm.totalPages {
                        Text("— 已经到底了 —").font(.system(size: 11.5)).foregroundStyle(Color.mtTertiary).padding(.vertical, 10)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("#\(tagName)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .refreshable { await vm.refresh() }
        .task { await vm.loadInitial() }
    }
}

// MARK: - Rankings

@MainActor
final class RankingsViewModel: ObservableObject {
    @Published var kind: RankKind = .credit
    @Published var entries: [RankEntry] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    private let api = DiscuzAPI.shared

    func load(kind: RankKind, force: Bool = false) async {
        self.kind = kind
        if isLoading { return }
        isLoading = true
        error = nil
        entries = []
        do {
            entries = try await api.fetchRankings(kind)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}

struct RankingsView: View {
    @StateObject private var vm = RankingsViewModel()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(RankKind.allCases) { kind in
                            Button {
                                Haptics.selection()
                                Task { await vm.load(kind: kind) }
                            } label: {
                                Text(kind.title)
                                    .font(.system(size: 13, weight: vm.kind == kind ? .semibold : .medium))
                                    .foregroundStyle(vm.kind == kind ? Color.white : Color.mtSecondary)
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(vm.kind == kind ? AnyShapeStyle(Color.mtAccentGradient) : AnyShapeStyle(Color.mtCard), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if vm.isLoading {
                    LoadingStateView(text: "正在加载榜单…")
                } else if let error = vm.error {
                    ErrorStateView(message: error) { Task { await vm.load(kind: vm.kind, force: true) } }
                } else if vm.entries.isEmpty {
                    EmptyStateView(systemImage: "trophy", title: "暂无榜单数据")
                } else {
                    podium
                    restList
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("排行榜")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await vm.load(kind: .credit) }
    }

    private var podium: some View {
        let top = Array(vm.entries.prefix(3))
        return HStack(alignment: .bottom, spacing: 8) {
            if top.count > 1 { podiumCard(top[1], place: 2, height: 132) }
            if top.count > 0 { podiumCard(top[0], place: 1, height: 154) }
            if top.count > 2 { podiumCard(top[2], place: 3, height: 124) }
        }
        .padding(.top, 8)
    }

    private func podiumCard(_ entry: RankEntry, place: Int, height: CGFloat) -> some View {
        NavigationLink(value: Route.user(uid: entry.uid)) {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    AvatarView(url: entry.avatar, uid: entry.uid, name: entry.name, size: place == 1 ? 58 : 48)
                    Text("\(place)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(placeColor(place), in: Circle())
                        .offset(x: 4, y: -3)
                }
                Text(entry.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.mtText)
                    .lineLimit(1)
                Text(entry.valueText)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(placeColor(place))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height, alignment: .top)
            .padding(.top, 14)
            .background(
                LinearGradient(colors: [placeColor(place).opacity(0.16), Color.mtCard], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(placeColor(place).opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(PressableCardButtonStyle())
    }

    private func placeColor(_ place: Int) -> Color {
        switch place {
        case 1: return Color(hex: "#F59E0B")
        case 2: return Color(hex: "#94A3B8")
        default: return Color(hex: "#C47B46")
        }
    }

    private var restList: some View {
        VStack(spacing: 0) {
            ForEach(Array(vm.entries.dropFirst(3).enumerated()), id: \.element.id) { index, entry in
                NavigationLink(value: Route.user(uid: entry.uid)) {
                    HStack(spacing: 11) {
                        Text("\(entry.rank)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.mtSecondary)
                            .frame(width: 26)
                        AvatarView(url: entry.avatar, uid: entry.uid, name: entry.name, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(1)
                            if !entry.groupTitle.isEmpty {
                                Text(entry.groupTitle).font(.system(size: 11)).foregroundStyle(Color.mtSecondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(entry.valueText)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.mtAccent)
                            .lineLimit(1)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.mtTertiary)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < vm.entries.count - 4 { DividerLine() }
            }
        }
        .cardStyle(padding: 12)
    }
}

// MARK: - Tags

@MainActor
final class TagsViewModel: ObservableObject {
    @Published var tags: [TagItem] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    private let api = DiscuzAPI.shared

    func load() async {
        guard tags.isEmpty, !isLoading else { return }
        isLoading = true
        error = nil
        do { tags = try await api.fetchTags() } catch { self.error = error.localizedDescription }
        isLoading = false
    }
}

struct TagsView: View {
    @StateObject private var vm = TagsViewModel()
    @State private var query = ""

    private var filtered: [TagItem] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.isEmpty { return vm.tags }
        return vm.tags.filter { $0.name.lowercased().contains(text) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.mtSecondary)
                    TextField("筛选标签", text: $query)
                        .font(.system(size: 14))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mtTertiary) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 13).padding(.vertical, 11)
                .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

                if vm.isLoading && vm.tags.isEmpty {
                    LoadingStateView(text: "正在加载标签…")
                } else if let error = vm.error, vm.tags.isEmpty {
                    ErrorStateView(message: error) { Task { await vm.load() } }
                } else if filtered.isEmpty {
                    EmptyStateView(systemImage: "tag", title: "没有匹配的标签")
                } else {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(filtered) { tag in
                            NavigationLink(value: Route.tagThreads(id: tag.id, name: tag.name)) {
                                Text("# \(tag.name)")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.mtText)
                                    .padding(.horizontal, 11).padding(.vertical, 7)
                                    .background(Color.mtCard, in: Capsule())
                                    .overlay(Capsule().stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .cardStyle(padding: 13)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("标签汇")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await vm.load() }
    }
}
