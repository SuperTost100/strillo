import AVFoundation
import CryptoKit
import MLX
import MLXAudioCore
import MLXAudioTTS
import StrilloCore

/// The furious voice. A model that runs on this Mac imitates a recording of a sergeant, so each yell is made before it's due.
@Observable final class Sergeant {
    enum State: Equatable { case missing, downloading(Double), ready }

    private(set) var state = State.missing
    @ObservationIgnored private var wanted: [Job] = []
    @ObservationIgnored private var failed: Set<String> = []
    @ObservationIgnored private var maker: Process?

    /// The model needs about 6 GB of memory while it makes a yell.
    static let canRun = ProcessInfo.processInfo.physicalMemory >= 16 << 30

    init() { if Self.isInstalled { state = .ready } }

    // MARK: - Getting the model

    private nonisolated struct File: Sendable {
        var path: String
        var size: Int
        var sha256: String? = nil
    }

    // The exact version that was tested, so a change upstream can't reach anyone's Mac.
    private static let source = "https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-0.6B-Base-8bit/resolve/50f45ef0047cde7e84c2ef04326acb8ada2436a7/"
    private static let files = [
        File(path: "config.json", size: 5522),
        File(path: "generation_config.json", size: 245),
        File(path: "merges.txt", size: 1_671_839),
        File(path: "model.safetensors", size: 1_304_461_214, sha256: "9488e7005cc0cf44f8804eb543668d0763bb1c649ce6f1eddc663519524b3182"),
        File(path: "model.safetensors.index.json", size: 77731),
        File(path: "preprocessor_config.json", size: 127),
        File(path: "speech_tokenizer/config.json", size: 2336),
        File(path: "speech_tokenizer/configuration.json", size: 76),
        File(path: "speech_tokenizer/model.safetensors", size: 682_293_092, sha256: "836b7b357f5ea43e889936a3709af68dfe3751881acefe4ecf0dbd30ba571258"),
        File(path: "speech_tokenizer/preprocessor_config.json", size: 234),
        File(path: "tokenizer_config.json", size: 7344),
        File(path: "vocab.json", size: 2_776_833),
    ]

    private nonisolated static let folder = URL.applicationSupportDirectory.appending(path: "Strillo/Sergeant")

    private nonisolated static func sizeOnDisk(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int
    }

    private static var isInstalled: Bool { files.allSatisfy { sizeOnDisk(folder.appending(path: $0.path)) == $0.size } }

    /// Downloads whatever is missing. Files that arrived whole are kept, so trying again picks up from there.
    func download() async throws {
        guard state == .missing else { return }
        state = .downloading(0)
        defer { state = Self.isInstalled ? .ready : .missing }
        let total = Double(Self.files.map(\.size).reduce(0, +))
        var done = 0
        for file in Self.files {
            let destination = Self.folder.appending(path: file.path)
            if Self.sizeOnDisk(destination) != file.size {
                let before = done
                try await Self.fetch(file, to: destination) { fraction in
                    self.state = .downloading((Double(before) + fraction * Double(file.size)) / total)
                }
            }
            done += file.size
        }
    }

    private static func fetch(_ file: File, to destination: URL, progress: @escaping (Double) -> Void) async throws {
        var task: URLSessionDownloadTask?
        let watcher = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                if let task, task.countOfBytesExpectedToReceive > 0 { progress(Double(task.countOfBytesReceived) / Double(task.countOfBytesExpectedToReceive)) }
            }
        }
        defer { watcher.cancel() }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            task = URLSession.shared.downloadTask(with: URL(string: source + file.path)!) { @Sendable temporary, response, error in
                done.resume(with: Result {
                    if let error { throw error }
                    guard let temporary, (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                    guard sizeOnDisk(temporary) == file.size, try file.sha256 == nil || hash(of: temporary) == file.sha256 else { throw URLError(.cannotDecodeContentData) }
                    try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: temporary, to: destination)
                })
            }
            task?.resume()
        }
    }

    private nonisolated static func hash(of url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        var sha = SHA256()
        while let chunk = try file.read(upToCount: 8 << 20), !chunk.isEmpty { sha.update(data: chunk) }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Making yells

    private nonisolated struct Job: Codable, Hashable, Sendable {
        var text: String, language: String, file: URL
    }

    /// Made-up notes get a folder of their own, because `prepare` deletes the yells that no note needs.
    private static let recordings = URL.cachesDirectory.appending(path: CommandLine.arguments.contains { ["--demo", "--yells"].contains($0) } ? "one.tost.strillo/Demo yells" : "one.tost.strillo/Yells")

    private static func job(_ title: String, _ level: Int) -> Job {
        let language = Voice.language(of: title)
        let text = Voice.line(title, level: level, language: language)
        let name = SHA256.hash(data: Data("1 \(text)".utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return Job(text: text, language: language == "it" ? "Italian" : "English", file: recordings.appending(path: "\(name).wav"))
    }

    /// The recording of a yell, if it's been made.
    func recording(_ title: String, level: Int) -> URL? {
        let file = Self.job(title, level).file
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Makes the yells for these titles, and deletes the ones that no title needs any more.
    func prepare(_ titles: [String]) {
        guard state == .ready else { return }
        wanted = titles.flatMap { title in (1...3).map { Self.job(title, $0) } }
        let keep = Set(wanted.map(\.file.lastPathComponent))
        for old in (try? FileManager.default.contentsOfDirectory(at: Self.recordings, includingPropertiesForKeys: nil)) ?? [] where !keep.contains(old.lastPathComponent) && maker == nil {
            try? FileManager.default.removeItem(at: old)
        }
        makeMissing()
    }

    /// Runs the model in a process of its own, so its memory is free again afterwards and a crash can't take the notes down.
    private func makeMissing() {
        let missing = wanted.filter { !failed.contains($0.text) && !FileManager.default.fileExists(atPath: $0.file.path) }
        guard maker == nil, !missing.isEmpty, let executable = Bundle.main.executableURL, let data = try? JSONEncoder().encode(missing) else { return }
        let process = Process(), input = Pipe()
        process.executableURL = executable
        process.arguments = ["--make-yells"]
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.qualityOfService = .utility
        process.terminationHandler = { @Sendable _ in
            Task { @MainActor in
                self.maker = nil
                // Whatever is still missing won't work on a second try either. The distorted voice stands in for it.
                for job in missing where !FileManager.default.fileExists(atPath: job.file.path) { self.failed.insert(job.text) }
                self.makeMissing()
            }
        }
        do {
            try process.run()
            maker = process
            input.fileHandleForWriting.write(data)
            try input.fileHandleForWriting.close()
        } catch {
            failed.formUnion(missing.map(\.text))
        }
    }

    /// Without this, the process would go on for a while after Strillo quits.
    func stop() { maker?.terminate() }

    /// What the separate process does: `Strillo --make-yells`, with the jobs on standard input.
    nonisolated static func makeYells() async throws {
        let jobs = try JSONDecoder().decode([Job].self, from: FileHandle.standardInput.readDataToEndOfFile())
        guard let sample = Bundle.main.url(forResource: "Sergeant", withExtension: "wav") else { throw CocoaError(.fileNoSuchFile) }
        for folder in Set(jobs.map { $0.file.deletingLastPathComponent() }) { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        // Left alone, the model holds on to twice the memory it needs.
        Memory.cacheLimit = 256 << 20
        let model = try await Qwen3TTSModel.fromModelDirectory(folder)
        let (_, recording) = try loadAudioArray(from: sample, sampleRate: model.sampleRate)
        for job in jobs {
            // Some takes come out calm, so make two and keep the angrier one. The limit stops a take that rambles.
            var best: [Float] = []
            defer { Memory.clearCache() }
            for _ in 0..<2 {
                let take = try await model.generate(
                    text: job.text, voice: nil, refAudio: recording, refText: "Scrivere a club! Adesso! Muoviti!", language: job.language,
                    generationParameters: GenerateParameters(maxTokens: 60 + job.text.count * 2, temperature: 0.9, topP: 1, repetitionPenalty: 1.05)
                ).asArray(Float.self)
                if Loudness.power(take) > Loudness.power(best) { best = take }
            }
            guard !best.isEmpty else { continue }
            try Loudness.write(Loudness.shout(best, rate: Double(model.sampleRate)), rate: Double(model.sampleRate), to: job.file)
        }
    }
}

extension AVAudioPCMBuffer {
    nonisolated convenience init?(_ samples: [Float], rate: Double) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return nil }
        self.init(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))
        guard let channel = floatChannelData?[0] else { return nil }
        for (i, sample) in samples.enumerated() { channel[i] = sample }
        frameLength = AVAudioFrameCount(samples.count)
    }
}

nonisolated enum Loudness {
    static func power(_ samples: [Float]) -> Float {
        samples.isEmpty ? 0 : (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    /// Squashes the quiet and loud parts together, sharpens the voice and drives it until it's as loud as speech can get.
    static func shout(_ input: [Float], rate: Double) -> [Float] {
        let peak = input.map(abs).max() ?? 0
        guard peak > 0.001 else { return input }

        // Compressor: above -22 dB, six times quieter. Fast to react and slower to let go.
        let threshold: Float = 0.08
        let attack = Float(exp(-1 / (0.003 * rate))), release = Float(exp(-1 / (0.08 * rate)))
        var envelope: Float = 0
        var samples = input.map { raw -> Float in
            let x = raw / peak
            let slow = abs(x) > envelope ? attack : release
            envelope = slow * envelope + (1 - slow) * abs(x)
            return envelope > threshold ? x * pow(envelope / threshold, 1 / 6 - 1) : x
        }

        // 4 dB more around 2.8 kHz, where a shout cuts through.
        let a = pow(10, 4.0 / 40), w = 2 * Double.pi * 2800 / rate, alpha = sin(w) / 2, a0 = 1 + alpha / a
        let b0 = Float((1 + alpha * a) / a0), b1 = Float(-2 * cos(w) / a0), b2 = Float((1 - alpha * a) / a0), a2 = Float((1 - alpha / a) / a0)
        var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0
        for i in samples.indices {
            let x = samples[i], y = b0 * x + b1 * x1 + b2 * x2 - b1 * y1 - a2 * y2
            (x2, x1, y2, y1) = (x1, x, y1, y)
            samples[i] = y
        }

        let drive = 0.4 / power(samples)
        return samples.map { tanh($0 * drive) * 0.97 }
    }

    static func write(_ samples: [Float], rate: Double, to file: URL) throws {
        let temporary = file.deletingPathExtension().appendingPathExtension("part.wav")
        guard let buffer = AVAudioPCMBuffer(samples, rate: rate) else { return }
        do {
            let audio = try AVAudioFile(forWriting: temporary, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
            try audio.write(from: buffer)
        }
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: temporary, to: file)
    }
}
