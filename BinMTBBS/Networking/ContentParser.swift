import Foundation

// MARK: - Inline style

private struct InlineStyle: Equatable {
    var bold = false
    var italic = false
    var underline = false
    var strike = false
    var monospace = false
    var colorHex: String?
    var backgroundHex: String?
    var link: String?
    var size: Int?

    func applying(_ node: HTMLNode, tag: String) -> InlineStyle {
        var next = self
        switch tag {
        case "strong", "b":
            next.bold = true
        case "em", "i":
            next.italic = true
        case "u", "ins":
            next.underline = true
        case "s", "strike", "del":
            next.strike = true
        case "code", "kbd", "samp", "tt":
            next.monospace = true
        case "a":
            let href = node.attr("href").trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = href.lowercased()
            if !href.isEmpty && !lower.hasPrefix("javascript:") && !lower.hasPrefix("#") {
                next.link = ContentParser.absoluteURL(href)
            }
        case "font":
            if let color = ContentParser.parseColor(node.attr("color")) { next.colorHex = color }
            if let size = Int(node.attr("size").trimmingCharacters(in: .whitespaces)), (1...7).contains(size) { next.size = size }
        default:
            break
        }
        let style = node.attr("style")
        if !style.isEmpty {
            let css = ContentParser.parseStyle(style)
            if let color = css["color"], let hex = ContentParser.parseColor(color) { next.colorHex = hex }
            if let bg = css["background-color"] ?? css["background"], let hex = ContentParser.parseColor(bg) { next.backgroundHex = hex }
            if css["font-weight"]?.lowercased() == "bold" || css["font-weight"] == "700" || css["font-weight"] == "600" { next.bold = true }
            if css["font-style"]?.lowercased() == "italic" { next.italic = true }
            if let deco = css["text-decoration"]?.lowercased(), deco.contains("underline") { next.underline = true }
            if let deco = css["text-decoration"]?.lowercased(), deco.contains("line-through") { next.strike = true }
        }
        return next
    }
}

// MARK: - Content parser

enum ContentParser {
    static let baseURL = "https://bbs.binmt.cc/"

    static func parse(_ node: HTMLNode) -> [ContentBlock] {
        let builder = ContentBuilder(style: InlineStyle())
        return builder.build(childrenOf: node, skip: [])
    }

    static func parseFragment(_ html: String) -> [ContentBlock] {
        let root = HTMLParser.parse(html)
        return parse(root)
    }

    static func parsePostBody(_ node: HTMLNode) -> [ContentBlock] {
        // 有些模板把正文放在 .comiis_message_table 里，有些直接放在 .comiis_messages 下。
        if let table = node.first(where: { $0.hasClass("comiis_message_table") }) {
            let blocks = parse(table)
            if !blocks.isEmpty { return blocks }
        }
        return parse(node)
    }

    // MARK: Helpers shared with the builder

    static func absoluteURL(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return "" }
        if value.hasPrefix("//") { return "https:" + value }
        if value.lowercased().hasPrefix("http://") || value.lowercased().hasPrefix("https://") { return value }
        if value.hasPrefix("mailto:") || value.hasPrefix("tel:") { return value }
        if value.hasPrefix("/") { return "https://bbs.binmt.cc" + value }
        if let url = URL(string: value, relativeTo: URL(string: baseURL)!)?.absoluteURL { return url.absoluteString }
        return value
    }

    static func parseStyle(_ style: String) -> [String: String] {
        var result: [String: String] = [:]
        for part in style.split(separator: ";") {
            let pieces = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if pieces.count == 2 {
                result[pieces[0].lowercased()] = pieces[1]
            }
        }
        return result
    }

    static func parseColor(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        value = value.replacingOccurrences(of: "!important", with: "").trimmingCharacters(in: .whitespaces)
        if value.isEmpty { return nil }
        if value.hasPrefix("#") {
            let hex = String(value.dropFirst())
            if hex.count == 3 || hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) {
                if hex.count == 3 {
                    return "#" + hex.map { "\($0)\($0)" }.joined()
                }
                return "#" + hex
            }
            return nil
        }
        if value.hasPrefix("rgb") {
            let numbers = value.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
            if numbers.count >= 3 {
                return String(format: "#%02X%02X%02X", min(255, numbers[0]), min(255, numbers[1]), min(255, numbers[2]))
            }
        }
        let named: [String: String] = [
            "red": "#FF0000", "green": "#008000", "blue": "#0000FF", "black": "#000000",
            "white": "#FFFFFF", "gray": "#808080", "grey": "#808080", "orange": "#FFA500",
            "purple": "#800080", "pink": "#FFC0CB", "yellow": "#FFFF00", "cyan": "#00FFFF",
            "magenta": "#FF00FF", "brown": "#A52A2A", "silver": "#C0C0C0", "navy": "#000080",
            "teal": "#008080", "olive": "#808000", "lime": "#00FF00", "maroon": "#800000",
            "darkred": "#8B0000", "darkblue": "#00008B", "darkgreen": "#006400", "gold": "#FFD700",
            "transparent": "#00000000"
        ]
        return named[value]
    }

    static func isSmiley(_ node: HTMLNode) -> Bool {
        if !node.attr("smilieid").isEmpty { return true }
        let src = (node.attr("src") + node.attr("comiis_loadimages")).lowercased()
        return src.contains("/smiley/") || src.contains("smilies") || node.hasClass("smiley")
    }

    static func imageItem(from img: HTMLNode) -> ImageItem? {
        guard let raw = pickImageSource(img) else { return nil }
        let lower = raw.lowercased()
        if lower.contains("static/image/filetype") || lower.contains("static/image/common") || lower.contains("static/image/click") { return nil }
        if lower.contains("none.png") || lower.contains("comiis_loadimg") { return nil }
        let url = absoluteURL(raw)
        if url.isEmpty { return nil }
        var link: String?
        if let anchor = img.closest({ $0.tag == "a" && !$0.attr("href").isEmpty && !$0.attr("href").hasPrefix("javascript") }) {
            let href = absoluteURL(anchor.attr("href"))
            if !href.isEmpty && href != url { link = href }
        }
        return ImageItem(url: url, thumb: nil, link: link)
    }
}

// MARK: - Content builder

private final class ContentBuilder {
    var blocks: [ContentBlock] = []
    var current: [InlineRun] = []
    let baseStyle: InlineStyle

    init(style: InlineStyle) {
        self.baseStyle = style
    }

    func build(childrenOf node: HTMLNode, skip: Set<ObjectIdentifier>) -> [ContentBlock] {
        for child in node.children {
            switch child {
            case .text(let value):
                appendText(value, style: baseStyle)
            case .node(let n):
                if skip.contains(ObjectIdentifier(n)) { continue }
                process(n, style: baseStyle, skip: skip)
            }
        }
        flushParagraph()
        return normalize(blocks)
    }

    // MARK: Inline text

    private func makeRun(_ text: String, style: InlineStyle) -> InlineRun {
        InlineRun(
            text: text,
            bold: style.bold,
            italic: style.italic,
            underline: style.underline,
            strike: style.strike,
            colorHex: style.colorHex,
            backgroundHex: style.backgroundHex,
            link: style.link,
            size: style.size,
            monospace: style.monospace
        )
    }

    private func appendRun(_ run: InlineRun) {
        guard !run.text.isEmpty else { return }
        if var last = current.last, isSameStyle(last, run) {
            last.text += run.text
            current[current.count - 1] = last
        } else {
            current.append(run)
        }
    }

    private func isSameStyle(_ a: InlineRun, _ b: InlineRun) -> Bool {
        a.bold == b.bold && a.italic == b.italic && a.underline == b.underline && a.strike == b.strike &&
            a.colorHex == b.colorHex && a.backgroundHex == b.backgroundHex && a.link == b.link &&
            a.size == b.size && a.monospace == b.monospace
    }

    private func normalizedInline(_ raw: String) -> String {
        let cleaned = cleanForumText(raw)
        let collapsed = cleaned.replacingOccurrences(of: "[\\s]+", with: " ", options: .regularExpression)
        return collapsed
    }

    func appendText(_ raw: String, style: InlineStyle) {
        let text = normalizedInline(raw)
        guard !text.isEmpty else { return }
        appendRun(makeRun(text, style: style))
    }

    private func trimRuns(_ runs: [InlineRun]) -> [InlineRun] {
        var result = runs
        while let first = result.first {
            var copy = first
            copy.text = String(copy.text.drop(while: { $0 == " " || $0 == "\n" || $0 == "\t" }))
            if copy.text.isEmpty {
                result.removeFirst()
            } else {
                result[0] = copy
                break
            }
        }
        while let last = result.last {
            var copy = last
            copy.text = String(copy.text.reversed().drop(while: { $0 == " " || $0 == "\n" || $0 == "\t" }).reversed())
            if copy.text.isEmpty {
                result.removeLast()
            } else {
                result[result.count - 1] = copy
                break
            }
        }
        return result
    }

    func flushParagraph() {
        let runs = trimRuns(current)
        current.removeAll(keepingCapacity: true)
        let meaningful = runs.contains { $0.text.contains(where: { !$0.isWhitespace }) }
        guard meaningful else { return }
        blocks.append(.paragraph(runs))
    }

    private func appendBlock(_ block: ContentBlock) {
        flushParagraph()
        blocks.append(block)
    }

    private func appendImages(_ items: [ImageItem]) {
        guard !items.isEmpty else { return }
        flushParagraph()
        if case .image(let existing)? = blocks.last {
            blocks[blocks.count - 1] = .image(existing + items)
        } else {
            blocks.append(.image(items))
        }
    }

    // MARK: Dispatch

    func process(_ node: HTMLNode, style inherited: InlineStyle, skip: Set<ObjectIdentifier>) {
        let tag = node.tag
        if tag == "script" || tag == "style" || tag == "noscript" || tag == "template" { return }
        if node.hasClass("comiis_dzhan_img") || node.hasClass("comiis_rate") || node.hasClass("comiis_tags") ||
            node.hasClass("comiis_recommend_list_a") || node.hasClass("comiis_sign") || node.hasClass("comiis_post_actions") {
            return
        }
        if node.hasClass("comiis_modact") || node.hasClass("pstatus") {
            let value = node.text
            if !value.isEmpty { appendBlock(.notice(value)) }
            return
        }
        if node.hasClass("comiis_quote") {
            handleQuote(node, style: inherited, skip: skip)
            return
        }
        if node.hasClass("comiis_blockcode") {
            let code = extractCode(node)
            if !code.isEmpty { appendBlock(.code(code)) }
            return
        }
        if node.hasClass("comiis_attach") {
            if let attachment = extractAttachment(node) { appendBlock(.attachment(attachment)) }
            return
        }
        if node.hasClass("comiis_img_list") || node.hasClass("comiis_postimg") || node.hasClass("comiis_pyqlist_imgs") {
            let images = node.findAll("img").compactMap { ContentParser.imageItem(from: $0) }
            if !images.isEmpty {
                appendImages(images)
                return
            }
        }
        if node.hasClass("ignore_js_op") {
            handleMedia(node, style: inherited, skip: skip)
            return
        }

        switch tag {
        case "br":
            appendRun(InlineRun(text: "\n", bold: inherited.bold, italic: inherited.italic, underline: inherited.underline, strike: inherited.strike, colorHex: inherited.colorHex, backgroundHex: inherited.backgroundHex, link: inherited.link, size: inherited.size, monospace: inherited.monospace))
        case "img":
            if ContentParser.isSmiley(node) {
                appendText(" 😊 ", style: inherited)
            } else if let item = ContentParser.imageItem(from: node) {
                appendImages([item])
            }
        case "hr":
            appendBlock(.divider)
        case "iframe", "video", "audio", "embed", "object":
            handleMedia(node, style: inherited, skip: skip)
        case "table":
            handleTable(node, style: inherited)
        case "ul", "ol":
            handleList(node, style: inherited, skip: skip)
        case "blockquote":
            handleBlockquote(node, style: inherited, skip: skip)
        case "pre":
            let code = node.preformattedText()
            if !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { appendBlock(.code(code)) }
        case "h1", "h2", "h3", "h4", "h5", "h6":
            flushParagraph()
            let level = Int(tag.dropFirst()) ?? 2
            let runs = inlineRuns(node, style: inherited)
            let trimmed = trimRuns(runs)
            if trimmed.contains(where: { $0.text.contains(where: { !$0.isWhitespace }) }) {
                blocks.append(.heading(level, trimmed))
            }
        case "strong", "b", "em", "i", "u", "ins", "s", "strike", "del", "code", "kbd", "samp", "tt", "font", "a", "span", "sub", "sup", "small", "big", "label", "mark", "abbr", "cite", "q":
            let next = inherited.applying(node, tag: tag)
            for child in node.children {
                switch child {
                case .text(let value): appendText(value, style: next)
                case .node(let n):
                    if skip.contains(ObjectIdentifier(n)) { continue }
                    process(n, style: next, skip: skip)
                }
            }
            if (tag == "a" || tag == "font" || tag == "span") && !node.attr("title").isEmpty && node.childNodes.isEmpty && node.text.isEmpty {
                appendText(node.attr("title"), style: next)
            }
        case "div", "p", "section", "article", "header", "footer", "center", "dd", "dt", "main", "figure", "figcaption", "form", "fieldset", "details", "summary":
            let next = styledBlock(node, base: inherited)
            flushParagraph()
            for child in node.children {
                switch child {
                case .text(let value): appendText(value, style: next)
                case .node(let n):
                    if skip.contains(ObjectIdentifier(n)) { continue }
                    process(n, style: next, skip: skip)
                }
            }
            flushParagraph()
        default:
            let next = styledBlock(node, base: inherited)
            if hasBlockDescendant(node) {
                flushParagraph()
                for child in node.children {
                    switch child {
                    case .text(let value): appendText(value, style: next)
                    case .node(let n):
                        if skip.contains(ObjectIdentifier(n)) { continue }
                        process(n, style: next, skip: skip)
                    }
                }
                flushParagraph()
            } else {
                for child in node.children {
                    switch child {
                    case .text(let value): appendText(value, style: next)
                    case .node(let n):
                        if skip.contains(ObjectIdentifier(n)) { continue }
                        process(n, style: next, skip: skip)
                    }
                }
            }
        }
    }

    private func styledBlock(_ node: HTMLNode, base: InlineStyle) -> InlineStyle {
        let style = node.attr("style")
        guard !style.isEmpty else { return base }
        return base.applying(node, tag: node.tag)
    }

    private func hasBlockDescendant(_ node: HTMLNode) -> Bool {
        let blockTags: Set<String> = ["div", "p", "ul", "ol", "table", "blockquote", "pre", "h1", "h2", "h3", "h4", "h5", "h6", "hr"]
        return node.first { $0 !== node && blockTags.contains($0.tag) } != nil
    }

    // MARK: Special blocks

    private func handleQuote(_ node: HTMLNode, style: InlineStyle, skip: Set<ObjectIdentifier>) {
        let rawText = node.text
        if rawText.contains("隐藏") && (rawText.contains("回复") || rawText.contains("游客")) {
            appendBlock(.notice("本帖包含回复可见内容，回复后刷新即可查看"))
            return
        }
        var authorNode: HTMLNode?
        var authorText: String?
        var candidate = node.first { candidate in
            guard candidate !== node else { return false }
            let value = candidate.text
            guard value.contains("发表于") else { return false }
            if let color = candidate.attr("color").lowercased() as String?, color.replacingOccurrences(of: "#", with: "").hasPrefix("999999") { return true }
            return candidate.tag == "font" || candidate.hasClass("quote_author")
        }
        if candidate == nil {
            candidate = node.first { $0 !== node && $0.tag == "font" && $0.text.contains("发表于") }
        }
        if let candidate = candidate {
            authorNode = candidate
            authorText = candidate.text
        }
        var childSkip = skip
        if let authorNode = authorNode { childSkip.insert(ObjectIdentifier(authorNode)) }
        let nested = ContentBuilder(style: style)
        let nestedBlocks = nested.build(childrenOf: node, skip: childSkip)
        if nestedBlocks.isEmpty {
            let text = node.text
            if text.isEmpty { return }
            appendBlock(.quote(author: authorText, blocks: [.paragraph([InlineRun(text: text)])]))
        } else {
            appendBlock(.quote(author: authorText, blocks: nestedBlocks))
        }
    }

    private func handleBlockquote(_ node: HTMLNode, style: InlineStyle, skip: Set<ObjectIdentifier>) {
        let nested = ContentBuilder(style: style)
        let nestedBlocks = nested.build(childrenOf: node, skip: skip)
        if nestedBlocks.isEmpty { return }
        appendBlock(.quote(author: nil, blocks: nestedBlocks))
    }

    private func extractCode(_ node: HTMLNode) -> String {
        let lines = node.findAll("li")
        if !lines.isEmpty {
            let values = lines.map { $0.preformattedText().trimmingCharacters(in: .newlines) }
            return values.joined(separator: "\n")
        }
        let list = node.find("ol") ?? node.find("ul")
        if let list = list {
            return list.preformattedText().trimmingCharacters(in: .newlines)
        }
        return node.preformattedText().trimmingCharacters(in: .newlines)
    }

    private func extractAttachment(_ node: HTMLNode) -> AttachmentItem? {
        guard let anchor = node.find("a") ?? node.first(where: { $0.tag == "a" && !$0.attr("href").isEmpty }) ?? node.first(where: { $0.tag == "a" && !$0.attr("href").isEmpty }) else {
            return nil
        }
        let href = anchor.attr("href")
        guard !href.isEmpty else { return nil }
        let title = node.first(where: { $0.hasClass("f_ok") })?.text
            ?? node.first(where: { $0.hasClass("attach_tit") })?.text
            ?? node.first(where: { $0.tag == "p" && $0.hasClass("attach_tit") })?.text
            ?? anchor.text
        let sizeNode = node.first { $0.hasClass("attach_size") }
        let size = sizeNode?.text ?? ""
        let cost = parseCoins(size)
        let icon = node.first { $0.tag == "img" && $0.attr("src").lowercased().contains("filetype") }.map { ContentParser.absoluteURL($0.attr("src")) }
        let cleanTitle = title.isEmpty ? "附件" : title
        return AttachmentItem(title: cleanTitle, size: size, url: ContentParser.absoluteURL(href), icon: icon, costCoins: cost)
    }

    private func parseCoins(_ text: String) -> Int {
        guard let range = text.range(of: "(?:金币|金钱)\\s*-?\\s*(\\d+)", options: .regularExpression) else { return 0 }
        let matched = String(text[range])
        let digits = matched.filter { $0.isNumber }
        return Int(digits) ?? 0
    }

    private func handleMedia(_ node: HTMLNode, style: InlineStyle, skip: Set<ObjectIdentifier>) {
        var url = ""
        var kind = "video"
        if node.tag == "iframe" || node.tag == "embed" { url = node.attr("src"); kind = "iframe" }
        else if node.tag == "video" { url = node.attr("src").isEmpty ? (node.find("source")?.attr("src") ?? "") : node.attr("src") }
        else if node.tag == "audio" { url = node.attr("src"); kind = "audio" }
        if url.isEmpty {
            if let media = node.first(where: { ["iframe", "embed", "video", "audio"].contains($0.tag) }) {
                handleMedia(media, style: style, skip: skip)
                return
            }
            if let link = node.first(where: { $0.tag == "a" && !$0.attr("href").isEmpty }) {
                url = link.attr("href")
                kind = "link"
            }
        }
        if url.isEmpty { return }
        url = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if url.hasPrefix("//") { url = "https:" + url }
        let title = node.text.isEmpty ? (kind == "audio" ? "音频" : "视频 / 媒体") : String(node.text.prefix(60))
        appendBlock(.media(MediaLink(title: title, url: ContentParser.absoluteURL(url), kind: kind, cover: node.attr("poster").isEmpty ? nil : ContentParser.absoluteURL(node.attr("poster")))))
    }

    private func handleList(_ node: HTMLNode, style: InlineStyle, skip: Set<ObjectIdentifier>) {
        let ordered = node.tag == "ol" || node.attr("type") == "1" || node.hasClass("litype_1")
        let items = node.childNodes.filter { $0.tag == "li" }
        var result: [[ContentBlock]] = []
        for item in items {
            let nested = ContentBuilder(style: style)
            let content = nested.build(childrenOf: item, skip: skip)
            let cleaned = content.filter { block in
                if case .paragraph(let runs) = block { return runs.contains { $0.text.contains(where: { !$0.isWhitespace }) } }
                return true
            }
            if !cleaned.isEmpty { result.append(cleaned) }
        }
        if result.isEmpty {
            let text = node.text
            if !text.isEmpty { appendBlock(.paragraph([InlineRun(text: text)])) }
        } else {
            appendBlock(.list(ordered: ordered, items: result))
        }
    }

    private func handleTable(_ node: HTMLNode, style: InlineStyle) {
        let trs = tableRows(node)
        guard !trs.isEmpty else { return }
        var rows: [[TableCell]] = []
        var hasTH = false
        for tr in trs {
            let cells = tr.childNodes.filter { $0.tag == "td" || $0.tag == "th" }
            if cells.isEmpty { continue }
            var row: [TableCell] = []
            for cell in cells {
                let isTH = cell.tag == "th"
                if isTH { hasTH = true }
                var cellStyle = style
                cellStyle.bold = isTH || style.bold
                let runs = trimRuns(inlineRuns(cell, style: cellStyle))
                row.append(TableCell(runs: runs, colspan: max(1, Int(cell.attr("colspan")) ?? 1), isHeader: isTH))
            }
            if !row.isEmpty { rows.append(row) }
        }
        guard !rows.isEmpty else { return }
        var header: [TableCell]?
        if hasTH {
            header = rows.removeFirst()
        } else if let first = rows.first, first.allSatisfy({ cell in
            let meaningful = cell.runs.filter { $0.text.contains(where: { !$0.isWhitespace }) }
            return !meaningful.isEmpty && meaningful.allSatisfy { $0.bold }
        }) {
            header = rows.removeFirst()
        }
        appendBlock(.table(TableBlock(header: header, rows: rows)))
    }

    private func tableRows(_ node: HTMLNode) -> [HTMLNode] {
        var result: [HTMLNode] = []
        for child in node.childNodes {
            if child.tag == "tr" { result.append(child) }
            else if ["thead", "tbody", "tfoot"].contains(child.tag) {
                result.append(contentsOf: child.childNodes.filter { $0.tag == "tr" })
            }
        }
        if result.isEmpty { result = node.findAll("tr", class: nil) }
        return result
    }

    // MARK: Inline-only flattening (headings, table cells)

    private func inlineRuns(_ node: HTMLNode, style: InlineStyle) -> [InlineRun] {
        var runs: [InlineRun] = []
        func add(_ text: String, _ st: InlineStyle) {
            let value = normalizedInline(text)
            guard !value.isEmpty else { return }
            let run = InlineRun(text: value, bold: st.bold, italic: st.italic, underline: st.underline, strike: st.strike, colorHex: st.colorHex, backgroundHex: st.backgroundHex, link: st.link, size: st.size, monospace: st.monospace)
            if var last = runs.last, isSameStyle(last, run) {
                last.text += run.text
                runs[runs.count - 1] = last
            } else { runs.append(run) }
        }
        func walk(_ n: HTMLNode, _ st: InlineStyle) {
            for child in n.children {
                switch child {
                case .text(let value):
                    add(value, st)
                case .node(let c):
                    if c.tag == "script" || c.tag == "style" { continue }
                    if c.tag == "br" {
                        let br = InlineRun(text: "\n", bold: st.bold, italic: st.italic, underline: st.underline, strike: st.strike, colorHex: st.colorHex, backgroundHex: st.backgroundHex, link: st.link, size: st.size, monospace: st.monospace)
                        runs.append(br)
                    } else if c.tag == "img" {
                        if ContentParser.isSmiley(c) { add(" 😊 ", st) }
                        else if ContentParser.imageItem(from: c) != nil { add(" [图片] ", st) }
                    } else if c.tag == "iframe" || c.tag == "video" || c.tag == "audio" {
                        add(" [媒体] ", st)
                    } else {
                        let next = st.applying(c, tag: c.tag)
                        let block = ["div", "p", "li", "tr", "ul", "ol", "table", "blockquote"].contains(c.tag)
                        if block { add(" ", next) }
                        walk(c, next)
                        if block { add(" ", next) }
                    }
                }
            }
        }
        let initial = node.tag == "td" || node.tag == "th" ? style : style.applying(node, tag: node.tag)
        walk(node, initial)
        return runs
    }

    // MARK: Cleanup

    private func normalize(_ input: [ContentBlock]) -> [ContentBlock] {
        var result: [ContentBlock] = []
        for block in input {
            switch block {
            case .paragraph(let runs):
                let trimmed = trimRuns(runs)
                guard trimmed.contains(where: { $0.text.contains(where: { !$0.isWhitespace }) }) else { continue }
                if case .paragraph(let existing)? = result.last {
                    var merged = existing
                    merged.append(InlineRun(text: "\n"))
                    merged.append(contentsOf: trimmed)
                    result[result.count - 1] = .paragraph(merged)
                } else {
                    result.append(.paragraph(trimmed))
                }
            case .image(let items):
                if items.isEmpty { continue }
                if case .image(let existing)? = result.last {
                    result[result.count - 1] = .image(existing + items)
                } else { result.append(block) }
            case .heading(_, let runs):
                guard runs.contains(where: { $0.text.contains(where: { !$0.isWhitespace }) }) else { continue }
                result.append(block)
            default:
                result.append(block)
            }
        }
        return result
    }
}

// MARK: - Preformatted text

extension HTMLNode {
    /// 保留空白与换行的原始文本，供代码块使用。
    func preformattedText() -> String {
        var out = ""
        func walk(_ node: HTMLNode) {
            if node.tag == "script" || node.tag == "style" { return }
            for child in node.children {
                switch child {
                case .text(let value):
                    out += value
                case .node(let n):
                    if n.tag == "br" { out += "\n"; continue }
                    if n.tag == "div" || n.tag == "p" || n.tag == "li" { out += "\n" }
                    walk(n)
                    if n.tag == "li" { out += "\n" }
                }
            }
        }
        if let raw = rawContent { return cleanForumText(raw) }
        walk(self)
        var lines = cleanForumText(out).components(separatedBy: "\n").map { line -> String in
            // 去掉行尾空格，保留行首缩进
            var value = line
            while value.last == " " || value.last == "\t" { value.removeLast() }
            return value
        }
        while lines.first == "" { lines.removeFirst() }
        while lines.last == "" { lines.removeLast() }
        return lines.joined(separator: "\n")
    }
}
