// Text extraction adapted from the original Stethoscore iOS app.
import Foundation

/// Text from the visible runs of a Word document.
///
/// A .docx is a zip holding one XML file of text plus a folder of images. There
/// is no parsing to speak of - the text is between the tags - so this is pure
/// Foundation and every decision in it can be tested, the same split as
/// SourceText against SourceIngest.
///
/// What is deliberately NOT attempted: styles, numbering, tables as tables,
/// footnotes. A handout's meaning survives as paragraphs; carrying the styling
/// through would change nothing about the cards made from it.
enum DocxText {

    /// Where Word keeps the text, and where it keeps the pictures.
    static let documentPath = "word/document.xml"

    /// One entry per paragraph, blank ones dropped.
    ///
    /// Only the words Word shows are kept: the text of its runs (<w:t>, and
    /// <m:t> in an equation), with the tabs and breaks between them. Other
    /// character data in the XML is not the document's text, and reading it
    /// as if it were puts wrong facts on cards:
    ///   * <w:delText> is a tracked DELETION - "500 mg" struck out and
    ///     replaced by "250 mg" must not read as "500 mg250 mg";
    ///   * <w:instrText> is a field's code (PAGE, TOC \o "1-3",
    ///     HYPERLINK "https://..."), whose result is in ordinary runs beside it;
    ///   * <mc:Fallback> repeats every text box for older readers of the file,
    ///     so its words would appear twice; and a tracked move keeps the moved
    ///     text in <w:moveFrom> as well as where it went.
    ///
    /// Walked byte by byte, once: a long handout's XML is megabytes, and a
    /// run with no end must not cost a search to the end of the file per run.
    static func paragraphs(fromXML xml: String) -> [String] {
        let bytes = Array(xml.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count / 4)
        var inText = false
        var skipping = 0
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            guard byte == UInt8(ascii: "<") else {
                if inText && skipping == 0 { out.append(byte) }
                index += 1
                continue
            }
            guard let end = bytes[index...].firstIndex(of: UInt8(ascii: ">")) else { break }
            let tag = Tag(bytes, from: index + 1, to: end)
            index = end + 1
            switch tag.name {
            case "w:t", "m:t":
                if tag.closing { inText = false } else if !tag.empty { inText = true }
            case "mc:Fallback", "w:del", "w:moveFrom":
                // a self-closing <w:del/> marks a deleted paragraph mark and
                // holds nothing to skip
                if tag.closing { skipping = max(0, skipping - 1) } else if !tag.empty { skipping += 1 }
            case "w:tab":
                // with attributes it is a tab STOP in the paragraph's
                // settings, not a tab character in the text
                if !tag.closing && !tag.attributes && skipping == 0 { out.append(UInt8(ascii: "\t")) }
            case "w:br", "w:cr":
                // the breaks Word writes inside a paragraph mean a line
                // break: without them a page of the handout arrives as one
                // unbroken sentence
                if !tag.closing && skipping == 0 { out.append(UInt8(ascii: "\n")) }
            case "w:p":
                if (tag.closing || tag.empty) && skipping == 0 { out.append(UInt8(ascii: "\n")) }
            default:
                break
            }
        }
        return decodeEntities(String(decoding: out, as: UTF8.self))
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// One tag, read from between its angle brackets.
    private struct Tag {
        var name = ""
        /// </w:t>
        var closing = false
        /// <w:p/>
        var empty = false
        /// Whether anything follows the name.
        var attributes = false

        init(_ bytes: [UInt8], from start: Int, to end: Int) {
            guard start < end else { return }
            var cursor = start
            if bytes[cursor] == UInt8(ascii: "/") { closing = true; cursor += 1 }
            empty = end > start && bytes[end - 1] == UInt8(ascii: "/")
            let nameStart = cursor
            while cursor < end, !Tag.isBlank(bytes[cursor]), bytes[cursor] != UInt8(ascii: "/") {
                cursor += 1
            }
            name = String(decoding: bytes[nameStart..<cursor], as: UTF8.self)
            attributes = bytes[cursor..<end].contains { !Tag.isBlank($0) && $0 != UInt8(ascii: "/") }
        }

        static func isBlank(_ byte: UInt8) -> Bool {
            byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
        }
    }

    /// The whole document as plain text, one paragraph per line.
    static func text(fromXML xml: String) -> String {
        paragraphs(fromXML: xml).joined(separator: "\n")
    }

    /// After the tags are gone, not before: a `&lt;` in the text is a less-than
    /// sign the student typed, and decoding it first would turn the rest of the
    /// sentence into a tag and delete it.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = text
        for (entity, character) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
                                    ("&apos;", "'"), ("&#39;", "'"), ("&nbsp;", " ")] {
            out = out.replacingOccurrences(of: entity, with: character)
        }
        // last, or an escaped entity would be decoded twice
        return out.replacingOccurrences(of: "&amp;", with: "&")
    }
}

enum PptxText {
    private static let slidePrefix = "ppt/slides/slide"

    static func isSlide(_ path: String) -> Bool {
        guard path.hasPrefix(slidePrefix), path.hasSuffix(".xml") else { return false }
        let number = path.dropFirst(slidePrefix.count).dropLast(4)
        return !number.isEmpty && number.utf8.allSatisfy { (48...57).contains($0) } && self.number(in: path) > 0
    }

    static func number(in path: String) -> Int {
        let digits = path.dropFirst(slidePrefix.count).prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

    /// One slide's text, one line per text run.
    ///
    /// PowerPoint wraps every run in <a:t>, and a line break inside a text box
    /// is a new run - so runs are joined with newlines rather than spaces, and
    /// a bulleted slide arrives as a list rather than one long sentence.
    ///
    /// The tag has to be matched exactly. Looking for "<a:t" alone also matches
    /// <a:tbl>, the tag that opens a TABLE - and since a table has no </a:t> of
    /// its own, everything from the table to the end of the next real run gets
    /// swallowed as one blob of markup. Tables are common on a lecture slide.
    static func text(fromSlideXML xml: String) -> String {
        var out: [String] = []
        var rest = Substring(xml)
        while let open = rest.range(of: "<a:t") {
            var contentStart: Substring.Index?
            if open.upperBound < rest.endIndex {
                let next = rest[open.upperBound]
                if next == ">" {
                    contentStart = rest.index(after: open.upperBound)
                } else if next == " " || next == "\n" || next == "\r" || next == "\t" {
                    // <a:t dirty="0"> - attributes are allowed on the run
                    guard let gt = rest[open.upperBound...].firstIndex(of: ">") else { break }
                    // <a:t lang="en"/> is an empty run, not the start of one
                    // that would swallow everything up to the next run's end
                    if rest[rest.index(before: gt)] == "/" {
                        rest = rest[rest.index(after: gt)...]
                        continue
                    }
                    contentStart = rest.index(after: gt)
                }
            }
            guard let start = contentStart else {
                // <a:tbl>, <a:tc>: step over the tag name and carry on
                // rather than swallowing the rest
                rest = rest[open.upperBound...]
                continue
            }
            // A run with no closing tag ends the slide: no later run can have
            // one either, and searching to the end again for every run of a
            // malformed slide is what made reading one hang.
            guard let close = rest.range(of: "</a:t>", range: start..<rest.endIndex) else { break }
            let text = DocxText.decodeEntities(String(rest[start..<close.lowerBound]))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { out.append(text) }
            rest = rest[close.upperBound...]
        }
        return out.joined(separator: "\n")
    }

}

enum OfficeStudyText {
    static func read(_ data: Data, ext: String) -> String? {
        let limits = Zip.Limits(entryBytes: 8 << 20, totalBytes: 32 << 20, ratio: Zip.Limits.standard.ratio)
        if ext == "docx",
           let xml = Zip.entries(in: data, limits: limits, where: { $0 == DocxText.documentPath })[DocxText.documentPath] {
            let text = DocxText.text(fromXML: String(decoding: xml, as: UTF8.self))
            return text.isEmpty ? nil : text
        }
        guard ext == "pptx" else { return nil }
        let parts = Zip.entries(in: data, limits: limits, where: PptxText.isSlide)
        let text = parts.sorted { PptxText.number(in: $0.key) < PptxText.number(in: $1.key) }.compactMap { path, xml -> String? in
            let lines = PptxText.text(fromSlideXML: String(decoding: xml, as: UTF8.self))
            return lines.isEmpty ? nil : "Slide \(PptxText.number(in: path))\n" + lines
        }.joined(separator: "\n\n")
        return text.isEmpty ? nil : text
    }
}
