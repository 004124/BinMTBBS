import SwiftUI
import UIKit

// MARK: - Attributed text builder

func forumAttributedString(_ runs: [InlineRun], baseSize: CGFloat = 15.5, forceBold: Bool = false, defaultColor: Color = .mtText) -> AttributedString {
    var result = AttributedString()
    for run in runs {
        guard !run.text.isEmpty else { continue }
        var piece = AttributedString(run.text)
        let size: CGFloat = {
            if let level = run.size {
                let sizes: [Int: CGFloat] = [1: 11, 2: 13, 3: 15, 4: 18, 5: 21, 6: 25, 7: 30]
                return (sizes[level] ?? baseSize) * (baseSize < 15 ? 0.93 : 1)
            }
            return baseSize
        }()
        var font = Font.system(size: size, weight: (run.bold || forceBold) ? .semibold : .regular, design: run.monospace ? .monospaced : .default)
        if run.italic { font = font.italic() }
        piece.font = font
        if run.underline { piece.underlineStyle = .single }
        if run.strike { piece.strikethroughStyle = .single }
        if let color = Color(forumHex: run.colorHex) {
            piece.foregroundColor = color
        } else {
            piece.foregroundColor = defaultColor
        }
        if let background = Color(forumHex: run.backgroundHex) {
            piece.backgroundColor = background.opacity(0.28)
        }
        if let link = run.link, let url = URL(string: link) {
            piece.link = url
            piece.foregroundColor = .mtAccent
            piece.underlineStyle = .single
        }
        result.append(piece)
    }
    return result
}

// MARK: - Image viewer

struct ImageViewerState: Identifiable {
    let id = UUID()
    let items: [ImageItem]
    var index: Int
}

struct ZoomableImage: View {
    let url: String
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        RemoteImage(url: url, contentMode: .fit, placeholderColor: .black)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(scale)
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(max(lastScale * value, 1), 4)
                    }
                    .onEnded { _ in
                        lastScale = scale
                        if scale < 1 {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { scale = 1; lastScale = 1 }
                        }
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                    if scale > 1.05 { scale = 1; lastScale = 1 } else { scale = 2; lastScale = 2 }
                }
            }
    }
}

struct ImageViewerView: View {
    let items: [ImageItem]
    @State var index: Int
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(items.indices, id: \.self) { i in
                    ZoomableImage(url: items[i].url)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.black.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    if items.count > 1 {
                        Text("\(index + 1) / \(items.count)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Color.black.opacity(0.5), in: Capsule())
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: items[index].url) { app.handleURL(url) }
                    } label: {
                        Image(systemName: "safari")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.black.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
                if items.count > 1 {
                    HStack(spacing: 5) {
                        ForEach(items.indices, id: \.self) { i in
                            Circle()
                                .fill(i == index ? Color.white : Color.white.opacity(0.35))
                                .frame(width: i == index ? 7 : 5, height: i == index ? 7 : 5)
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .statusBarHidden(true)
    }
}

// MARK: - Public post content view

struct PostContentView: View {
    let blocks: [ContentBlock]
    var compact: Bool = false
    var referer: String = "https://bbs.binmt.cc/"
    @State private var viewer: ImageViewerState?

    var body: some View {
        BlocksStack(blocks: blocks, compact: compact, referer: referer) { items, index in
            viewer = ImageViewerState(items: items, index: index)
        }
        .fullScreenCover(item: $viewer) { state in
            ImageViewerView(items: state.items, index: state.index)
                .environmentObject(AppState.shared)
        }
    }
}

struct BlocksStack: View {
    let blocks: [ContentBlock]
    var compact: Bool = false
    var referer: String = "https://bbs.binmt.cc/"
    let onOpenImage: ([ImageItem], Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            ForEach(blocks.indices, id: \.self) { index in
                BlockRow(block: blocks[index], compact: compact, referer: referer, onOpenImage: onOpenImage)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BlockRow: View {
    let block: ContentBlock
    var compact: Bool
    let referer: String
    let onOpenImage: ([ImageItem], Int) -> Void
    @EnvironmentObject private var app: AppState

    @ViewBuilder
    var body: some View {
        switch block {
        case .paragraph(let runs):
            Text(forumAttributedString(runs, baseSize: compact ? 13.5 : 15.5))
                .lineSpacing(compact ? 3 : 4.5)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

        case .heading(let level, let runs):
            let size: CGFloat = [1: 23, 2: 20, 3: 18, 4: 17, 5: 16, 6: 15.5][level] ?? 17
            HStack(alignment: .top, spacing: 8) {
                if level <= 2 {
                    RoundedRectangle(cornerRadius: 2).fill(Color.mtAccentGradient).frame(width: 3.5, height: size + 3)
                }
                Text(forumAttributedString(runs, baseSize: size, forceBold: true))
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 4)

        case .image(let items):
            imageGrid(items)

        case .code(let code):
            CodeBlockView(code: code)

        case .quote(let author, let nested):
            HStack(alignment: .top, spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.mtAccent.opacity(0.7))
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 6) {
                    if let author = author, !author.isEmpty {
                        Text(author)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.mtSecondary)
                            .lineLimit(2)
                    }
                    AnyView(BlocksStack(blocks: nested, compact: true, referer: referer, onOpenImage: onOpenImage))
                }
                .padding(11)
            }
            .background(Color.mtCardAlt, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

        case .list(let ordered, let items):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(items.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(ordered ? "\(index + 1)." : "•")
                            .font(.system(size: compact ? 12.5 : 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.mtAccent)
                            .frame(width: ordered ? 24 : 14, alignment: .leading)
                        AnyView(BlocksStack(blocks: items[index], compact: true, referer: referer, onOpenImage: onOpenImage))
                    }
                }
            }

        case .table(let table):
            ForumTableBlockView(table: table, compact: compact)

        case .attachment(let item):
            AttachmentBlockView(item: item, referer: referer)

        case .media(let link):
            Button {
                Haptics.tap()
                if let url = URL(string: link.url) { app.handleURL(url) }
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.mtAccent.opacity(0.12))
                            .frame(width: 42, height: 42)
                        Image(systemName: link.kind == "audio" ? "waveform" : "play.rectangle.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color.mtAccent)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(link.title.isEmpty ? "媒体内容" : link.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.mtText)
                            .lineLimit(2)
                        Text(URL(string: link.url)?.host ?? "外部媒体")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.mtSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right.square").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mtAccent)
                }
                .padding(10)
                .background(Color.mtCardAlt, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)

        case .divider:
            Rectangle().fill(Color.mtSeparator).frame(height: 1).padding(.vertical, 4)

        case .notice(let text):
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.mtOrange)
                    .padding(.top, 1)
                Text(text)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.mtSecondary)
                    .lineSpacing(2)
            }
            .padding(.horizontal, 11).padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.mtOrange.opacity(0.09), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }

    private func imageGrid(_ items: [ImageItem]) -> some View {
        let columns = items.count == 1 ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        let height: CGFloat = items.count == 1 ? 210 : 118
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(items.indices, id: \.self) { index in
                Button {
                    Haptics.tap()
                    onOpenImage(items, index)
                } label: {
                    RemoteImage(url: items[index].thumb ?? items[index].url, contentMode: .fill, placeholderColor: Color.mtCardAlt)
                        .frame(maxWidth: .infinity)
                        .frame(height: items.count == 1 ? nil : height)
                        .frame(minHeight: items.count == 1 ? height : nil, maxHeight: items.count == 1 ? 300 : height)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.mtSeparator.opacity(0.5), lineWidth: 0.5))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(5)
                                .background(Color.black.opacity(0.45), in: Circle())
                                .padding(5)
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Code block

struct CodeBlockView: View {
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 5) {
                    Circle().fill(Color(hex: "#FF5F57")).frame(width: 8, height: 8)
                    Circle().fill(Color(hex: "#FEBC2E")).frame(width: 8, height: 8)
                    Circle().fill(Color(hex: "#28C840")).frame(width: 8, height: 8)
                    Text("代码").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.white.opacity(0.62)).padding(.leading, 3)
                }
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    Haptics.success()
                    withAnimation { copied = true }
                    Task {
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        withAnimation { copied = false }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 10, weight: .semibold))
                        Text(copied ? "已复制" : "复制").font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(copied ? Color.mtGreen : Color.white.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.white.opacity(0.05))

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color(hex: "#DDE6F5"))
                    .lineSpacing(3)
                    .padding(12)
                    .textSelection(.enabled)
            }
        }
        .background(Color(hex: "#10151F"), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.5))
    }
}

// MARK: - Table

struct ForumTableBlockView: View {
    let table: TableBlock
    var compact: Bool

    private var columnCount: Int {
        let headerCount = table.header?.reduce(0) { $0 + max(1, $1.colspan) } ?? 0
        let rowMax = table.rows.map { $0.reduce(0) { $0 + max(1, $1.colspan) } }.max() ?? 0
        return max(1, max(headerCount, rowMax))
    }

    private var columnWidths: [CGFloat] {
        var weights = Array(repeating: 7.0, count: columnCount)
        func consider(_ rows: [[TableCell]]) {
            for row in rows {
                var column = 0
                for cell in row {
                    let length = Double(cell.runs.map { $0.text }.joined().count)
                    let weight = min(max(length * 0.9, 5.5), 34)
                    if cell.colspan <= 1, column < weights.count {
                        weights[column] = max(weights[column], weight)
                    }
                    column += max(1, cell.colspan)
                }
            }
        }
        if let header = table.header { consider([header]) }
        consider(table.rows)
        let scale = compact ? 6.7 : 7.4
        return weights.map { CGFloat($0 * scale) }
    }

    var body: some View {
        let widths = columnWidths
        let spacing: CGFloat = 0
        ScrollView(.horizontal, showsIndicators: true) {
            VStack(alignment: .leading, spacing: spacing) {
                if let header = table.header {
                    rowView(header, widths: widths, isHeader: true)
                }
                ForEach(table.rows.indices, id: \.self) { index in
                    rowView(table.rows[index], widths: widths, isHeader: false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.mtSeparator, lineWidth: 0.8))
        }
    }

    private func rowView(_ cells: [TableCell], widths: [CGFloat], isHeader: Bool) -> some View {
        let cellWidths = computedCellWidths(cells, widths: widths)
        return HStack(spacing: 0) {
            ForEach(cells.indices, id: \.self) { index in
                let cell = cells[index]
                let width = cellWidths[index]
                let text = forumAttributedString(cell.runs, baseSize: compact ? 11.5 : 12.5, forceBold: isHeader || cell.isHeader)
                Text(text)
                    .lineSpacing(2)
                    .frame(width: max(width, 40) - 16, alignment: .leading)
                    .padding(8)
                    .background(isHeader ? Color.mtAccent.opacity(0.10) : (index % 2 == 0 ? Color.clear : Color.mtCardAlt.opacity(0.35)))
                    .overlay(Rectangle().stroke(Color.mtSeparator.opacity(0.55), lineWidth: 0.4))
            }
        }
    }

    private func computedCellWidths(_ cells: [TableCell], widths: [CGFloat]) -> [CGFloat] {
        var result: [CGFloat] = []
        var column = 0
        for cell in cells {
            let span = max(1, cell.colspan)
            let start = min(column, max(0, widths.count - 1))
            let end = min(column + span, widths.count)
            let width = start < end ? widths[start..<end].reduce(0, +) : (widths.last ?? 80)
            result.append(width)
            column += span
        }
        return result
    }
}

// MARK: - Attachment

struct DownloadedFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct AttachmentBlockView: View {
    let item: AttachmentItem
    let referer: String
    @EnvironmentObject private var app: AppState
    @State private var isDownloading = false
    @State private var shareItem: DownloadedFile?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.mtAccent.opacity(0.11))
                        .frame(width: 42, height: 42)
                    if let iconString = item.icon, let url = URL(string: iconString) {
                        RemoteImage(url: iconString, contentMode: .fit, placeholderColor: .clear)
                            .frame(width: 25, height: 25)
                    } else {
                        Image(systemName: "paperclip").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.mtAccent)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.mtText)
                        .lineLimit(2)
                    Text(item.size.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.mtSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                if isDownloading {
                    ProgressView().tint(.mtAccent)
                } else {
                    Button {
                        Haptics.tap()
                        Task { await download() }
                    } label: {
                        Label("下载", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.mtAccent)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(Color.mtAccent.opacity(0.11), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            if item.costCoins > 0 {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11))
                    Text("下载将扣除 \(item.costCoins) 金币").font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(Color.mtOrange)
            }
        }
        .padding(11)
        .background(Color.mtCardAlt, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .sheet(item: $shareItem) { file in
            ShareSheet(items: [file.url])
        }
    }

    @MainActor
    private func download() async {
        if item.url.lowercased().contains("action=login") || !app.isLoggedIn {
            // 免费附件游客也能下；只有明确要求登录或付费附件才提示登录
            if item.costCoins > 0 {
                app.openLogin(reason: "下载付费附件需要登录")
                return
            }
        }
        isDownloading = true
        do {
            let url = try await app.api.downloadAttachment(urlString: item.url, referer: referer, filename: item.title)
            Haptics.success()
            app.showToast("附件已下载，可选择保存或分享")
            shareItem = DownloadedFile(url: url)
        } catch {
            if let apiError = error as? APIError, case .notLoggedIn = apiError {
                app.openLogin(reason: "登录后即可下载附件")
            } else {
                app.errorToast(error)
            }
        }
        isDownloading = false
    }
}
