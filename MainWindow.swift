// 主窗口: History, Settings, Claude Session 三个 tab。
import AppKit
import Combine
import ServiceManagement
import SwiftUI

/// 识别哪种语言。自动是两个识别器一起听。
enum SpeechChoice: String, CaseIterable {
    case automatic, english, mandarin
    var name: String {
        switch self {
        case .automatic: L("Automatic")
        case .english: L("English")
        case .mandarin: L("Mandarin")
        }
    }
}

/// 人能改的设置, 以及设置页要显示的系统状态。store 为 nil 时不存盘(自动化验证用)。
@MainActor
final class Settings: ObservableObject {
    @Published var typeAtCursor: Bool { didSet { store?.set(typeAtCursor, forKey: "typeAtCursor") } }
    @Published var speech: SpeechChoice { didSet { store?.set(speech.rawValue, forKey: "speech") } }
    @Published var permitted = true
    @Published var startsAtLogin = false
    @Published var installed = InstalledSpeech()
    private let store: UserDefaults?

    init(store: UserDefaults?) {
        self.store = store
        typeAtCursor = store?.object(forKey: "typeAtCursor") as? Bool ?? true   // 默认打到光标处, 人关掉过就听人的
        speech = store?.string(forKey: "speech").flatMap(SpeechChoice.init) ?? .automatic
    }

    /// 选定只用一种语言的人, 不提醒另一种。
    var lacksEnglish: Bool { !installed.english && speech != .mandarin }
    var lacksMandarin: Bool { !installed.mandarin && speech != .english }

    /// 缺的情况变了才再提醒。
    func shouldRemindAboutSpeech() -> Bool {
        let lacking = (lacksEnglish ? "english " : "") + (lacksMandarin ? "mandarin" : "")
        defer { store?.set(lacking, forKey: "remindedSpeech") }
        return !lacking.isEmpty && store?.string(forKey: "remindedSpeech") != lacking
    }
}

enum Tab: Hashable { case history, settings, session }

@MainActor
final class MainWindow {
    private final class Selection: ObservableObject { @Published var tab = Tab.history }
    private let selection = Selection()
    let window: NSWindow

    init(_ controller: Controller) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 520),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Local Agent IME"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 620, height: 360)
        window.contentView = NSHostingView(rootView: Root(selection: selection, controller: controller))
        window.center()
    }

    func show(_ tab: Tab) {
        selection.tab = tab
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private struct Root: View {
        @ObservedObject var selection: Selection
        let controller: Controller
        var body: some View {
            TabView(selection: $selection.tab) {
                HistoryView(history: controller.history, controller: controller)
                    .tabItem { Text(L("History")) }.tag(Tab.history)
                SettingsView(settings: controller.settings, controller: controller)
                    .tabItem { Text(L("Settings")) }.tag(Tab.settings)
                SessionView(log: controller.polisher.log, controller: controller)
                    .tabItem { Text(L("Claude Session")) }.tag(Tab.session)
            }
            .padding()
        }
    }
}

/// 菜单栏程序没有主菜单, 那样输入框里 Command+C 和 Command+V 都不灵, 所以补一个。
@MainActor
func editingMenu() -> NSMenu {
    let bar = NSMenu()
    bar.addItem(NSMenuItem())   // 第一项是应用自己的, 留空
    let edit = NSMenu(title: L("Edit"))
    for (title, action, key) in [
        (L("Undo"), Selector(("undo:")), "z"), (L("Redo"), Selector(("redo:")), "Z"),
        (L("Cut"), #selector(NSText.cut), "x"), (L("Copy"), #selector(NSText.copy(_:)), "c"),
        (L("Paste"), #selector(NSText.paste), "v"), (L("Select All"), #selector(NSText.selectAll), "a"),
        (L("Close Window"), #selector(NSWindow.performClose), "w"),
    ] { edit.addItem(withTitle: title, action: action, keyEquivalent: key) }
    let item = NSMenuItem()
    item.submenu = edit
    bar.addItem(item)
    return bar
}

// MARK: - History

private struct HistoryView: View {
    @ObservedObject var history: History
    let controller: Controller
    @State private var search = ""

    private var shown: [Utterance] {
        let newest = Array(history.all.reversed())
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return newest }
        return newest.filter { one in
            [one.raw, one.polished, one.edited, one.glossary].contains { $0?.localizedCaseInsensitiveContains(words) == true }
        }
    }

    var body: some View {
        let shown = shown
        VStack(spacing: 8) {
            HStack {
                TextField(L("Search"), text: $search).textFieldStyle(.roundedBorder)
                Text(String(shown.count)).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack(spacing: 16) {
                Text(L("Recognized")).frame(maxWidth: .infinity, alignment: .leading)
                Text(L("Polished, click to edit")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.headline).padding(.horizontal, 16)
            if shown.isEmpty {
                Text(search.isEmpty ? L("Nothing here yet. Hold Control+Option+Space and speak.") : L("No match"))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(shown) { Row(utterance: $0, controller: controller) }
            }
        }
    }
}

private struct Row: View {
    let utterance: Utterance
    let controller: Controller
    @State private var draft: String?
    @State private var failure: String?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(utterance.time.formatted(Date.FormatStyle(date: .abbreviated, time: .standard, locale: interfaceLocale)))
                if utterance.typed != nil { Text(L("typed at the cursor")) }
                if utterance.edited != nil { Text(L("edited by you")).foregroundStyle(.tint) }
            }
            .font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 16) {
                Text(utterance.raw).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                right.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private var right: some View {
        if let entry = utterance.glossary {
            Text(L("Saved: \(entry)")).foregroundStyle(.secondary)
        } else if let draft {
            VStack(alignment: .leading, spacing: 6) {
                TextField("", text: Binding(get: { draft }, set: { self.draft = $0 }), axis: .vertical)
                    .textFieldStyle(.roundedBorder).focused($typing).onAppear { typing = true }
                HStack {
                    Button(L("Confirm"), action: confirm).keyboardShortcut(.return, modifiers: .command)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft == utterance.current)
                    Button(L("Cancel")) { self.draft = nil }.keyboardShortcut(.cancelAction)
                }
                if let failure { Text(failure).foregroundStyle(.red).font(.caption) }
            }
        } else {
            Button { draft = utterance.current } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(utterance.current)
                    if utterance.edited != nil, let polished = utterance.polished {
                        Text(polished).strikethrough().font(.callout).foregroundStyle(.secondary)
                    } else if utterance.polished == nil {
                        Text(L("Not polished")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(L("Click to edit"))
        }
    }

    private func confirm() {
        guard let draft else { return }
        do {
            try controller.edit(utterance.id, to: draft.trimmingCharacters(in: .whitespacesAndNewlines))
            (self.draft, failure) = (nil, nil)
        } catch {
            failure = describe(error)
        }
    }
}

// MARK: - Settings

/// 落在「系统设置, 键盘」。听写在那一页的最下面; 带了 Dictation 锚点, 但 macOS 27.2 上不会自己滚过去。
@MainActor
func openDictationSettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Dictation")!)
}

private struct SettingsView: View {
    @ObservedObject var settings: Settings
    let controller: Controller
    @State private var clearing = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Picker(L("Polished text"), selection: $settings.typeAtCursor) {
                    Text(L("Type at the cursor")).tag(true)
                    Text(L("Copy to the clipboard only")).tag(false)
                }
                .pickerStyle(.radioGroup)
                if settings.typeAtCursor, !settings.permitted {
                    HStack {
                        Text(L("Accessibility permission is missing, so text is only copied.")).foregroundStyle(.red)
                        Button(L("Allow…")) { Cursor.askPermission() }
                    }
                }
            }
            Section {
                Picker(L("Speech"), selection: $settings.speech) {
                    ForEach(SpeechChoice.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Text(L("Automatic handles English, Mandarin and both mixed."))
                    .font(.caption).foregroundStyle(.secondary)
                model(L("English"), settings.installed.english,
                      lacking: settings.lacksEnglish ? L("English is not installed, so English will be misheard.") : nil)
                model(L("Mandarin"), settings.installed.mandarin,
                      lacking: settings.lacksMandarin ? L("Mandarin is not installed, so Chinese will be misheard.") : nil)
                if settings.lacksEnglish || settings.lacksMandarin {
                    HStack {
                        Text(L("In Keyboard settings, scroll down to Dictation, turn it on, and add the language next to Languages. This page updates once it has downloaded."))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(L("Open Keyboard Settings…")) { openDictationSettings() }
                    }
                }
            }
            Section {
                Toggle(L("Start at Login"), isOn: Binding(get: { settings.startsAtLogin }, set: { _ in controller.toggleLogin() }))
            }
            Section {
                LabeledContent(L("History")) {
                    Button(L("Clear History…"), role: .destructive) { clearing = true }.disabled(controller.history.all.isEmpty)
                }
                Text(L("Kept on this Mac in \(controller.folder.history.path)")).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(L("Delete all history? This cannot be undone. The glossary is kept."), isPresented: $clearing) {
            Button(L("Delete All"), role: .destructive) { controller.clearHistory() }
            Button(L("Cancel"), role: .cancel) {}
        }
        .onAppear(perform: refresh)
        .onReceive(tick) { _ in refresh() }   // 人在系统设置里勾上权限, 这里一秒内跟上
    }

    @ViewBuilder private func model(_ name: String, _ installed: Bool, lacking: String?) -> some View {
        LabeledContent(name) { Text(installed ? L("Installed") : L("Not installed")).foregroundStyle(lacking == nil ? Color.secondary : .red) }
        if let lacking { Text(lacking).foregroundStyle(.red) }
    }

    private func refresh() {
        Task {
            let installed = await controller.world.installedSpeech()
            if settings.installed != installed { settings.installed = installed }
        }
        let permitted = controller.world.cursorPermitted(), login = SMAppService.mainApp.status == .enabled
        if settings.permitted != permitted { settings.permitted = permitted }
        if settings.startsAtLogin != login { settings.startsAtLogin = login }
    }
}

// MARK: - Claude Session

/// 只能看, 不能往里打字。会话是本程序的子进程, 用管道收发 JSON, 没有能接到终端里的画面;
/// 在终端里另开一个也不是同一个会话。所以把收发的内容原样显示在这里, 坏了就换一个。
private struct SessionView: View {
    @ObservedObject var log: SessionLog
    let controller: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().frame(width: 9, height: 9).foregroundStyle(color)
                Text(status).font(.headline)
                Spacer()
                Button(L("Start a New Session")) { controller.restartSession() }
            }
            Text(L("You can watch here but not type, so nothing you do can break it. If it gets stuck, start a new session. The glossary and history are kept."))
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup(L("Instructions it was started with")) {
                ScrollView {
                    Text(log.instructions).font(.callout.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 160)
            }
            HStack(spacing: 16) {
                Text(L("Sent")).frame(maxWidth: .infinity, alignment: .leading)
                Text(L("Replied")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.headline).padding(.horizontal, 16)
            List(log.exchanges.reversed()) { one in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(one.time.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: interfaceLocale)))
                        Text(L("process \(String(one.pid))"))
                        switch one.ended {
                        case nil: Text(L("waiting"))
                        case let end?: Text(L("\(String(format: "%.1f", end.timeIntervalSince(one.time))) s"))
                        }
                        if one.failed { Text(L("failed")).foregroundStyle(.red) }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .top, spacing: 16) {
                        Text(one.sent).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        Text(one.replies.joined(separator: "\n")).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    private var status: String {
        switch log.state {
        case .running(let pid): L("Running, process \(String(pid))")
        case .starting: L("Starting")
        case .stopped: L("Not running. It starts again with the next thing you say.")
        }
    }
    private var color: Color {
        switch log.state {
        case .running: .green
        case .starting: .orange
        case .stopped: .red
        }
    }
}
