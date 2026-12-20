# Local Agent IME

Push-to-talk dictation for the macOS menu bar. Hold Control+Option+Space, speak, release: the recognized text goes to the clipboard, then is replaced by a version polished by Claude Code. You can [change the key](#the-key-to-hold), for example to Fn alone.

Despite the name, it is not an input method registered with macOS. It is a menu bar app, so it does not appear under System Settings > Keyboard > Input Sources.

Speak English, Mandarin, or Mandarin with English terms mixed in. One built-in model understands all three, so there is nothing to switch, download or set up.

[Website](https://local-agent-ime.pages.dev) | [中文说明](#中文说明)

## How it works

- Speech is recognized on your Mac by a model that ships inside the app ([X-ASR](https://github.com/Gilgamesh-J/X-ASR), run by [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)). Audio stays in memory and is never written to disk.
- The model is told to expect about 50 common programming words plus your glossary, so add the terms you use. Entries with digits, or with characters the model does not know, are left out of this hint but still used for polishing.
- If the model cannot be loaded, the app falls back to the dictation built into macOS and says so in Settings.
- The recognized text is sent to a background Claude Code session (Sonnet), which fixes misheard words, adds punctuation and drops filler words. If Claude Code is not installed or not signed in, the recognized text is typed as it is. If polishing fails for another reason or takes over 15 seconds, the recognized text stays in the clipboard and is not typed, because you may have moved to another window by then.
- The polished text is also typed at the cursor, by pressing Command+V for you. It never presses Return. To only copy, change Polished text in Settings.
- A plain-text glossary helps with your own terms. Say "Correction, X is Y" or "纠正，X 是 Y" to add one by voice.

## The key to hold

Control+Option+Space is the default. In Settings, under Key to hold while speaking:

- **Record Shortcut** takes a new combination with Control, Option or Command, or a function key such as F5.
- **Use Fn (Globe)** uses the Fn key by itself. macOS may react to that key too: if so, Settings says so and has a button to Keyboard settings, where you set "Press Globe key to" to "Do Nothing". Fn needs the Accessibility permission. Pressing another key while holding Fn, such as Fn+Delete, cancels the recording. Keyboards from other makers often do not report Fn to the Mac, so it may not work there.
- **Restore Default** goes back to Control+Option+Space.

Settings also warns when macOS already uses the combination or when other apps commonly do. It cannot see which shortcuts your other apps have actually set.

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

## History and teaching it

The menu opens a window with three tabs: History, Settings and Claude Session. History lists everything you said, newest first, with search: the recognized text on the left, the polished text on the right.

There are two ways to teach it:

- **A word it mishears**: say "Correction, X is Y". This adds a glossary entry, which helps both recognition and polishing.
- **How you want things written**: click the polished text in History, change it, and confirm. The session is told what you changed and follows the wording, tone and punctuation from then on. Something you add to a single sentence stays with that sentence. If the edit also fixes a misheard word, the session may add it to the glossary under "Learned".

Claude Session shows whether the polishing session is running, what was sent to it and what it replied, most recent first, kept in memory only. You can watch but not type: the session is a background process that talks to the app through pipes, so there is no screen to bring up in Terminal. If it gets stuck, choose Start a New Session.

Your last 20 edits are given to every new session. The session may also read the whole history by itself to look for patterns.

## Requirements

- A Mac with Apple silicon, macOS 26 or later
- About 200 MB of disk space and 0.7 GB of memory
- For polishing: [Claude Code](https://code.claude.com), installed and logged in. No separate API key is needed. Without it, what you say is typed as recognized, and corrections and learning do not work. Settings shows whether it is installed and signed in.

## Install

1. Download the zip from Releases and double-click it to unzip. Do not use the `unzip` command, which breaks the app's signature. Then move the app to Applications before opening it.
2. Open it. The app is signed with a Developer ID and notarized by Apple, so macOS only asks you to confirm that it was downloaded from the internet.
3. Allow the microphone, then allow Accessibility. That is all the setup there is: the speech model is already inside the app, which is why the download is about 150 MB.
4. A microphone icon appears in the menu bar. Click it for History and Settings. There is no Dock icon.

## Permissions

- **Microphone** (required): asked the first time you open the app.
- **Accessibility**: needed to type at the cursor, and to use Fn as the key to hold. The app asks at launch while either is on and the permission is missing. Without it, the text is only copied and the app tells you so. With Fn chosen, the app is told about key presses but only checks for Fn and whether another key interrupts it. It does not look at or keep what you type.

## Build from source

Needs `swiftc` from Xcode or the Command Line Tools. The first build runs `fetch.sh`, which downloads the speech model and sherpa-onnx (about 160 MB) into `vendor/` and checks them against fixed checksums. They are not in git.

    ./build.sh
    open "build/Local Agent IME.app"

Your own build is signed ad hoc, so macOS may ask for permissions again after each build. `release.sh` is how the maintainer makes the signed and notarized zip.

The website is plain HTML in `site/public`. The maintainer publishes it with `site/deploy.sh`, also after each release, so that its download links point to the new version.

To check recognition alone, from a terminal:

    "./build/Local Agent IME.app/Contents/MacOS/local-agent-ime" --cli --glossary sample-glossary.txt

To run the automated check, which uses no microphone, your real clipboard or other windows (it does use Claude Code):

    "./build/Local Agent IME.app/Contents/MacOS/local-agent-ime" --test /tmp/some-folder "text:some spoken text" recording.aiff

## Data and privacy

Everything is kept in `~/.local-agent-ime`:

- `CLAUDE.md`: the polishing instructions, written in Chinese
- `glossary.txt`: your glossary. After editing, choose Reload Glossary in the menu.
- `history.jsonl`: everything you said, one JSON object per line, kept until you choose Clear History in Settings. Fields: `time`, `raw` (recognized), `polished`, `typed` (what was typed at the cursor), `glossary` (the entry saved by a correction), `edited` and `editedAt`. A field with nothing in it is left out.

These files stay on this Mac and the app uploads them nowhere. Polishing does use Claude Code, though, so what you say, your glossary, your edits, and any history the session reads to find patterns are sent to the service your Claude Code is logged in to. The app itself has no telemetry.

## License

The code in this repository is [MIT](LICENSE).

The app also contains work by others, under their own licenses:

- **X-ASR-zh-en** speech model by the [X-ASR](https://github.com/Gilgamesh-J/X-ASR) project, converted to ONNX by the sherpa-onnx project. Apache 2.0.
- **[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)** by the k2-fsa project. Apache 2.0.
- **[ONNX Runtime](https://github.com/microsoft/onnxruntime)** by Microsoft. MIT.

[ThirdParty](ThirdParty/README.md) has the exact versions, download links, checksums and license texts. They are also inside the app, in `Contents/Resources/Licenses`.

## 中文说明

Mac 菜单栏小程序。它不是系统登记的输入法，不会出现在系统的输入法列表里。按住 Control+Option+空格说话(键可以换)，松开后原话进剪贴板，一两秒后换成润色稿。识别用应用自带的模型，在本机运行，润色用一个常驻的 Claude Code 会话(Sonnet)。声音只在内存里，不存盘；识别出的文字会发给 Claude Code 登录的那个服务。

**语言**：说英文、普通话或中英夹杂都可以，不用切换，也不用下载或设置：应用自带一个三种都听得懂的模型。润色稿跟着你说的语言走，不翻译。界面有英文(默认)、简体中文和繁体中文，跟随系统设置里排第一的语言，其他语言显示英文。加语言只要加 `Languages/<语言代码>.lproj` 两个文件，做法见上面的 Languages 一节。

**要求**：Apple 芯片，macOS 26 以上，约 200 MB 硬盘和 0.7 GB 内存；润色要装好并登录 Claude Code，不需要另外的 API 密钥；没有它时，直接打出没润色的原话，设置里会写明怎么装和登录。

**安装**：从 Releases 下载 zip，双击解开(别用命令行 unzip，会弄坏签名)，先把应用移到「应用程序」再打开。应用有开发者签名，经过 Apple 公证，第一次打开只需确认一次。模型已经在包里，所以下载约 150 MB。

**换按住的键**：在设置的「按住说话的键」里录一个组合键，或单独用 Fn(地球仪键)，也能恢复默认。单用 Fn 要有辅助功能权限，还要在系统的键盘设置里把「按下地球仪键时」改成「不执行任何操作」，没改时设置里会提醒并给按钮。按住 Fn 时又按了别的键，这次录音作废。别家的键盘常常不把 Fn 报给 Mac，可能用不了。组合键和系统或常见应用冲突时也会提醒，但看不到你装的应用实际设了哪些快捷键。

**授权**：麦克风必须给，第一次打开时会问。辅助功能用来直接打到光标处(默认开)，没给时启动会提示，文字只进剪贴板；不想要就在设置里改成只复制。单用 Fn 键时也需要它。

**从源码编译**：装好 Xcode 或 Command Line Tools，运行 `./build.sh`(第一次会下载模型和推理库，约 160 MB，按校验和核对)，再 `open "build/Local Agent IME.app"`。自己编译的是临时签名，每次重新编译后，系统可能重新要权限；辅助功能列表里有旧的一条时，先删掉再加(没有验证过)。

**历史**：菜单栏点开的窗口里有历史、设置和 Claude 会话三页。Claude 会话那页能看到润色会话在不在跑、最近收发了什么，只能看，卡住了可以换一个新的。历史按时间倒序，可以搜索，左边识别原文，右边润色后。点右边的文字可以改，确认后会告诉润色会话，它以后照你的写法来；只属于某一句的内容不会带到别的话里。单个词听错，用「纠正，X 是 Y」改词表更合适，识别和润色都用得上。历史存在 `~/.local-agent-ime/history.jsonl`，只在这台 Mac 上，在设置里可以清空；但润色会话读到的内容会发给 Claude Code 登录的那个服务。

**开机自启**：在设置里打开「登录时自动启动」。打开之后不要移动应用的位置。

**许可**：本仓库的代码是 MIT。应用里带的 X-ASR 模型(由 sherpa-onnx 项目转成 ONNX)和 sherpa-onnx 是 Apache 2.0，ONNX Runtime 是 MIT。版本、下载地址、校验和和许可证原文见 [ThirdParty](ThirdParty/README.md)。
