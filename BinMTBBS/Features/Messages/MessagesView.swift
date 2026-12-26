import SwiftUI
import PhotosUI
import UIKit

extension Notification.Name {
    static let pmDidRead = Notification.Name("mtbbs.pmDidRead")
}

// MARK: - View models

@MainActor
final class PmListViewModel: ObservableObject {
    @Published var items: [PmConversation] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    private var loaded = false
    private let api = DiscuzAPI.shared

    func load(force: Bool = false) async {
        if isLoading { return }
        if loaded && !force { return }
        isLoading = items.isEmpty
        error = nil
        do {
            items = try await api.fetchPmConversations()
            loaded = true
        } catch {
            if items.isEmpty { self.error = error.localizedDescription }
        }
        isLoading = false
    }
}

@MainActor
final class NoticesViewModel: ObservableObject {
    @Published var items: [NoticeItem] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    private var loadedView: NoticeView?
    private let api = DiscuzAPI.shared

    func load(view: NoticeView, force: Bool = false) async {
        if isLoading { return }
        if loadedView == view && !force && !items.isEmpty { return }
        isLoading = true
        error = nil
        do {
            items = try await api.fetchNotices(view)
            loadedView = view
        } catch {
            items = []
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}

@MainActor
final class UserSearchViewModel: ObservableObject {
    @Published var query = ""
    @Published var results: [UserProfile] = []
    @Published var isSearching = false
    @Published var error: String?
    @Published var didSearch = false
    private let api = DiscuzAPI.shared

    func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSearching = true
        error = nil
        didSearch = false
        do {
            results = try await api.searchUsers(text)
            didSearch = true
        } catch {
            results = []
            self.error = error.localizedDescription
        }
        isSearching = false
    }
}

@MainActor
final class PmChatViewModel: ObservableObject {
    let uid: Int
    let myUid: Int
    @Published var page: PmChatPage?
    @Published var messages: [PmMessage] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var draft = ""
    @Published var isSending = false
    @Published var pickerItem: PhotosPickerItem?
    @Published var pickedImage: DraftImage?
    @Published var uploadNote = ""
    private let api = DiscuzAPI.shared

    init(uid: Int, myUid: Int) {
        self.uid = uid
        self.myUid = myUid
    }

    func load(silent: Bool = false) async {
        if !silent { isLoading = messages.isEmpty }
        error = nil
        do {
            let value = try await api.fetchPmChat(uid: uid, myUid: myUid)
            page = value
            messages = value.messages
        } catch {
            if messages.isEmpty { self.error = error.localizedDescription }
        }
        isLoading = false
    }

    func handlePicker(_ item: PhotosPickerItem?) {
        guard let item = item else { return }
        pickerItem = nil
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                await MainActor.run { pickedImage = DraftImage(data: data, preview: image) }
            }
        }
    }

    func send() async throws -> String {
        guard !isSending else { return "" }
        let raw = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty || pickedImage != nil else { return "" }
        isSending = true
        defer {
            isSending = false
            uploadNote = ""
        }
        var message = raw
        if let image = pickedImage {
            uploadNote = "上传图片中…"
            let uploaded = try await ImageHostClient.shared.upload(imageData: image.data)
            if !message.isEmpty { message += "\n" }
            message += uploaded.bbcode
        }
        uploadNote = "发送中…"
        let result = try await api.sendPm(uid: uid, message: message, formhash: page?.formhash ?? "", pmid: page?.pmid ?? "")
        draft = ""
        pickedImage = nil
        pickerItem = nil
        await load(silent: true)
        return result
    }
}

// MARK: - Messages root view

enum MessageSegment: Hashable {
    case pm
    case notices
}

struct MessagesView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var pmVM = PmListViewModel()
    @StateObject private var noticeVM = NoticesViewModel()
    @State private var segment: MessageSegment = .pm
    @State private var noticeView: NoticeView = .interactive
    @State private var showUserSearch = false

    var body: some View {
        Group {
            if app.isLoggedIn {
                loggedInContent
            } else {
                loggedOutContent
            }
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onReceive(NotificationCenter.default.publisher(for: .pmDidRead)) { _ in
            Task { await pmVM.load(force: true) }
        }
    }

    private var loggedOutContent: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.mtAccent.opacity(0.1)).frame(width: 84, height: 84)
                Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 34, weight: .medium)).foregroundStyle(Color.mtAccent)
            }
            Text("登录后查看消息").font(.system(size: 20, weight: .bold)).foregroundStyle(Color.mtText)
            Text("与坛友私信交流，及时查看回复、提及和系统提醒。")
                .font(.system(size: 13.5)).foregroundStyle(Color.mtSecondary).multilineTextAlignment(.center).lineSpacing(3)
            Button("登录 / 注册") { app.openLogin(reason: "登录后查看私信和提醒") }
                .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                .padding(.top, 4)
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var loggedInContent: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                header
                PillTabBar(items: [(MessageSegment.pm, "私信"), (.notices, "提醒")], selection: Binding(get: { segment }, set: { newValue in
                    withAnimation(.easeInOut(duration: 0.2)) { segment = newValue }
                    Haptics.selection()
                    if newValue == .notices { Task { await noticeVM.load(view: noticeView) } }
                }))
                if segment == .pm {
                    pmContent
                } else {
                    noticeContent
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
        }
        .refreshable {
            if segment == .pm {
                await pmVM.load(force: true)
            } else {
                await noticeVM.load(view: noticeView, force: true)
            }
        }
        .task {
            await pmVM.load()
        }
        .onChange(of: pmVM.items) { items in
            app.unreadMessages = items.filter { $0.unread }.count
        }
        .sheet(isPresented: $showUserSearch) {
            NavigationStack {
                UserSearchView()
                    .withAppDestinations()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("关闭") { showUserSearch = false }
                        }
                    }
            }
            .environmentObject(app)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("消息").font(.system(size: 24, weight: .bold)).foregroundStyle(Color.mtText)
                Text(app.unreadMessages > 0 ? "有 \(app.unreadMessages) 个会话未读" : "私信与提醒都在这里")
                    .font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary)
            }
            Spacer()
            Button {
                Haptics.tap()
                showUserSearch = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.pencil").font(.system(size: 13, weight: .semibold))
                    Text("发私信").font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Color.mtAccent)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.mtCard, in: Capsule())
                .overlay(Capsule().stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: PM list

    @ViewBuilder
    private var pmContent: some View {
        if pmVM.isLoading && pmVM.items.isEmpty {
            LoadingStateView(text: "正在加载私信…")
        } else if let error = pmVM.error, pmVM.items.isEmpty {
            ErrorStateView(message: error) { Task { await pmVM.load(force: true) } }
        } else if pmVM.items.isEmpty {
            EmptyStateView(systemImage: "envelope.open", title: "还没有私信", message: "点击右上角「发私信」，找一位坛友聊聊吧。", actionTitle: "发私信") {
                showUserSearch = true
            }
        } else {
            ForEach(pmVM.items) { conversation in
                NavigationLink(value: Route.pm(uid: conversation.uid, name: conversation.name)) {
                    PmConversationRow(conversation: conversation)
                }
                .buttonStyle(PressableCardButtonStyle())
            }
        }
    }

    // MARK: Notices

    @ViewBuilder
    private var noticeContent: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NoticeView.allCases) { view in
                    Button {
                        Haptics.selection()
                        noticeView = view
                        Task { await noticeVM.load(view: view, force: true) }
                    } label: {
                        Text(view.title)
                            .font(.system(size: 12.5, weight: noticeView == view ? .semibold : .medium))
                            .foregroundStyle(noticeView == view ? Color.white : Color.mtSecondary)
                            .padding(.horizontal, 13).padding(.vertical, 7)
                            .background(noticeView == view ? AnyShapeStyle(Color.mtAccentGradient) : AnyShapeStyle(Color.mtCard), in: Capsule())
                            .overlay(Capsule().stroke(Color.mtSeparator.opacity(noticeView == view ? 0 : 0.6), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task { await noticeVM.load(view: noticeView) }

        if noticeVM.isLoading {
            LoadingStateView(text: "正在加载提醒…")
        } else if let error = noticeVM.error {
            ErrorStateView(message: error) { Task { await noticeVM.load(view: noticeView, force: true) } }
        } else if noticeVM.items.isEmpty {
            EmptyStateView(systemImage: "bell.slash", title: "暂时没有提醒", message: "新的回复、提及和互动会出现在这里。")
        } else {
            VStack(spacing: 0) {
                ForEach(Array(noticeVM.items.enumerated()), id: \.element.id) { index, item in
                    NoticeRowView(item: item)
                    if index < noticeVM.items.count - 1 { DividerLine().padding(.leading, 58) }
                }
            }
            .cardStyle(padding: 6, radius: 18)
        }
    }
}

struct PmConversationRow: View {
    let conversation: PmConversation

    var body: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack(alignment: .topTrailing) {
                AvatarView(url: conversation.avatar, uid: conversation.uid, name: conversation.name, size: 46)
                if conversation.unread {
                    Circle().fill(Color.mtRed).frame(width: 10, height: 10).overlay(Circle().stroke(Color.mtCard, lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(conversation.name)
                        .font(.system(size: 14.5, weight: conversation.unread ? .bold : .semibold))
                        .foregroundStyle(Color.mtText)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(conversation.time)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.mtSecondary)
                        .lineLimit(1)
                }
                Text(conversation.preview.isEmpty ? "（无文字内容）" : conversation.preview)
                    .font(.system(size: 13, weight: conversation.unread ? .medium : .regular))
                    .foregroundStyle(conversation.unread ? Color.mtText.opacity(0.88) : Color.mtSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .cardStyle(padding: 12, radius: 16)
    }
}

struct NoticeRowView: View {
    let item: NoticeItem

    private var iconInfo: (name: String, tint: Color) {
        switch item.kind {
        case "reply": return ("bubble.left.fill", .mtAccent)
        case "follow": return ("person.badge.plus.fill", .mtGreen)
        case "pm": return ("envelope.fill", .mtPurple)
        default: return ("bell.fill", .mtOrange)
        }
    }

    @ViewBuilder
    var body: some View {
        switch item.target {
        case .thread(let tid, let pid):
            NavigationLink(value: Route.thread(tid: tid, pid: pid)) { row }.buttonStyle(.plain)
        case .user(let uid):
            NavigationLink(value: Route.user(uid: uid)) { row }.buttonStyle(.plain)
        case .pm(let uid):
            NavigationLink(value: Route.pm(uid: uid, name: "用户 \(uid)")) { row }.buttonStyle(.plain)
        case .none:
            row
        }
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack(alignment: .bottomTrailing) {
                AvatarView(url: item.avatar, uid: 0, name: item.title, size: 40)
                Image(systemName: iconInfo.name)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(iconInfo.tint, in: Circle())
                    .overlay(Circle().stroke(Color.mtCard, lineWidth: 1.5))
                    .offset(x: 3, y: 2)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Color.mtText)
                    .lineSpacing(2.5)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                if !item.time.isEmpty {
                    Text(item.time).font(.system(size: 11)).foregroundStyle(Color.mtSecondary)
                }
            }
            Spacer(minLength: 4)
            if item.target != .none {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.mtTertiary).padding(.top, 12)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
    }
}

// MARK: - User search for PM

struct UserSearchView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = UserSearchViewModel()
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtSecondary)
                        TextField("输入用户名查找坛友", text: $vm.query)
                            .font(.system(size: 14.5))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .focused($focused)
                            .onSubmit { Task { await vm.search() } }
                    }
                    .padding(.horizontal, 12).frame(height: 44)
                    .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

                    Button("查找") {
                        focused = false
                        Task { await vm.search() }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).frame(height: 44)
                    .background(Color.mtAccentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .buttonStyle(.plain)
                    .disabled(vm.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isSearching)
                }

                if vm.isSearching {
                    LoadingStateView(text: "正在查找用户…")
                } else if let error = vm.error {
                    ErrorStateView(message: error) { Task { await vm.search() } }
                } else if vm.didSearch && vm.results.isEmpty {
                    EmptyStateView(systemImage: "person.crop.circle.badge.questionmark", title: "没有找到该用户", message: "请检查用户名是否正确，或让对方先回复你的帖子。")
                } else if vm.results.isEmpty {
                    Text("输入完整的论坛用户名，找到后即可发起私信。")
                        .font(.system(size: 13)).foregroundStyle(Color.mtSecondary).padding(.top, 30)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(vm.results.enumerated()), id: \.element.id) { index, user in
                            NavigationLink(value: Route.pm(uid: user.uid, name: user.username)) {
                                HStack(spacing: 11) {
                                    AvatarView(url: user.avatar, uid: user.uid, name: user.username, size: 42)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(user.username).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(1)
                                        HStack(spacing: 5) {
                                            if !user.groupTitle.isEmpty { Text(user.groupTitle).font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary) }
                                            if !user.credits.isEmpty { Text("积分 \(user.credits)").font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary) }
                                        }
                                    }
                                    Spacer()
                                    Label("私信", systemImage: "envelope.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.mtAccent)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(Color.mtAccent.opacity(0.11), in: Capsule())
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if index < vm.results.count - 1 { DividerLine() }
                        }
                    }
                    .cardStyle(padding: 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("发起私信")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - PM chat

struct PmChatView: View {
    @EnvironmentObject private var app: AppState
    let uid: Int
    let peerName: String
    let peerAvatar: String
    @StateObject private var vm: PmChatViewModel
    @FocusState private var inputFocused: Bool
    @State private var showPicker = false
    @State private var shouldScrollToBottom = false

    init(uid: Int, peerName: String, peerAvatar: String) {
        self.uid = uid
        self.peerName = peerName
        self.peerAvatar = peerAvatar
        _vm = StateObject(wrappedValue: PmChatViewModel(uid: uid, myUid: AppState.shared.user?.uid ?? 0))
    }

    private var displayName: String {
        let remote = vm.page?.peerName ?? ""
        return remote.isEmpty || remote.hasPrefix("用户 ") ? peerName : remote
    }

    private var displayAvatar: String {
        vm.page?.peerAvatar.isEmpty == false ? (vm.page?.peerAvatar ?? "") : peerAvatar
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if vm.isLoading && vm.messages.isEmpty {
                        LoadingStateView(text: "正在加载私信…")
                    } else if let error = vm.error, vm.messages.isEmpty {
                        ErrorStateView(message: error) { Task { await vm.load() } }
                    } else if vm.messages.isEmpty {
                        EmptyStateView(systemImage: "envelope.open", title: "还没有私信记录", message: "发一条消息，和 \(peerName) 打个招呼吧。")
                    } else {
                        ForEach(vm.messages) { message in
                            PmBubbleView(message: message, peerName: displayName, peerAvatar: displayAvatar)
                                .id(message.id)
                        }
                    }
                    Color.clear.frame(height: 1).id("pm-bottom")
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 14)
            }
            .background(Color.mtBackground.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .onChange(of: vm.messages.count) { _ in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("pm-bottom", anchor: .bottom) }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    proxy.scrollTo("pm-bottom", anchor: .bottom)
                }
            }
            .onChange(of: vm.pickedImage?.id) { _ in
                if vm.pickedImage != nil { shouldScrollToBottom = true }
            }
        }
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.user(uid: uid)) {
                    Image(systemName: "person.crop.circle")
                }
            }
        }
        .task {
            await vm.load()
            NotificationCenter.default.post(name: .pmDidRead, object: nil)
            Task { await app.refreshBadges() }
        }
        .photosPicker(isPresented: $showPicker, selection: Binding(get: { vm.pickerItem }, set: { vm.handlePicker($0) }), matching: .images)
        .onChange(of: vm.pickerItem) { item in vm.handlePicker(item) }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let image = vm.pickedImage {
                HStack(spacing: 8) {
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: image.preview).resizable().scaledToFill().frame(width: 58, height: 58).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Button {
                            vm.pickedImage = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(.white, Color.black.opacity(0.6))
                        }
                        .buttonStyle(.plain)
                        .offset(x: 5, y: -5)
                    }
                    Text("图片将上传到图床并发送").font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    Haptics.tap()
                    inputFocused = false
                    showPicker = true
                } label: {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.mtAccent)
                        .frame(width: 40, height: 40)
                        .background(Color.mtCardAlt, in: Circle())
                }
                .buttonStyle(.plain)

                HStack(alignment: .bottom, spacing: 6) {
                    TextField("发私信…", text: $vm.draft, axis: .vertical)
                        .font(.system(size: 14.5))
                        .lineLimit(1...4)
                        .focused($inputFocused)
                        .padding(.vertical, 9)
                    if vm.isSending {
                        ProgressView().controlSize(.small).tint(.mtAccent).padding(.bottom, 10)
                    }
                }
                .padding(.horizontal, 12)
                .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))

                Button {
                    Haptics.tap()
                    inputFocused = false
                    Task { await send() }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(canSend ? AnyShapeStyle(Color.mtAccentGradient) : AnyShapeStyle(Color.mtTertiary.opacity(0.5)), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 8)
            if !vm.uploadNote.isEmpty {
                Text(vm.uploadNote).font(.system(size: 11.5)).foregroundStyle(Color.mtSecondary).padding(.bottom, 4)
            }
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { DividerLine() }
    }

    private var canSend: Bool {
        !vm.isSending && (!vm.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.pickedImage != nil)
    }

    @MainActor
    private func send() async {
        do {
            let message = try await vm.send()
            if !message.isEmpty {
                Haptics.success()
                app.showToast(message)
            }
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                app.openLogin(reason: "登录状态已失效，请重新登录")
            } else {
                app.errorToast(error)
            }
        }
    }
}

struct PmBubbleView: View {
    let message: PmMessage
    let peerName: String
    let peerAvatar: String

    private var blocks: [ContentBlock] {
        let parsed = ContentParser.parseFragment(message.html)
        return parsed
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.isMine {
                Spacer(minLength: 46)
                VStack(alignment: .trailing, spacing: 3) {
                    bubble
                    if !message.time.isEmpty {
                        Text(message.time).font(.system(size: 10.5)).foregroundStyle(Color.mtTertiary).padding(.trailing, 3)
                    }
                }
            } else {
                AvatarView(url: peerAvatar, uid: message.uid, name: peerName.isEmpty ? message.author : peerName, size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    bubble
                    if !message.time.isEmpty {
                        Text(message.time).font(.system(size: 10.5)).foregroundStyle(Color.mtTertiary).padding(.leading, 3)
                    }
                }
                Spacer(minLength: 46)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !message.author.isEmpty && !message.isMine {
                Text(message.author).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color.mtAccent)
            }
            if blocks.isEmpty {
                Text(message.text.isEmpty ? "（空消息）" : message.text)
                    .font(.system(size: 14.5))
                    .lineSpacing(3)
                    .foregroundStyle(Color.mtText)
            } else {
                PostContentView(blocks: blocks, compact: true)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            message.isMine ? Color.mtAccent.opacity(0.13) : Color.mtCard,
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(message.isMine ? Color.mtAccent.opacity(0.20) : Color.mtSeparator.opacity(0.65), lineWidth: 0.6)
        )
        .frame(maxWidth: 292, alignment: message.isMine ? .trailing : .leading)
    }
}
