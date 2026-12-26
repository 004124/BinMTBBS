import Foundation

// MARK: - Text cleanup

func cleanForumText(_ input: String) -> String {
    var scalars = String.UnicodeScalarView()
    scalars.reserveCapacity(input.unicodeScalars.count)
    for scalar in input.unicodeScalars {
        let value = scalar.value
        if (0xE000...0xF8FF).contains(value) { continue } // 站点图标字体（私有区）
        if value == 0x200B || value == 0x200C || value == 0x200D || value == 0xFEFF { continue }
        if (0x202A...0x202E).contains(value) || (0x2066...0x2069).contains(value) { continue }
        if value == 0x00A0 || value == 0x3000 {
            scalars.append(" ")
        } else {
            scalars.append(scalar)
        }
    }
    return String(scalars)
}

private let namedEntities: [String: String] = [
    "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
    "nbsp": " ", "middot": "·", "mdash": "—", "ndash": "–", "hellip": "…",
    "copy": "©", "reg": "®", "times": "×", "laquo": "«", "raquo": "»",
    "ldquo": "“", "rdquo": "”", "lsquo": "‘", "rsquo": "’", "yen": "¥",
    "euro": "€", "deg": "°", "plusmn": "±", "sect": "§", "bull": "•",
    "trade": "™", "ensp": " ", "emsp": " ", "zwj": "", "zwnj": "",
    "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓", "harr": "↔",
    "hearts": "♥", "spades": "♠", "clubs": "♣", "diams": "♦"
]

func decodeHTMLEntities(_ input: String) -> String {
    guard input.contains("&") else { return input }
    let scalars = Array(input.unicodeScalars)
    var output = String.UnicodeScalarView()
    output.reserveCapacity(scalars.count)
    var i = 0
    let n = scalars.count
    while i < n {
        let scalar = scalars[i]
        if scalar != "&" {
            output.append(scalar)
            i += 1
            continue
        }
        var j = i + 1
        if j < n && scalars[j] == "#" {
            j += 1
            var hex = false
            if j < n && (scalars[j] == "x" || scalars[j] == "X") {
                hex = true
                j += 1
            }
            let start = j
            var value: UInt32 = 0
            while j < n {
                let c = scalars[j]
                var digit: UInt32?
                if c.value >= 48 && c.value <= 57 { digit = c.value - 48 }
                else if hex && c.value >= 65 && c.value <= 70 { digit = c.value - 55 }
                else if hex && c.value >= 97 && c.value <= 102 { digit = c.value - 87 }
                guard let d = digit else { break }
                if j - start >= 7 { break }
                value = value * (hex ? 16 : 10) + d
                j += 1
            }
            if j > start && j - start <= 7, let unicode = UnicodeScalar(value), !(0xD800...0xDFFF).contains(value) {
                output.append(unicode)
                if j < n && scalars[j] == ";" { j += 1 }
                i = j
                continue
            }
            output.append(scalar)
            i += 1
            continue
        }
        var k = j
        while k < n && k - j < 12 {
            let ascii = scalars[k].value
            if (65...90).contains(ascii) || (97...122).contains(ascii) || (48...57).contains(ascii) {
                k += 1
            } else {
                break
            }
        }
        if k > j {
            let name = String(String.UnicodeScalarView(scalars[j..<k]))
            if let replacement = namedEntities[name] {
                output.append(contentsOf: replacement.unicodeScalars)
                if k < n && scalars[k] == ";" { k += 1 }
                i = k
                continue
            }
        }
        output.append(scalar)
        i += 1
    }
    return String(output)
}

// MARK: - DOM node

final class HTMLNode {
    enum Child {
        case text(String)
        case node(HTMLNode)
    }

    let tag: String
    var attrs: [String: String]
    weak var parent: HTMLNode?
    var children: [Child] = []
    var rawContent: String?

    init(tag: String, attrs: [String: String] = [:], parent: HTMLNode? = nil) {
        self.tag = tag
        self.attrs = attrs
        self.parent = parent
    }

    var classes: [String] {
        (attrs["class"] ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" }).map(String.init)
    }

    func hasClass(_ name: String) -> Bool {
        classes.contains(name)
    }

    func attr(_ name: String) -> String {
        attrs[name] ?? ""
    }

    var childNodes: [HTMLNode] {
        children.compactMap {
            if case .node(let node) = $0 { return node }
            return nil
        }
    }

    var elementChildren: [HTMLNode] { childNodes }

    func append(_ child: Child) {
        if case .text(let value) = child, case .text(let existing)? = children.last {
            children[children.count - 1] = .text(existing + value)
        } else {
            children.append(child)
        }
    }

    func appendText(_ value: String) {
        guard !value.isEmpty else { return }
        append(.text(value))
    }

    // MARK: Queries

    func all(_ predicate: (HTMLNode) -> Bool, into result: inout [HTMLNode]) {
        for node in childNodes {
            if predicate(node) { result.append(node) }
            node.all(predicate, into: &result)
        }
    }

    func all(_ predicate: (HTMLNode) -> Bool) -> [HTMLNode] {
        var result: [HTMLNode] = []
        all(predicate, into: &result)
        return result
    }

    func first(where predicate: (HTMLNode) -> Bool) -> HTMLNode? {
        for node in childNodes {
            if predicate(node) { return node }
            if let found = node.first(where: predicate) { return found }
        }
        return nil
    }

    func find(_ tag: String? = nil, class className: String? = nil, id: String? = nil) -> HTMLNode? {
        first { node in
            if let tag = tag, node.tag != tag { return false }
            if let className = className, !node.hasClass(className) { return false }
            if let id = id, node.attr("id") != id { return false }
            return true
        }
    }

    func findAll(_ tag: String? = nil, class className: String? = nil) -> [HTMLNode] {
        all { node in
            if let tag = tag, node.tag != tag { return false }
            if let className = className, !node.hasClass(className) { return false }
            return true
        }
    }

    func byId(_ id: String) -> HTMLNode? {
        first { $0.attr("id") == id }
    }

    func closest(_ predicate: (HTMLNode) -> Bool) -> HTMLNode? {
        var node: HTMLNode? = self
        while let current = node {
            if predicate(current) { return current }
            node = current.parent
        }
        return nil
    }

    // MARK: Text

    var directText: String {
        var out = ""
        for child in children {
            if case .text(let value) = child { out += value }
        }
        return out
    }

    private func collectText(into output: inout String) {
        for child in children {
            switch child {
            case .text(let value):
                output += value
            case .node(let node):
                if node.tag == "script" || node.tag == "style" || node.tag == "noscript" { continue }
                if node.tag == "br" { output += " "; continue }
                node.collectText(into: &output)
            }
        }
    }

    /// 去掉图标字体、实体解码后的单行文本。
    var text: String {
        if let raw = rawContent {
            return cleanForumText(raw).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var out = ""
        collectText(into: &out)
        out = cleanForumText(out)
        out = out.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let blockTags: Set<String> = [
        "div", "p", "li", "h1", "h2", "h3", "h4", "h5", "h6", "tr", "ul", "ol",
        "section", "article", "blockquote", "pre", "table", "hr", "figure", "figcaption"
    ]

    /// 保留段落结构的纯文本，作为正文无法解析时的兜底或摘要。
    func multilineText() -> String {
        var out = ""
        func walk(_ node: HTMLNode) {
            for child in node.children {
                switch child {
                case .text(let value):
                    out += value
                case .node(let n):
                    if n.tag == "script" || n.tag == "style" || n.tag == "noscript" { continue }
                    if n.tag == "br" { out += "\n"; continue }
                    let block = HTMLNode.blockTags.contains(n.tag)
                    if block { out += "\n" }
                    if n.tag == "img" {
                        if let src = pickImageSource(n), !src.isEmpty { out += " [图片] " }
                    } else {
                        walk(n)
                    }
                    if block { out += "\n" }
                }
            }
        }
        walk(self)
        let cleaned = cleanForumText(out)
        let lines = cleaned.components(separatedBy: .newlines).map { line -> String in
            line.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        var result: [String] = []
        for line in lines {
            if line.isEmpty {
                if let last = result.last, !last.isEmpty { result.append("") }
            } else {
                result.append(line)
            }
        }
        while result.last == "" { result.removeLast() }
        return result.joined(separator: "\n")
    }

    // MARK: Serialization

    private func escapedText(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private func escapedAttr(_ value: String) -> String {
        escapedText(value).replacingOccurrences(of: "\"", with: "&quot;")
    }

    func outerHTML() -> String {
        if tag.hasPrefix("#") {
            return children.map { child -> String in
                switch child {
                case .text(let value): return escapedText(value)
                case .node(let node): return node.outerHTML()
                }
            }.joined()
        }
        if let raw = rawContent {
            return "<\(tag)>\(raw)</\(tag)>"
        }
        var out = "<\(tag)"
        for (key, value) in attrs where !key.isEmpty {
            out += " \(key)=\"\(escapedAttr(value))\""
        }
        out += ">"
        if HTMLParser.voidTags.contains(tag) { return out }
        for child in children {
            switch child {
            case .text(let value): out += escapedText(value)
            case .node(let node): out += node.outerHTML()
            }
        }
        out += "</\(tag)>"
        return out
    }
}

// MARK: - Image source helper

private let placeholderFragments = ["none.png", "none_", "comiis_loadimg.gif", "img_err.gif", "loading"]

func pickImageSource(_ node: HTMLNode) -> String? {
    let candidates = ["comiis_loadimages", "data-src", "data-original", "data-url", "zoomfile", "file", "src"]
    for key in candidates {
        let value = node.attr(key).trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { continue }
        let lower = value.lowercased()
        if lower.hasPrefix("data:") { continue }
        if placeholderFragments.contains(where: { lower.contains($0) }) { continue }
        if value.hasPrefix("//") { return "https:" + value }
        return value
    }
    return nil
}

// MARK: - HTML parser

enum HTMLParser {
    static let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
        "meta", "param", "source", "track", "wbr"
    ]
    private static let rawTags: Set<String> = ["script", "style", "title", "textarea"]

    static func parse(_ html: String) -> HTMLNode {
        var source = html.replacingOccurrences(of: "\u{FEFF}", with: "")
        if let start = source.range(of: "<![CDATA["), let end = source.range(of: "]]>", options: .backwards), start.lowerBound < end.lowerBound {
            source = String(source[start.upperBound..<end.lowerBound])
        }
        let root = HTMLNode(tag: "#root")
        var stack: [HTMLNode] = [root]
        var index = source.startIndex
        let end = source.endIndex

        func appendText(_ value: String) {
            guard !value.isEmpty, let parent = stack.last else { return }
            parent.appendText(decodeHTMLEntities(value))
        }

        while index < end {
            guard let lt = source[index...].firstIndex(of: "<") else {
                appendText(String(source[index...]))
                break
            }
            if lt > index {
                appendText(String(source[index..<lt]))
            }
            if source[lt...].hasPrefix("<!--") {
                if let close = source.range(of: "-->", range: source.index(lt, offsetBy: 4)..<end) {
                    index = close.upperBound
                } else {
                    break
                }
                continue
            }
            if source[lt...].hasPrefix("<![CDATA[") {
                if let close = source.range(of: "]]>", range: source.index(lt, offsetBy: 9)..<end) {
                    let content = String(source[source.index(lt, offsetBy: 9)..<close.lowerBound])
                    appendText(content)
                    index = close.upperBound
                } else { break }
                continue
            }
            if source[lt...].hasPrefix("<!") || source[lt...].hasPrefix("<?") {
                if let close = source[lt...].firstIndex(of: ">") {
                    index = source.index(after: close)
                } else { break }
                continue
            }

            // 找到标签结束的 '>'，跳过引号里的内容。
            var cursor = source.index(after: lt)
            var quote: Character?
            var tagEnd: String.Index?
            while cursor < end {
                let ch = source[cursor]
                if let q = quote {
                    if ch == q { quote = nil }
                } else if ch == "\"" || ch == "'" {
                    quote = ch
                } else if ch == ">" {
                    tagEnd = cursor
                    break
                }
                cursor = source.index(after: cursor)
            }
            guard let gt = tagEnd else {
                appendText(String(source[lt...]))
                break
            }
            let rawTag = String(source[source.index(after: lt)..<gt])
            index = source.index(after: gt)
            if rawTag.isEmpty { continue }

            let isClosing = rawTag.hasPrefix("/")
            var body = isClosing ? String(rawTag.dropFirst()) : rawTag
            let selfClosing = body.hasSuffix("/")
            if selfClosing { body = String(body.dropLast()) }
            body = body.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = body.first, first.isLetter || first == "!" else { continue }
            var nameEnd = body.startIndex
            while nameEnd < body.endIndex, body[nameEnd].isLetter || body[nameEnd].isNumber || body[nameEnd] == ":" || body[nameEnd] == "-" || body[nameEnd] == "_" {
                nameEnd = body.index(after: nameEnd)
            }
            let tag = body[..<nameEnd].lowercased()
            let attrString = String(body[nameEnd...])

            if isClosing {
                if let match = stack.lastIndex(where: { $0.tag == tag }), match > 0 {
                    stack.removeSubrange(match..<stack.count)
                }
                continue
            }

            let attrs = parseAttributes(attrString)
            let parent = stack.last ?? root
            let node = HTMLNode(tag: tag, attrs: attrs, parent: parent)
            parent.append(.node(node))

            if voidTags.contains(tag) || selfClosing { continue }

            if rawTags.contains(tag) {
                if let closeRange = source.range(of: "</\(tag)", options: [.caseInsensitive], range: index..<end) {
                    let content = String(source[index..<closeRange.lowerBound])
                    if tag == "title" || tag == "textarea" {
                        node.appendText(decodeHTMLEntities(content))
                    } else {
                        node.rawContent = content
                    }
                    if let closeGt = source[closeRange.lowerBound...].firstIndex(of: ">") {
                        index = source.index(after: closeGt)
                    } else {
                        index = end
                    }
                } else {
                    node.rawContent = String(source[index...])
                    index = end
                }
                continue
            }
            stack.append(node)
        }
        return root
    }

    private static func parseAttributes(_ string: String) -> [String: String] {
        var attrs: [String: String] = [:]
        let scalars = Array(string.unicodeScalars)
        var i = 0
        let n = scalars.count
        func isSpace(_ s: UnicodeScalar) -> Bool { s == " " || s == "\t" || s == "\n" || s == "\r" }
        while i < n {
            while i < n && isSpace(scalars[i]) { i += 1 }
            if i >= n { break }
            let nameStart = i
            while i < n && !isSpace(scalars[i]) && scalars[i] != "=" && scalars[i] != "/" { i += 1 }
            if i == nameStart {
                i += 1
                continue
            }
            let name = String(String.UnicodeScalarView(scalars[nameStart..<i])).lowercased()
            while i < n && isSpace(scalars[i]) { i += 1 }
            var value = ""
            if i < n && scalars[i] == "=" {
                i += 1
                while i < n && isSpace(scalars[i]) { i += 1 }
                if i < n && (scalars[i] == "\"" || scalars[i] == "'") {
                    let q = scalars[i]
                    i += 1
                    let valueStart = i
                    while i < n && scalars[i] != q { i += 1 }
                    value = String(String.UnicodeScalarView(scalars[valueStart..<i]))
                    if i < n { i += 1 }
                } else {
                    let valueStart = i
                    while i < n && !isSpace(scalars[i]) { i += 1 }
                    value = String(String.UnicodeScalarView(scalars[valueStart..<i]))
                }
            }
            attrs[name] = decodeHTMLEntities(value)
        }
        return attrs
    }
}
