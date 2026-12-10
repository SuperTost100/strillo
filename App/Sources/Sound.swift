import AVFoundation
import CoreAudio
import NaturalLanguage

/// Reads a note aloud in the language it's written in.
final class Voice {
    var isMuted = false
    private let synthesizer = AVSpeechSynthesizer()

    func yell(_ title: String, level: Int) {
        guard !isMuted else { return }
        synthesizer.stopSpeaking(at: .immediate)
        let language = Self.language(of: title)
        let endings = language == "it" ? ["", ". Adesso.", "! Adesso! Muoviti!"] : ["", ". Now.", "! Now! Move!"]
        let utterance = AVSpeechUtterance(string: title + endings[min(max(level, 1), 3) - 1])
        utterance.voice = Self.voice(for: language)
        utterance.volume = [0.4, 0.7, 1][min(max(level, 1), 3) - 1]
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * (level >= 3 ? 1.12 : 1)
        synthesizer.speak(utterance)
    }

    func hush() { synthesizer.stopSpeaking(at: .immediate) }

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

/// Knows when another app is using the microphone, without recording anything.
enum Microphone {
    /// Dictation and Siri use the microphone too, but nobody is on a call.
    private static let notCalls = ["wispr", "whisper", "dictation", "com.apple.CoreSpeech", "com.apple.assistantd", "com.apple.Siri", "com.apple.SpeechRecognition"]

    static var isOnCall: Bool {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return false }
        return processes.contains { process in
            guard isListening(process) else { return false }
            let id = bundleID(process)
            return !notCalls.contains { id.localizedCaseInsensitiveContains($0) }
        }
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
