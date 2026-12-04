import AVFoundation
import Observation
import Speech

private enum VoiceCaptureFailure: LocalizedError {
    case microphone, recognition, unavailable, unreadable, tooLong, empty, audioInput

    var errorDescription: String? {
        switch self {
        case .microphone: "Allow microphone access in Settings to record. You can still type or import audio."
        case .recognition: "Allow speech recognition in Settings to transcribe."
        case .unavailable: "On-device transcription isn’t available for this language or device."
        case .unreadable: "This recording couldn’t be opened. Try a different audio file."
        case .tooLong: "Choose a recording under 30 minutes."
        case .empty: "No speech was detected in this recording."
        case .audioInput: "The microphone couldn’t start. Check the audio input and try again."
        }
    }
}

@Observable @MainActor
final class VoiceRecorder {
    private var recorder: AVAudioRecorder?
    private var currentFile: URL?
    private(set) var recording = false

    func start(limit: TimeInterval = 1800) async throws {
        let permitted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard permitted else { throw VoiceCaptureFailure.microphone }
        try Task.checkCancellation()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
        do {
            let next = try AVAudioRecorder(url: target, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue])
            guard next.record(forDuration: limit) else { throw VoiceCaptureFailure.audioInput }
            recorder = next
            currentFile = target
            recording = true
        } catch {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? FileManager.default.removeItem(at: target)
            throw error
        }
    }

    func stop() -> URL? {
        defer { currentFile = nil }
        guard let recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return currentFile
    }

    func cancel() {
        if let file = stop() { try? FileManager.default.removeItem(at: file) }
    }
}

enum VoiceTranscription {
    static func prepare() async throws {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { throw VoiceCaptureFailure.recognition }
        _ = try recognizer()
    }

    static func read(_ url: URL) async throws -> [VoiceTranscriptBlock] {
        try await prepare()
        let recognizer = try recognizer()
        guard let original = try? AVAudioFile(forReading: url) else { throw VoiceCaptureFailure.unreadable }
        let rate = original.processingFormat.sampleRate
        guard rate > 0, original.length > 0 else { throw VoiceCaptureFailure.unreadable }
        guard Double(original.length) / rate <= 1801 else { throw VoiceCaptureFailure.tooLong }
        let chunkLength = AVAudioFramePosition(rate * 48)
        if original.length <= chunkLength {
            let blocks = try await recognize(url, with: recognizer, offset: 0)
            guard !blocks.isEmpty else { throw VoiceCaptureFailure.empty }
            return blocks
        }

        var blocks: [VoiceTranscriptBlock] = []
        while original.framePosition < original.length {
            try Task.checkCancellation()
            let offset = Double(original.framePosition) / rate
            let chunk = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("caf")
            defer { try? FileManager.default.removeItem(at: chunk) }
            try writeChunk(from: original, to: chunk, frames: min(chunkLength, original.length - original.framePosition))
            do { blocks.append(contentsOf: try await recognize(chunk, with: recognizer, offset: offset)) }
            catch is CancellationError { throw CancellationError() }
            catch let error as NSError where error.domain == "kAFAssistantErrorDomain" && error.code == 1110 {
                // A quiet interval can occur in an otherwise usable lecture.
            }
        }
        guard !blocks.isEmpty else { throw VoiceCaptureFailure.empty }
        return blocks
    }

    private static func recognizer() throws -> SFSpeechRecognizer {
        guard let recognizer = SFSpeechRecognizer(locale: .current), recognizer.supportsOnDeviceRecognition else {
            throw VoiceCaptureFailure.unavailable
        }
        return recognizer
    }

    private static func writeChunk(from original: AVAudioFile, to url: URL, frames: AVAudioFramePosition) throws {
        let format = original.processingFormat
        let chunk = try AVAudioFile(forWriting: url, settings: format.settings,
                                    commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16384) else {
            throw VoiceCaptureFailure.unreadable
        }
        var remaining = frames
        while remaining > 0 {
            try original.read(into: buffer, frameCount: AVAudioFrameCount(min(remaining, 16384)))
            guard buffer.frameLength > 0 else { throw VoiceCaptureFailure.unreadable }
            try chunk.write(from: buffer)
            remaining -= AVAudioFramePosition(buffer.frameLength)
        }
    }

    private static func recognize(_ url: URL, with recognizer: SFSpeechRecognizer,
                                  offset: TimeInterval) async throws -> [VoiceTranscriptBlock] {
        let stream = AsyncThrowingStream<[VoiceTranscriptBlock], Error> { continuation in
            let request = SFSpeechURLRecognitionRequest(url: url)
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = false
            request.addsPunctuation = true
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    continuation.yield(blocks(from: result.bestTranscription, offset: offset))
                    continuation.finish()
                } else if let error {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        for try await result in stream { return result }
        try Task.checkCancellation()
        return []
    }

    private static func blocks(from transcript: SFTranscription, offset: TimeInterval) -> [VoiceTranscriptBlock] {
        var blocks: [VoiceTranscriptBlock] = []
        let text = transcript.formattedString as NSString
        let segments = transcript.segments.filter { NSMaxRange($0.substringRange) <= text.length }
        var start = 0
        while start < segments.count {
            let first = segments[start]
            var end = start + 1
            while end < segments.count && end - start < 24 && segments[end].timestamp - first.timestamp < 12 { end += 1 }
            let begin = first.substringRange.location
            let stop = end < segments.count ? segments[end].substringRange.location : text.length
            let paragraph = text.substring(with: NSRange(location: begin, length: stop - begin))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !paragraph.isEmpty {
                let words = segments[start..<end].map {
                    VoiceTranscriptBlock.Word(offset: $0.substringRange.location - begin, length: $0.substringRange.length,
                                              time: $0.timestamp + offset)
                }
                blocks.append(.init(text: paragraph, time: first.timestamp + offset, words: words))
            }
            start = end
        }
        return blocks
    }
}

@Observable @MainActor
final class RecordedVoicePlayer {
    private var player: AVAudioPlayer?
    private(set) var playing = false
    private(set) var time: TimeInterval = 0
    var duration: TimeInterval { player?.duration ?? 0 }

    func open(_ url: URL) -> Bool {
        player = try? AVAudioPlayer(contentsOf: url)
        player?.enableRate = true
        return player != nil
    }

    func play(at offset: TimeInterval? = nil, rate: Float) {
        guard let player else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        if let offset { player.currentTime = min(player.duration, max(0, offset)) }
        else if time >= player.duration { player.currentTime = 0 }
        player.rate = rate
        playing = player.play()
        time = player.currentTime
    }

    func seek(to offset: TimeInterval) {
        guard let player else { return }
        player.currentTime = min(player.duration, max(0, offset))
        time = player.currentTime
    }

    func pause() {
        player?.pause()
        playing = false
        time = player?.currentTime ?? 0
    }

    func tick() -> Bool {
        guard let player, playing else { return false }
        if player.isPlaying { time = player.currentTime; return true }
        playing = false
        time = player.duration
        return false
    }

    func setRate(_ rate: Float) { player?.rate = rate }
}
