// 按住说话 (hold-to-talk)
// 设计: 系统自带的本机识别出字, 常驻 Claude Code 会话润色。声音只在内存里, 任何时候都不写文件。
// 全部源码在这一个文件里, 用 build.sh 直接 swiftc 编译, 不引第三方库。
import AVFoundation
import Foundation
import Speech

struct AppError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

// MARK: - 词表

/// 词表只读不写。一行一条:「听成的样子=正确写法」或只有正确写法; # 开头是标题。返回去重后的正确写法。
func glossaryTerms(_ url: URL) throws -> [String] {
    var seen = Set<String>()
    return try String(contentsOf: url, encoding: .utf8)
        .components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.hasPrefix("#") }
        .map { line in
            guard let eq = line.firstIndex(of: "=") else { return line }
            return line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
        }
        .filter { !$0.isEmpty && seen.insert($0).inserted }
}

// MARK: - 识别

/// 一段话的识别。声音经 AsyncStream 进来, 流本身就是缓冲: 麦克风可以先开,
/// 识别器晚几百毫秒就绪也不丢开头。流结束后 text() 返回整段文字。
final class Recognition {
    private let input: AsyncStream<AVAudioPCMBuffer>.Continuation
    private let task: Task<String, Error>

    init(terms: [String]) {
        let (stream, continuation) = AsyncStream.makeStream(of: AVAudioPCMBuffer.self)
        input = continuation
        task = Task { try await Self.run(stream, terms: terms) }
    }

    func feed(_ buffer: AVAudioPCMBuffer) { input.yield(buffer) }

    func finish() async throws -> String {
        input.finish()
        return try await task.value
    }

    /// 只查不下载: 中文听写模型没装就报错, 由人去系统设置里装。
    static func makeTranscriber() async throws -> DictationTranscriber {
        let wanted = Locale(identifier: "zh_CN")
        let installed = await DictationTranscriber.installedLocales
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: wanted),
              installed.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) })
        else {
            let names = installed.map(\.identifier).sorted().joined(separator: ", ")
            throw AppError("这台 Mac 没装 zh_CN 的听写模型(已装: \(names)), 没有自动下载")
        }
        return DictationTranscriber(locale: locale, preset: .longDictation)
    }

    private static func run(_ audio: AsyncStream<AVAudioPCMBuffer>, terms: [String]) async throws -> String {
        let transcriber = try await makeTranscriber()
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw AppError("识别器没有给出可用的声音格式")
        }
        let context = AnalysisContext()
        context.contextualStrings[.general] = terms
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        try await analyzer.setContext(context)

        let collector = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal {
                text += String(result.text.characters)
            }
            return text
        }
        let (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        do {
            try await analyzer.start(inputSequence: inputs)
            var converter: Converter?
            for await buffer in audio {
                if converter == nil { converter = try Converter(from: buffer.format, to: format) }
                if let out = try converter?.convert(buffer) { continuation.yield(AnalyzerInput(buffer: out)) }
            }
            if let tail = try converter?.convert(nil) { continuation.yield(AnalyzerInput(buffer: tail)) }
            continuation.finish()
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            continuation.finish()
            collector.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return try await collector.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 麦克风格式转成识别器要的格式。传 nil 表示结束, 取出重采样器里剩的尾巴。
private final class Converter {
    private let converter: AVAudioConverter

    init(from: AVAudioFormat, to: AVAudioFormat) throws {
        guard let made = AVAudioConverter(from: from, to: to) else {
            throw AppError("声音格式转不了: \(from) 到 \(to)")
        }
        converter = made
    }

    func convert(_ buffer: AVAudioPCMBuffer?) throws -> AVAudioPCMBuffer? {
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer?.frameLength ?? 0) * ratio) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else {
            throw AppError("申请不到声音缓冲")
        }
        var pending = buffer
        var failure: NSError?
        converter.convert(to: out, error: &failure) { _, status in
            if let next = pending {
                pending = nil
                status.pointee = .haveData
                return next
            }
            status.pointee = buffer == nil ? .endOfStream : .noDataNow
            return nil
        }
        if let failure { throw failure }
        return out.frameLength > 0 ? out : nil
    }
}

// MARK: - 麦克风

final class Microphone {
    private let engine = AVAudioEngine()

    func start(_ onBuffer: @escaping (AVAudioPCMBuffer) -> Void) throws {
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AppError("没有可用的麦克风") }
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in onBuffer(buffer) }
        do { try engine.start() } catch {
            node.removeTap(onBus: 0)
            throw error
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}

// MARK: - 命令行: 第一步的验证工具, 换一台 Mac 时也先跑它

/// hold-to-talk --cli [--glossary 词表] [--file 音频]
/// 带词表时把同一段声音(只在内存里)不带词表再识别一遍, 好对照词表有没有用。
func runCLI(_ args: [String]) async throws {
    func value(_ name: String) -> String? {
        args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }
    let terms = try value("--glossary").map { try glossaryTerms(URL(fileURLWithPath: $0)) } ?? []
    _ = try await Recognition.makeTranscriber()

    var heard: [AVAudioPCMBuffer] = []
    let lock = NSLock()
    let recognition = Recognition(terms: terms)
    let feed = { (buffer: AVAudioPCMBuffer) in
        lock.withLock { heard.append(buffer) }
        recognition.feed(buffer)
    }

    if let path = value("--file") {
        // 按真实语速喂, 这样量到的收尾时间才和现场说话可比。
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
        while file.framePosition < file.length {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096) else { break }
            try file.read(into: buffer)
            feed(buffer)
            try await Task.sleep(for: .seconds(Double(buffer.frameLength) / buffer.format.sampleRate))
        }
    } else {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw AppError("没有麦克风权限。到「系统设置, 隐私与安全性, 麦克风」里打开启动本程序的那个终端")
        }
        let microphone = Microphone()
        try microphone.start(feed)
        print("在听。说完按回车。")
        await Task.detached { _ = readLine() }.value
        microphone.stop()
    }

    let clock = ContinuousClock()
    let released = clock.now
    let text = try await recognition.finish()
    let took = released.duration(to: clock.now)
    let buffers = lock.withLock { heard }
    let seconds = buffers.reduce(0.0) { $0 + Double($1.frameLength) / $1.format.sampleRate }
    let peak = buffers.reduce(Float(0)) { top, buffer in
        guard let samples = buffer.floatChannelData?[0] else { return top }
        return (0..<Int(buffer.frameLength)).reduce(top) { max($0, abs(samples[$1])) }
    }

    print(terms.isEmpty ? "识别结果:" : "识别结果(带词表 \(terms.count) 条):")
    print(text.isEmpty ? "(没听出话)" : text)
    print(String(format: "录音 %.1f 秒, 最大音量 %.3f, 从结束到出字 %.2f 秒", seconds, peak,
                 Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18))
    if !terms.isEmpty {
        let plain = Recognition(terms: [])
        buffers.forEach(plain.feed)
        let text = try await plain.finish()
        print("同一段声音不带词表:")
        print(text.isEmpty ? "(没听出话)" : text)
    }
}

// MARK: - 入口

setvbuf(stdout, nil, _IOLBF, 0)
do {
    try await runCLI(Array(CommandLine.arguments.dropFirst()))
} catch {
    print("失败: \(error)")
    exit(1)
}
