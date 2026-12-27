import SwiftUI
import UIKit

// MARK: - Reusable login prompt / metrics

struct LoginRequiredView: View {
    @EnvironmentObject private var app: AppState
    let systemImage: String
    let title: String
    let message: String
    var reason: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.mtAccent.opacity(0.1)).frame(width: 82, height: 82)
                Image(systemName: systemImage).font(.system(size: 33, weight: .medium)).foregroundStyle(Color.mtAccent)
            }
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(Color.mtText)
            Text(message).font(.system(size: 13.5)).foregroundStyle(Color.mtSecondary).multilineTextAlignment(.center).lineSpacing(3)
            Button("登录 / 注册") { app.openLogin(reason: reason) }
                .buttonStyle(PrimaryButtonStyle(fullWidth: false))
                .padding(.top, 2)
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MetricCell: View {
    let title: String
    let value: String
    var tint: Color = .mtText

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(title).font(.system(size: 11)).foregroundStyle(Color.mtSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Color.mtCardAlt.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Profile tab

struct ProfileView: View {
    @EnvironmentObject private var app: AppState
    @AppStorage("mtbbs.appearance") private var appearance: String = "system"
    @AppStorage("mtbbs.haptics") private var haptics: Bool = true
    @StateObject private var signVM = SignInViewModel()
    @State private var showLogoutConfirm = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                titleHeader
                if app.isLoggedIn, let user = app.user {
                    profileCard(user)
                    quickGrid
                    signCard
                } else {
                    guestCard
                    guestLinks
                }
                linksSection
                settingsCard
                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 34)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            if app.isLoggedIn {
                await app.refreshProfile()
                await signVM.load()
            }
        }
        .task(id: app.isLoggedIn) {
            if app.isLoggedIn {
                await signVM.load()
            } else {
                signVM.reset()
            }
        }
        .confirmationDialog("确定要退出登录吗？", isPresented: $showLogoutConfirm, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                Task {
                    await app.logout()
                    signVM.reset()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后需要重新登录才能发帖、回复和查看私信。")
        }
    }

    private var titleHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("我的").font(.system(size: 24, weight: .bold)).foregroundStyle(Color.mtText)
                Text("账号、签到与个人设置").font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary)
            }
            Spacer()
        }
    }

    private func profileCard(_ user: UserProfile) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.mtAccentGradient)
            Circle().fill(Color.white.opacity(0.10)).frame(width: 140, height: 140).offset(x: 52, y: -62)
            Circle().stroke(Color.white.opacity(0.12), lineWidth: 14).frame(width: 110, height: 110).offset(x: -28, y: 58)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 13) {
                    AvatarView(url: user.avatar, uid: user.uid, name: user.username, size: 64)
                        .overlay(Circle().stroke(Color.white.opacity(0.75), lineWidth: 2))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(user.username)
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if !user.gender.isEmpty {
                                Image(systemName: user.gender == "女" ? "female" : "male")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.white.opacity(0.86))
                            }
                        }
                        HStack(spacing: 5) {
                            if !user.level.isEmpty {
                                Text(user.level).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 7).padding(.vertical, 2.5).background(Color.white.opacity(0.18), in: Capsule())
                            }
                            if !user.groupTitle.isEmpty {
                                Text(user.groupTitle).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.white.opacity(0.88)).lineLimit(1)
                            }
                        }
                        Text("UID " + String(user.uid)).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.white.opacity(0.72))
                    }
                    Spacer(minLength: 0)
                }
                if !user.signature.isEmpty {
                    Text(user.signature)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .lineSpacing(3)
                        .lineLimit(3)
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                HStack(spacing: 8) {
                    profileStat("帖子", user.posts.map(String.init) ?? "—")
                    profileStat("回复", user.replies.map(String.init) ?? "—")
                    profileStat("粉丝", user.followerCount.map(String.init) ?? "—")
                    profileStat("积分", user.credits.isEmpty ? "—" : user.credits)
                }
            }
            .padding(18)
        }
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: Color.mtAccent.opacity(0.24), radius: 16, x: 0, y: 8)
    }

    private func profileStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.white.opacity(0.76))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private var quickGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            NavigationLink(value: Route.favorites) {
                ProfileMenuTile(title: "我的收藏", subtitle: "收藏的帖子", systemImage: "star.fill", tint: Color(hex: "#F59E0B"))
            }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.myThreads(drafts: false)) {
                ProfileMenuTile(title: "我的主题", subtitle: "我发布的帖子", systemImage: "doc.text.fill", tint: .mtAccent)
            }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.myThreads(drafts: true)) {
                ProfileMenuTile(title: "草稿箱", subtitle: "论坛草稿", systemImage: "tray.fill", tint: .mtPurple)
            }.buttonStyle(PressableCardButtonStyle())
            Button {
                Haptics.tap()
                app.selectedTab = .messages
            } label: {
                ProfileMenuTile(title: "消息中心", subtitle: app.unreadMessages > 0 ? "\(app.unreadMessages) 个未读会话" : "私信与提醒", systemImage: "bell.fill", tint: .mtGreen)
            }.buttonStyle(PressableCardButtonStyle())
        }
    }

    private var signCard: some View {
        NavigationLink(value: Route.signIn) {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.mtGreenGradient).frame(width: 50, height: 50)
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 23, weight: .semibold)).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("每日签到").font(.system(size: 15.5, weight: .bold)).foregroundStyle(Color.mtText)
                    if let state = signVM.state {
                        Text(state.signedToday ? "今日已签到 · 连续 \(state.consecutiveDays)" : "今天还没签到，连续 \(state.consecutiveDays)，快来领取奖励")
                            .font(.system(size: 12)).foregroundStyle(Color.mtSecondary).lineLimit(1)
                    } else {
                        Text("签到领取金币，连续签到奖励更多").font(.system(size: 12)).foregroundStyle(Color.mtSecondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let state = signVM.state, state.signedToday {
                    TagChip(text: "已签到", systemImage: "checkmark", tint: .mtGreen)
                } else {
                    TagChip(text: "去签到", tint: .mtGreen)
                }
            }
            .cardStyle(padding: 13)
        }
        .buttonStyle(PressableCardButtonStyle())
    }

    private var guestCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.mtAccent.opacity(0.12)).frame(width: 76, height: 76)
                Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 34, weight: .medium)).foregroundStyle(Color.mtAccent)
            }
            Text("登录 MT论坛").font(.system(size: 19, weight: .bold)).foregroundStyle(Color.mtText)
            Text("登录后即可签到、发帖、回复、收藏和查看私信。").font(.system(size: 13)).foregroundStyle(Color.mtSecondary).multilineTextAlignment(.center).lineSpacing(3)
            Button("登录 / 注册") { app.openLogin(reason: "登录后解锁全部功能") }.buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 20, radius: 22)
    }

    private var guestLinks: some View {
        HStack(spacing: 8) {
            NavigationLink(value: Route.rankings) { guestLink(icon: "trophy.fill", title: "排行榜", tint: .mtOrange) }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.tags) { guestLink(icon: "tag.fill", title: "标签汇", tint: .mtPurple) }.buttonStyle(PressableCardButtonStyle())
            NavigationLink(value: Route.search) { guestLink(icon: "magnifyingglass", title: "搜索", tint: .mtAccent) }.buttonStyle(PressableCardButtonStyle())
        }
    }

    private func guestLink(icon: String, title: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }

    private var settingsCard: some View {
        VStack(spacing: 0) {
            settingRow(icon: "circle.lefthalf.filled", title: "外观", tint: .mtPurple) {
                Picker("外观", selection: $appearance) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }
                .pickerStyle(.menu)
                .tint(.mtAccent)
            }
            DividerLine()
            settingRow(icon: "iphone.radiowaves.left.and.right", title: "触感反馈", tint: .mtGreen) {
                Toggle("", isOn: $haptics).labelsHidden().toggleStyle(SwitchToggleStyle(tint: .mtAccent))
            }
            DividerLine()
            Button {
                ImageMemoryCache.shared.clear()
                FeedCache.clear()
                Haptics.success()
                app.showToast("已清除图片与离线缓存", style: .info)
            } label: {
                settingRow(icon: "trash.fill", title: "清除缓存", tint: .mtOrange) {
                    Text("清理图片与离线内容").font(.system(size: 12)).foregroundStyle(Color.mtTertiary)
                }
            }
            .buttonStyle(.plain)
            DividerLine()
            NavigationLink(value: Route.about) {
                settingRow(icon: "info.circle.fill", title: "关于与反馈", tint: .mtAccent) {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.mtTertiary)
                }
            }
            .buttonStyle(.plain)
            if app.isLoggedIn {
                DividerLine()
                Button {
                    Haptics.tap()
                    showLogoutConfirm = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtRed).frame(width: 24)
                        Text("退出登录").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtRed)
                        Spacer()
                    }
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }

    private var linksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "开源与开发者", systemImage: "link")
            VStack(spacing: 0) {
                Link(destination: AppLinks.repositoryURL) {
                    settingRow(icon: "chevron.left.forwardslash.chevron.right", title: "开源地址", tint: .mtText) {
                        HStack(spacing: 4) {
                            Text(AppLinks.repositoryDisplay)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.mtSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Color.mtTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)

                DividerLine()

                NavigationLink(value: Route.user(uid: AppLinks.developerUID)) {
                    settingRow(icon: "person.crop.circle.fill", title: "开发者主页", tint: .mtAccent) {
                        HStack(spacing: 4) {
                            Text(AppLinks.developerProfileDisplay)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.mtSecondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Color.mtTertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 13)
            .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
        }
    }

    private func settingRow<Trailing: View>(icon: String, title: String, tint: Color, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint).frame(width: 24)
            Text(title).font(.system(size: 14, weight: .medium)).foregroundStyle(Color.mtText)
            Spacer()
            trailing()
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("MT论坛原生客户端").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color.mtSecondary)
            Text("内容来自 bbs.binmt.cc · 与站点官方无隶属关系").font(.system(size: 10.5)).foregroundStyle(Color.mtTertiary)
        }
        .padding(.top, 8)
    }
}

struct ProfileMenuTile: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.14)).frame(width: 38, height: 38)
                Image(systemName: systemImage).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Color.mtText).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(Color.mtSecondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mtCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }
}

// MARK: - Sign in

@MainActor
final class SignInViewModel: ObservableObject {
    @Published var state: SignState?
    @Published var isLoading = false
    @Published var isSigning = false
    @Published var error: String?
    @Published var needsLogin = false
    @Published var message: String?
    private let api = DiscuzAPI.shared

    func reset() {
        state = nil
        error = nil
        needsLogin = false
        message = nil
    }

    func load(force: Bool = false) async {
        if isLoading || (state != nil && !force) { return }
        isLoading = state == nil
        error = nil
        needsLogin = false
        do {
            state = try await api.fetchSignState()
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                needsLogin = true
            } else {
                self.error = error.localizedDescription
            }
        }
        isLoading = false
    }

    @MainActor
    func sign() async -> String? {
        guard !isSigning else { return nil }
        isSigning = true
        error = nil
        message = nil
        do {
            let result = try await api.signIn()
            message = result.message
            if let fresh = result.state {
                state = fresh
            } else {
                state = try? await api.fetchSignState()
            }
            isSigning = false
            return result.message
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                needsLogin = true
            } else {
                self.error = error.localizedDescription
            }
            isSigning = false
            return nil
        }
    }
}

struct SignInView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = SignInViewModel()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if !app.isLoggedIn {
                    LoginRequiredView(systemImage: "checkmark.seal.fill", title: "登录后签到", message: "每日签到可以领取金币奖励，连续签到奖励更丰厚。", reason: "登录后即可每日签到")
                        .frame(minHeight: 460)
                } else if vm.isLoading && vm.state == nil {
                    LoadingStateView(text: "正在读取签到信息…")
                } else if let error = vm.error, vm.state == nil {
                    ErrorStateView(message: error) { Task { await vm.load(force: true) } }
                } else if vm.needsLogin && vm.state == nil {
                    LoginRequiredView(systemImage: "checkmark.seal.fill", title: "登录已失效", message: "请重新登录后再签到。", reason: "登录后即可每日签到")
                        .frame(minHeight: 460)
                } else {
                    signHero
                    statsGrid
                    if let error = vm.error {
                        errorBanner(error)
                    }
                    if let message = vm.message, !message.isEmpty {
                        messageBanner(message)
                    }
                    rulesCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("每日签到")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .refreshable { await vm.load(force: true) }
        .task(id: app.isLoggedIn) {
            // 每次进入签到页 / 登录态变化都强制刷新，避免沿用上一次的“已签到”状态
            if app.isLoggedIn { await vm.load(force: true) }
        }
    }

    private var signHero: some View {
        let state = vm.state
        let signed = state?.signedToday ?? false
        return ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: "#1FC77A"), Color(hex: "#0FA3A3")], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(Color.white.opacity(0.10)).frame(width: 150, height: 150).offset(x: 54, y: -66)
            Circle().stroke(Color.white.opacity(0.13), lineWidth: 16).frame(width: 120, height: 120).offset(x: -28, y: 64)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 11) {
                    AvatarView(url: state?.avatar, uid: app.user?.uid ?? 0, name: state?.username ?? app.user?.username ?? "M", size: 46)
                        .overlay(Circle().stroke(Color.white.opacity(0.75), lineWidth: 1.5))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state?.username.isEmpty == false ? (state?.username ?? "") : (app.user?.username ?? "坛友"))
                            .font(.system(size: 17, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        Text(state?.levelTitle.isEmpty == false ? (state?.levelTitle ?? "签到等级") : "每日签到 · 领取金币")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.86)).lineLimit(1)
                    }
                    Spacer()
                    Text(signed ? "今日已签" : "今日未签")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(signed ? Color(hex: "#0FA3A3") : Color(hex: "#E07A00"))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.white.opacity(0.92), in: Capsule())
                }
                HStack(spacing: 10) {
                    Image(systemName: signed ? "checkmark.circle.fill" : "calendar.badge.clock")
                        .font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(signed ? "今天已经签到啦" : "点击下方按钮完成签到")
                            .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                        Text(signed ? "明天记得再来，继续保持连续签到" : "签到成功后排名与天数会自动刷新")
                            .font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.82))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            }
            .padding(18)
        }
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: Color(hex: "#0FA3A3").opacity(0.24), radius: 16, x: 0, y: 8)
    }

    private var statsGrid: some View {
        let state = vm.state
        let signed = state?.signedToday ?? false
        return VStack(spacing: 12) {
            HStack(spacing: 8) {
                MetricCell(title: "今日排名", value: state?.todayRank.isEmpty == false ? (state?.todayRank ?? "—").replacingOccurrences(of: "名", with: "") : "—", tint: .mtAccent)
                MetricCell(title: "连续签到", value: state?.consecutiveDays.isEmpty == false ? (state?.consecutiveDays ?? "—") : "—", tint: .mtOrange)
                MetricCell(title: "累计签到", value: state?.totalDays.isEmpty == false ? (state?.totalDays ?? "—") : "—", tint: .mtGreen)
            }
            Button {
                Haptics.tap()
                if signed {
                    app.showToast("今天已经签到过了，明天再来吧", style: .info)
                } else {
                    Task {
                        if let message = await vm.sign() {
                            Haptics.success()
                            app.showToast(message)
                        } else if let error = vm.error {
                            app.showToast(error, style: .error)
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if vm.isSigning {
                        ProgressView().tint(.white)
                        Text("签到中…")
                    } else {
                        Image(systemName: signed ? "checkmark.seal.fill" : "hand.tap.fill")
                        Text(signed ? "今日已签到" : "立即签到")
                    }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(signed || vm.isSigning)
            .opacity(signed ? 0.6 : 1)
        }
        .cardStyle(padding: 14)
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "签到说明", systemImage: "info.circle.fill")
            ruleRow("每日签到可领取金币奖励，具体数额以论坛服务器为准。")
            ruleRow("连续签到天数越多，奖励通常越丰厚；断签后连续天数会重新计算。")
            ruleRow("「今日排名」在签到成功后会更新为最新名次。")
            ruleRow("签到功能由论坛 k_misign 插件提供，若提示频繁请稍后再试。")
            if !(vm.state?.rulesText ?? "").isEmpty {
                Text(vm.state?.rulesText ?? "").font(.system(size: 12)).foregroundStyle(Color.mtSecondary).lineSpacing(3)
            }
        }
        .cardStyle(padding: 14)
    }

    private func ruleRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(Color.mtAccent).frame(width: 5, height: 5).padding(.top, 6)
            Text(text).font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary).lineSpacing(3)
            Spacer(minLength: 0)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12.5)).foregroundStyle(Color.mtRed)
            Text(message).font(.system(size: 12.5)).foregroundStyle(Color.mtRed).lineSpacing(2)
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mtRed.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func messageBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 12.5)).foregroundStyle(Color.mtGreen)
            Text(message).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.mtGreen).lineSpacing(2)
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mtGreen.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Favorites

@MainActor
final class FavoritesViewModel: ObservableObject {
    @Published var items: [FavoriteItem] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var removingId: String?
    private let api = DiscuzAPI.shared
    private var loaded = false

    func load(force: Bool = false) async {
        if isLoading { return }
        if loaded && !force { return }
        isLoading = items.isEmpty
        error = nil
        do {
            items = try await api.fetchFavorites()
            loaded = true
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                self.error = "登录状态已失效，请重新登录"
            } else if items.isEmpty {
                self.error = error.localizedDescription
            }
        }
        isLoading = false
    }

    func remove(_ item: FavoriteItem) async throws -> String {
        removingId = item.id
        defer { removingId = nil }
        let message: String
        if !item.favid.isEmpty {
            message = try await api.removeFavorite(favid: item.favid, formhash: "")
        } else {
            message = try await api.removeFavorite(tid: item.tid, formhash: "")
        }
        items.removeAll { $0.id == item.id }
        return message
    }
}

struct FavoritesView: View {
    @EnvironmentObject private var app: AppState
    @StateObject private var vm = FavoritesViewModel()
    @State private var removeTarget: FavoriteItem?

    var body: some View {
        Group {
            if !app.isLoggedIn {
                LoginRequiredView(systemImage: "star.fill", title: "登录后查看收藏", message: "收藏的帖子会显示在这里，方便随时回看。", reason: "登录后查看我的收藏")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if vm.isLoading && vm.items.isEmpty {
                            LoadingStateView(text: "正在加载收藏…")
                        } else if let error = vm.error, vm.items.isEmpty {
                            ErrorStateView(message: error) { Task { await vm.load(force: true) } }
                        } else if vm.items.isEmpty {
                            EmptyStateView(systemImage: "star", title: "还没有收藏", message: "在帖子右上角收藏感兴趣的内容，之后可以在这里找到。")
                        } else {
                            ForEach(vm.items) { item in
                                favoriteRow(item)
                            }
                            Text("— 共 \(vm.items.count) 条收藏 —").font(.system(size: 11.5)).foregroundStyle(Color.mtTertiary).padding(.vertical, 8)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                }
                .background(Color.mtBackground.ignoresSafeArea())
                .refreshable { await vm.load(force: true) }
            }
        }
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: app.isLoggedIn) {
            if app.isLoggedIn { await vm.load() }
        }
        .confirmationDialog("取消收藏这篇帖子？", isPresented: Binding(get: { removeTarget != nil }, set: { if !$0 { removeTarget = nil } }), titleVisibility: .visible) {
            Button("取消收藏", role: .destructive) {
                if let item = removeTarget {
                    removeTarget = nil
                    Task { await remove(item) }
                }
            }
            Button("保留", role: .cancel) { removeTarget = nil }
        }
    }

    private func favoriteRow(_ item: FavoriteItem) -> some View {
        HStack(alignment: .center, spacing: 10) {
            NavigationLink(value: Route.thread(tid: item.tid, pid: nil)) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.mtText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !item.excerpt.isEmpty {
                        Text(item.excerpt)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.mtSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    HStack(spacing: 8) {
                        if !item.forumName.isEmpty { TagChip(text: item.forumName, tint: .mtAccent) }
                        if !item.timeText.isEmpty { Text(item.timeText).font(.system(size: 11)).foregroundStyle(Color.mtTertiary).lineLimit(1) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if vm.removingId == item.id {
                ProgressView().controlSize(.small).tint(.mtAccent)
            } else {
                Button {
                    Haptics.tap()
                    removeTarget = item
                } label: {
                    Image(systemName: "star.slash")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.mtOrange)
                        .frame(width: 36, height: 36)
                        .background(Color.mtOrange.opacity(0.11), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .cardStyle(padding: 13, radius: 17)
    }

    @MainActor
    private func remove(_ item: FavoriteItem) async {
        do {
            let message = try await vm.remove(item)
            Haptics.success()
            app.showToast(message)
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                app.openLogin(reason: "登录状态已失效，请重新登录")
            } else {
                app.errorToast(error)
            }
        }
    }
}

// MARK: - My threads / drafts

@MainActor
final class MyThreadsViewModel: ObservableObject {
    let drafts: Bool
    @Published var threads: [ThreadSummary] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var error: String?
    @Published var page = 1
    @Published var totalPages = 1
    private var loaded = false
    private let api = DiscuzAPI.shared

    init(drafts: Bool) { self.drafts = drafts }

    func load(force: Bool = false) async {
        if isLoading { return }
        if loaded && !force { return }
        isLoading = threads.isEmpty
        error = nil
        do {
            let result = try await api.fetchMyThreads(page: 1, drafts: drafts)
            threads = result.threads
            page = 1
            totalPages = result.totalPages
            loaded = true
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                self.error = "登录状态已失效，请重新登录"
            } else if threads.isEmpty {
                self.error = error.localizedDescription
            }
        }
        isLoading = false
    }

    func loadMoreIfNeeded(current: ThreadSummary) async {
        guard current.tid == threads.last?.tid, !isLoadingMore, page < totalPages else { return }
        isLoadingMore = true
        let next = page + 1
        do {
            let result = try await api.fetchMyThreads(page: next, drafts: drafts)
            var seen = Set(threads.map { $0.tid })
            threads.append(contentsOf: result.threads.filter { seen.insert($0.tid).inserted })
            page = next
            totalPages = max(totalPages, result.totalPages)
            if result.threads.isEmpty { totalPages = page }
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingMore = false
    }
}

struct MyThreadsView: View {
    @EnvironmentObject private var app: AppState
    let drafts: Bool
    @StateObject private var vm: MyThreadsViewModel

    init(drafts: Bool) {
        self.drafts = drafts
        _vm = StateObject(wrappedValue: MyThreadsViewModel(drafts: drafts))
    }

    var body: some View {
        Group {
            if !app.isLoggedIn {
                LoginRequiredView(systemImage: drafts ? "tray.fill" : "doc.text.fill", title: "登录后查看", message: drafts ? "登录后查看保存在论坛的草稿。" : "登录后查看你发布过的主题。", reason: "登录后查看我的主题")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if vm.isLoading && vm.threads.isEmpty {
                            LoadingStateView(text: drafts ? "正在加载草稿…" : "正在加载主题…")
                        } else if let error = vm.error, vm.threads.isEmpty {
                            ErrorStateView(message: error) { Task { await vm.load(force: true) } }
                        } else if vm.threads.isEmpty {
                            EmptyStateView(systemImage: drafts ? "tray" : "doc.text", title: drafts ? "草稿箱是空的" : "还没有发布过主题", message: drafts ? "发帖时开启「仅保存为草稿」，帖子会出现在这里。" : "去版块里分享你的第一篇内容吧。")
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
                .refreshable { await vm.load(force: true) }
            }
        }
        .navigationTitle(drafts ? "草稿箱" : "我的主题")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: app.isLoggedIn) {
            if app.isLoggedIn { await vm.load() }
        }
    }
}

// MARK: - User profile (other users)

@MainActor
final class UserProfileViewModel: ObservableObject {
    let uid: Int
    @Published var profile: UserProfile?
    @Published var threads: [ThreadSummary] = []
    @Published var wall: [CommentItem] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var isFollowingBusy = false
    @Published var wallText = ""
    @Published var isPostingWall = false
    @Published var wallError: String?
    @Published var needsLogin = false
    private let api = DiscuzAPI.shared

    init(uid: Int) { self.uid = uid }

    func load() async {
        isLoading = profile == nil
        error = nil
        needsLogin = false
        do {
            profile = try await api.fetchUserProfile(uid: uid)
            wall = (try? await api.fetchWall(uid: uid)) ?? []
            threads = (try? await api.fetchUserThreads(uid: uid))?.threads ?? []
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                needsLogin = true
            } else {
                self.error = error.localizedDescription
            }
        }
        isLoading = false
    }

    func refresh() async {
        if let fresh = try? await api.fetchUserProfile(uid: uid) { profile = fresh }
        wall = (try? await api.fetchWall(uid: uid)) ?? wall
        threads = (try? await api.fetchUserThreads(uid: uid))?.threads ?? threads
    }

    func toggleFollow() async throws -> String {
        guard var current = profile else { throw APIError.server("资料尚未加载") }
        guard current.uid > 0 else { throw APIError.server("用户不存在") }
        let original = current.isFollowing
        current.isFollowing = !original
        profile = current
        do {
            let message = try await api.followUser(uid: uid, follow: !original, hash: current.formhash)
            if let fresh = try? await api.fetchUserProfile(uid: uid) { profile = fresh }
            return message
        } catch {
            if var rollback = profile {
                rollback.isFollowing = original
                profile = rollback
            }
            throw error
        }
    }

    func postWall() async throws -> String {
        let text = wallText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw APIError.server("留言内容不能为空") }
        isPostingWall = true
        defer { isPostingWall = false }
        let message = try await api.postWall(uid: uid, message: text, formhash: profile?.formhash ?? "")
        wallText = ""
        wall = (try? await api.fetchWall(uid: uid)) ?? wall
        return message
    }
}

struct UserProfileView: View {
    @EnvironmentObject private var app: AppState
    let uid: Int
    @StateObject private var vm: UserProfileViewModel

    init(uid: Int) {
        self.uid = uid
        _vm = StateObject(wrappedValue: UserProfileViewModel(uid: uid))
    }

    var body: some View {
        Group {
            if vm.isLoading && vm.profile == nil {
                LoadingStateView(text: "正在加载用户资料…")
            } else if let error = vm.error, vm.profile == nil {
                ErrorStateView(message: error) { Task { await vm.load() } }
            } else if vm.needsLogin && vm.profile == nil {
                LoginRequiredView(systemImage: "person.crop.circle", title: "无法查看该用户", message: "登录后可以查看用户资料、留言和主题。", reason: "登录后查看用户资料")
            } else if let profile = vm.profile {
                content(profile)
            } else {
                EmptyStateView(systemImage: "person.crop.circle", title: "无法加载用户资料")
            }
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle(vm.profile?.username ?? "用户主页")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await vm.load() }
        .refreshable { await vm.refresh() }
    }

    private func content(_ profile: UserProfile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(profile)
                metrics(profile)
                if !vm.threads.isEmpty {
                    SectionTitle(title: "最近发表", subtitle: "\(vm.threads.count) 条", systemImage: "doc.text.fill").padding(.top, 2)
                    ForEach(vm.threads.prefix(3)) { thread in
                        ThreadCardView(thread: thread)
                    }
                }
                wallSection(profile)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
    }

    private func header(_ profile: UserProfile) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.mtAccentGradient)
            Circle().fill(Color.white.opacity(0.1)).frame(width: 140, height: 140).offset(x: 50, y: -64)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 13) {
                    AvatarView(url: profile.avatar, uid: profile.uid, name: profile.username, size: 68)
                        .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 2))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(profile.username).font(.system(size: 20, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        HStack(spacing: 5) {
                            if !profile.level.isEmpty {
                                Text(profile.level).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 7).padding(.vertical, 2.5).background(Color.white.opacity(0.18), in: Capsule())
                            }
                            if !profile.groupTitle.isEmpty {
                                Text(profile.groupTitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.white.opacity(0.9)).lineLimit(1)
                            }
                            if !profile.gender.isEmpty {
                                Image(systemName: profile.gender == "女" ? "female" : "male").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white.opacity(0.85))
                            }
                        }
                        Text("UID " + String(profile.uid)).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.white.opacity(0.72))
                    }
                    Spacer(minLength: 0)
                }
                if !profile.signature.isEmpty {
                    Text(profile.signature).font(.system(size: 12.5)).foregroundStyle(Color.white.opacity(0.9)).lineSpacing(3)
                        .padding(.horizontal, 11).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                HStack(spacing: 8) {
                    if profile.isSelf {
                        Label("这是你自己的主页", systemImage: "person.fill.checkmark")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 11).padding(.vertical, 7).background(Color.white.opacity(0.16), in: Capsule())
                    } else {
                        Button {
                            Haptics.tap()
                            guard app.requireLogin(reason: "登录后即可关注用户") else { return }
                            Task {
                                do {
                                    let message = try await vm.toggleFollow()
                                    app.showToast(message)
                                    Haptics.success()
                                } catch {
                                    if let apiError = error as? APIError, case .notLoggedIn = apiError { app.openLogin(reason: "登录状态已失效，请重新登录") } else { app.errorToast(error) }
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if vm.isFollowingBusy { ProgressView().tint(.white) }
                                Image(systemName: profile.isFollowing ? "checkmark" : "plus").font(.system(size: 11, weight: .bold))
                                Text(profile.isFollowing ? "已关注" : "关注").font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(profile.isFollowing ? Color.white : Color.mtAccent)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(profile.isFollowing ? AnyShapeStyle(Color.white.opacity(0.18)) : AnyShapeStyle(Color.white), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        NavigationLink(value: Route.pm(uid: uid, name: profile.username)) {
                            HStack(spacing: 5) {
                                Image(systemName: "envelope.fill").font(.system(size: 11, weight: .semibold))
                                Text("发私信").font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Color.white.opacity(0.18), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(18)
        }
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: Color.mtAccent.opacity(0.24), radius: 16, x: 0, y: 8)
    }

    private func metrics(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MetricCell(title: "人气", value: "\(profile.popularity)")
                MetricCell(title: "帖子", value: profile.posts.map(String.init) ?? "—")
                MetricCell(title: "回复", value: profile.replies.map(String.init) ?? "—")
            }
            HStack(spacing: 8) {
                MetricCell(title: "关注", value: profile.followingCount.map(String.init) ?? "—")
                MetricCell(title: "粉丝", value: profile.followerCount.map(String.init) ?? "—")
                MetricCell(title: "好友", value: profile.friends.map(String.init) ?? "—")
            }
            HStack(spacing: 8) {
                MetricCell(title: "积分", value: profile.credits.isEmpty ? "—" : profile.credits, tint: .mtAccent)
                MetricCell(title: "金币", value: profile.coins.isEmpty ? "—" : profile.coins, tint: .mtOrange)
                MetricCell(title: "信誉", value: profile.prestige.isEmpty ? "—" : profile.prestige, tint: .mtGreen)
                MetricCell(title: "好评", value: profile.goodRating.isEmpty ? "—" : profile.goodRating, tint: .mtPurple)
            }
            DividerLine()
            VStack(spacing: 8) {
                infoRow("用户 ID", "\(profile.uid)")
                if !profile.gender.isEmpty { infoRow("性别", profile.gender) }
                if !profile.onlineHours.isEmpty { infoRow("在线时间", profile.onlineHours) }
                if !profile.regTime.isEmpty { infoRow("注册时间", profile.regTime) }
                if !profile.lastVisit.isEmpty { infoRow("最后访问", profile.lastVisit) }
            }
        }
        .cardStyle(padding: 14)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary)
            Spacer()
            Text(value).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.mtText)
        }
    }

    private func wallSection(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "留言", subtitle: vm.wall.isEmpty ? nil : "\(vm.wall.count) 条", systemImage: "text.bubble.fill")
            if !profile.isSelf {
                HStack(spacing: 8) {
                    TextField("给 \(profile.username) 留言…", text: $vm.wallText, axis: .vertical)
                        .font(.system(size: 14))
                        .lineLimit(1...3)
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(Color.mtCardAlt, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    Button {
                        Haptics.tap()
                        guard app.requireLogin(reason: "登录后即可留言") else { return }
                        Task {
                            do {
                                let message = try await vm.postWall()
                                Haptics.success()
                                app.showToast(message)
                            } catch {
                                if let apiError = error as? APIError, case .notLoggedIn = apiError { app.openLogin(reason: "登录状态已失效，请重新登录") } else { app.errorToast(error) }
                            }
                        }
                    } label: {
                        if vm.isPostingWall { ProgressView().tint(.white).frame(width: 38, height: 38) }
                        else { Image(systemName: "paperplane.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).frame(width: 38, height: 38) }
                    }
                    .background(Color.mtAccentGradient, in: Circle())
                    .buttonStyle(.plain)
                    .disabled(vm.wallText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isPostingWall)
                }
            }
            if vm.wall.isEmpty {
                Text("还没有人留言，来抢个沙发吧。").font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary).padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(vm.wall.enumerated()), id: \.element.id) { index, comment in
                        HStack(alignment: .top, spacing: 9) {
                            AvatarView(url: "", uid: comment.uid, name: comment.author, size: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    if comment.uid > 0 {
                                        NavigationLink(value: Route.user(uid: comment.uid)) {
                                            Text(comment.author).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color.mtAccent).lineLimit(1)
                                        }.buttonStyle(.plain)
                                    } else {
                                        Text(comment.author).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color.mtAccent).lineLimit(1)
                                    }
                                    Text(comment.time).font(.system(size: 10.5)).foregroundStyle(Color.mtTertiary).lineLimit(1)
                                }
                                Text(comment.text).font(.system(size: 13.5)).foregroundStyle(Color.mtText).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 10)
                        if index < vm.wall.count - 1 { DividerLine() }
                    }
                }
                .cardStyle(padding: 12)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - About

struct AboutView: View {
    @EnvironmentObject private var app: AppState

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.mtAccentGradient).frame(width: 84, height: 84)
                            .shadow(color: Color.mtAccent.opacity(0.3), radius: 16, x: 0, y: 8)
                        Text("MT").font(.system(size: 36, weight: .black, design: .rounded)).foregroundStyle(.white)
                    }
                    Text("MT论坛").font(.system(size: 22, weight: .bold)).foregroundStyle(Color.mtText)
                    Text("原生社区客户端 · 版本 \(version)").font(.system(size: 12.5)).foregroundStyle(Color.mtSecondary)
                }
                .padding(.top, 14)

                VStack(alignment: .leading, spacing: 11) {
                    aboutRow(icon: "globe", title: "论坛地址", value: "bbs.binmt.cc")
                    DividerLine()
                    aboutRow(icon: "square.stack.3d.up.fill", title: "客户端类型", value: "第三方原生客户端")
                    DividerLine()
                    aboutRow(icon: "lock.shield.fill", title: "数据说明", value: "内容与账号数据均来自 bbs.binmt.cc")
                }
                .cardStyle(padding: 14)

                VStack(alignment: .leading, spacing: 10) {
                    Text("功能一览").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.mtText)
                    FlowLayout(spacing: 7, lineSpacing: 7) {
                        ForEach(["每日签到", "账号登录", "Cookie 登录", "账号注册", "发帖", "回复", "评论", "点赞", "收藏", "关注", "私信", "提醒", "搜索", "个人资料", "留言", "排行榜", "标签", "附件下载"], id: \.self) { item in
                            TagChip(text: item, tint: .mtAccent)
                        }
                    }
                    Text("本项目为独立的第三方原生客户端，与 MT论坛 官方无隶属关系。应用不保存账号密码，登录 Cookie 加密存放在系统钥匙串中；所有操作结果以论坛服务器返回为准。")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.mtSecondary)
                        .lineSpacing(3)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle(padding: 14)

                VStack(spacing: 8) {
                    Button {
                        if let url = URL(string: "https://bbs.binmt.cc/forum.php?mod=guide&view=hot&mobile=2") { UIApplication.shared.open(url) }
                    } label: {
                        Label("在浏览器打开论坛", systemImage: "safari.fill")
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true, height: 44))
                }

                Text("感谢每一位在 MT论坛 分享教程与资源的坛友。")
                    .font(.system(size: 11.5)).foregroundStyle(Color.mtTertiary).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .background(Color.mtBackground.ignoresSafeArea())
        .navigationTitle("关于与反馈")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func aboutRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mtAccent).frame(width: 24)
            Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color.mtText)
            Spacer()
            Text(value).font(.system(size: 12)).foregroundStyle(Color.mtSecondary).multilineTextAlignment(.trailing).lineLimit(2)
        }
    }
}
