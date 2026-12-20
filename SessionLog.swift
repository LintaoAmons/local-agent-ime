// 和润色会话的最近收发, 只在内存里, 给主窗口看。
import Foundation

@MainActor
final class SessionLog: ObservableObject {
    enum State { case stopped, starting, running(pid_t) }
    /// 上一次起会话时看到的: 没装(找不到), 没登录, 找到了但没回话(例如定制版不认某个参数), 还是能用。
    enum Claude {
        case unknown, ready, notInstalled, signedOut, notWorking
        var isMissing: Bool { self == .notInstalled || self == .signedOut }
    }
    struct Exchange: Identifiable {
        let id = UUID(), time = Date()
        let pid: pid_t, sent: String
        var replies: [String] = [], ended: Date?, failed = false
    }
    @Published var state = State.stopped
    @Published var claude = Claude.unknown
    @Published var program: String?   // 用的是哪一个 claude
    @Published var trouble: String?   // 它报的错
    @Published var instructions = ""
    @Published private(set) var exchanges: [Exchange] = []   // 从早到晚, 最多 50 条

    func sent(_ text: String, to pid: pid_t) -> UUID {
        let one = Exchange(pid: pid, sent: text)
        exchanges = exchanges.suffix(49) + [one]
        return one.id
    }
    func replied(_ text: String, in id: UUID?) { change(id) { $0.replies.append(text) } }
    func ended(_ id: UUID?, ok: Bool) { change(id) { ($0.ended, $0.failed) = (Date(), !ok) } }
    func clear() { exchanges = [] }

    private func change(_ id: UUID?, _ work: (inout Exchange) -> Void) {
        guard let index = exchanges.lastIndex(where: { $0.id == id }) else { return }
        work(&exchanges[index])
    }
}
