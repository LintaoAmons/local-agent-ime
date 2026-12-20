# Local Agent IME

Push-to-talk dictation for the macOS menu bar. Hold Control+Option+Space, speak, release: the recognized text goes to the clipboard, then is replaced by a version polished by Claude Code.

Despite the name, it is not an input method registered with macOS. It is a menu bar app, so it does not appear under System Settings > Keyboard > Input Sources.

Speak English, Mandarin, or Mandarin with English terms mixed in. There is nothing to switch: both recognizers listen at the same time and the more confident one is used.

[中文说明](#中文说明)

## How it works

- Speech is recognized on your Mac by the system's own dictation model. Audio stays in memory and is never written to disk.
- An English and a Mandarin recognizer hear the same audio. When neither is sure, which is typical of mixed speech, what both of them heard goes to the polishing step.
- The recognized text is sent to a background Claude Code session (Sonnet), which fixes misheard words, adds punctuation and drops filler words. If that fails or takes over 15 seconds, the raw text stays in the clipboard.
- The polished text is also typed at the cursor, by pressing Command+V for you. It never presses Return. To only copy, turn off Paste at Cursor in the menu.
- A plain-text glossary helps with your own terms. Say "Correction, X is Y" or "纠正，X 是 Y" to add one by voice.

## Languages

Speech: English and Mandarin. Mandarin is written in Simplified Chinese.

The interface is in English (the default), Simplified Chinese and Traditional Chinese. It follows the first language in System Settings > General > Language & Region, and falls back to English.

The interface language does not affect your text: polishing keeps the language you spoke and does not translate.

To add a language, add files only, no code:

1. Copy `Languages/en.lproj` to `Languages/<code>.lproj`, for example `fr.lproj`.
2. In both files, translate the text to the right of each `=`. Leave the left side and every `%@` as they are. Anything you leave out of `Localizable.strings` shows in English.
3. Build and look at it, without changing your system language:

       ./build.sh
       open "build/Local Agent IME.app" --args -AppleLanguages "(fr)"

4. Open a pull request. Please write commit messages in English.

## Requirements

- A Mac with Apple silicon, macOS 26 or later
- The dictation models for the languages you speak: System Settings > Keyboard > Dictation, add English (US) and Mandarin (China mainland). The app never downloads a model. Its menu shows which languages it can recognize.
- For polishing: [Claude Code](https://code.claude.com), installed and logged in. No separate API key is needed. Without it you should still get the raw text (not tested).

## Install

1. Download the zip from Releases and double-click it to unzip. Do not use the `unzip` command, which breaks the app's signature. Then move the app to Applications before opening it.
2. Open it. The app is signed with a Developer ID and notarized by Apple, so macOS only asks you to confirm that it was downloaded from the internet.
3. A microphone icon appears in the menu bar. There is no window or Dock icon.

## Permissions

- **Microphone** (required): asked the first time you hold the keys. Allow it, then hold them again.
- **Accessibility**: needed to type at the cursor. The app asks at launch while this is on and the permission is missing. Without it, the text is only copied and the app tells you so.

## Build from source

Needs `swiftc` from Xcode or the Command Line Tools. There are no third-party dependencies.

    ./build.sh
    open "build/Local Agent IME.app"

Your own build is signed ad hoc, so macOS may ask for permissions again after each build. `release.sh` is how the maintainer makes the signed and notarized zip.

To check recognition alone, from a terminal:

    "./build/Local Agent IME.app/Contents/MacOS/local-agent-ime" --cli --glossary sample-glossary.txt

To run the automated check, which uses no microphone, your real clipboard or other windows (it does use Claude Code):

    "./build/Local Agent IME.app/Contents/MacOS/local-agent-ime" --test /tmp/some-folder "text:some spoken text" recording.aiff

## Data and privacy

Everything is kept in `~/.local-agent-ime`:

- `CLAUDE.md`: the polishing instructions, written in Chinese
- `glossary.txt`: your glossary. After editing, choose Reload Glossary in the menu.
- `history.txt`: the last 20 utterances, raw and polished, as plain text

The recognized text and your glossary are sent to the service your Claude Code is logged in to. The app itself has no telemetry.

## License

[MIT](LICENSE)

## 中文说明

Mac 菜单栏小程序。它不是系统登记的输入法，不会出现在系统的输入法列表里。按住 Control+Option+空格说话，松开后原话进剪贴板，一两秒后换成润色稿。识别用系统自带的本机听写，润色用一个常驻的 Claude Code 会话(Sonnet)。声音只在内存里，不存盘；识别出的文字会发给 Claude Code 登录的那个服务。

**语言**：说英文、普通话或中英夹杂都可以，不用切换：两个识别器同时听，用更有把握的那个，都没把握时两边听到的都交给润色。润色稿跟着你说的语言走，不翻译。界面有英文(默认)、简体中文和繁体中文，跟随系统设置里排第一的语言，其他语言显示英文。加语言只要加 `Languages/<语言代码>.lproj` 两个文件，做法见上面的 Languages 一节。

**要求**：Apple 芯片，macOS 26 以上；「系统设置，键盘，听写」里加上你要说的语言，英文(美国)和中文(普通话)，应用不会自己下载，菜单里会显示能识别哪些；润色要装好并登录 Claude Code，不需要另外的 API 密钥。

**安装**：从 Releases 下载 zip，双击解开(别用命令行 unzip，会弄坏签名)，先把应用移到「应用程序」再打开。应用有开发者签名，经过 Apple 公证，第一次打开只需确认一次。

**授权**：麦克风必须给，第一次按住键时会问，允许后再按一次。辅助功能用来直接打到光标处(默认开)，没给时启动会提示，文字只进剪贴板；不想要就在菜单里关掉。

**从源码编译**：装好 Xcode 或 Command Line Tools，运行 `./build.sh`，再 `open "build/Local Agent IME.app"`。自己编译的是临时签名，每次重新编译后，系统可能重新要权限；辅助功能列表里有旧的一条时，先删掉再加(没有验证过)。

**开机自启**：菜单里勾「登录时自动启动」。勾之后不要移动应用的位置。
