import Foundation
import CryptoKit

/// The metadata is grouped by set ID. File names come from the content hash,
/// while the original title is used for display and sharing.
struct StudySourceDocument: Codable, Identifiable, Equatable {
    let id: String
    let title: String

    static let extensions: Set<String> = ["pdf", "docx", "pptx", "txt", "md", "csv", "tsv"]

    static func make(named title: String, extension ext: String, bytes: Data) -> Self? {
        guard extensions.contains(ext), !bytes.isEmpty else { return nil }
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        return Self(id: hash + "." + ext, title: title)
    }

    var valid: Bool {
        let stem = (id as NSString).deletingPathExtension
        return Self.extensions.contains((id as NSString).pathExtension) && stem.utf8.count == 64 &&
            stem.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } &&
            !title.isEmpty && title.utf8.count <= 512
    }
}

enum StudySourceFiles {
    static let directory = URL.applicationSupportDirectory.appendingPathComponent("StudySources", isDirectory: true)
    static let manifest = "index.json"

    static func ownerDirectory(_ owner: UUID, in directory: URL = StudySourceFiles.directory) -> URL {
        directory.appendingPathComponent(owner.uuidString, isDirectory: true)
    }

    static func available(_ owner: UUID, in directory: URL = StudySourceFiles.directory) -> [StudySourceDocument] {
        let folder = ownerDirectory(owner, in: directory)
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(manifest)) else { return [] }
        return documents(in: data).filter { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0.id).path) }
    }

    static func documents(in data: Data) -> [StudySourceDocument] {
        guard data.count <= 128 << 10, let items = try? JSONDecoder().decode([StudySourceDocument].self, from: data) else { return [] }
        var found = Set<String>()
        return items.prefix(128).filter { $0.valid && found.insert($0.id).inserted }
    }

    static func url(_ document: StudySourceDocument, owner: UUID) -> URL {
        ownerDirectory(owner).appendingPathComponent(document.id)
    }

    static func put(_ documents: [(StudySourceDocument, Data)], owner: UUID, in directory: URL = StudySourceFiles.directory) throws {
        guard !documents.isEmpty else { return }
        let folder = ownerDirectory(owner, in: directory)
        let manager = FileManager.default
        var index = available(owner, in: directory)
        var known = Set(index.map(\.id))
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        for (file, bytes) in documents where file.valid && !known.contains(file.id) {
            guard index.count < 128,
                  let actual = StudySourceDocument.make(named: file.title, extension: (file.id as NSString).pathExtension, bytes: bytes),
                  actual.id == file.id else { continue }
            let destination = folder.appendingPathComponent(file.id)
            if manager.fileExists(atPath: destination.path) {
                let existing = try Data(contentsOf: destination, options: .mappedIfSafe)
                guard StudySourceDocument.make(named: file.title, extension: destination.pathExtension, bytes: existing)?.id == file.id
                else { continue }
            } else {
                #if os(iOS)
                try bytes.write(to: destination, options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
                #else
                try bytes.write(to: destination, options: .withoutOverwriting)
                #endif
            }
            index.append(file)
            known.insert(file.id)
            // Commit the index after each file so an interrupted restore can resume.
            let manifestURL = folder.appendingPathComponent(manifest)
            #if os(iOS)
            try JSONEncoder().encode(index).write(to: manifestURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try JSONEncoder().encode(index).write(to: manifestURL, options: .atomic)
            #endif
        }
    }

    static func copy(from source: UUID, to owner: UUID) throws {
        for document in available(source) {
            let bytes = try Data(contentsOf: url(document, owner: source), options: .mappedIfSafe)
            try put([(document, bytes)], owner: owner)
        }
    }

    static func remove(_ owner: UUID) {
        try? FileManager.default.removeItem(at: ownerDirectory(owner))
    }

    static func archiveOwner(_ path: String) -> (UUID, String)? {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.count == 3, components[0] == "sources", let owner = UUID(uuidString: String(components[1])),
              components[1] == owner.uuidString else { return nil }
        let file = String(components[2])
        guard file == manifest || StudySourceDocument(id: file, title: "Source").valid else { return nil }
        return (owner, file)
    }
}

struct LegacySourceReference: Decodable {
    let name: String?
    let kind: String?
    let fileBlob: String?

    var document: StudySourceDocument? {
        let ext: String
        switch kind {
        case "pdf", nil: ext = "pdf"
        case "word": ext = "docx"
        case "powerpoint": ext = "pptx"
        case "text": ext = "txt"
        default: return nil
        }
        guard let fileBlob else { return nil }
        let title = name.flatMap { $0.isEmpty ? nil : $0 } ?? "Source"
        let filename = title.lowercased().hasSuffix("." + ext) ? title : title + "." + ext
        let document = StudySourceDocument(id: fileBlob.lowercased() + "." + ext, title: filename)
        return document.valid ? document : nil
    }
}

struct VoiceTranscriptBlock: Codable, Sendable {
    struct Word: Codable, Sendable {
        let offset: Int
        let length: Int
        let time: TimeInterval
    }

    let text: String
    let time: TimeInterval
    let words: [Word]

    var valid: Bool {
        let length = text.utf16.count
        return time.isFinite && time >= 0 && words.allSatisfy {
            $0.offset >= 0 && $0.offset <= length && $0.length > 0 && $0.length <= length - $0.offset &&
                $0.time.isFinite && $0.time >= time
        } && zip(words, words.dropFirst()).allSatisfy { $0.time <= $1.time }
    }
}

struct LegacyTranscriptLine: Decodable {
    struct Word: Decodable { let text: String; let start: TimeInterval }
    let text: String
    let start: TimeInterval?
    let words: [Word]?

    static func blocks(_ lines: [Self], transcript: [String]) -> [VoiceTranscriptBlock] {
        guard lines.map(\.text) == transcript,
              lines.allSatisfy({ $0.start.map { $0.isFinite && $0 >= 0 } == true }) else { return [] }
        let blocks = lines.compactMap(\.block)
        return zip(blocks, blocks.dropFirst()).allSatisfy { $0.time <= $1.time } ? blocks : []
    }

    private var block: VoiceTranscriptBlock? {
        guard let start else { return nil }
        let string = text as NSString
        var offset = 0
        var wordsWithRanges: [VoiceTranscriptBlock.Word] = []
        for word in words ?? [] {
            guard !word.text.isEmpty, word.start.isFinite, word.start >= start,
                  word.start >= (wordsWithRanges.last?.time ?? start) else { continue }
            let range = string.range(of: word.text, options: [.caseInsensitive],
                                     range: NSRange(location: offset, length: string.length - offset))
            guard range.location != NSNotFound else { continue }
            wordsWithRanges.append(.init(offset: range.location, length: range.length, time: word.start))
            offset = NSMaxRange(range)
        }
        return VoiceTranscriptBlock(text: text, time: start, words: wordsWithRanges)
    }
}

struct RecordedLecture: Codable {
    let extensionName: String
    let blocks: [VoiceTranscriptBlock]

    static let directory = URL.applicationSupportDirectory.appendingPathComponent("StudyAudio", isDirectory: true)

    var valid: Bool {
        Self.validExtension(extensionName) && blocks.allSatisfy(\.valid) &&
            zip(blocks, blocks.dropFirst()).allSatisfy { $0.time <= $1.time }
    }

    static func validExtension(_ ext: String) -> Bool {
        (1...12).contains(ext.utf8.count) && ext.lowercased() != "json" &&
            ext.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }
    }

    static func load(_ id: UUID) -> Self? {
        guard let data = try? Data(contentsOf: Self.metadataURL(id)),
              let lecture = try? JSONDecoder().decode(Self.self, from: data), lecture.valid else { return nil }
        return lecture
    }

    func audioURL(_ id: UUID) -> URL {
        Self.directory.appendingPathComponent(id.uuidString).appendingPathExtension(extensionName)
    }

    static func save(id: UUID, audio: URL, blocks: [VoiceTranscriptBlock]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lecture = RecordedLecture(extensionName: audio.pathExtension, blocks: blocks)
        guard validExtension(lecture.extensionName) else { throw CocoaError(.fileWriteInvalidFileName) }
        let target = lecture.audioURL(id)
        try FileManager.default.copyItem(at: audio, to: target)
        do {
            try JSONEncoder().encode(lecture).write(to: metadataURL(id), options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
    }

    static func remove(_ id: UUID) {
        if let lecture = load(id) { try? FileManager.default.removeItem(at: lecture.audioURL(id)) }
        try? FileManager.default.removeItem(at: metadataURL(id))
        try? FileManager.default.removeItem(at: correctionURL(id))
    }

    static func corrections(for id: UUID) -> [String]? {
        guard let data = try? Data(contentsOf: correctionURL(id)) else { return nil }
        return try? JSONDecoder().decode([String].self, from: data)
    }

    static func correct(_ lines: [String], for id: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(lines).write(to: correctionURL(id), options: .atomic)
    }

    static func metadataURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString)-audio.json") }
    private static func correctionURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString)-text.json") }
}

/// Converts original ZIP entries into the device backup's names and metadata.
enum LegacyBackupAssets {
    struct Sources {
        let owner: UUID
        let files: [StudySourceDocument]
    }
    struct Audio {
        let owner: UUID
        let blocks: [VoiceTranscriptBlock]
    }

    static func read(_ archive: Data, sources: [Sources], recordings: [Audio]) throws -> [String: Data] {
        let folder = "files/lectures/"
        let eligible = Set(recordings.map(\.owner))
        var audioNames: [UUID: [String]] = [:]
        for entry in Zip.directory(of: archive) where entry.name.hasPrefix(folder) {
            let name = String(entry.name.dropFirst(folder.count))
            let stem = (name as NSString).deletingPathExtension
            guard !name.contains("/"), let owner = UUID(uuidString: stem), eligible.contains(owner),
                  RecordedLecture.validExtension((name as NSString).pathExtension) else { continue }
            audioNames[owner, default: []].append(entry.name)
        }
        let preferred = ["m4a", "mp3", "wav", "aac", "caf", "mp4"]
        func rank(_ path: String) -> Int {
            preferred.firstIndex(of: (path as NSString).pathExtension.lowercased()) ?? preferred.count
        }
        let chosen = audioNames.compactMapValues { files in
            files.min { rank($0) == rank($1) ? $0 < $1 : rank($0) < rank($1) }
        }
        let documents = Set(sources.flatMap(\.files).map { "files/sources/\($0.id)" })
        let wanted = Set(chosen.values).union(documents)
        guard !wanted.isEmpty else { return [:] }
        let files = Zip.entries(in: archive, where: wanted.contains)
        var assets: [String: Data] = [:]

        for source in sources {
            let prefix = "sources/\(source.owner.uuidString)/"
            var installed: [StudySourceDocument] = []
            for document in source.files where assets[prefix + document.id] == nil {
                if let bytes = files["files/sources/\(document.id)"], !bytes.isEmpty {
                    assets[prefix + document.id] = bytes
                    installed.append(document)
                }
            }
            if !installed.isEmpty { assets[prefix + StudySourceFiles.manifest] = try JSONEncoder().encode(installed) }
        }
        for recording in recordings {
            guard let path = chosen[recording.owner], let bytes = files[path], !bytes.isEmpty else { continue }
            let ext = (path as NSString).pathExtension
            let prefix = "audio/\(recording.owner.uuidString)"
            let metadata = RecordedLecture(extensionName: ext, blocks: recording.blocks)
            assets[prefix + "." + ext] = bytes
            assets[prefix + "-audio.json"] = try JSONEncoder().encode(metadata)
        }
        return assets
    }
}

struct BackupStudyPreferences: Codable {
    static let path = "study/preferences.json"

    var exam: String?
    var secondExam: String?
    var examDate: Double?
    var dailyGoal: Int?
    var fsrs: Bool?
    var newCards: Int?
    var reviews: Int?

    init(defaults: UserDefaults) {
        exam = defaults.string(forKey: "exam.primary")
        secondExam = defaults.string(forKey: "exam.secondary")
        examDate = (defaults.object(forKey: "examDate") as? NSNumber)?.doubleValue
        dailyGoal = (defaults.object(forKey: "dailyGoal") as? NSNumber)?.intValue
        fsrs = (defaults.object(forKey: "review.useFSRS") as? NSNumber)?.boolValue
        newCards = (defaults.object(forKey: "review.newPerDay") as? NSNumber)?.intValue
        reviews = (defaults.object(forKey: "review.reviewsPerDay") as? NSNumber)?.intValue
    }

    init?(original data: Data) {
        guard data.count <= 128 << 10,
              let raw = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return nil }
        exam = raw["exam.primary"] as? String
        secondExam = raw["exam.secondary"] as? String
        examDate = (raw["exam.date"] as? NSNumber)?.doubleValue
        dailyGoal = (raw["stethoscore.dailyGoal"] as? NSNumber)?.intValue
        if let scheduler = raw["review.scheduler"] as? String, ["fsrs", "classic"].contains(scheduler) {
            fsrs = scheduler == "fsrs"
        }
        newCards = (raw["review.newPerDay"] as? NSNumber)?.intValue
        reviews = (raw["review.reviewsPerDay"] as? NSNumber)?.intValue
    }

    func restoreMissing(in defaults: UserDefaults, knownExams: Set<String>) {
        func set<T>(_ value: T?, _ key: String) {
            if let value, defaults.object(forKey: key) == nil { defaults.set(value, forKey: key) }
        }
        if let exam, knownExams.contains(exam) { set(exam, "exam.primary") }
        if let secondExam, knownExams.contains(secondExam), secondExam != defaults.string(forKey: "exam.primary") {
            set(secondExam, "exam.secondary")
        }
        if let examDate, examDate.isFinite, (0...253_402_300_799).contains(examDate) { set(examDate, "examDate") }
        if let dailyGoal, (1...500).contains(dailyGoal) { set(dailyGoal, "dailyGoal") }
        set(fsrs, "review.useFSRS")
        if let newCards, newCards >= 0 { set(newCards, "review.newPerDay") }
        if let reviews, reviews >= 0 { set(reviews, "review.reviewsPerDay") }
    }
}
