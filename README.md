# Local Agent IME

Push-to-talk dictation for the macOS menu bar. Hold Control+Option+Space, speak, release: the recognized text goes to the clipboard, then is replaced by a version polished by Claude Code.

Despite the name, it is not an input method registered with macOS. It is a menu bar app, so it does not appear under System Settings > Keyboard > Input Sources.

It is made for dictating Chinese mixed with English technical terms. The interface is in Chinese, and recognition uses the Mandarin (zh_CN) model.

[中文说明](#中文说明)

## How it works

- Speech is recognized on your Mac by the system's own dictation model. Audio stays in memory and is never written to disk.
- The recognized text is sent to a background Claude Code session (Sonnet), which fixes misheard words, adds punctuation and drops filler words. If that fails or takes over 15 seconds, the raw text stays in the clipboard.
- Optionally, the polished text is also pasted at the cursor. It never presses Return.
- A plain-text glossary helps with your own terms. Say "纠正，X 是 Y" to add one by voice.

## Requirements

- A Mac with Apple silicon, macOS 26 or later
- The Chinese dictation model: System Settings > Keyboard > Dictation, add Mandarin (China mainland)
- For polishing: [Claude Code](https://code.claude.com), installed and logged in. No separate API key is needed. Without it you should still get the raw text (not tested).

## Install

1. Download the zip from Releases, unzip it, and move the app to Applications before opening it.
2. Open it. macOS will block it, because the app is ad-hoc signed and not notarized.
3. Go to System Settings > Privacy & Security, scroll down and click Open Anyway.
4. A microphone icon appears in the menu bar. There is no window or Dock icon.

If you would rather not run an unsigned download, build it from source.

## Permissions

- **Microphone** (required): asked the first time you hold the keys. Allow it, then hold them again.
- **Accessibility** (optional): only needed for pasting at the cursor, which is off by default.

## Build from source

Needs `swiftc` from Xcode or the Command Line Tools. There are no third-party dependencies.

    ./build.sh
    open "build/Local Agent IME.app"

To check recognition alone, from a terminal:

    "./build/Local Agent IME.app/Contents/MacOS/local-agent-ime" --cli --glossary sample-glossary.txt

To run the automated check, which uses no microphone, your real clipboard or other windows (it does use Claude Code):

    "./build/Local Agent IME.app/Contents/MacOS/local-agent-ime" --test /tmp/some-folder "text:一句原话" recording.aiff

## Data and privacy

Everything is kept in `~/.local-agent-ime`:

- `CLAUDE.md`: the polishing instructions
- `glossary.txt`: your glossary. After editing, choose 重新载入词表 (reload glossary) in the menu.
- `history.txt`: the last 20 utterances, raw and polished, as plain text

The recognized text and your glossary are sent to the service your Claude Code is logged in to. The app itself has no telemetry.

## License

[MIT](LICENSE)

## 中文说明

Mac 菜单栏小程序。它不是系统登记的输入法，不会出现在系统的输入法列表里。按住 Control+Option+空格说话，松开后原话进剪贴板，一两秒后换成润色稿。识别用系统自带的本机听写，润色用一个常驻的 Claude Code 会话(Sonnet)。声音只在内存里，不存盘；识别出的文字会发给 Claude Code 登录的那个服务。

**要求**：Apple 芯片，macOS 26 以上；「系统设置，键盘，听写」里加上中文(普通话)；润色要装好并登录 Claude Code，不需要另外的 API 密钥。

**安装**：从 Releases 下载 zip 解开，先把应用移到「应用程序」再打开。应用是临时签名，没有公证，第一次会被系统拦下，到「系统设置，隐私与安全性」里点「仍要打开」。

**授权**：麦克风必须给，第一次按住键时会问，允许后再按一次。辅助功能只有打开「直接打到光标处」才需要。

**从源码编译**：装好 Xcode 或 Command Line Tools，运行 `./build.sh`，再 `open "build/Local Agent IME.app"`。每次重新编译后，系统可能重新要权限；辅助功能列表里有旧的一条时，先删掉再加(没有验证过)。

**开机自启**：菜单里勾「登录时自动启动」。勾之后不要移动应用的位置。
