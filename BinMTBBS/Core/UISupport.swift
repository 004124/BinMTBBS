import SwiftUI
import UIKit

// MARK: - App links

enum AppLinks {
    /// 本项目的开源仓库地址
    static let repositoryURL = URL(string: "https://github.com/004124/BinMTBBS")!
    static let repositoryDisplay = "github.com/004124/BinMTBBS"
    /// 开发者（作者）的 MT论坛主页
    static let developerUID = 124423
    static let developerProfileURL = URL(string: "https://bbs.binmt.cc/home.php?mod=space&uid=124423&do=profile")!
    static let developerProfileDisplay = "UID 124423"
}

// MARK: - Colors

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        if value.count == 3 { value = value.map { "\($0)\($0)" }.joined() }
        var number: UInt64 = 0
        Scanner(string: value).scanHexInt64(&number)
        let r, g, b, a: Double
        if value.count == 8 {
            r = Double((number >> 24) & 0xFF) / 255
            g = Double((number >> 16) & 0xFF) / 255
            b = Double((number >> 8) & 0xFF) / 255
            a = Double(number & 0xFF) / 255
        } else {
            r = Double((number >> 16) & 0xFF) / 255
            g = Double((number >> 8) & 0xFF) / 255
            b = Double(number & 0xFF) / 255
            a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    static let mtAccent = Color(hex: "#2F8BFF")
    static let mtAccentEnd = Color(hex: "#5B6CFF")
    static let mtGreen = Color(hex: "#22C55E")
    static let mtOrange = Color(hex: "#FF9F43")
    static let mtRed = Color(hex: "#FF5A5F")
    static let mtPurple = Color(hex: "#8B5CF6")

    static let mtBackground = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.043, green: 0.055, blue: 0.078, alpha: 1)
            : UIColor(red: 0.953, green: 0.961, blue: 0.980, alpha: 1)
    })
    static let mtCard = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.082, green: 0.102, blue: 0.137, alpha: 1)
            : UIColor.white
    })
    static let mtCardAlt = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.118, green: 0.145, blue: 0.192, alpha: 1)
            : UIColor(red: 0.941, green: 0.953, blue: 0.973, alpha: 1)
    })
    static let mtText = Color(uiColor: .label)
    static let mtSecondary = Color(uiColor: .secondaryLabel)
    static let mtTertiary = Color(uiColor: .tertiaryLabel)
    static let mtSeparator = Color(uiColor: .separator).opacity(0.55)

    static let mtAccentGradient = LinearGradient(
        colors: [Color(hex: "#2F8BFF"), Color(hex: "#5B6CFF")],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let mtWarmGradient = LinearGradient(
        colors: [Color(hex: "#FF9F43"), Color(hex: "#FF5A5F")],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let mtGreenGradient = LinearGradient(
        colors: [Color(hex: "#22C55E"), Color(hex: "#10B981")],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

extension Color {
    /// 内容里的 HTML 颜色（十六进制）转 SwiftUI Color；解析失败返回 nil。
    init?(forumHex: String?) {
        guard let value = forumHex, value.hasPrefix("#") else { return nil }
        let hex = String(value.dropFirst())
        guard hex.count == 6 || hex.count == 8, hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        self.init(hex: value)
    }
}

// MARK: - Toast

enum ToastStyle {
    case success, error, info

    var symbol: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        }
    }
    var tint: Color {
        switch self {
        case .success: return .mtGreen
        case .error: return .mtRed
        case .info: return .mtAccent
        }
    }
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let style: ToastStyle
}

struct ToastView: View {
    let message: ToastMessage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: message.style.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(message.style.tint)
            Text(message.text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.mtText)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Capsule().fill(Color.mtCard.opacity(0.86)))
        .overlay(Capsule().stroke(Color.mtSeparator, lineWidth: 0.5))
        .shadow(color: Color.black.opacity(0.16), radius: 16, x: 0, y: 8)
        .padding(.horizontal, 24)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

// MARK: - Image loading

final class ImageMemoryCache {
    static let shared = ImageMemoryCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.totalCostLimit = 96 * 1024 * 1024
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 240 * 1024 * 1024, diskPath: "mtbbs-images")
    }

    func image(for url: String) -> UIImage? {
        cache.object(forKey: url as NSString)
    }

    func store(_ image: UIImage, for url: String) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: url as NSString, cost: cost)
    }

    func clear() {
        cache.removeAllObjects()
        URLCache.shared.removeAllCachedResponses()
    }
}

struct RemoteImage: View {
    let url: String?
    var contentMode: ContentMode = .fill
    var placeholderColor: Color = Color.mtCardAlt

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            placeholderColor
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else if failed {
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.mtTertiary)
            }
        }
        .task(id: url) { await load() }
    }

    @MainActor
    private func load() async {
        failed = false
        guard let url = url?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty, let resolved = URL(string: url) else {
            image = nil
            failed = true
            return
        }
        if let cached = ImageMemoryCache.shared.image(for: url) {
            image = cached
            return
        }
        image = nil
        var request = URLRequest(url: resolved)
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://bbs.binmt.cc/", forHTTPHeaderField: "Referer")
        request.timeoutInterval = 25
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled else { return }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), let decoded = UIImage(data: data) else {
                failed = true
                return
            }
            ImageMemoryCache.shared.store(decoded, for: url)
            withAnimation(.easeOut(duration: 0.2)) { image = decoded }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

// MARK: - Avatar

struct AvatarView: View {
    let url: String?
    let uid: Int
    let name: String
    var size: CGFloat = 40

    private var resolvedURL: String? {
        if let url = url, !url.isEmpty { return url }
        return Author.avatarURL(for: uid)?.absoluteString
    }

    private var palette: [Color] {
        let palettes: [[Color]] = [
            [Color(hex: "#3B82F6"), Color(hex: "#6366F1")],
            [Color(hex: "#F97316"), Color(hex: "#EF4444")],
            [Color(hex: "#10B981"), Color(hex: "#0EA5E9")],
            [Color(hex: "#8B5CF6"), Color(hex: "#EC4899")],
            [Color(hex: "#F59E0B"), Color(hex: "#F97316")],
            [Color(hex: "#06B6D4"), Color(hex: "#3B82F6")]
        ]
        let seed = (uid > 0 ? uid : abs(name.hashValue)) % palettes.count
        return palettes[seed]
    }

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(1)).uppercased()
    }

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing))
            Text(initial.isEmpty ? "M" : initial)
                .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            RemoteImage(url: resolvedURL, contentMode: .fill, placeholderColor: .clear)
                .frame(width: size, height: size)
                .clipShape(Circle())
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.6))
    }
}

// MARK: - Badges & chips

struct LevelBadge: View {
    let text: String
    var compact: Bool = false

    private var levelNumber: Int {
        if let groups = regexGroups("Lv\\.?\\s*(\\d+)", in: text), let n = Int(groups[1]) { return n }
        return 0
    }

    private var color: Color {
        switch levelNumber {
        case 8...: return Color(hex: "#EF4444")
        case 6...7: return Color(hex: "#F97316")
        case 4...5: return Color(hex: "#3B82F6")
        case 1...3: return Color(hex: "#10B981")
        default: return Color.mtSecondary
        }
    }

    var body: some View {
        if !text.isEmpty {
            Text(compact ? text.replacingOccurrences(of: "Lv.", with: "Lv") : text)
                .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .padding(.horizontal, compact ? 5 : 7)
                .padding(.vertical, compact ? 1.5 : 2.5)
                .background(color.opacity(0.13), in: Capsule())
                .lineLimit(1)
        }
    }
}

struct TagChip: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color = .mtAccent
    var filled: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage = systemImage {
                Image(systemName: systemImage).font(.system(size: 10, weight: .bold))
            }
            Text(text).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(filled ? Color.white : tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)), in: Capsule())
    }
}

struct IconCircleButton: View {
    let systemImage: String
    var size: CGFloat = 38
    var tint: Color = .mtText
    var background: Color = .mtCard
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .adaptiveGlassCircle()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = true
    var height: CGFloat = 48

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if #available(iOS 26.0, *) {
            configuration.label
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .padding(.horizontal, fullWidth ? 0 : 20)
                .glassEffect(.regular.tint(Color.mtAccent).interactive(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .opacity(configuration.isPressed ? 0.84 : 1)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
        } else {
            configuration.label
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .padding(.horizontal, fullWidth ? 0 : 20)
                .background(Color.mtAccentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(configuration.isPressed ? 0.82 : 1)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    var height: CGFloat = 42
    var tint: Color = .mtText

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if #available(iOS 26.0, *) {
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .padding(.horizontal, 16)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .opacity(configuration.isPressed ? 0.78 : 1)
        } else {
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: height)
                .padding(.horizontal, 16)
                .background(Color.mtCardAlt, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.mtSeparator, lineWidth: 0.5))
                .opacity(configuration.isPressed ? 0.75 : 1)
        }
    }
}

struct SoftIconButtonStyle: ButtonStyle {
    var tint: Color = .mtAccent
    var active: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(active ? Color.white : tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(active ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.11)), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Cards & states

extension View {
    func cardStyle(padding: CGFloat = 14, radius: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .background(Color.mtCard, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.mtSeparator.opacity(0.6), lineWidth: 0.5))
    }

    func subtleShadow() -> some View {
        self.shadow(color: Color.black.opacity(0.045), radius: 10, x: 0, y: 4)
    }
}

struct LoadingStateView: View {
    var text: String = "加载中…"
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(.mtAccent)
            Text(text).font(.system(size: 13)).foregroundStyle(Color.mtSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
    }
}

struct ErrorStateView: View {
    let message: String
    var retryTitle: String = "重试"
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.mtRed.opacity(0.1)).frame(width: 54, height: 54)
                Image(systemName: "wifi.exclamationmark").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.mtRed)
            }
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(Color.mtSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Button(retryTitle, action: retry)
                .buttonStyle(SecondaryButtonStyle(fullWidth: false, height: 38))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.vertical, 40)
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    var message: String = ""
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.mtAccent.opacity(0.1)).frame(width: 62, height: 62)
                Image(systemName: systemImage).font(.system(size: 25, weight: .medium)).foregroundStyle(Color.mtAccent)
            }
            Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.mtText)
            if !message.isEmpty {
                Text(message).font(.system(size: 13)).foregroundStyle(Color.mtSecondary).multilineTextAlignment(.center).lineSpacing(3)
            }
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action).buttonStyle(SecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.vertical, 42)
    }
}

// MARK: - Flow layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let result = arrange(width: width, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            maxWidth = max(maxWidth, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: min(maxWidth, width), height: y + rowHeight), points)
    }
}

// MARK: - Share sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Haptics

enum Haptics {
    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "mtbbs.haptics") as? Bool ?? true
    }

    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

// MARK: - Small reusable pieces

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if let systemImage = systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.mtAccent)
            }
            Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(Color.mtText)
            if let subtitle = subtitle {
                Text(subtitle).font(.system(size: 12)).foregroundStyle(Color.mtSecondary)
            }
            Spacer()
        }
    }
}

struct PillTabBar<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    var tint: Color = .mtAccent

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selection = item.0 }
                    Haptics.selection()
                } label: {
                    Text(item.1)
                        .font(.system(size: 13.5, weight: selection == item.0 ? .semibold : .medium))
                        .foregroundStyle(selection == item.0 ? Color.white : Color.mtSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selection == item.0 ? AnyShapeStyle(tint) : AnyShapeStyle(Color.clear), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .systemGlassCapsuleSurface()
    }
}

struct PressableCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct DividerLine: View {
    var body: some View {
        Rectangle().fill(Color.mtSeparator).frame(height: 0.6)
    }
}

// MARK: - System Liquid Glass helpers (iOS 26+)

/// 与系统 Liquid Glass 协作的悬浮胶囊表面；iOS 26 以下退回毛玻璃材质胶囊。
extension View {
    @ViewBuilder
    func systemGlassBar() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.72), Color.white.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
                .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
        }
    }

    @ViewBuilder
    func systemGlassCapsuleSurface() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule(style: .continuous))
        } else {
            self.background(Color.mtCardAlt, in: Capsule(style: .continuous))
        }
    }

    @ViewBuilder
    func adaptiveGlassCircle(darkFallback: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Circle())
        } else {
            self
                .background(darkFallback ? Color.black.opacity(0.5) : Color.mtCard, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(darkFallback ? 0 : 0.35), lineWidth: 0.6))
        }
    }
}
