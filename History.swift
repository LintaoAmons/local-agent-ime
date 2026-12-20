// 说过的话, 一行一条 JSON, 只追加; 只有人改了某一条时才改那一行。
import Foundation

struct Utterance: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var time = Date()
    var raw: String            // 识别原文
    var polished: String?      // 润色后; 没成就没有
    var typed: String?         // 真的打到光标处的文字; 只进剪贴板的没有
    var glossary: String?      // 这一句是在改词表时, 记下的词条
    var edited: String?        // 人改成的样子
    var editedAt: Date?

    var current: String { edited ?? polished ?? raw }
}

@MainActor
final class History: ObservableObject {
    @Published private(set) var all: [Utterance] = []   // 从早到晚
    private let file: URL

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()
    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(_ file: URL) {
        self.file = file
        all = lines().compactMap(Self.parse)
    }

    func append(_ utterance: Utterance) throws {
        all.append(utterance)
        if !FileManager.default.fileExists(atPath: file.path) {
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Self.encoder.encode(utterance) + Data("\n".utf8))
    }

    /// 只换那一行。认不出的行原样留着, 不因为改一条就丢掉别的。
    func edit(_ id: String, to text: String) throws -> Utterance {
        guard let index = all.firstIndex(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
        var changed = all[index]
        changed.edited = text
        changed.editedAt = Date()
        let line = String(decoding: try Self.encoder.encode(changed), as: UTF8.self)
        let updated = lines().map { Self.parse($0)?.id == id ? line : $0 }
        try Data((updated.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        all[index] = changed
        return changed
    }

    func clear() throws {
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        all = []
    }

    private func lines() -> [String] {
        ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }
    private static func parse(_ line: String) -> Utterance? { try? decoder.decode(Utterance.self, from: Data(line.utf8)) }

    /// 1.2 以前只留最近 20 条在 history.txt(时间, 原话, 润色各一行)。搬进来之后删掉它, 免得清空历史时漏掉。
    func adopt(_ old: URL) throws {
        guard let text = try? String(contentsOf: old, encoding: .utf8) else { return }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "yyyy-MM-dd HH:mm:ss"
        for entry in text.components(separatedBy: "\n\n") {
            let lines = entry.components(separatedBy: "\n")
            guard lines.count >= 3, let time = clock.date(from: lines[0]) else { continue }
            let value = { (line: String) in   // 去掉行首的「原话:」之类
                line.firstIndex { ":：".contains($0) }.map { line[line.index(after: $0)...].trimmingCharacters(in: .whitespaces) } ?? line
            }
            let polished = value(lines[2])
            let failed = ["(没成)", "(failed)", "(沒有成功)"].contains(polished)
            try append(Utterance(time: time, raw: value(lines[1]), polished: failed ? nil : polished))
        }
        try FileManager.default.removeItem(at: old)
    }
}
