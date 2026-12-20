# 按住说话

Mac 菜单栏小程序。按住 Control+Option+空格说话，松开后原话进剪贴板，一两秒后换成润色稿。识别用系统自带的本机听写，润色用一个常驻的 Claude Code 会话(Sonnet)。声音只在内存里，不存盘。

## 编译和启动

要求 macOS 26 以上、`swiftc`(Xcode 或 Command Line Tools)、装好并登录的 `claude`、系统听写的中文模型(系统设置，键盘，听写，语言里有中文)。

    ./build.sh
    open build/按住说话.app

第一次按住键时系统会问麦克风权限，允许后再按一次。开机自启：菜单里勾「登录时自动启动」。勾之后不要移动应用的位置。

临时签名的应用每次重新编译后，系统可能把它当成新程序，重新要麦克风和辅助功能权限(没有验证过)。辅助功能列表里有旧的一条时，先删掉再加。

## 带到另一台 Mac

打好的包(Apple 芯片，macOS 26 以上，临时签名，没有公证)：

    ./build.sh
    ditto -c -k --norsrc --noextattr --noqtn --keepParent build/按住说话.app build/hold-to-talk-1.0-arm64.zip

对方从网上下载后第一次打开会被系统拦下，到「系统设置，隐私与安全性」里点「仍要打开」。先移到「应用程序」再打开。

不让跑打好的包时，拷 `main.swift`、`Info.plist`、`build.sh`、`sample-glossary.txt` 这四个文件过去重新编译。先在终端里跑第一步，确认能拿到麦克风、能出字：

    ./build/按住说话.app/Contents/MacOS/hold-to-talk --cli --glossary sample-glossary.txt

## 数据文件夹 ~/.hold-to-talk

- `CLAUDE.md`：校对规定。`glossary.txt`：词表。改完在菜单里点「重新载入词表」。
- `history.txt`：最近 20 条原话和润色稿。

## 自动化验证

    ./build/按住说话.app/Contents/MacOS/hold-to-talk --test 临时文件夹 "text:一句原话" 录音.aiff

不用麦克风，不碰真的剪贴板，不往别的窗口按键。动作列表见 `main.swift` 里 `runTest` 的注释。
