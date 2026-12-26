import SwiftUI
import UIKit

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var user: UserProfile?
    @Published var isLoggedIn: Bool = false
    @Published var isBootstrapping: Bool = true
    @Published var selectedTab: AppTab = .home
    @Published var showLogin: Bool = false
    @Published var loginReason: String?
    @Published var toast: ToastMessage?
    @Published var unreadMessages: Int = 0
    @Published var webRoute: Route?

    let api = DiscuzAPI.shared
    private let defaults = UserDefaults.standard
    private let profileCacheKey = "mtbbs.cachedProfile"

    init() {
        if let data = defaults.data(forKey: profileCacheKey), let cached = try? JSONDecoder().decode(UserProfile.self, from: data) {
            user = cached
            isLoggedIn = SessionManager.shared.hasAuthCookie()
        }
    }

    // MARK: - Session

    func bootstrap() async {
        defer { isBootstrapping = false }
        guard SessionManager.shared.hasAuthCookie() else {
            isLoggedIn = false
            user = nil
            return
        }
        do {
            let profile = try await api.fetchMyProfile()
            apply(profile)
            await refreshBadges()
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                clearSession()
            }
            // 网络类错误保留本地缓存的登录态，用户仍可浏览离线缓存内容。
        }
    }

    private func apply(_ profile: UserProfile) {
        user = profile
        isLoggedIn = true
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: profileCacheKey) }
    }

    private func clearSession() {
        SessionManager.shared.clearAll()
        defaults.removeObject(forKey: profileCacheKey)
        user = nil
        isLoggedIn = false
        unreadMessages = 0
    }

    func login(username: String, password: String, questionId: Int, answer: String) async throws {
        let profile = try await api.login(username: username, password: password, questionId: questionId, answer: answer)
        apply(profile)
        await refreshBadges()
        showToast("欢迎回来，\(profile.username)")
    }

    func loginWithCookie(_ raw: String) async throws {
        let profile = try await api.loginWithCookie(raw)
        apply(profile)
        await refreshBadges()
        showToast("已通过 Cookie 登录：\(profile.username)")
    }

    func register(username: String, password: String, password2: String, email: String, inviteCode: String) async throws -> String {
        let message = try await api.register(username: username, password: password, password2: password2, email: email, inviteCode: inviteCode)
        if SessionManager.shared.hasAuthCookie(), let profile = try? await api.fetchMyProfile() {
            apply(profile)
            await refreshBadges()
        }
        showToast(message)
        return message
    }

    func logout() async {
        await api.logout()
        clearSession()
        showToast("已退出登录", style: .info)
    }

    func refreshProfile() async {
        guard isLoggedIn else { return }
        if let profile = try? await api.fetchMyProfile() {
            apply(profile)
        }
    }

    func refreshBadges() async {
        guard isLoggedIn else { return }
        if let conversations = try? await api.fetchPmConversations() {
            unreadMessages = conversations.filter { $0.unread }.count
        }
    }

    @discardableResult
    func requireLogin(reason: String? = nil) -> Bool {
        if isLoggedIn { return true }
        loginReason = reason
        showLogin = true
        return false
    }

    func openLogin(reason: String? = nil) {
        loginReason = reason
        showLogin = true
    }

    // MARK: - Toast

    func showToast(_ text: String, style: ToastStyle = .success) {
        let message = ToastMessage(text: text, style: style)
        toast = message
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self?.toast?.id == message.id { self?.toast = nil }
        }
    }

    func errorToast(_ error: Error) {
        if let apiError = error as? APIError, case .cancelled = apiError { return }
        showToast(error.localizedDescription, style: .error)
    }

    // MARK: - Deep links

    func handleURL(_ url: URL) {
        let raw = url.absoluteString
        let host = url.host?.lowercased() ?? ""
        let isForumHost = host.hasSuffix("binmt.cc") || host.hasSuffix("mt2.cn")
        guard isForumHost else {
            UIApplication.shared.open(url)
            return
        }
        if let groups = regexGroups("(?:thread-|(?:[?&]|&amp;)?(?:ptid|tid)=)(\\d+)", in: raw), let tid = Int(groups[1]) {
            let pid = regexGroups("(?:[?&]|&amp;)pid=(\\d+)", in: raw).flatMap { Int($0[1]) }
            webRoute = .thread(tid: tid, pid: pid)
            return
        }
        if raw.contains("forum-") || raw.contains("mod=forumdisplay") || raw.contains("fid=") {
            if let groups = regexGroups("(?:forum-|fid=)(\\d+)", in: raw), let fid = Int(groups[1]) {
                webRoute = .forum(fid: fid, name: "版块")
                return
            }
        }
        if raw.contains("mod=space") || raw.contains("space-uid-") {
            let uid = ForumHTML.uidFromHref(raw)
            if uid > 0 {
                webRoute = .user(uid: uid)
                return
            }
        }
        if raw.contains("k_misign-sign") {
            webRoute = .signIn
            return
        }
        if raw.contains("search.php") {
            webRoute = .search
            return
        }
        UIApplication.shared.open(url)
    }

    /// 仅 DEBUG 构建使用：由 CI 启动参数 `-smokeRoute <name>` 直接打开某个页面并截图验证。
    func applyDebugLaunchRoute() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-smokeRoute"), index + 1 < arguments.count else { return }
        let route = arguments[index + 1]
        switch route {
        case "forums":
            selectedTab = .forums
        case "messages":
            selectedTab = .messages
        case "profile":
            selectedTab = .profile
        case "login":
            openLogin(reason: "登录后即可发帖、回复、签到和接收私信")
        case "thread":
            let tid = index + 2 < arguments.count ? (Int(arguments[index + 2]) ?? 178699) : 178699
            webRoute = .thread(tid: tid, pid: nil)
        case "user":
            let uid = index + 2 < arguments.count ? (Int(arguments[index + 2]) ?? 145345) : 145345
            webRoute = .user(uid: uid)
        case "forum":
            webRoute = .forum(fid: 2, name: "版本发布")
        case "search":
            webRoute = .search
        case "signIn":
            webRoute = .signIn
        case "rankings":
            webRoute = .rankings
        case "tags":
            webRoute = .tags
        case "about":
            webRoute = .about
        default:
            break
        }
        #endif
    }
}
