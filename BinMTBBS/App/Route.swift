import SwiftUI

enum AppTab: Hashable {
    case home
    case forums
    case messages
    case profile
}

enum Route: Hashable, Identifiable {
    case thread(tid: Int, pid: Int? = nil)
    case forum(fid: Int, name: String)
    case user(uid: Int)
    case search
    case compose(fid: Int, forumName: String)
    case pm(uid: Int, name: String)
    case signIn
    case favorites
    case myThreads(drafts: Bool)
    case rankings
    case tags
    case tagThreads(id: Int, name: String)
    case about

    var id: String {
        switch self {
        case .thread(let tid, let pid): return "thread-\(tid)-\(pid ?? 0)"
        case .forum(let fid, _): return "forum-\(fid)"
        case .user(let uid): return "user-\(uid)"
        case .search: return "search"
        case .compose(let fid, _): return "compose-\(fid)"
        case .pm(let uid, _): return "pm-\(uid)"
        case .signIn: return "signIn"
        case .favorites: return "favorites"
        case .myThreads(let drafts): return "myThreads-\(drafts)"
        case .rankings: return "rankings"
        case .tags: return "tags"
        case .tagThreads(let id, _): return "tag-\(id)"
        case .about: return "about"
        }
    }
}

struct AppRouteView: View {
    let route: Route
    @EnvironmentObject private var app: AppState

    var body: some View {
        switch route {
        case .thread(let tid, let pid):
            ThreadDetailView(tid: tid, initialPid: pid)
        case .forum(let fid, let name):
            ForumThreadListView(fid: fid, forumName: name)
        case .user(let uid):
            UserProfileView(uid: uid)
        case .search:
            SearchView()
        case .compose(let fid, let forumName):
            ComposeView(fid: fid, forumName: forumName)
        case .pm(let uid, let name):
            PmChatView(uid: uid, peerName: name, peerAvatar: "")
        case .signIn:
            SignInView()
        case .favorites:
            FavoritesView()
        case .myThreads(let drafts):
            MyThreadsView(drafts: drafts)
        case .rankings:
            RankingsView()
        case .tags:
            TagsView()
        case .tagThreads(let id, let name):
            TagThreadsView(tagId: id, tagName: name)
        case .about:
            AboutView()
        }
    }
}

extension View {
    func withAppDestinations() -> some View {
        self.navigationDestination(for: Route.self) { route in
            AppRouteView(route: route)
        }
    }
}
