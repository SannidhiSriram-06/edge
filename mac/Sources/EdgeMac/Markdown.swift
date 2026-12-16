import AppKit
import SwiftUI

private enum Block {
    case paragraph(String), heading(Int, String), code(String, String), item(Int, String, String), quote(String), table([[String]]), rule
}

private func parse(_ source: String) -> [Block] {
    var blocks: [Block] = [], paragraph: [String] = [], table: [[String]] = []
    var fence: (language: String, lines: [String])?
    func flush() {
        if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))); paragraph = [] }
        if !table.isEmpty { blocks.append(.table(table)); table = [] }
    }
    for raw in source.components(separatedBy: "\n") {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if let open = fence {
            if line.hasPrefix("```") { blocks.append(.code(open.language, open.lines.joined(separator: "\n"))); fence = nil }
            else { fence?.lines.append(raw) }
            continue
        }
        if line.hasPrefix("```") { flush(); fence = (String(line.dropFirst(3)), []); continue }
        if line.hasPrefix("|") {
            if !paragraph.isEmpty { flush() }
            let cells = line.trimmingCharacters(in: CharacterSet(charactersIn: "|")).components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if !cells.allSatisfy({ !$0.isEmpty && $0.allSatisfy { "-: ".contains($0) } }) { table.append(cells) }
            continue
        }
        if !table.isEmpty { flush() }
        let indent = raw.prefix { $0 == " " }.count / 2
        if line.isEmpty { flush() }
        else if let marks = line.firstMatch(of: #/^(#{1,6}) +(.*)$/#) { flush(); blocks.append(.heading(marks.1.count, String(marks.2))) }
        else if line == "---" || line == "***" { flush(); blocks.append(.rule) }
        else if let item = line.firstMatch(of: #/^[-*+] +(.*)$/#) { flush(); blocks.append(.item(indent, "•", String(item.1))) }
        else if let item = line.firstMatch(of: #/^(\d+[.)]) +(.*)$/#) { flush(); blocks.append(.item(indent, String(item.1), String(item.2))) }
        else if line.hasPrefix(">") { flush(); blocks.append(.quote(line.dropFirst().trimmingCharacters(in: .whitespaces))) }
        else { paragraph.append(line) }
    }
    if let open = fence { blocks.append(.code(open.language, open.lines.joined(separator: "\n"))) }
    flush()
    return blocks
}

private func inline(_ text: String) -> Text {
    let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    return Text((try? AttributedString(markdown: text, options: options)) ?? AttributedString(text))
}

func copyToPasteboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

struct Markdown: View {
    let source: String
    var sources: MessageSources?

    /// `[n]` citing a given passage becomes a link to it; other brackets stay as written.
    private var cited: String {
        guard let sources else { return source }
        return sources.passages.reduce(source) { text, passage in
            text.replacingOccurrences(of: "[\(passage.number)]", with: "[\\[\(passage.number)\\]](edge-source:\(passage.number))")
        }
    }

    /// Replies can name any address, so only web pages and cited passages open.
    private func open(_ url: URL) -> OpenURLAction.Result {
        if url.scheme == "https" || url.scheme == "http" { return .systemAction }
        if url.scheme == "edge-source", let sources, let number = Int(url.absoluteString.dropFirst("edge-source:".count)),
           let passage = sources.passages.first(where: { $0.number == number }) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: sources.folder).appendingPathComponent(passage.path)])
        }
        return .handled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(parse(cited).enumerated()), id: \.offset) { _, block in view(block) }
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction(handler: open))
    }

    @ViewBuilder private func view(_ block: Block) -> some View {
        switch block {
        case .paragraph(let text): inline(text).font(.chat(15)).lineSpacing(5)
        case .heading(let level, let text): inline(text).font(.serif(level == 1 ? 30 : level == 2 ? 25 : 21))
        case .item(let depth, let mark, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(mark).foregroundStyle(Palette.faint); inline(text) }
                .font(.chat(15)).padding(.leading, CGFloat(depth) * 16)
        case .quote(let text):
            inline(text).font(.chat(15)).foregroundStyle(Palette.soft).padding(.leading, 10)
                .overlay(alignment: .leading) { Rectangle().fill(Palette.edge).frame(width: 2) }
        case .rule: Divider()
        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow { ForEach(Array(row.enumerated()), id: \.offset) { _, cell in inline(cell).font(.sans(14, index == 0 ? .semibold : .regular)) } }
                    if index == 0 { Divider() }
                }
            }
        case .code(let language, let code): CodeCard(language: language, code: code)
        }
    }
}

struct CodeCard: View {
    let language: String
    let code: String

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(language.isEmpty ? "CODE" : language.uppercased()).font(.mono(11.5)).kerning(1.4).foregroundStyle(Palette.faint)
                Spacer()
                if ["html", "svg"].contains(language.lowercased()) {
                    Button { AppModel.shared.preview = code } label: { Label("Open", systemImage: "rectangle.righthalf.inset.filled") }
                }
                Button { saveText(code, name: "reply.\(fileExtension(language))") } label: { Label("Save", systemImage: "square.and.arrow.down") }
                Button { copyToPasteboard(code) } label: { Label("Copy", systemImage: "doc.on.doc") }
            }
            .buttonStyle(EdgeButton(kind: .ghost, height: 30))
            .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 6)
            Palette.line.frame(height: 1)
            CodeLines(language: language, code: code)
        }
        .surface(Palette.code, radius: 22).clipShape(squircle(22))
    }
}

struct CodeLines: View {
    let language: String
    let code: String
    var body: some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(code.components(separatedBy: "\n").enumerated()), id: \.offset) { index, line in
                    HStack(spacing: 16) {
                        Text("\(index + 1)").foregroundStyle(Palette.faint.opacity(0.7)).frame(width: 26, alignment: .trailing)
                        Text(highlight(line, language: language.lowercased()))
                    }
                }
            }
            .font(.mono(12.5)).foregroundStyle(Palette.text).padding(.horizontal, 16).padding(.vertical, 14)
        }
    }
}

/// Line-at-a-time colouring: tags and attributes for markup, else keywords, strings, numbers and comments.
private func highlight(_ line: String, language: String) -> AttributedString {
    var out = AttributedString(line)
    func paint(_ pattern: String, _ color: Color, group: Int = 0) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
        for match in regex.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
            guard let range = Range(match.range(at: group), in: line), let target = Range(range, in: out) else { continue }
            out[target].foregroundColor = color
        }
    }
    if ["html", "xml", "svg"].contains(language) {
        paint("</?|/?>|=", Palette.faint)
        paint("</?([A-Za-z][A-Za-z0-9-]*)", Palette.clayText, group: 1)
        paint("\\s([A-Za-z-]+)=", Palette.sageText, group: 1)
        paint("\"[^\"]*\"", Palette.amber)
    } else {
        paint("\\b(func|let|var|const|def|class|struct|enum|return|if|else|for|while|import|from|export|fn|pub|use|async|await|new|try|catch|switch|case)\\b", Palette.clayText)
        paint("\\b\\d+(\\.\\d+)?\\b", Palette.sageText)
        paint("\"[^\"]*\"|'[^']*'", Palette.amber)
        paint(["python", "sh", "bash", "yaml", "toml"].contains(language) ? "#.*$" : "//.*$", Palette.faint)
    }
    return out
}

func fileExtension(_ language: String) -> String {
    ["python": "py", "javascript": "js", "typescript": "ts", "swift": "swift", "html": "html", "svg": "svg", "css": "css",
     "json": "json", "rust": "rs", "bash": "sh", "sh": "sh", "yaml": "yaml", "markdown": "md"][language.lowercased()] ?? "txt"
}

@MainActor func saveText(_ text: String, name: String) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name
    if panel.runModal() == .OK, let url = panel.url {
        do { try text.write(to: url, atomically: true, encoding: .utf8) }
        catch { NSAlert(error: error).runModal() }
    }
}
