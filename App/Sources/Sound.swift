import AppKit
import AVFoundation
import CoreAudio
import NaturalLanguage

/// Yells a note in the language it's written in: as the sergeant when that recording exists, or else with a system voice, distorted.
final class Voice {
    var isMuted = false
    /// The loudest yell, from the settings. Quieter levels scale down from it.
    var loudest: Float = 1
    var prefersSergeant = true
    let sergeant = Sergeant()
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    /// Counts the yells, so one that was hushed while it was being made doesn't play.
    private var current = 0

    func yell(_ title: String, level: Int) {
        hush()
        guard !isMuted else { return }
        let volume: Float = [0.75, 0.9, 1][min(max(level, 1), 3) - 1] * loudest
        if prefersSergeant, let file = sergeant.recording(title, level: level) { return play(file, volume) }
        let language = Self.language(of: title)
        let mine = current
        distort(Self.line(title, level: level, language: language), language: language) { file in
            if mine == self.current { self.play(file, volume) }
        }
    }

    private func play(_ file: URL, _ volume: Float) {
        player = try? AVAudioPlayer(contentsOf: file)
        player?.volume = volume
        player?.play()
    }

    func hush() {
        current += 1
        player?.stop()
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// What gets yelled. It gets nastier with each level.
    static func line(_ title: String, level: Int, language: String) -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return switch (language, level) {
        case ("it", ...1): "\(title)!!! Adesso!!!"
        case ("it", 2): "\(title)!!! Adesso!!! Muoviti!!!"
        case ("it", _): "Basta scuse!!! \(title)!!! Adesso!!! Muoviti!!!"
        case (_, ...1): "\(title)!!! Now!!!"
        case (_, 2): "\(title)!!! Now!!! Move!!!"
        default: "No more excuses!!! \(title)!!! Now!!! Move!!!"
        }
    }

    /// Records a system voice saying this and makes it angrier.
    func distort(_ line: String, language: String, done: @escaping @MainActor @Sendable (URL) -> Void) {
        let utterance = AVSpeechUtterance(string: line)
        utterance.voice = Self.voice(for: language)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.1
        let collected = Collected()
        synthesizer.write(utterance) { @Sendable buffer in
            guard let buffer = buffer as? AVAudioPCMBuffer else { return }
            if buffer.frameLength > 0 { return collected.add(buffer) }
            let (samples, rate) = (collected.samples, collected.rate)
            Task { @MainActor in
                let file = URL.temporaryDirectory.appending(path: "strillo-yell.wav")
                guard !samples.isEmpty, let deep = try? Self.deepen(Loudness.shout(samples, rate: rate), rate: rate) else { return }
                if (try? Loudness.write(Loudness.shout(deep, rate: rate), rate: rate, to: file)) != nil { done(file) }
            }
        }
    }

    /// The voice a little lower, with a deeper copy of itself underneath.
    private static func deepen(_ samples: [Float], rate: Double) throws -> [Float] {
        guard let source = AVAudioPCMBuffer(samples, rate: rate) else { return samples }
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: source.format, maximumFrameCount: 4096)
        var players: [AVAudioPlayerNode] = []
        for (pitch, level) in [(Float(-107), Float(1)), (-617, 0.5)] {
            let player = AVAudioPlayerNode(), shift = AVAudioUnitTimePitch()
            shift.pitch = pitch
            player.volume = level
            engine.attach(player)
            engine.attach(shift)
            engine.connect(player, to: shift, format: source.format)
            engine.connect(shift, to: engine.mainMixerNode, format: source.format)
            player.scheduleBuffer(source)
            players.append(player)
        }
        try engine.start()
        players.forEach { $0.play() }
        guard let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096) else { return samples }
        var result: [Float] = []
        // The pitch change delays the sound a little, so this runs a bit past the end.
        while result.count < samples.count + Int(rate * 0.2), try engine.renderOffline(4096, to: out) == .success, let channel = out.floatChannelData?[0] {
            result += UnsafeBufferPointer(start: channel, count: Int(out.frameLength))
        }
        return result
    }

    /// Italian or English, the two languages that the sentence reader understands.
    static func language(of text: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.italian, .english]
        recognizer.processString(text)
        return recognizer.dominantLanguage?.rawValue ?? Locale.current.language.languageCode?.identifier ?? "en"
    }

    /// The best voice the user has downloaded, or else the one the system would pick.
    static func voice(for language: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(language) && $0.quality != .default && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: language == "it" ? "it-IT" : "en-US")
    }
}

/// Gathers the pieces of speech as the synthesizer hands them over, one after the other on its own thread.
private nonisolated final class Collected: @unchecked Sendable {
    private(set) var samples: [Float] = []
    private(set) var rate: Double = 22050

    func add(_ buffer: AVAudioPCMBuffer) {
        rate = buffer.format.sampleRate
        let count = Int(buffer.frameLength)
        if let floats = buffer.floatChannelData?[0] {
            samples += UnsafeBufferPointer(start: floats, count: count)
        } else if let integers = buffer.int16ChannelData?[0] {
            samples += UnsafeBufferPointer(start: integers, count: count).map { Float($0) / 32768 }
        }
    }
}

/// Knows when another app is using the microphone, without recording anything.
enum Microphone {
    /// Dictation and Siri use the microphone too, but nobody is on a call.
    private static let notCalls = ["wispr", "whisper", "dictation", "com.apple.CoreSpeech", "com.apple.assistantd", "com.apple.Siri", "com.apple.SpeechRecognition"]

    /// The name of an app that is listening, so the menu can say why the notes are hidden. Nil when none is.
    static var caller: String? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return nil }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return nil }
        let listening = processes.first { process in
            guard isListening(process) else { return false }
            let id = bundleID(process)
            return !notCalls.contains { id.localizedCaseInsensitiveContains($0) }
        }
        return listening.map(name)
    }

    /// Web pages listen through a helper process that has no name of its own.
    private static func name(_ process: AudioObjectID) -> String {
        var address = address(kAudioProcessPropertyPID), pid = pid_t(0), size = UInt32(MemoryLayout<pid_t>.size)
        if AudioObjectGetPropertyData(process, &address, 0, nil, &size, &pid) == noErr, let app = NSRunningApplication(processIdentifier: pid)?.localizedName {
            return app
        }
        return bundleID(process).contains("WebKit") ? String(localized: "a web page") : String(localized: "another app")
    }

    private static func isListening(_ process: AudioObjectID) -> Bool {
        var address = address(kAudioProcessPropertyIsRunningInput), value = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private static func bundleID(_ process: AudioObjectID) -> String {
        var address = address(kAudioProcessPropertyBundleID), value: Unmanaged<CFString>?, size = UInt32(MemoryLayout<CFString?>.size)
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value) == noErr else { return "" }
        return value?.takeRetainedValue() as String? ?? ""
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
