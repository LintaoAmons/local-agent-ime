// 词表: 读, 改, 和主窗口里的那一页。
// 文件是给人和润色会话直接读写的纯文本, 一行一条:「听成的样子=正确写法」或只有正确写法; # 开头是标题。
// 所以这里只动要改的那一行, 其余原样留着; 每次改之前都重新读文件, 因为会话随时会往里加词。
import AppKit
import Combine
import SwiftUI

struct GlossaryEntry: Identifiable, Equatable {
    let line: Int, section: String?, heard: String?, right: String
    var id: String { "\(line) \(heard ?? "")=\(right)" }
    /// 行号会因为别处的增删而变, 认一条词看内容。
    func isSame(as other: GlossaryEntry) -> Bool { (section, heard, right) == (other.section, other.heard, other.right) }
}

private func heading(_ line: String) -> String? {
    let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
    return line.hasPrefix("#") ? line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) : nil
}

private func parse(_ lines: [String]) -> [GlossaryEntry] {
    var section: String?
    return lines.enumerated().compactMap { number, line in
        if let title = heading(line) { section = title; return nil }
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let eq = text.firstIndex(of: "=") else {
            return text.isEmpty ? nil : GlossaryEntry(line: number, section: section, heard: nil, right: text)
        }
        let heard = text[..<eq].trimmingCharacters(in: .whitespaces), right = text[text.index(after: eq)...].trimmingCharacters(in: .whitespaces)
        return right.isEmpty ? nil : GlossaryEntry(line: number, section: section, heard: heard.isEmpty ? nil : heard, right: right)
    }
}

/// 按换行符拆, 行尾的 \r 留在行里, 拼回去一个字节都不变。
private func readLines(_ url: URL) throws -> [String] {
    try String(contentsOf: url, encoding: .utf8).unicodeScalars
        .split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
}

/// 去重后的正确写法, 给识别用。
func glossaryTerms(_ url: URL) throws -> [String] {
    var seen = Set<String>()
    return parse(try readLines(url)).map(\.right).filter { seen.insert($0).inserted }
}

/// 「人确认过」和「待确认」两个标题在这个词表里的写法。文件是第一次启动时按当时的界面语言建的, 之后换了语言也不改它。
func glossaryTitles(_ url: URL) -> (confirmed: String, learned: String) {
    let titles = ((try? readLines(url)) ?? []).compactMap(heading)
    let languages = Bundle.main.localizations.compactMap { Bundle.main.path(forResource: $0, ofType: "lproj") }.compactMap(Bundle.init(path:))
    func used(_ key: String, _ otherwise: String) -> String {
        let known = languages.map { $0.localizedString(forKey: key, value: nil, table: nil) }
        return titles.first(where: known.contains) ?? otherwise
    }
    return (used("Confirmed", L("Confirmed")), used("Learned, to be confirmed", L("Learned, to be confirmed")))
}

@MainActor
final class Glossary: ObservableObject {
    @Published private(set) var entries: [GlossaryEntry] = []
    @Published private(set) var failure: String?
    @Published var search = ""
    let url: URL
    let confirmed: String, learned: String
    var onChange: () -> Void = {}

    init(_ folder: DataFolder) {
        url = folder.glossary
        (confirmed, learned) = glossaryTitles(url)
        refresh()
    }

    var shown: [GlossaryEntry] {
        let words = search.trimmingCharacters(in: .whitespaces)
        return words.isEmpty ? entries : entries.filter { one in
            [one.heard, one.right].contains { $0?.localizedCaseInsensitiveContains(words) == true }
        }
    }

    /// 会话和别的编辑器也会改这个文件, 页面开着时每秒看一次。
    func refresh() {
        do {
            let now = parse(try readLines(url))
            if now != entries { entries = now }
            if failure != nil { failure = nil }
        } catch {
            if !entries.isEmpty { entries = [] }
            if failure != describe(error) { failure = describe(error) }
        }
    }

    func add(heard: String, right: String) throws {
        let text = try line(heard, right)
        try change { lines in
            try Self.refuseDuplicate(text, in: lines)
            insert(text, into: &lines)
        }
    }

    func replace(_ entry: GlossaryEntry, heard: String, right: String) throws {
        let text = try line(heard, right)
        try change { lines in
            let index = try Self.find(entry, in: lines)
            try Self.refuseDuplicate(text, in: lines, except: index)
            lines[index] = text + (lines[index].hasSuffix("\r") ? "\r" : "")
        }
    }

    func delete(_ entry: GlossaryEntry) throws {
        try change { $0.remove(at: try Self.find(entry, in: $0)) }
    }

    /// 从「待确认」挪到「人确认过」, 之后会话不许再动它。
    func confirm(_ entry: GlossaryEntry) throws {
        try change { lines in
            let text = lines.remove(at: try Self.find(entry, in: lines))
            insert(text.trimmingCharacters(in: .whitespacesAndNewlines), into: &lines)
        }
    }

    private func change(_ work: (inout [String]) throws -> Void) throws {
        defer { refresh() }
        var lines = try readLines(url)
        try work(&lines)
        // 词表可能是指向别处的符号链接, 写到它指的那个文件, 不把链接换掉
        try lines.joined(separator: "\n").write(to: url.resolvingSymlinksInPath(), atomically: true, encoding: .utf8)
        onChange()
    }

    /// 加在「人确认过」那一段的最后一条后面; 没有这个标题就在文件末尾补上。
    private func insert(_ text: String, into lines: inout [String]) {
        let ending = lines.first?.hasSuffix("\r") == true ? "\r" : ""
        guard let title = lines.firstIndex(where: { heading($0) == confirmed }) else {
            if lines.last?.isEmpty == true { lines.removeLast() }
            lines += ["# \(confirmed)" + ending, text + ending, ""]
            return
        }
        let end = lines[(title + 1)...].firstIndex { heading($0) != nil } ?? lines.count
        let last = lines[title..<end].lastIndex { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }!
        lines.insert(text + ending, at: last + 1)
    }

    private static func find(_ entry: GlossaryEntry, in lines: [String]) throws -> Int {
        let same = parse(lines).filter { $0.isSame(as: entry) }
        guard let found = same.first(where: { $0.line == entry.line }) ?? same.first else {
            throw AppError(L("This entry was just changed elsewhere. Please try again."))
        }
        return found.line
    }

    private static func refuseDuplicate(_ text: String, in lines: [String], except index: Int? = nil) throws {
        let new = parse([text])[0]
        if parse(lines).contains(where: { $0.line != index && $0.heard == new.heard && $0.right == new.right }) {
            throw AppError(L("This is already in the glossary."))
        }
    }

    /// 拼成文件里的一行。会让这一行读成别的意思的写法一律不收。
    private func line(_ heard: String, _ right: String) throws -> String {
        let clean = { (text: String) in
            text.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        }
        let heard = clean(heard), right = clean(right)
        let text = heard.isEmpty ? right : "\(heard)=\(right)"
        guard let read = parse([text]).first, (read.heard ?? "", read.right) == (heard, right) else {
            throw AppError(L("An entry cannot start with #, and only the correct spelling of a misheard word can contain =."))
        }
        return text
    }
}

// MARK: - 词表页

struct GlossaryView: View {
    @ObservedObject var glossary: Glossary
    @State private var editing: GlossaryEntry?
    @State private var adding = false
    @State private var heard = ""
    @State private var right = ""
    @State private var failure: String?
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        let shown = glossary.shown
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(L("Search"), text: $glossary.search).textFieldStyle(.roundedBorder)
                Text(String(shown.count)).foregroundStyle(.secondary).monospacedDigit()
                Button(L("Add…")) { start(nil) }.disabled(adding)
                Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([glossary.url]) }
            }
            Text(L("Helps both recognition and polishing. Changes here take effect by themselves. After editing the file in another app, choose Reload Glossary in the menu."))
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Text(L("Heard as")).frame(maxWidth: .infinity, alignment: .leading)
                Text(L("Correct spelling")).frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(width: Self.buttons, height: 1)
            }
            .font(.headline).padding(.horizontal, 16)
            if adding { editor.padding(.horizontal, 16) }
            if let problem = glossary.failure ?? (editing == nil && !adding ? failure : nil) {
                Text(problem).foregroundStyle(.red).font(.caption).padding(.horizontal, 16)
            }
            if shown.isEmpty {
                Text(glossary.search.isEmpty ? L("No entries yet. Add one here, or hold the key and say “Correction, X is Y”.") : L("No match"))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(sections(shown), id: \.first!.id) { section in
                        Section(section.first!.section ?? "") {
                            ForEach(section) { row($0) }
                        }
                    }
                }
            }
        }
        .onAppear(perform: glossary.refresh)
        .onReceive(tick) { _ in glossary.refresh() }
    }

    private static let buttons: CGFloat = 200

    /// 按文件里的顺序, 同一个标题下的归一组。
    private func sections(_ entries: [GlossaryEntry]) -> [[GlossaryEntry]] {
        entries.reduce(into: []) { groups, one in
            if groups.last?.last?.section == one.section, !groups.isEmpty { groups[groups.count - 1].append(one) } else { groups.append([one]) }
        }
    }

    @ViewBuilder private func row(_ entry: GlossaryEntry) -> some View {
        if let editing, editing.isSame(as: entry) { editor } else {
            HStack(spacing: 16) {
                Text(entry.heard ?? "").foregroundStyle(.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                Text(entry.right).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    if entry.section == glossary.learned { Button(L("Confirm")) { attempt { try glossary.confirm(entry) } } }
                    Button(L("Edit")) { start(entry) }
                    Button(L("Delete"), role: .destructive) { attempt { try glossary.delete(entry) } }
                }
                .controlSize(.small).frame(width: Self.buttons, alignment: .trailing)
            }
            .padding(.vertical, 3)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 16) {
                TextField("", text: $heard, prompt: Text(L("Optional"))).labelsHidden()
                TextField("", text: $right, prompt: Text(L("Correct spelling"))).labelsHidden()
                HStack {
                    Button(L("Cancel"), action: stop).keyboardShortcut(.cancelAction)
                    Button(L("Save"), action: save).keyboardShortcut(.defaultAction)
                        .disabled(right.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .controlSize(.small).frame(width: Self.buttons, alignment: .trailing)
            }
            .textFieldStyle(.roundedBorder)
            if let failure { Text(failure).foregroundStyle(.red).font(.caption) }
        }
    }

    private func start(_ entry: GlossaryEntry?) {
        (editing, adding, failure) = (entry, entry == nil, nil)
        (heard, right) = (entry?.heard ?? "", entry?.right ?? "")
    }
    private func stop() { (editing, adding, failure) = (nil, false, nil) }
    private func save() {
        attempt {
            if let editing { try glossary.replace(editing, heard: heard, right: right) } else { try glossary.add(heard: heard, right: right) }
            stop()
        }
    }
    private func attempt(_ work: () throws -> Void) {
        failure = nil
        do { try work() } catch { failure = describe(error) }
    }
}
