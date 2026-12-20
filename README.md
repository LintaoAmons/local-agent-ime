# Local Agent IME

Push-to-talk dictation for the macOS menu bar. Hold Control+Option+Space, speak, release: the recognized text goes to the clipboard, then is replaced by a version polished by Claude Code. You can [change the key](#the-key-to-hold), for example to Fn alone.

Despite the name, it is not an input method registered with macOS. It is a menu bar app, so it does not appear under System Settings > Keyboard > Input Sources.

Speak English, Mandarin, or Mandarin with English terms mixed in. One built-in model understands all three, so there is nothing to switch, download or set up.

[Website](https://local-agent-ime.pages.dev) | [中文说明](#中文说明)

## What problem it solves

You want to talk instead of type on a company-managed computer, and neither usual option fits:

- **The dictation built into macOS** works in one language at a time: with several set up, you [switch between them](https://support.apple.com/guide/mac-help/use-dictation-mh40584/mac) as you go. Mandarin with English terms mixed in comes out garbled, and what you get is spoken language, not something you would send.
- **Many good voice typing apps** send your voice and text to their own cloud. Your company may not let you install them or sign in.

Local Agent IME recognizes speech on your Mac, with a built-in model that handles mixed Mandarin and English and needs no internet. It leaves the polishing to the agent you are already allowed to use on that computer, currently Claude Code, and types the result at the cursor. If you already use Claude Code, that adds no new outside service and no new account.

In one sentence: on a computer where cloud voice tools are not an option, it uses the agent you are already allowed to use to turn casual, mixed-language speech into clean text.

### Made for agents that are locked down

Some workplaces allow one agent only: often a customized build that runs nowhere but on the work computer and is limited by company policy, such as an in-house version of Claude Code. You cannot connect other tools to it, and you cannot bring your own.

This app is built to work there too. It starts the agent's command-line program on your Mac, the same one you would run in Terminal, and passes text to it and back. It needs no plug-in, no API key and no server of ours. Today that agent has to be Claude Code, or a customized version that accepts the same command-line options. If yours has another name or location, [tell the app where it is](#which-claude-code-it-uses), and you can [change the instructions](#your-own-instructions) it is given.

Polishing is not local: the recognized text, but never the audio, goes to the service your Claude Code is signed in to. See [Data and privacy](#data-and-privacy).

## How it compares

Three well-known apps, according to their own websites and documentation, checked on 2026-12-20. We did not test them side by side. Prices are in US dollars and may have changed.

| | Local Agent IME | Typeless | Wispr Flow | Superwhisper |
| --- | --- | --- | --- | --- |
| Where speech is recognized | On your Mac | [Cloud](https://www.typeless.com/data-controls) | [Cloud](https://wisprflow.ai/data-controls) | [Cloud or on your device](https://superwhisper.com/docs/get-started/choose-your-model.md), your choice |
| What polishes the text | Your own Claude Code (Sonnet), in the cloud | [Cloud models from providers such as Microsoft and Google](https://www.typeless.com/data-controls) | [Large language models](https://wisprflow.ai/terms-of-service), including [third-party ones](https://wisprflow.ai/data-controls); we found no names on these pages | [Its own cloud model, or Claude, GPT, Gemini and others; an on-device model for English only](https://superwhisper.com/docs/models/language.md). [Your own API keys](https://superwhisper.com/docs/billing/plans.md) also work |
| Account | None for the app; Claude Code must be signed in for polishing | [Required](https://www.typeless.com/terms) | [Required](https://docs.wisprflow.ai/articles/2772472373-what-is-flow) | [Company plan: sign in with a work email](https://superwhisper.com/docs/enterprise/activate.md). Personal use: not stated on the pages we checked |
| Internet | Only for polishing | Needed, as [transcription is in the cloud](https://www.typeless.com/data-controls) | [Needed](https://docs.wisprflow.ai/articles/2772472373-what-is-flow) | [Not needed with local models](https://superwhisper.com/docs/get-started/introduction.md) |
| Mandarin and English in one sentence | Yes, the model is built for it | [Says you can mix languages](https://www.typeless.com/); this pair is not mentioned | [Detects one language per dictation; mixed speech is "less reliable"](https://docs.wisprflow.ai/articles/4048537120-what-to-expect-from-flow-accuracy-and-known-limitations) | [Possible with automatic detection and a vocabulary hint](https://superwhisper.com/docs/common-issues/language-detection.md); this pair is not mentioned |
| Price | Free; polishing counts toward your Claude Code usage | [Free with a word limit; Pro $30 a month, or $12 a month billed yearly](https://www.typeless.com/pricing) | [Free with a weekly word limit; Pro $15 a month, or $12 a month billed yearly](https://wisprflow.ai/pricing) | [Free with local Whisper models and no AI polishing; Pro $8.49 a month, $84.99 a year or $249.99 once](https://superwhisper.com/docs/billing/plans.md) |
| Open source | Yes, MIT | No ([terms](https://www.typeless.com/terms)) | No ([terms](https://wisprflow.ai/terms-of-service)) | No ([terms](https://superwhisper.com/terms)) |

Where the others are ahead:

- **Platforms**: all three also run on Windows, Linux, iPhone and Android. This app needs a Mac with Apple silicon and macOS 26.
- **Languages**: each lists 100 or more. This app understands English and Mandarin only.
- **Choice of polishing**: this app works with Claude Code only. Superwhisper lets you pick from many models, and can polish English without internet.
- **Features**: for example, Typeless and Wispr Flow adapt the tone to the app you are writing in, and Wispr Flow and Superwhisper take meeting notes. This app does neither.
- **Company support**: all three offer business plans with single sign-on and support. This is a small open-source project without either.

If your company allows one of them, it may well suit you better. If you need everything to stay on the device, polishing included, this app cannot do that.

## How it works

- Speech is recognized on your Mac by a model that ships inside the app ([X-ASR](https://github.com/Gilgamesh-J/X-ASR), run by [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)). Audio stays in memory and is never written to disk.
- The model is told to expect about 50 common programming words plus your glossary, so add the terms you use. Entries with digits, or with characters the model does not know, are left out of this hint but still used for polishing.
- If the model cannot be loaded, the app falls back to the dictation built into macOS and says so in Settings.
- The recognized text is sent to a background Claude Code session (Sonnet), which fixes misheard words, adds punctuation and drops filler words. If Claude Code is not installed or not signed in, the recognized text is typed as it is. If polishing fails for another reason or takes over 15 seconds, the recognized text stays in the clipboard and is not typed, because you may have moved to another window by then.
- The polished text is also typed at the cursor, by pressing Command+V for you. It never presses Return. To only copy, change Polished text in Settings.
- A plain-text glossary helps with your own terms. Say "Correction, X is Y" or "纠正，X 是 Y" to add one by voice, or edit it in the Glossary tab.

## The key to hold

Control+Option+Space is the default. In Settings, under Key to hold while speaking:

- **Record Shortcut** takes a new combination with Control, Option or Command, or a function key such as F5.
- **Use Fn (Globe)** uses the Fn key by itself. macOS may react to that key too: if so, Settings says so and has a button to Keyboard settings, where you set "Press Globe key to" to "Do Nothing". Fn needs the Accessibility permission. Pressing another key while holding Fn, such as Fn+Delete, cancels the recording. Keyboards from other makers often do not report Fn to the Mac, so it may not work there.
- **Restore Default** goes back to Control+Option+Space.

Settings also warns when macOS already uses the combination or when other apps commonly do. It cannot see which shortcuts your other apps have actually set.

## Which Claude Code it uses

The app looks for a program named `claude` in the `PATH` your login shell sets up, then in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`. Settings shows which one it uses.

If yours has another name or is somewhere else, enter its path or command name in Settings, under Claude Code program. Shell aliases and functions are not seen, so enter what the alias points to. Once you set a program, the app never falls back to another one, so your words do not go to a different service by accident.

A customized version has to accept the same command-line options as the official one. If it does not, Settings shows the error it gave.

## Your own instructions

When a polishing session starts, the app tells Claude Code how to polish. These instructions are in English, whatever language you speak. You can rewrite them in Settings, under Instructions for polishing, for example to ask for a more formal tone or to always get English. The label there changes from Default to Custom. Saving starts a new session, and Restore Default brings back the original text.

The app always adds its own rules after yours: how to use the glossary, how corrections work, and how to learn from your edits. The Claude Session tab shows the full text under Instructions it was started with.

## Languages

Speech: English and Mandarin. Mandarin is written in Simplified Chinese.

The interface is in English (the default), Simplified Chinese and Traditional Chinese. It follows the first language in System Settings > General > Language & Region, and falls back to English.

The interface language does not affect your text: unless you change the instructions, polishing keeps the language you spoke and does not translate.

To add a language, add files only, no code:

1. Copy `Languages/en.lproj` to `Languages/<code>.lproj`, for example `fr.lproj`.
2. In both files, translate the text to the right of each `=`. Leave the left side and every `%@` as they are. Anything you leave out of `Localizable.strings` shows in English.
3. Build and look at it, without changing your system language:

       ./build.sh
       open "build/Local Agent IME.app" --args -AppleLanguages "(fr)"

4. Open a pull request. Please write commit messages in English.

## History and teaching it

The menu opens a window with four tabs: History, Glossary, Settings and Claude Session. History lists everything you said, newest first, with search: the recognized text on the left, the polished text on the right.

There are two ways to teach it:

- **A word it mishears**: say "Correction, X is Y". This adds a glossary entry, which helps both recognition and polishing.
- **How you want things written**: click the polished text in History, change it, and confirm. The session is told what you changed and follows the wording, tone and punctuation from then on. Something you add to a single sentence stays with that sentence. If the edit also fixes a misheard word, the session may add it to the glossary under "Learned".

Glossary shows every entry as a table, with search. You can add, change and delete entries, and confirm the ones the session learned by itself. Show in Finder takes you to the file. Only the lines you change are rewritten; the rest of the file stays as it is.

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

- `CLAUDE.md`: your own polishing instructions. It exists only if you changed them in Settings. Version 1.8 and earlier always wrote this file, in Chinese; if you never changed it, version 1.9 removes it and uses the English default.
- `glossary.txt`: your glossary, one entry per line: `misheard=correct`, or only the correct spelling. After editing it in another app, choose Reload Glossary in the menu.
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

**解决什么问题**：在公司受管控的电脑上想用说话代替打字，两条常见的路都不好走。系统自带的听写一次只认一种语言，要自己切换，中英混说就乱，出来的还是口语原话；很多好用的语音输入工具要把声音和文字传到它们的云端，公司可能不让装、不让登录。本工具在本机识别，自带听得懂中英混说的模型，识别不联网；润色交给这台电脑上你已经被允许用的 agent(现在是 Claude Code)，结果直接打到光标处。已经在用 Claude Code 的话，不新增外部服务和账号。

一句话：在不能用云端语音工具的电脑上，用你已经被允许的 agent，把随口说的中英混杂的话变成干净的文字。

**被限制住的 agent 也能用**：有些工作环境只许用一个 agent，常常是定制版，只能在工作电脑上跑，还受公司规定限制，比如内网定制的 Claude Code。别的工具接不进去，自己的也带不进来。本工具在这种环境里也能用：它在本机启动这个 agent 的命令行程序，就是你在终端里运行的那个，把文字交给它再拿回来，不要插件，不要 API 密钥，也没有我们的服务器。现在这个 agent 要是 Claude Code，或者认得同样命令行参数的定制版。换了名字或位置的，可以在设置里指定；给它的说明也可以自己改。

润色不在本机：识别出的文字(不含声音)会发给 Claude Code 登录的那个服务。

**和其他软件比**：下表只依据各家官网和文档，2026-12-20 查，没有并排实测。价格是美元，可能已变。每格的出处见上面英文表里的链接。

| | Local Agent IME | Typeless | Wispr Flow | Superwhisper |
| --- | --- | --- | --- | --- |
| 识别在哪跑 | 本机 | 云端 | 云端 | 云端或本机，自己选 |
| 润色用什么 | 你自己的 Claude Code(Sonnet)，在云端 | 云端模型，供应商包括微软和谷歌 | 大语言模型，含第三方的；所查页面没写是哪些 | 自家云端模型，或 Claude、GPT、Gemini 等；本机模型只支持英文；也可用自己的 API 密钥 |
| 账号 | 应用本身不要；润色要登录 Claude Code | 要 | 要 | 企业版用工作邮箱登录；个人使用未公开(所查页面没写) |
| 联网 | 只有润色要 | 要，转写在云端 | 要 | 用本机模型时不要 |
| 一句话里中英混说 | 支持，模型就是为此做的 | 称可以混说多种语言，没单独提中英 | 每次听写只认一种语言，混说「较不可靠」 | 用自动识别加词汇提示可以，没单独提中英 |
| 价格 | 免费；润色计入你的 Claude Code 用量 | 免费版限字数；Pro 每月 30，按年付每月 12 | 免费版每周限字数；Pro 每月 15，按年付每月 12 | 免费版用本机 Whisper 模型，没有 AI 润色；Pro 每月 8.49、每年 84.99 或一次买断 249.99 |
| 是否开源 | 是，MIT | 否 | 否 | 否 |

我们不如它们的地方：它们都还有 Windows、Linux、iPhone 和 Android 版，我们只支持 Apple 芯片、macOS 26 以上的 Mac；它们都列出 100 种以上语言，我们只有英文和普通话；我们的润色只支持 Claude Code，Superwhisper 有很多模型可选，英文还能离线润色；Typeless 和 Wispr Flow 会按所在应用调整语气，Wispr Flow 和 Superwhisper 能做会议记录，我们都没有；它们有带单点登录和客服的企业版，我们没有。公司允许用其中一个的话，它可能更适合你；要求连润色也完全留在本机的，本工具做不到。

**语言**：说英文、普通话或中英夹杂都可以，不用切换，也不用下载或设置：应用自带一个三种都听得懂的模型。润色稿跟着你说的语言走，不翻译(除非你改了润色说明)。界面有英文(默认)、简体中文和繁体中文，跟随系统设置里排第一的语言，其他语言显示英文。加语言只要加 `Languages/<语言代码>.lproj` 两个文件，做法见上面的 Languages 一节。

**要求**：Apple 芯片，macOS 26 以上，约 200 MB 硬盘和 0.7 GB 内存；润色要装好并登录 Claude Code，不需要另外的 API 密钥；没有它时，直接打出没润色的原话，设置里会写明怎么装和登录。

**安装**：从 Releases 下载 zip，双击解开(别用命令行 unzip，会弄坏签名)，先把应用移到「应用程序」再打开。应用有开发者签名，经过 Apple 公证，第一次打开只需确认一次。模型已经在包里，所以下载约 150 MB。

**换按住的键**：在设置的「按住说话的键」里录一个组合键，或单独用 Fn(地球仪键)，也能恢复默认。单用 Fn 要有辅助功能权限，还要在系统的键盘设置里把「按下地球仪键时」改成「不执行任何操作」，没改时设置里会提醒并给按钮。按住 Fn 时又按了别的键，这次录音作废。别家的键盘常常不把 Fn 报给 Mac，可能用不了。组合键和系统或常见应用冲突时也会提醒，但看不到你装的应用实际设了哪些快捷键。

**授权**：麦克风必须给，第一次打开时会问。辅助功能用来直接打到光标处(默认开)，没给时启动会提示，文字只进剪贴板；不想要就在设置里改成只复制。单用 Fn 键时也需要它。

**从源码编译**：装好 Xcode 或 Command Line Tools，运行 `./build.sh`(第一次会下载模型和推理库，约 160 MB，按校验和核对)，再 `open "build/Local Agent IME.app"`。自己编译的是临时签名，每次重新编译后，系统可能重新要权限；辅助功能列表里有旧的一条时，先删掉再加(没有验证过)。

**历史**：菜单栏点开的窗口里有历史、词表、设置和 Claude 会话四页。Claude 会话那页能看到润色会话在不在跑、最近收发了什么，只能看，卡住了可以换一个新的。历史按时间倒序，可以搜索，左边识别原文，右边润色后。点右边的文字可以改，确认后会告诉润色会话，它以后照你的写法来；只属于某一句的内容不会带到别的话里。单个词听错，用「纠正，X 是 Y」改词表更合适，识别和润色都用得上。历史存在 `~/.local-agent-ime/history.jsonl`，只在这台 Mac 上，在设置里可以清空；但润色会话读到的内容会发给 Claude Code 登录的那个服务。

**词表**：词表页把 `~/.local-agent-ime/glossary.txt` 显示成表格，可以搜索、添加、修改、删除，也可以把会话自己学到的词确认下来；「在访达中显示」能找到原文件。只改动你改的那一行，改完自动生效。用别的程序改了文件，要在菜单里点「重新载入词表」。

**用哪个 Claude Code**：先在登录 shell 的 `PATH` 里找名叫 `claude` 的程序，再找 `~/.local/bin`、`/opt/homebrew/bin` 和 `/usr/local/bin`，设置里会写明用的是哪个。换了名字或位置的，在设置的「Claude Code 程序」里填路径或命令名；shell 别名认不出来，要填它指向的程序。指定之后不会退回去用别的。定制版要认得官方版的命令行参数，不认时设置里会显示它报的错。

**自己写润色说明**：润色会话启动时，应用会告诉 Claude Code 怎么润色，默认是英文写的，不影响你说什么语言。在设置的「润色说明」里可以改，例如要更正式的语气，或者一律输出英文；改过之后标着「自定义」，保存后换一个新会话，「恢复默认」就变回原来的。词表、纠正和从修改里学习的规定由应用自己加在后面，全文在「Claude 会话」页能看到。

**开机自启**：在设置里打开「登录时自动启动」。打开之后不要移动应用的位置。

**许可**：本仓库的代码是 MIT。应用里带的 X-ASR 模型(由 sherpa-onnx 项目转成 ONNX)和 sherpa-onnx 是 Apache 2.0，ONNX Runtime 是 MIT。版本、下载地址、校验和和许可证原文见 [ThirdParty](ThirdParty/README.md)。
