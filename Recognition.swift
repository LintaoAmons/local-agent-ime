// 识别: 应用自带一个本来就懂中英混说的模型(X-ASR), 开箱能用, 不用人去装听写语言。
// 模型约 170 MB, 打在应用包里而不是首次启动下载: 大小和普通应用差不多, 换来不用等、不怕断网、公司网络拦不住。
// 模型读不出来时(例如从源码编译时没带上)退回系统自带的听写。声音只在内存里。
import AVFoundation
import os
import SherpaOnnx
import Speech

/// 一段话的识别结果。hint 是另一种听法, 只有系统听写没把握时才有, 给润色会话参考。
struct Heard: Sendable {
    var text = "", hint: String?
}

/// 常见开发用词, 让模型往这些词上靠。排在词表后面; 个人的词放词表。
private let commonTerms = [
    "API", "agent", "backend", "branch", "bug", "build", "button", "cache", "class", "commit", "component", "config",
    "daemon", "database", "debug", "deploy", "Docker", "endpoint", "error", "frontend", "function", "GitHub", "log",
    "login", "login page", "main", "merge", "prompt", "pull request", "push", "query", "README", "rebase", "release", "repo",
    "request", "response", "retry", "review", "run", "schema", "server", "service", "session", "staging", "test",
    "token", "workspace",
]

// MARK: - 自带的模型

/// sherpa-onnx 的一层薄包装。actor 保证一次只算一段。
actor SpeechModel {
    /// 第一次用到时读进来, 约半秒, 之后一直留在内存里。
    static let shared = Task.detached(priority: .userInitiated) { try SpeechModel(Bundle.main.resourceURL!.appendingPathComponent("Model")) }

    static let sampleRate = 16000
    private let recognizer: OpaquePointer
    private let known: Set<String>   // 模型认得的字

    init(_ folder: URL) throws {
        func path(_ name: String) throws -> UnsafePointer<CChar> {
            let file = folder.appendingPathComponent(name).path
            guard FileManager.default.isReadableFile(atPath: file) else { throw AppError(L("\(name) is missing")) }
            return UnsafePointer(strdup(file))   // 随程序一直存在, 不释放
        }
        func text(_ value: String) -> UnsafePointer<CChar> { UnsafePointer(strdup(value)) }
        var config = SherpaOnnxOfflineRecognizerConfig()
        config.feat_config = .init(sample_rate: Int32(Self.sampleRate), feature_dim: 80)
        config.model_config.transducer.encoder = try path("encoder.onnx")
        config.model_config.transducer.decoder = try path("decoder.onnx")
        config.model_config.transducer.joiner = try path("joiner.onnx")
        config.model_config.tokens = try path("tokens.txt")
        config.model_config.num_threads = 2   // 实测比 4 个省四成电脑算力, 出字只慢 0.03 秒
        config.model_config.provider = text("cpu")
        // 按词加分要 beam search 和这两项
        config.model_config.modeling_unit = text("cjkchar+bpe")
        config.model_config.bpe_vocab = try path("bpe.vocab")
        config.decoding_method = text("modified_beam_search")
        config.max_active_paths = 4
        config.hotwords_score = 3   // 合成人声实测: 1.5 认对的少一些, 3 时整句中文和英文没有变差
        guard let made = SherpaOnnxCreateOfflineRecognizer(&config) else { throw AppError(L("The speech model could not be read")) }
        recognizer = made
        known = Set(try String(contentsOf: folder.appendingPathComponent("tokens.txt"), encoding: .utf8)
            .split(separator: "\n").compactMap { $0.split(separator: " ").first.map(String.init) })
    }

    /// 词之间用 / 隔开。有一个词带了模型不认得的字(例如数字), 整批提示都会作废, 所以先挑掉。
    func hints(_ terms: [String]) -> String {
        (terms + commonTerms.filter { !terms.contains($0) }).filter { term in
            term.allSatisfy { $0 == " " || known.contains(String($0)) }
        }.joined(separator: "/")
    }

    func text(of samples: ArraySlice<Float>, hints: String) -> String {
        guard let stream = SherpaOnnxCreateOfflineStreamWithHotwords(recognizer, hints) else { return "" }
        defer { SherpaOnnxDestroyOfflineStream(stream) }
        samples.withUnsafeBufferPointer {
            SherpaOnnxAcceptWaveformOffline(stream, Int32(Self.sampleRate), $0.baseAddress, Int32($0.count))
        }
        SherpaOnnxDecodeOfflineStream(recognizer, stream)
        guard let result = SherpaOnnxGetOfflineStreamResult(stream) else { return "" }
        defer { SherpaOnnxDestroyOfflineRecognizerResult(result) }
        return result.pointee.text.map { tidy(String(cString: $0)) } ?? ""
    }
}

/// 模型在中文标点后面留空格, 把字母一个个拆开念的缩写写成「A P I」。
private func tidy(_ text: String) -> String {
    text.replacingOccurrences(of: #"\s*([，。？！、；：])\s*"#, with: "$1", options: .regularExpression)
        .replacingOccurrences(of: #"(?<=(?<![A-Za-z])[A-Z]) (?=(?!I [a-z])[A-Z](?![A-Za-z]))"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

/// 边说边认: 每多听一小段就把没定下来的部分整个重认一遍, 因为整段认比流式的模型准。
/// 每满 15 秒在最安静的地方切一刀, 前面的定下来: 模型一次吃不下一分钟以上的声音(会直接崩), 切短了松开后也出字快。
private struct Transcript {
    let model: SpeechModel, hints: String
    private(set) var settled = ""
    private var samples: [Float] = []
    private var heardUpTo = 0
    private var wait = 0.4            // 再攒多少秒才值得重认
    private static let limit = 15 * SpeechModel.sampleRate

    init(model: SpeechModel, hints: String) { (self.model, self.hints) = (model, hints) }

    /// 有新的文字就返回到目前为止的整段话。
    mutating func add(_ buffer: AVAudioPCMBuffer) async -> String? {
        samples.append(contentsOf: UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        while samples.count >= Self.limit {
            let cut = quietest(from: Self.limit / 2, to: Self.limit - SpeechModel.sampleRate / 2)
            settled = join(settled, await model.text(of: samples[..<cut], hints: hints))
            samples.removeFirst(cut)
            heardUpTo = 0
        }
        guard Double(samples.count - heardUpTo) >= wait * Double(SpeechModel.sampleRate) else { return nil }
        heardUpTo = samples.count
        let clock = ContinuousClock(), start = clock.now
        let text = await whole()
        wait = max(0.4, 4 * (start.duration(to: clock.now) / .seconds(1)))
        return text
    }

    func whole() async -> String {
        samples.isEmpty ? settled : join(settled, await model.text(of: samples[...], hints: hints))
    }

    /// 0.2 秒一格, 找声音最小的那格的中间。
    private func quietest(from: Int, to: Int) -> Int {
        let width = SpeechModel.sampleRate / 5
        let best = stride(from: from, to: to - width, by: width / 2).min { loudness($0, width) < loudness($1, width) }
        return (best ?? from) + width / 2
    }
    private func loudness(_ start: Int, _ width: Int) -> Float { samples[start..<start + width].reduce(0) { $0 + $1 * $1 } }

    private func join(_ first: String, _ second: String) -> String {
        let tight = [first.last, second.first].contains { $0.map { !$0.isASCII } ?? true }
        return first + (tight ? "" : " ") + second
    }
}

// MARK: - 一段话

/// 声音经 AsyncStream 进来, 流本身就是缓冲: 麦克风可以先开,
/// 识别器晚几百毫秒就绪也不丢开头。流结束后 finish() 返回整段话。
final class Recognition {
    private let input: AsyncStream<AVAudioPCMBuffer>.Continuation
    private let task: Task<Heard, Error>

    /// onPartial 在后台线程被调用, 给的是到目前为止的整段文字(还会变)。
    init(terms: [String], onPartial: @escaping @Sendable (String) -> Void = { _ in }) {
        let (stream, continuation) = AsyncStream.makeStream(of: AVAudioPCMBuffer.self)
        input = continuation
        task = Task(priority: .userInitiated) {
            guard let model = try? await SpeechModel.shared.value else {
                return try await SystemDictation.run(stream, terms: terms + commonTerms, onPartial: onPartial)
            }
            let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(SpeechModel.sampleRate), channels: 1, interleaved: false)!
            var transcript = Transcript(model: model, hints: await model.hints(terms))
            try await convert(stream, to: format) { if let text = await transcript.add($0) { onPartial(text) } }
            return Heard(text: await transcript.whole())
        }
    }

    func feed(_ buffer: AVAudioPCMBuffer) { input.yield(buffer) }

    func finish() async throws -> Heard {
        input.finish()
        return try await task.value
    }
}

private func convert(_ audio: AsyncStream<AVAudioPCMBuffer>, to format: AVAudioFormat,
                     _ use: (AVAudioPCMBuffer) async -> Void) async throws {
    var converter: Converter?
    for await buffer in audio {
        if converter == nil { converter = try Converter(from: buffer.format, to: format) }
        if let out = try converter?.convert(buffer) { await use(out) }
    }
    if let tail = try converter?.convert(nil) { await use(tail) }
}

// MARK: - 后备: 系统自带的听写

/// 只用已经装好的语言, 不下载。一次只懂一种语言, 所以中文英文各一个一起听, 谁有把握用谁。
private enum SystemDictation {
    struct Candidate: Sendable {
        var text = "", confidence = 0.0   // 把握 0 到 1, 按字数平均
        init() {}
        init(_ heard: AttributedString) {
            text = String(heard.characters).trimmingCharacters(in: .whitespacesAndNewlines)
            let scored = heard.runs.compactMap { run in
                run.transcriptionConfidence.map { (sum: $0 * Double(heard[run.range].characters.count), count: Double(heard[run.range].characters.count)) }
            }
            let count = scored.map(\.count).reduce(0, +)
            confidence = count > 0 ? scored.map(\.sum).reduce(0, +) / count : 0
        }
    }

    /// 合成人声实测: 整句英文时英文高出 0.42 以上, 中文里夹英文词时多数不超过 0.27。
    /// 夹杂的话归中文, 因为中文识别器认得一些英文词, 反过来不行。
    static func choose(_ candidates: [String: Candidate]) -> Heard {
        let chinese = candidates["zh_CN"] ?? Candidate(), english = candidates["en_US"] ?? Candidate()
        let isEnglish = !english.text.isEmpty && (chinese.text.isEmpty || english.confidence > chinese.confidence + 0.35)
        let (best, other) = isEnglish ? (english, chinese) : (chinese, english)
        return Heard(text: best.text, hint: best.confidence < 0.8 && !other.text.isEmpty ? other.text : nil)
    }

    static func run(_ audio: AsyncStream<AVAudioPCMBuffer>, terms: [String], onPartial: @escaping @Sendable (String) -> Void) async throws -> Heard {
        var modules: [String: DictationTranscriber] = [:]
        let installed = await DictationTranscriber.installedLocales.map { $0.identifier(.bcp47) }
        for identifier in ["zh_CN", "en_US"] {
            guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)),
                  installed.contains(locale.identifier(.bcp47)) else { continue }
            modules[identifier] = DictationTranscriber(locale: locale, contentHints: [], transcriptionOptions: [.punctuation],
                                                       reportingOptions: [.volatileResults], attributeOptions: [.transcriptionConfidence])
        }
        guard !modules.isEmpty else { throw AppError(L("The speech model did not load. Please download the app again.")) }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: Array(modules.values)) else {
            throw AppError(L("The recognizer offered no usable audio format"))
        }
        let context = AnalysisContext()
        context.contextualStrings[.general] = terms
        let analyzer = SpeechAnalyzer(
            modules: Array(modules.values), options: .init(priority: .userInitiated, modelRetention: .processLifetime))
        try await analyzer.setContext(context)

        let soFar = OSAllocatedUnfairLock(initialState: [String: Candidate]())
        let collectors = modules.map { name, transcriber in
            Task {
                var heard = AttributedString()
                for try await result in transcriber.results {
                    let candidate = Candidate(heard + result.text)
                    if result.isFinal { heard += result.text }
                    let now = soFar.withLock { state in
                        state[name] = candidate
                        return state
                    }
                    onPartial(choose(now).text)
                }
                return (name, Candidate(heard))
            }
        }
        let (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        do {
            try await analyzer.start(inputSequence: inputs)
            try await convert(audio, to: format) { continuation.yield(AnalyzerInput(buffer: $0)) }
            continuation.finish()
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            continuation.finish()
            collectors.forEach { $0.cancel() }
            await analyzer.cancelAndFinishNow()
            throw error
        }
        var final: [String: Candidate] = [:]
        for collector in collectors {
            let (name, candidate) = try await collector.value
            final[name] = candidate
        }
        return choose(final)
    }
}

/// 麦克风格式转成识别器要的格式。传 nil 表示结束, 取出重采样器里剩的尾巴。
private final class Converter {
    private let converter: AVAudioConverter

    init(from: AVAudioFormat, to: AVAudioFormat) throws {
        guard let made = AVAudioConverter(from: from, to: to) else {
            throw AppError(L("Cannot convert audio from \(from.description) to \(to.description)"))
        }
        converter = made
    }

    func convert(_ buffer: AVAudioPCMBuffer?) throws -> AVAudioPCMBuffer? {
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer?.frameLength ?? 0) * ratio) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else {
            throw AppError(L("Cannot allocate an audio buffer"))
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

