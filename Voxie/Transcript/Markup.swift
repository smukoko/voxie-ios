import Foundation

/// A small tree of a book's XHTML: elements and text in order.
/// The same reading as the gateway's `core/page_audio.py`, because the sync
/// map's paragraph paths have to lead to the same place in both.
final class Markup {
    enum Child {
        case text(String)
        case element(Markup)
    }

    let tag: String
    let attributes: [String: String]
    private(set) var children: [Child] = []
    private unowned(unsafe) let parent: Markup?

    private init(tag: String, attributes: [String: String] = [:], parent: Markup? = nil) {
        self.tag = tag
        self.attributes = attributes
        self.parent = parent
    }

    var elements: [Markup] {
        children.compactMap { if case .element(let element) = $0 { element } else { nil } }
    }

    /// The first `tag` below this one, in document order.
    func first(_ tag: String) -> Markup? {
        for element in elements {
            if element.tag == tag { return element }
            if let found = element.first(tag) { return found }
        }
        return nil
    }

    func all(_ tag: String) -> [Markup] {
        elements.flatMap { ($0.tag == tag ? [$0] : []) + $0.all(tag) }
    }

    /// The element at ["div", "p[10]"] below this one: the n-th of its tag among its siblings.
    func resolve(_ steps: [Substring]) -> Markup? {
        var at = self
        for step in steps {
            let parts = step.split(separator: "[", maxSplits: 1)
            guard let name = parts.first?.lowercased() else { return nil }
            var index = 1
            if parts.count == 2 {
                guard let number = Int(parts[1].dropLast()), number > 0 else { return nil }
                index = number
            }
            let same = at.elements.filter { $0.tag == name }
            guard index <= same.count else { return nil }
            at = same[index - 1]
        }
        return at
    }

    /// The narrated text: runs joined as they stand, a <br> as a space.
    var text: String {
        // A container the map anchors loose text to: its own runs, not the
        // paragraphs inside, which the map has on their own.
        if elements.contains(where: { $0.holdsBlocks }) {
            let own = collect(skippingBlocks: true)
            if own.contains(where: { !$0.isWhitespace }) { return own }
        }
        return collect(skippingBlocks: false)
    }

    private var holdsBlocks: Bool { Self.blocks.contains(tag) || elements.contains { $0.holdsBlocks } }

    private func collect(skippingBlocks: Bool) -> String {
        var out = ""
        for child in children {
            switch child {
            case .text(let text): out += text
            case .element(let element):
                if element.tag == "br" { out += " " }
                if skippingBlocks, element.holdsBlocks { out += " "; continue }
                out += element.collect(skippingBlocks: skippingBlocks)
            }
        }
        return out
    }

    private static let blocks: Set<String> = [
        "p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "ul", "ol", "dl", "dt", "dd", "blockquote",
        "table", "tr", "td", "th", "section", "article", "aside", "header", "footer", "figure", "figcaption", "pre",
    ]
    private static let void: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr",
    ]

    // MARK: - Reading

    static func parse(_ data: Data) -> Markup {
        let bytes = [UInt8](data)
        let root = Markup(tag: "#document")
        var current = root
        var at = 0
        let lt = UInt8(ascii: "<"), gt = UInt8(ascii: ">")

        func add(text range: Range<Int>, decode: Bool = true) {
            guard !range.isEmpty else { return }
            let raw = String(decoding: bytes[range], as: UTF8.self)
            let text = decode && raw.contains("&") ? decodeEntities(raw) : raw
            if case .text(let before)? = current.children.last {
                current.children[current.children.count - 1] = .text(before + text)
            } else {
                current.children.append(.text(text))
            }
        }
        /// The index just past `mark`, or the end.
        func past(_ mark: String, from start: Int) -> Int {
            let mark = Array(mark.utf8)
            var i = start
            while i + mark.count <= bytes.count {
                if bytes[i] == mark[0], bytes[i..<(i + mark.count)].elementsEqual(mark) { return i + mark.count }
                i += 1
            }
            return bytes.count
        }
        func starts(_ mark: String, at start: Int) -> Bool {
            let mark = Array(mark.utf8)
            return start + mark.count <= bytes.count && bytes[start..<(start + mark.count)].elementsEqual(mark)
        }

        while at < bytes.count {
            guard bytes[at] == lt else {
                let end = bytes[at...].firstIndex(of: lt) ?? bytes.count
                add(text: at..<end)
                at = end
                continue
            }
            if starts("<!--", at: at) { at = past("-->", from: at + 4); continue }
            if starts("<![CDATA[", at: at) {
                let end = past("]]>", from: at + 9)
                add(text: (at + 9)..<max(at + 9, end - 3), decode: false)
                at = end
                continue
            }
            if starts("<!", at: at) || starts("<?", at: at) { at = past(">", from: at); continue }

            // A tag, up to the ">" that is not inside a quoted value.
            var end = at + 1
            var quote: UInt8?
            while end < bytes.count {
                let byte = bytes[end]
                if let open = quote {
                    if byte == open { quote = nil }
                } else if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "'") {
                    quote = byte
                } else if byte == gt {
                    break
                }
                end += 1
            }
            let inside = String(decoding: bytes[(at + 1)..<min(end, bytes.count)], as: UTF8.self)
            at = min(end + 1, bytes.count)

            if inside.hasPrefix("/") {
                let name = localName(inside.dropFirst().prefix { !$0.isWhitespace })
                var node: Markup? = current
                while let open = node, open !== root, open.tag != name { node = open.parent }
                if let open = node, open !== root { current = open.parent ?? root }
                continue
            }
            let name = localName(inside.prefix { !$0.isWhitespace && $0 != "/" })
            guard !name.isEmpty else { continue }
            let element = Markup(tag: name, attributes: attributes(in: inside), parent: current)
            current.children.append(.element(element))
            if inside.hasSuffix("/") || void.contains(name) { continue }
            if name == "script" || name == "style" {
                at = past("</\(name)", from: at)
                at = past(">", from: at)
                continue
            }
            current = element
        }
        return root
    }

    private static func localName(_ name: some StringProtocol) -> String {
        String(name).components(separatedBy: ":").last?.lowercased() ?? ""
    }

    private static func attributes(in tag: String) -> [String: String] {
        var out: [String: String] = [:]
        for match in tag.matches(of: #/([^\s=\/"']+)\s*=\s*(?:"([^"]*)"|'([^']*)')/#) {
            out[localName(match.1)] = decodeEntities(String(match.2 ?? match.3 ?? ""))
        }
        return out
    }

    static func decodeEntities(_ text: String) -> String {
        text.replacing(#/&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z][A-Za-z0-9]*);/#) { match -> String in
            let name = match.1
            if name.hasPrefix("#") {
                let hex = name.dropFirst().first.map { $0 == "x" || $0 == "X" } ?? false
                let code = hex ? UInt32(name.dropFirst(2), radix: 16) : UInt32(name.dropFirst())
                return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.0)
            }
            return named[String(name)] ?? String(match.0)
        }
    }

    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{a0}", "shy": "\u{ad}",
        "mdash": "—", "ndash": "–", "hellip": "…", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”",
        "sbquo": "‚", "bdquo": "„", "laquo": "«", "raquo": "»", "bull": "•", "middot": "·", "copy": "©", "reg": "®",
        "trade": "™", "deg": "°", "pound": "£", "euro": "€", "cent": "¢", "sect": "§", "para": "¶", "times": "×",
        "frac12": "½", "frac14": "¼", "frac34": "¾", "ensp": "\u{2002}", "emsp": "\u{2003}", "thinsp": "\u{2009}",
        "zwnj": "\u{200c}", "zwj": "\u{200d}", "dagger": "†", "iexcl": "¡", "iquest": "¿",
        "agrave": "à", "aacute": "á", "acirc": "â", "atilde": "ã", "auml": "ä", "aring": "å", "aelig": "æ",
        "ccedil": "ç", "egrave": "è", "eacute": "é", "ecirc": "ê", "euml": "ë", "igrave": "ì", "iacute": "í",
        "icirc": "î", "iuml": "ï", "ntilde": "ñ", "ograve": "ò", "oacute": "ó", "ocirc": "ô", "otilde": "õ",
        "ouml": "ö", "oslash": "ø", "ugrave": "ù", "uacute": "ú", "ucirc": "û", "uuml": "ü", "yuml": "ÿ",
        "szlig": "ß", "oelig": "œ", "OElig": "Œ", "Agrave": "À", "Aacute": "Á", "Acirc": "Â", "Auml": "Ä",
        "Aring": "Å", "AElig": "Æ", "Ccedil": "Ç", "Egrave": "È", "Eacute": "É", "Ecirc": "Ê", "Iacute": "Í",
        "Ntilde": "Ñ", "Oacute": "Ó", "Ocirc": "Ô", "Ouml": "Ö", "Oslash": "Ø", "Uacute": "Ú", "Uuml": "Ü",
    ]
}
