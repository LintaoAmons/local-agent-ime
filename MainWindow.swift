// 主窗口: History, Glossary(在 Glossary.swift), Settings, Claude Session 四个 tab。
import AppKit
import Combine
import ServiceManagement
import SwiftUI

/// 人能改的设置, 以及设置页要显示的系统状态。store 为 nil 时不存盘(自动化验证用)。
@MainActor
final class Settings: ObservableObject {
    @Published var typeAtCursor: Bool { didSet { store?.set(typeAtCursor, forKey: "typeAtCursor") } }
    @Published var holdKey: Shortcut {
        didSet { holdKey == .standard ? store?.removeObject(forKey: "holdKey") : store?.set(holdKey.stored, forKey: "holdKey") }
    }
    /// 人指定的 Claude Code 路径或命令名, nil 是自己找。
    @Published var claude: String? { didSet { store?.set(claude, forKey: "claude") } }
    @Published var clash: Clash?
    @Published var permitted = true
    @Published var startsAtLogin = false
    /// 自带的模型没读出来的原因, 这时用的是系统听写。
    @Published var modelFailure: String?
    private let store: UserDefaults?
    var needsAccessibility: Bool { typeAtCursor || holdKey == .fn }

    init(store: UserDefaults?) {
        self.store = store
        holdKey = Shortcut(stored: store?.object(forKey: "holdKey")) ?? .standard
        claude = store?.string(forKey: "claude")
        typeAtCursor = store?.object(forKey: "typeAtCursor") as? Bool ?? true   // 默认打到光标处, 人关掉过就听人的
    }

    /// 只有第一次问时为真。
    func isFirstLaunch() -> Bool {
        defer { store?.set(true, forKey: "launched") }
        return store?.bool(forKey: "launched") != true
    }
}

enum Tab: Hashable { case history, glossary, settings, session }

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
                HistoryView(history: controller.history, settings: controller.settings, controller: controller)
                    .tabItem { Text(L("History")) }.tag(Tab.history)
                GlossaryView(glossary: controller.glossary)
                    .tabItem { Text(L("Glossary")) }.tag(Tab.glossary)
                SettingsView(settings: controller.settings, log: controller.polisher.log, glossary: controller.glossary, controller: controller) { selection.tab = .glossary }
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
    @ObservedObject var settings: Settings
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
                Text(search.isEmpty ? L("Nothing here yet. Hold \(settings.holdKey.name) and speak.") : L("No match"))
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

private struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var log: SessionLog
    @ObservedObject var glossary: Glossary
    let controller: Controller
    let openGlossary: () -> Void
    @State private var clearing = false
    @State private var claude = ""
    @State private var instructions = ""          // 编辑框里的
    @State private var savedInstructions = ""     // 会话在用的
    @State private var instructionsFailure: String?
    @State private var restoring = false
    @StateObject private var recorder = ShortcutRecorder()
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section { holdKey }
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
                LabeledContent(L("Speech")) {
                    Text(settings.modelFailure == nil ? L("Built-in model") : L("System dictation"))
                }
                if let failure = settings.modelFailure {
                    Text(L("The built-in model did not load, so the dictation built into macOS is used and mixed speech is misheard more often. Please download the app again. (\(failure))"))
                        .foregroundStyle(.red)
                } else {
                    Text(L("Understands English, Mandarin and both mixed. Runs on this Mac, nothing to install."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                LabeledContent(L("Polishing")) {
                    switch log.claude {
                    case .unknown: Text(L("Checking Claude Code"))
                    case .ready: Text(L("Claude Code, signed in"))
                    case .notInstalled: Text(settings.claude == nil ? L("Claude Code is not installed") : L("Claude Code was not found")).foregroundStyle(.red)
                    case .signedOut: Text(L("Claude Code is not signed in")).foregroundStyle(.red)
                    case .notWorking: Text(L("Claude Code was found but does not answer")).foregroundStyle(.red)
                    }
                }
                claudeHelp
                TextField(L("Claude Code program"), text: $claude, prompt: Text(L("Found automatically")))
                    .textFieldStyle(.roundedBorder).onSubmit { useClaude(claude) }
                HStack {
                    Button(L("Use This")) { useClaude(claude) }.disabled(claude == settings.claude ?? "")
                    Button(L("Choose…"), action: chooseClaude)
                    Button(L("Find Automatically")) { useClaude("") }.disabled(settings.claude == nil)
                }
                Text(L("Only needed if yours has another name or location, for example a version made by your company. Enter a path or a command name. Shell aliases are not seen."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section { instructionsEditor }
            Section {
                LabeledContent(L("Glossary")) {
                    Text(String(glossary.entries.count)).monospacedDigit()
                    Button(L("Open"), action: openGlossary)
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
        .confirmationDialog(L("Restore the default instructions? Your own version will be deleted."), isPresented: $restoring) {
            Button(L("Restore Default"), role: .destructive) { customize(nil) }
            Button(L("Cancel"), role: .cancel) {}
        }
        .onAppear {
            claude = settings.claude ?? ""
            if instructions == savedInstructions { loadInstructions() }   // 没存的改动不冲掉
            refresh()
        }
        .onChange(of: settings.claude) { claude = settings.claude ?? "" }
        .onDisappear(perform: recorder.cancel)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recorder.cancel() }
        .onReceive(tick) { _ in refresh() }   // 人在系统设置里勾上权限, 这里一秒内跟上
    }

    /// 用的是哪一个程序; 用不了时怎么办。
    @ViewBuilder private var claudeHelp: some View {
        if let program = log.program {
            Text(program).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        }
        if log.claude == .notWorking {
            if let trouble = log.trouble { Text(trouble).font(.caption.monospaced()).foregroundStyle(.red).textSelection(.enabled) }
            Text(L("Check your connection, or choose another program below. To try again, start a new session in the Claude Session tab."))
                .font(.caption).foregroundStyle(.secondary)
        } else if log.claude == .notInstalled, let chosen = settings.claude {
            Text(L("There is no program at “\(chosen)”. Your words are typed as recognized, without polishing."))
                .font(.caption).foregroundStyle(.red)
        } else if log.claude.isMissing {
            HStack {
                Text(log.claude == .signedOut
                     ? L("Your words are typed as recognized, without polishing. To turn it on, run claude in Terminal and sign in.")
                     : L("Your words are typed as recognized, without polishing. To turn it on, install Claude Code, then run claude in Terminal and sign in."))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Link(L("How to install and sign in"), destination: URL(string: "https://code.claude.com/docs/en/setup")!)
            }
        }
    }

    private var customized: Bool { savedInstructions != defaultInstructions }

    @ViewBuilder private var instructionsEditor: some View {
        LabeledContent(L("Instructions for polishing")) {
            if customized { Text(L("Custom")).foregroundStyle(.tint).bold() } else { Text(L("Default")) }
        }
        TextEditor(text: $instructions).font(.callout.monospaced()).frame(height: 170)
        HStack {
            Button(L("Save")) { customize(instructions) }
                .disabled(instructions == savedInstructions || instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(L("Discard Changes")) { instructions = savedInstructions }.disabled(instructions == savedInstructions)
            Button(L("Restore Default")) { restoring = true }.disabled(!customized)
        }
        if let instructionsFailure { Text(instructionsFailure).foregroundStyle(.red) }
        Text(L("What Claude Code is told when a session starts. Saving starts a new session. The app always adds its own rules for the glossary, corrections and history after this text. The Claude Session tab shows everything."))
            .font(.caption).foregroundStyle(.secondary)
    }

    private func loadInstructions() {
        do {
            savedInstructions = try controller.folder.customInstructions()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? defaultInstructions
            instructions = savedInstructions
        } catch { instructionsFailure = describe(error) }
    }

    private func customize(_ text: String?) {
        do {
            try controller.customize(text)
            instructionsFailure = nil
            loadInstructions()
        } catch { instructionsFailure = describe(error) }
    }

    private func useClaude(_ program: String) {
        controller.useClaude(program)
        claude = settings.claude ?? ""   // 去掉了首尾空格, 或者本来就没变
    }

    private func chooseClaude() {
        let panel = NSOpenPanel()
        panel.showsHiddenFiles = true     // 多半在 ~/.local 这类隐藏文件夹里
        panel.resolvesAliases = false     // 留着符号链接, 它升级后才跟得上
        if panel.runModal() == .OK, let url = panel.url { useClaude(url.path) }
    }

    @ViewBuilder private var holdKey: some View {
        LabeledContent(L("Key to hold while speaking")) {
            Text(recorder.recording ? L("Press the new keys, or Esc to cancel") : settings.holdKey.name)
                .foregroundStyle(recorder.recording ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        }
        HStack {
            Button(recorder.recording ? L("Cancel") : L("Record Shortcut…")) {
                if recorder.recording { return recorder.cancel() }
                controller.holdKey.stop()   // 不然按到现在用的键就开始录音了
                recorder.start { choose($0 ?? settings.holdKey) }
            }
            Button(L("Use Fn (Globe)")) { choose(.fn) }.disabled(recorder.recording || settings.holdKey == .fn)
            Button(L("Restore Default")) { choose(.standard) }.disabled(recorder.recording || settings.holdKey == .standard)
        }
        if let hint = recorder.hint { Text(hint).foregroundStyle(.red) }
        if settings.holdKey == .fn, !settings.permitted {
            HStack {
                Text(L("Accessibility permission is missing, so the Fn key does not work yet.")).foregroundStyle(.red)
                Button(L("Allow…")) { Cursor.askPermission() }
            }
        }
        if let clash = settings.clash {
            HStack {
                Text(clash.text).foregroundStyle(.orange)
                if clash.inKeyboardSettings {
                    Spacer()
                    Button(L("Open Keyboard Settings…"), action: Clash.openKeyboardSettings)
                }
            }
        }
    }

    private func choose(_ shortcut: Shortcut) {
        controller.hold(shortcut)
        refresh()
    }

    private func refresh() {
        let clash = Clash.with(settings.holdKey)   // 人在系统设置里改好了, 这里也一秒内跟上
        if settings.clash != clash { settings.clash = clash }
        if NSApp.isActive { controller.polisher.recheck() }   // 窗口关着时不去反复起进程
        let permitted = controller.world.cursorPermitted(), login = SMAppService.mainApp.status == .enabled
        glossary.refresh()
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
