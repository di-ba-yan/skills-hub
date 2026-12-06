import AppKit
import SwiftUI

/// Lightweight native SwiftUI Markdown renderer for `SKILL.md` (zero external dependencies).
struct MarkdownPreviewView: View {
    let markdown: String

    private enum Block: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case paragraph(id: Int, text: String)
        case codeBlock(id: Int, language: String?, code: String)
        case listItem(id: Int, marker: String, text: String)
        case blockquote(id: Int, text: String)
        case table(id: Int, headers: [String], rows: [[String]])
        case divider(id: Int)

        var id: Int {
            switch self {
            case .heading(let id, _, _),
                 .paragraph(let id, _),
                 .codeBlock(let id, _, _),
                 .listItem(let id, _, _),
                 .blockquote(let id, _),
                 .table(let id, _, _),
                 .divider(let id):
                return id
            }
        }
    }

    var body: some View {
        let blocks = Self.parseBlocks(from: markdown)
        if blocks.isEmpty {
            Text("(正文为空)")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(blocks) { block in
                    renderBlock(block)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func renderBlock(_ block: Block) -> some View {
        switch block {
        case .heading(_, let level, let text):
            inlineText(text)
                .font(headingFont(for: level))
                .padding(.top, level == 1 ? 6 : 4)
        case .paragraph(_, let text):
            inlineText(text)
                .font(.body)
                .lineSpacing(3)
        case .codeBlock(_, let language, let code):
            CodeBlockView(language: language, code: code)
        case .listItem(_, let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 16, alignment: .trailing)
                inlineText(text)
                    .font(.body)
                    .lineSpacing(2)
            }
            .padding(.leading, 4)
        case .blockquote(_, let text):
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor.opacity(0.6))
                    .frame(width: 3)
                inlineText(text)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        case .table(_, let headers, let rows):
            MarkdownTableView(headers: headers, rows: rows)
        case .divider:
            Divider()
                .padding(.vertical, 4)
        }
    }

    private func headingFont(for level: Int) -> Font {
        switch level {
        case 1: return .title2.bold()
        case 2: return .title3.bold()
        case 3: return .headline
        default: return .subheadline.bold()
        }
    }

    private func inlineText(_ source: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(source)
    }

    // MARK: - Block Parser

    private static func parseBlocks(from input: String) -> [Block] {
        let lines = input.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [Block] = []
        var nextID = 0

        func makeID() -> Int {
            defer { nextID += 1 }
            return nextID
        }

        var index = 0
        var paragraphBuffer: [String] = []

        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            let joined = paragraphBuffer.joined(separator: " ")
            blocks.append(.paragraph(id: makeID(), text: joined))
            paragraphBuffer.removeAll()
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Fenced code block
            if trimmed.hasPrefix("```") {
                flushParagraph()
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                index += 1
                while index < lines.count {
                    let inner = lines[index]
                    if inner.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        break
                    }
                    codeLines.append(inner)
                    index += 1
                }
                blocks.append(.codeBlock(id: makeID(), language: lang.isEmpty ? nil : lang, code: codeLines.joined(separator: "\n")))
                index += 1
                continue
            }

            // Blank line
            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            // GFM Table: header row + separator row (e.g. |---|---|)
            if index + 1 < lines.count,
               isTableRow(trimmed),
               isTableSeparator(lines[index + 1].trimmingCharacters(in: .whitespaces)) {
                flushParagraph()
                let headers = parseTableCells(trimmed)
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let rowTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                    guard !rowTrimmed.isEmpty, isTableRow(rowTrimmed) else { break }
                    var cells = parseTableCells(rowTrimmed)
                    while cells.count < headers.count {
                        cells.append("")
                    }
                    if cells.count > headers.count {
                        cells = Array(cells.prefix(headers.count))
                    }
                    rows.append(cells)
                    index += 1
                }
                blocks.append(.table(id: makeID(), headers: headers, rows: rows))
                continue
            }

            // Divider
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.divider(id: makeID()))
                index += 1
                continue
            }

            // Heading
            if let (level, title) = parseHeading(trimmed) {
                flushParagraph()
                blocks.append(.heading(id: makeID(), level: level, text: title))
                index += 1
                continue
            }

            // Blockquote
            if trimmed.hasPrefix(">") {
                flushParagraph()
                let quoteText = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
                blocks.append(.blockquote(id: makeID(), text: quoteText))
                index += 1
                continue
            }

            // Unordered list
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushParagraph()
                let itemText = String(trimmed.dropFirst(2))
                blocks.append(.listItem(id: makeID(), marker: "•", text: itemText))
                index += 1
                continue
            }

            // Ordered list
            if let (marker, itemText) = parseOrderedListItem(trimmed) {
                flushParagraph()
                blocks.append(.listItem(id: makeID(), marker: marker, text: itemText))
                index += 1
                continue
            }

            paragraphBuffer.append(trimmed)
            index += 1
        }

        flushParagraph()
        return blocks
    }

    private static func isTableRow(_ trimmedLine: String) -> Bool {
        trimmedLine.contains("|") && (trimmedLine.hasPrefix("|") || trimmedLine.split(separator: "|").count >= 2)
    }

    private static func isTableSeparator(_ trimmedLine: String) -> Bool {
        guard trimmedLine.contains("|") else { return false }
        let cells = parseTableCells(trimmedLine)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let stripped = cell.replacingOccurrences(of: ":", with: "")
                .replacingOccurrences(of: "-", with: "")
                .trimmingCharacters(in: .whitespaces)
            return stripped.isEmpty && cell.contains("-")
        }
    }

    private static func parseTableCells(_ trimmedLine: String) -> [String] {
        var line = trimmedLine
        if line.hasPrefix("|") { line.removeFirst() }
        if line.hasSuffix("|") { line.removeLast() }

        // Split on unescaped '|'
        var cells: [String] = []
        var current = ""
        var escaped = false
        for char in line {
            if escaped {
                current.append(char)
                escaped = false
            } else if char == "\\" {
                escaped = true
            } else if char == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func parseHeading(_ line: String) -> (Int, String)? {
        var level = 0
        for char in line {
            if char == "#" {
                level += 1
            } else {
                break
            }
        }
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " else { return nil }
        return (level, String(rest).trimmingCharacters(in: .whitespaces))
    }

    private static func parseOrderedListItem(_ line: String) -> (String, String)? {
        guard let dotIndex = line.firstIndex(of: ".") else { return nil }
        let prefix = line[..<dotIndex]
        guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber) else { return nil }
        let afterDot = line[line.index(after: dotIndex)...]
        guard afterDot.first == " " else { return nil }
        return ("\(prefix).", String(afterDot.dropFirst()))
    }
}

private struct MarkdownTableView: View {
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(headers.enumerated()), id: \.offset) { _, header in
                        cellText(header)
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(maxWidth: 320, alignment: .leading)
                            .background(Color.secondary.opacity(0.12))
                    }
                }

                Divider()
                    .gridCellUnsizedAxes([.horizontal])

                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            cellText(cell)
                                .font(.callout)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(maxWidth: 320, alignment: .leading)
                                .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.04))
                        }
                    }

                    if rowIndex < rows.count - 1 {
                        Divider()
                            .gridCellUnsizedAxes([.horizontal])
                    }
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private func cellText(_ source: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(source)
    }
}

private struct CodeBlockView: View {
    let language: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language?.isEmpty == false ? language! : "code")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copied = false
                    }
                } label: {
                    Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.secondary.opacity(0.1))

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(10)
            }
        }
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
        )
    }
}
