import Foundation
import PDFKit
import ZIPFoundation

extension ReadingLibrary {
    func importBook(_ url: URL, replacing old: ReadingSource? = nil) throws -> ReadingSource {
        try Task.checkCancellation()
        guard url.isFileURL else { throw LibraryError.unsupported }
        let document: ReadingDocument
        switch url.pathExtension.lowercased() {
        case "pdf": document = try PDFBook.read(url)
        case "epub": document = try EPUBBook(url).read()
        default: throw LibraryError.unsupported
        }
        return try save(document, replacing: old)
    }
}

private enum PDFBook {
    static func read(_ url: URL) throws -> ReadingDocument {
        guard let pdf = PDFDocument(url: url), !pdf.isLocked, pdf.allowsCopying else { throw LibraryError.unsupported }
        var outlines: [Int: String] = [:]
        func visit(_ entry: PDFOutline, depth: Int) {
            guard depth < 32 else { return }
            if let page = entry.destination?.page, let title = entry.label {
                outlines[pdf.index(for: page)] = title
            }
            for i in 0..<entry.numberOfChildren {
                if let child = entry.child(at: i) { visit(child, depth: depth + 1) }
            }
        }
        if let root = pdf.outlineRoot { visit(root, depth: 0) }
        var heading = ""
        var sections: [ReadingSection] = []
        for i in 0..<pdf.pageCount {
            try Task.checkCancellation()
            heading = outlines[i] ?? heading
            guard let text = pdf.page(at: i)?.string else { continue }
            let paragraphs = PassageText.joinedLines(text)
                .replacingOccurrences(of: #"(?<![.!?\n])\n(?!\n)"#, with: " ", options: .regularExpression)
                .components(separatedBy: .newlines)
            sections.append(ReadingSection(heading: heading, location: "Page \(i + 1)", paragraphs: paragraphs))
        }
        let metadata = pdf.documentAttributes
        let title = metadata?[PDFDocumentAttribute.titleAttribute] as? String
        let author = metadata?[PDFDocumentAttribute.authorAttribute] as? String
        return ReadingDocument(kind: .pdf, identity: url.standardizedFileURL.absoluteString,
            title: title?.isEmpty == false ? title! : url.deletingPathExtension().lastPathComponent,
            author: author ?? "", sections: sections)
    }
}

private extension XMLElement {
    func descendants(_ name: String) -> [XMLElement] {
        (try? nodes(forXPath: ".//*[local-name()='\(name)']") as? [XMLElement]) ?? []
    }

    func attr(_ name: String) -> String? { attribute(forName: name)?.stringValue }
    var text: String { (stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
}

// Resolve spine and TOC references inside the archive only. Never unpack files or load remote resources.
private final class EPUBBook {
    let url: URL
    let archive: Archive
    var remaining = 64 * 1024 * 1024

    init(_ url: URL) throws {
        self.url = url
        guard let archive = try? Archive(url: url, accessMode: .read, pathEncoding: nil) else { throw LibraryError.unsupported }
        self.archive = archive
    }

    func xml(_ path: String) throws -> XMLElement {
        try Task.checkCancellation()
        guard let entry = archive[path], entry.type == .file else { throw LibraryError.unsupported }
        guard entry.uncompressedSize <= min(remaining, 8 * 1024 * 1024) else { throw LibraryError.oversized }
        var data = Data()
        let checksum = try archive.extract(entry) { chunk in
            try Task.checkCancellation()
            guard chunk.count <= self.remaining, data.count + chunk.count <= 8 * 1024 * 1024 else { throw LibraryError.oversized }
            self.remaining -= chunk.count
            data.append(chunk)
        }
        guard checksum == entry.checksum, !data.contains(0), data.range(of: Data("<!ENTITY".utf8)) == nil,
              let root = try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever]).rootElement()
        else { throw LibraryError.unsupported }
        return root
    }

    func resolve(_ href: String, from path: String) -> String {
        let file = href.components(separatedBy: "#")[0].removingPercentEncoding ?? href
        if file.isEmpty { return path }
        let base = URL(fileURLWithPath: "/" + path).deletingLastPathComponent()
        return String(base.appendingPathComponent(file).standardizedFileURL.path.dropFirst())
    }

    func read() throws -> ReadingDocument {
        let container = try xml("META-INF/container.xml")
        guard let path = container.descendants("rootfile").first?.attr("full-path") else { throw LibraryError.unsupported }
        let package = try xml(path)
        let metadata = package.descendants("metadata").first
        let title = metadata?.descendants("title").first?.text ?? url.deletingPathExtension().lastPathComponent
        let author = metadata?.descendants("creator").first?.text ?? ""
        var manifest: [String: String] = [:]
        var navigation: String?
        for item in package.descendants("item") {
            guard let id = item.attr("id"), let href = item.attr("href") else { continue }
            let file = resolve(href, from: path)
            manifest[id] = file
            if item.attr("properties")?.split(separator: " ").contains("nav") == true { navigation = file }
        }
        guard let spine = package.descendants("spine").first else { throw LibraryError.unsupported }
        var titles: [String: String] = [:]
        if let nav = navigation ?? spine.attr("toc").flatMap({ manifest[$0] }), let toc = try? xml(nav) {
            let contents = toc.descendants("nav").first { $0.attr("epub:type") == "toc" } ?? toc
            func remember(_ href: String, _ label: String) {
                let fragment = href.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                let key = resolve(href, from: nav) + (fragment.count > 1 ? "#" + fragment[1] : "")
                titles[key] = label
            }
            for link in contents.descendants("a") {
                if let href = link.attr("href") { remember(href, link.text) }
            }
            for point in toc.descendants("navPoint") {
                if let src = point.descendants("content").first?.attr("src"),
                   let label = point.descendants("navLabel").first?.text { remember(src, label) }
            }
        }
        var sections: [ReadingSection] = []
        for (index, item) in spine.descendants("itemref").enumerated() {
            if item.attr("linear") == "no" { continue }
            guard let id = item.attr("idref"), let file = manifest[id] else { throw LibraryError.unsupported }
            if file == navigation { continue }
            let chapter = try xml(file)
            guard let body = chapter.descendants("body").first else { continue }
            let fallback = "Chapter \(index + 1)"
            var heading = titles[file] ?? chapter.descendants("title").first?.text ?? fallback
            var paragraphs: [String] = []
            func flush() {
                if !paragraphs.isEmpty {
                    sections.append(ReadingSection(heading: heading, location: "Section \(index + 1)", paragraphs: paragraphs))
                    paragraphs.removeAll()
                }
            }
            func walk(_ element: XMLElement, depth: Int) throws {
                guard depth < 128 else { throw LibraryError.oversized }
                let name = element.localName ?? ""
                if ["nav", "script", "style", "aside", "form"].contains(name) { return }
                if let anchor = element.attr("id"), let label = titles[file + "#" + anchor] {
                    flush()
                    heading = label
                }
                if ["h1", "h2", "h3", "h4", "h5", "h6"].contains(name) {
                    flush()
                    heading = element.text
                } else if ["p", "li", "pre", "blockquote", "dd", "dt"].contains(name) {
                    paragraphs.append(element.text)
                } else {
                    for case let child as XMLElement in element.children ?? [] { try walk(child, depth: depth + 1) }
                }
            }
            try walk(body, depth: 0)
            flush()
        }
        return ReadingDocument(kind: .epub, identity: url.standardizedFileURL.absoluteString,
                               title: title, author: author, sections: sections)
    }
}
