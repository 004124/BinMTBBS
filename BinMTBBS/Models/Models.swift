import Foundation

// MARK: - Errors

enum APIError: LocalizedError, Equatable {
    case notLoggedIn(String)
    case blocked(Int)
    case server(String)
    case network(String)
    case parse(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .notLoggedIn(let message):
            return message.isEmpty ? "登录状态已失效，请重新登录" : message
        case .blocked(let status):
            return "站点安全校验未通过（HTTP \(status)），请稍后重试或切换网络"
        case .server(let message):
            return message
        case .network(let message):
            return message
        case .parse(let message):
            return message
        case .cancelled:
            return "操作已取消"
        }
    }
}

// MARK: - Forum & threads

struct Forum: Identifiable, Hashable, Codable {
    let id: Int
    let name: String
    let icon: String
    let group: String
    let todayText: String?

    init(id: Int, name: String, icon: String = "", group: String = "", todayText: String? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.group = group
        self.todayText = todayText
    }
}

struct ForumGroup: Identifiable, Hashable, Codable {
    let name: String
    let forums: [Forum]
    var id: String { name }
}

struct ThreadSummary: Identifiable, Hashable, Codable {
    let tid: Int
    let title: String
    let excerpt: String
    let authorName: String
    let authorId: Int
    let avatar: String
    let level: String
    let timeText: String
    let forumName: String
    let forumId: Int
    let views: Int
    let replies: Int
    let likes: Int
    let images: [String]
    let isPinned: Bool
    let isDigest: Bool
    let isHot: Bool
    let isLocked: Bool

    var id: Int { tid }
    var url: URL { URL(string: "https://bbs.binmt.cc/thread-\(tid)-1-1.html")! }

    init(
        tid: Int,
        title: String,
        excerpt: String = "",
        authorName: String = "",
        authorId: Int = 0,
        avatar: String = "",
        level: String = "",
        timeText: String = "",
        forumName: String = "",
        forumId: Int = 0,
        views: Int = 0,
        replies: Int = 0,
        likes: Int = 0,
        images: [String] = [],
        isPinned: Bool = false,
        isDigest: Bool = false,
        isHot: Bool = false,
        isLocked: Bool = false
    ) {
        self.tid = tid
        self.title = title
        self.excerpt = excerpt
        self.authorName = authorName
        self.authorId = authorId
        self.avatar = avatar
        self.level = level
        self.timeText = timeText
        self.forumName = forumName
        self.forumId = forumId
        self.views = views
        self.replies = replies
        self.likes = likes
        self.images = images
        self.isPinned = isPinned
        self.isDigest = isDigest
        self.isHot = isHot
        self.isLocked = isLocked
    }
}

enum HomeFeedTab: String, CaseIterable, Identifiable {
    case hot = "hot"
    case newest = "newthread"
    case digest = "digest"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .hot: return "热门"
        case .newest: return "最新"
        case .digest: return "精华"
        }
    }
}

struct HomePortal: Hashable, Codable {
    var hotForums: [Forum] = []
    var topThreads: [ThreadSummary] = []
    var ticker: [ThreadSummary] = []
    var statsItems: [String] = []
}

struct ThreadListPage: Hashable, Codable {
    var threads: [ThreadSummary] = []
    var pinned: [ThreadSummary] = []
    var page: Int = 1
    var totalPages: Int = 1
    var forum: Forum?
    var forumDescription: String = ""
    var forumStatsText: String = ""
    var pageTitle: String = ""
}

enum ForumSort: String, CaseIterable, Identifiable, Hashable {
    case all
    case latest
    case hot
    case digest
    case newest
    case replies
    case views

    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部"
        case .latest: return "最新"
        case .hot: return "热门"
        case .digest: return "精华"
        case .newest: return "发帖时间"
        case .replies: return "回复/查看"
        case .views: return "查看"
        }
    }
}

// MARK: - Post content

struct InlineRun: Hashable, Codable {
    var text: String
    var bold: Bool = false
    var italic: Bool = false
    var underline: Bool = false
    var strike: Bool = false
    var colorHex: String? = nil
    var backgroundHex: String? = nil
    var link: String? = nil
    var size: Int? = nil
    var monospace: Bool = false

    init(
        text: String,
        bold: Bool = false,
        italic: Bool = false,
        underline: Bool = false,
        strike: Bool = false,
        colorHex: String? = nil,
        backgroundHex: String? = nil,
        link: String? = nil,
        size: Int? = nil,
        monospace: Bool = false
    ) {
        self.text = text
        self.bold = bold
        self.italic = italic
        self.underline = underline
        self.strike = strike
        self.colorHex = colorHex
        self.backgroundHex = backgroundHex
        self.link = link
        self.size = size
        self.monospace = monospace
    }
}

struct ImageItem: Hashable, Codable {
    let url: String
    let thumb: String?
    let link: String?

    init(url: String, thumb: String? = nil, link: String? = nil) {
        self.url = url
        self.thumb = thumb
        self.link = link
    }
}

struct AttachmentItem: Hashable, Codable {
    let title: String
    let size: String
    let url: String
    let icon: String?
    let costCoins: Int
}

struct CommentItem: Identifiable, Hashable, Codable {
    let id: String
    let author: String
    let uid: Int
    let text: String
    let time: String
}

struct MediaLink: Hashable, Codable {
    let title: String
    let url: String
    let kind: String
    let cover: String?
}

struct TableCell: Hashable, Codable {
    var runs: [InlineRun]
    var colspan: Int
    var isHeader: Bool
}

struct TableBlock: Hashable, Codable {
    var header: [TableCell]?
    var rows: [[TableCell]]
}

indirect enum ContentBlock: Hashable, Codable {
    case paragraph([InlineRun])
    case heading(Int, [InlineRun])
    case image([ImageItem])
    case code(String)
    case quote(author: String?, blocks: [ContentBlock])
    case list(ordered: Bool, items: [[ContentBlock]])
    case table(TableBlock)
    case attachment(AttachmentItem)
    case media(MediaLink)
    case divider
    case notice(String)
}

struct Author: Hashable, Codable {
    var uid: Int
    var name: String
    var avatar: String
    var level: String
    var gender: String?

    init(uid: Int = 0, name: String = "", avatar: String = "", level: String = "", gender: String? = nil) {
        self.uid = uid
        self.name = name
        self.avatar = avatar
        self.level = level
        self.gender = gender
    }

    var avatarURL: URL? {
        if !avatar.isEmpty { return URL(string: avatar) }
        return Author.avatarURL(for: uid)
    }

    static func avatarURL(for uid: Int) -> URL? {
        guard uid > 0 else { return nil }
        let padded = String(format: "%09d", uid)
        let s = Array(padded)
        let path = "https://cdn.binmt.cc/uc_server/data/avatar/\(String(s[0..<3]))/\(String(s[3..<5]))/\(String(s[5..<7]))/\(String(s[7..<9]))_avatar_middle.jpg"
        return URL(string: path)
    }
}

struct Post: Identifiable, Hashable, Codable {
    let pid: Int
    let tid: Int
    var author: Author
    var time: String
    var location: String
    var floor: String
    var isOP: Bool
    var isPinned: Bool
    var isFirst: Bool
    var blocks: [ContentBlock]
    var likes: Int
    var isLiked: Bool
    var comments: [CommentItem]

    var id: Int { pid }
}

struct ThreadDetail: Hashable, Codable {
    var tid: Int
    var fid: Int
    var title: String
    var forumName: String
    var author: Author
    var timeText: String
    var viewsText: String
    var replyCount: Int
    var likeCount: Int
    var isLiked: Bool
    var isFavorited: Bool
    var isFollowingAuthor: Bool
    var isLocked: Bool
    var isDigest: Bool
    var formhash: String
    var page: Int
    var totalPages: Int
    var posts: [Post]
    var tags: [String]
    var rewards: [String]
}

struct ComposeInfo: Hashable, Codable {
    var fid: Int
    var forumName: String
    var formhash: String
    var uploadHash: String
    var uid: Int
    var requiresCaptcha: Bool
    var notice: String
    var formAction: String = ""
    var hiddenFields: [String: String] = [:]
}

struct ReplyContext: Hashable, Codable {
    var noticeAuthor: String = ""
    var noticeTrim: String = ""
    var noticeAuthorMsg: String = ""
}

// MARK: - Users

struct UserProfile: Identifiable, Hashable, Codable {
    var uid: Int
    var username: String
    var avatar: String
    var level: String
    var groupTitle: String
    var gender: String
    var popularity: Int
    var followingCount: Int?
    var followerCount: Int?
    var posts: Int?
    var replies: Int?
    var friends: Int?
    var credits: String
    var coins: String
    var prestige: String
    var goodRating: String
    var onlineHours: String
    var regTime: String
    var lastVisit: String
    var signature: String
    var bio: String
    var isFollowing: Bool
    var isBlocked: Bool
    var isSelf: Bool
    var formhash: String

    var id: Int { uid }
    var avatarURL: URL? {
        if !avatar.isEmpty { return URL(string: avatar) }
        return Author.avatarURL(for: uid)
    }

    static let empty = UserProfile(
        uid: 0, username: "", avatar: "", level: "", groupTitle: "", gender: "",
        popularity: 0, followingCount: nil, followerCount: nil, posts: nil, replies: nil, friends: nil,
        credits: "", coins: "", prestige: "", goodRating: "", onlineHours: "",
        regTime: "", lastVisit: "", signature: "", bio: "", isFollowing: false,
        isBlocked: false, isSelf: false, formhash: ""
    )
}

// MARK: - Private messages & notices

struct PmConversation: Identifiable, Hashable, Codable {
    var uid: Int
    var name: String
    var avatar: String
    var preview: String
    var time: String
    var unread: Bool

    var id: Int { uid }
}

struct PmMessage: Identifiable, Hashable, Codable {
    var id: String
    var author: String
    var uid: Int
    var time: String
    var text: String
    var html: String
    var isMine: Bool
}

struct PmChatPage: Hashable, Codable {
    var peerUid: Int
    var peerName: String
    var peerAvatar: String
    var messages: [PmMessage]
    var formhash: String
    var pmid: String
}

enum NoticeView: String, CaseIterable, Identifiable {
    case interactive
    case mypost
    case system
    case app

    var id: String { rawValue }
    var title: String {
        switch self {
        case .interactive: return "互动"
        case .mypost: return "我的帖子"
        case .system: return "系统"
        case .app: return "应用"
        }
    }
}

enum NoticeTarget: Hashable, Codable {
    case thread(tid: Int, pid: Int?)
    case user(uid: Int)
    case pm(uid: Int)
    case none
}

struct NoticeItem: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let time: String
    let avatar: String
    let target: NoticeTarget
    let kind: String
}

// MARK: - Sign in, ranks, tags, search

struct SignState: Hashable, Codable {
    var username: String = ""
    var avatar: String = ""
    var levelTitle: String = ""
    var todayRank: String = "0"
    var consecutiveDays: String = "0"
    var totalDays: String = "0"
    var signedToday: Bool = false
    var formhash: String = ""
    var rulesText: String = ""
}

struct SignResult: Hashable, Codable {
    var alreadySigned: Bool
    var message: String
    var state: SignState?
}

struct RankEntry: Identifiable, Hashable, Codable {
    var rank: Int
    var uid: Int
    var name: String
    var avatar: String
    var valueText: String
    var groupTitle: String

    var id: Int { rank }
}

enum RankKind: String, CaseIterable, Identifiable {
    case credit
    case post
    case onlinetime
    case beauty
    case handsome

    var id: String { rawValue }
    var title: String {
        switch self {
        case .credit: return "积分榜"
        case .post: return "发帖榜"
        case .onlinetime: return "活跃榜"
        case .beauty: return "美女榜"
        case .handsome: return "帅哥榜"
        }
    }
    var query: [String: String] {
        switch self {
        case .credit: return ["type": "member", "view": "credit"]
        case .post: return ["type": "member", "view": "post"]
        case .onlinetime: return ["type": "member", "view": "onlinetime", "orderby": "all"]
        case .beauty: return ["type": "member", "view": "beauty"]
        case .handsome: return ["type": "member", "view": "handsome"]
        }
    }
}

struct TagItem: Identifiable, Hashable, Codable {
    var id: Int
    var name: String
}

struct SearchState: Hashable, Codable {
    var keyword: String
    var fid: Int?
    var searchId: String?
    var items: [ThreadSummary]
}

struct SearchPage: Hashable, Codable {
    var items: [ThreadSummary]
    var page: Int
    var totalPages: Int
    var notice: String
}

// MARK: - Auth forms

struct LoginFormInfo: Hashable, Codable {
    var action: String
    var hiddenFields: [String: String]
    var hasCaptcha: Bool
    var questionPrompt: String
}

struct RegisterField: Hashable, Codable {
    var name: String
    var placeholder: String
    var kind: String
    var value: String
}

struct RegisterFormInfo: Hashable, Codable {
    var action: String
    var hiddenFields: [String: String]
    var fields: [RegisterField]
}

struct CaptchaChallenge: Hashable, Codable {
    var imageURL: String
    var hash: String
    var fieldName: String
}

// MARK: - Favorites

struct FavoriteItem: Identifiable, Hashable, Codable {
    var id: String
    var tid: Int
    var favid: String
    var title: String
    var excerpt: String
    var forumName: String
    var timeText: String
}
