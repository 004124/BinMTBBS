import SwiftUI

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query: String = ""
    @Published var results: [ThreadSummary] = []
    @Published var history: [String] = []
    @Published var isSearching: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published var error: String?
    @Published var notice: String = ""
    @Published var needsLogin: Bool = false
    @Published var didSearch: Bool = false
    @Published var page: Int = 1
    @Published var totalPages: Int = 1

    private var searchState: SearchState?
    private let api = DiscuzAPI.shared
    private let historyKey = "mtbbs.searchHistory"

    init() {
        history = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
    }

    func search(keyword: String? = nil) async {
        let text = (keyword ?? query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        query = text
        isSearching = true
        error = nil
        notice = ""
        needsLogin = false
        didSearch = false
        results = []
        searchState = nil
        page = 1
        totalPages = 1
        do {
            let state = try await api.startSearch(keyword: text, fid: nil)
            searchState = state
            results = state.items
            didSearch = true
            totalPages = state.searchId == nil ? 1 : (state.items.count >= 10 ? max(2, 2) : 1)
            addHistory(text)
            if let sid = state.searchId {
                // 拉一次第一页以取得准确的总页数（结果已缓存，不重复展示）
                if let first = try? await api.fetchSearchPage(keyword: text, searchId: sid, page: 1) {
                    totalPages = max(1, first.totalPages)
                    if first.items.count > results.count { results = first.items }
                    if results.isEmpty { notice = first.notice }
                }
            }
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                needsLogin = true
                self.error = "搜索需要登录论坛账号"
            } else {
                self.error = error.localizedDescription
            }
        }
        isSearching = false
    }

    func loadMoreIfNeeded(current: ThreadSummary) async {
        guard current.tid == results.last?.tid else { return }
        await loadMore()
    }

    func loadMore() async {
        guard let state = searchState, let sid = state.searchId, !isLoadingMore, !isSearching, page < totalPages else { return }
        isLoadingMore = true
        let nextPage = page + 1
        do {
            let pageData = try await api.fetchSearchPage(keyword: state.keyword, searchId: sid, page: nextPage)
            var seen = Set(results.map { $0.tid })
            results.append(contentsOf: pageData.items.filter { seen.insert($0.tid).inserted })
            page = nextPage
            totalPages = max(page, pageData.totalPages)
            if pageData.items.isEmpty { totalPages = page }
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingMore = false
    }

    private func addHistory(_ keyword: String) {
        history.removeAll { $0 == keyword }
        history.insert(keyword, at: 0)
        if history.count > 12 { history = Array(history.prefix(12)) }
        UserDefaults.standard.set(history, forKey: historyKey)
    }

    func removeHistory(_ keyword: String) {
        history.removeAll { $0 == keyword }
        UserDefaults.standard.set(history, forKey: historyKey)
    }

    func clearHistory() {
        history = []
        UserDefaults.standard.removeObject(forKey: historyKey)
    }
}

struct SearchView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = SearchViewModel()
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                searchBar
                content
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task {
            // 从站内链接进入时若已有内容则不自动聚焦
            if vm.results.isEmpty && vm.history.isEmpty { focused = false }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtSecondary)
                TextField("搜索帖子、教程、资源…", text: $vm.query)
                    .font(.system(size: 14.5))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($focused)
                    .onSubmit { Task { await vm.search() } }
                if !vm.query.isEmpty {
                    Button {
                        vm.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mtTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

            Button {
                Haptics.tap()
                focused = false
                Task { await vm.search() }
            } label: {
                Text("搜索")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Color.mtAccentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(vm.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isSearching)
            .opacity(vm.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.isSearching {
            LoadingStateView(text: "正在搜索…")
        } else if vm.needsLogin {
            VStack(spacing: 12) {
                EmptyStateView(systemImage: "lock.fill", title: "搜索需要登录", message: "登录论坛账号后即可搜索全站帖子与教程。")
                Button("去登录") {
                    app.openLogin(reason: "登录后即可使用搜索")
                }
                .buttonStyle(PrimaryButtonStyle(fullWidth: false))
            }
            .padding(.top, 20)
        } else if let error = vm.error, vm.results.isEmpty {
            ErrorStateView(message: error) { Task { await vm.search() } }
        } else if vm.didSearch && vm.results.isEmpty {
            EmptyStateView(systemImage: "magnifyingglass", title: "没有找到相关内容", message: vm.notice.isEmpty ? "换个关键词试试，或减少关键词数量。" : vm.notice)
        } else if vm.results.isEmpty {
            historySection
        } else {
            HStack {
                Text("搜索结果").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.mtText)
                Text("\(vm.results.count) 条已加载").font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                Spacer()
            }
            .padding(.top, 2)
            ForEach(vm.results) { thread in
                ThreadCardView(thread: thread)
                    .onAppear {
                        if thread.tid == vm.results.last?.tid {
                            Task { await vm.loadMoreIfNeeded(current: thread) }
                        }
                    }
            }
            if vm.isLoadingMore {
                ProgressView().tint(.mtAccent).padding(.vertical, 12)
            } else if let error = vm.error {
                Text(error).font(.system(size: 12)).foregroundStyle(Color.mtRed).lineLimit(2)
            } else if vm.page >= vm.totalPages {
                Text("— 已经到底了 —").font(.system(size: 11.5)).foregroundStyle(Color.mtTertiary).padding(.vertical, 10)
            } else {
                Button("加载更多") { Task { await vm.loadMore() } }
                    .buttonStyle(SecondaryButtonStyle())
                    .padding(.vertical, 6)
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !vm.history.isEmpty {
                HStack {
                    Text("搜索历史").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.mtText)
                    Spacer()
                    Button("清空") { vm.clearHistory() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.mtSecondary)
                        .buttonStyle(.plain)
                }
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(vm.history, id: \.self) { keyword in
                        HStack(spacing: 5) {
                            Button {
                                vm.query = keyword
                                focused = false
                                Task { await vm.search(keyword: keyword) }
                            } label: {
                                Text(keyword).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.mtText).lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            Button {
                                vm.removeHistory(keyword)
                            } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.mtTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 11).padding(.vertical, 7)
                        .background(Color.mtCard, in: Capsule())
                        .overlay(Capsule().stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
                    }
                }
            } else {
                VStack(spacing: 10) {
                    EmptyStateView(systemImage: "magnifyingglass", title: "搜索全站内容", message: "输入关键词，查找帖子、教程和资源。")
                }
            }
        }
        .padding(.top, 6)
    }
}
