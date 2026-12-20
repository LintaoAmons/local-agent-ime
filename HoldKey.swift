// 按住说话的键: 是哪个键, 怎么听它的按下和松开, 会和谁冲突。
import AppKit
import Carbon.HIToolbox

// MARK: - 哪个键

/// 一个组合键(Carbon 的键码和修饰键), 或单独的 Fn。Fn 就是键码 63 不带修饰键, 不另设一种类型。
struct Shortcut: Equatable {
    let keyCode: Int, modifiers: Int
    static let fn = Shortcut(keyCode: kVK_Function, modifiers: 0)
    static let standard = Shortcut(keyCode: kVK_Space, modifiers: controlKey | optionKey)

    /// 存盘的样子是 [键码, 修饰键]。
    var stored: [Int] { [keyCode, modifiers] }
    init(keyCode: Int, modifiers: Int) { (self.keyCode, self.modifiers) = (keyCode, modifiers) }
    init?(stored: Any?) {
        guard let pair = stored as? [Int], pair.count == 2 else { return nil }
        self.init(keyCode: pair[0], modifiers: pair[1])
        guard self == .fn || isUsable else { return nil }
    }

    init(_ event: NSEvent) {
        let flags: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        self.init(keyCode: Int(event.keyCode), modifiers: flags.reduce(0) { event.modifierFlags.contains($1.0) ? $0 | $1.1 : $0 })
    }

    private static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
                                       kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
    var isFunctionKey: Bool { Self.functionKeys.contains(keyCode) }
    /// 光一个字母或 Shift+字母占下来, 人就打不了字了。
    var isUsable: Bool { isFunctionKey || modifiers & (controlKey | optionKey | cmdKey) != 0 }

    var name: String {
        if self == .fn { return L("Fn (Globe)") }
        let held = [(controlKey, "Control"), (optionKey, "Option"), (shiftKey, "Shift"), (cmdKey, "Command")]
        return (held.filter { modifiers & $0.0 != 0 }.map(\.1) + [keyName]).joined(separator: "+")
    }

    private var keyName: String {
        if let index = Self.functionKeys.firstIndex(of: keyCode) { return "F\(index + 1)" }
        switch keyCode {
        case kVK_Space: return L("Space")
        case kVK_Return: return "Return"
        case kVK_ANSI_KeypadEnter: return "Enter"
        case kVK_Tab: return "Tab"
        case kVK_Delete: return "Delete"
        case kVK_ForwardDelete: return "Forward Delete"
        case kVK_Home: return "Home"
        case kVK_End: return "End"
        case kVK_PageUp: return "Page Up"
        case kVK_PageDown: return "Page Down"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default: return Self.character(keyCode) ?? "#\(keyCode)"
        }
    }

    /// 键帽上的字随键盘布局变(例如法语键盘), 所以问系统。中文输入法开着时也给出拉丁字母。
    private static func character(_ keyCode: Int) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &characters)
        }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return status == noErr && !text.isEmpty ? text.uppercased() : nil
    }
}

// MARK: - 冲突

/// 用了也能按, 但别人也在用同一个键。只提醒, 不拦着。
struct Clash: Equatable {
    let text: String
    var inKeyboardSettings = false   // 要到系统设置的键盘那一页去改

    static func with(_ shortcut: Shortcut) -> Clash? {
        if shortcut == .fn { return globe() }
        if [controlKey, controlKey | optionKey].contains(shortcut.modifiers), shortcut.keyCode == kVK_Space {
            // 系统默认用这两个换输入法; 只有一个输入法时换不了, 不算冲突
            guard usedByMacOS(shortcut), inputSources() > 1 else { return nil }
            return Clash(text: L("macOS also uses \(shortcut.name) to switch input sources. If that gets in the way, turn it off in Keyboard settings > Keyboard Shortcuts > Input Sources, or pick another key."), inKeyboardSettings: true)
        }
        if usedByMacOS(shortcut) {
            return Clash(text: L("macOS already uses \(shortcut.name). Turn it off in Keyboard settings > Keyboard Shortcuts, or pick another key."), inKeyboardSettings: true)
        }
        if shortcut == Shortcut(keyCode: kVK_Space, modifiers: optionKey) {
            return Clash(text: L("Raycast, Alfred and ChatGPT often use \(shortcut.name) too. If you have one of them, change it there or pick another key."))
        }
        if shortcut.modifiers & cmdKey != 0, shortcut.modifiers & (controlKey | optionKey) == 0 {
            return Clash(text: L("Many apps have shortcuts like \(shortcut.name). While it is chosen here, other apps will not get it."))
        }
        if shortcut.modifiers & (controlKey | cmdKey) == 0, !shortcut.isFunctionKey {
            return Clash(text: L("\(shortcut.name) may type a special character or move the cursor in other apps. While it is chosen here, it will not."))
        }
        return nil
    }

    /// 键盘设置里「按下地球仪键时」。0 是不执行任何操作; 没有这一项就是人没改过, 系统按自己的默认做事。
    /// 这一项没有公开的接口, 只能读系统的设置文件。
    private static func globe() -> Clash? {
        let usage = UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType").flatMap { Int("\($0)") }
        let action: String? = switch usage {
        case 1: L("Change Input Source")
        case 2: L("Show Emoji & Symbols")
        case 3: L("Start Dictation")
        default: nil
        }
        if usage == 0 { return nil }
        return Clash(text: action.map { L("macOS also reacts to this key: “Press Globe key to” is set to “\($0)”. In Keyboard settings, change it to “Do Nothing”.") }
                     ?? L("macOS also reacts to this key, for example by changing the input source or showing emoji. In Keyboard settings, set “Press Globe key to” to “Do Nothing”."),
                     inKeyboardSettings: true)
    }

    private static func usedByMacOS(_ shortcut: Shortcut) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        let mask = controlKey | optionKey | shiftKey | cmdKey   // 方向键和 F 键那几条还带着 Fn 位, 比的时候去掉
        return all.contains {
            guard $0[kHISymbolicHotKeyEnabled] as? Bool == true, $0[kHISymbolicHotKeyCode] as? Int == shortcut.keyCode,
                  let modifiers = $0[kHISymbolicHotKeyModifiers] as? Int else { return false }
            // 带 Fn 位的字母键是 Fn+字母, 和不带的不是一回事
            let needsFn = modifiers & Int(kEventKeyModifierFnMask) != 0
            return modifiers & mask == shortcut.modifiers && (!needsFn || shortcut.isFunctionKey || (kVK_LeftArrow...kVK_UpArrow).contains(shortcut.keyCode))
        }
    }

    private static func inputSources() -> Int {
        let wanted = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any,
                      kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        return (TISCreateInputSourceList(wanted, false)?.takeRetainedValue() as? [TISInputSource])?.count ?? 0
    }

    static func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
}

// MARK: - 听按下和松开

/// 组合键用 Carbon 热键: 同时给按下和松开, 不需要权限。
/// Fn 单独按不能注册成热键, 只能用只听不改的事件监听, 要辅助功能权限; 只在选了 Fn 时才开。
@MainActor
final class HoldKey {
    private let onPress: () -> Void, onRelease: () -> Void, onCancel: () -> Void
    private var hotKey: EventHotKeyRef?
    private var tap: CFMachPort?
    private var waiting: Timer?      // 等人给权限
    private var fnHeld = false

    init(onPress: @escaping () -> Void, onRelease: @escaping () -> Void, onCancel: @escaping () -> Void) {
        (self.onPress, self.onRelease, self.onCancel) = (onPress, onRelease, onCancel)
        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        // 随程序一直存在, 所以不留注销用的引用
        let me = Unmanaged.passRetained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let key = Unmanaged<HoldKey>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { pressed ? key.onPress() : key.onRelease() }
            return noErr
        }, kinds.count, kinds, me, nil)
    }

    /// 换成这个键。Fn 缺权限时不算错: 每秒再试一次, 人一给权限就能用。
    func use(_ shortcut: Shortcut) throws {
        stop()
        if shortcut == .fn {
            listenForFn()
            if tap == nil {
                waiting = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.listenForFn() }
                }
            }
            return
        }
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers),
                                         EventHotKeyID(signature: 0x4C41_494D, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        guard status == noErr else { throw AppError(L("Cannot register \(shortcut.name) (\(String(status))). Another app may be using it.")) }
    }

    /// 哪个键都不听了, 正在录的那一句作废。
    func stop() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let tap { CFMachPortInvalidate(tap) }   // 连带从 run loop 里拿掉
        waiting?.invalidate()
        (hotKey, tap, waiting, fnHeld) = (nil, nil, nil, false)
        onCancel()
    }

    private func listenForFn() {
        let kinds: [CGEventType] = [.flagsChanged, .keyDown]
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                eventsOfInterest: kinds.reduce(0) { $0 | 1 << $1.rawValue }, callback: { _, type, event, context in
            let key = Unmanaged<HoldKey>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { key.hear(type, event) }
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        waiting?.invalidate()
        waiting = nil
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    }

    /// 只看 Fn 的按下松开, 以及按住期间有没有按别的键; 按了什么不看也不留。
    func hear(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            // 停听的那一会儿可能正好松开了, 不补上就会一直录下去
            if fnHeld, !CGEventSource.flagsState(.combinedSessionState).contains(.maskSecondaryFn) { fnHeld = false; onRelease() }
            return
        }
        let isFn = type == .flagsChanged && event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Function)
        if isFn, event.flags.contains(.maskSecondaryFn) {
            let others: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
            guard !fnHeld, event.flags.isDisjoint(with: others) else { return }
            fnHeld = true
            onPress()
        } else if fnHeld, isFn {
            fnHeld = false
            onRelease()
        } else if fnHeld, event.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) {
            // 是 Fn+别的键(例如 Fn+Delete), 不是在说话。本程序替人按的 Command+V 不算, 那是上一句出字了
            fnHeld = false
            onCancel()
        }
    }
}

// MARK: - 录一个新的键

/// 设置页里「录一个组合键」期间, 窗口收到的按键都归这里。只收得到本窗口的键, 所以不需要权限。
@MainActor
final class ShortcutRecorder: ObservableObject {
    @Published private(set) var recording = false
    @Published private(set) var hint: String?
    private var monitor: Any?
    private var fnAlone = false
    private var done: (Shortcut?) -> Void = { _ in }

    /// done 恰好调用一次, 取消时给 nil。
    func start(_ done: @escaping (Shortcut?) -> Void) {
        guard !recording else { return }
        (recording, hint, fnAlone, self.done) = (true, nil, false, done)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated { self?.hear(event) }
            return nil
        }
    }

    func cancel() { finish(nil) }

    func hear(_ event: NSEvent) {
        guard recording else { return }
        let shortcut = Shortcut(event)
        if event.type == .flagsChanged {
            // 单独按一下 Fn 再松开, 就是选 Fn
            if event.keyCode == kVK_Function, !event.modifierFlags.contains(.function), fnAlone { return finish(.fn) }
            fnAlone = event.keyCode == kVK_Function && event.modifierFlags.contains(.function) && shortcut.modifiers == 0
            return
        }
        let withFn = fnAlone
        fnAlone = false
        if shortcut.keyCode == kVK_Escape, shortcut.modifiers == 0 { return finish(nil) }
        if withFn, !shortcut.isFunctionKey { return hint = L("Fn only works by itself, not together with other keys.") }
        guard shortcut.isUsable else { return hint = L("Add Control, Option or Command, otherwise you could not type that key any more.") }
        finish(shortcut)
    }

    private func finish(_ shortcut: Shortcut?) {
        guard recording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        (monitor, recording, hint) = (nil, false, nil)
        done(shortcut)
    }
}
