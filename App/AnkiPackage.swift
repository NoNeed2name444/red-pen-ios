// Anki format utilities from the original Stethoscore iOS app (red-pen-ios, 82a00b1).
import Foundation
import SQLite3
import Compression
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

/// Reading an Anki package - `.apkg` (a deck) or `.colpkg` (a whole
/// collection) - into sets of cards.
///
/// Every generation of the format is read:
///   * `collection.anki2` / `collection.anki21`: the SQLite collection, with
///     note types and decks as JSON in the `col` row (Anki 2.0 - 2.1.49, and
///     "Support older Anki versions" exports);
///   * `collection.anki21b`: the same collection compressed with zstd, with
///     note types, fields, templates and decks in tables of their own and
///     protobuf in their config columns; the media list and every picture
///     are zstd frames too (Anki 2.1.50 and later - the default today). A
///     package like that also carries a stub `collection.anki2` holding one
///     note, "Please update to the latest Anki version", which is exactly
///     what an importer that did not look for the newer file would bring in.
///
/// What becomes what: Basic-style notes (any note type, any template - the
/// fields a template shows on the front are the question, the first field it
/// adds on the back is the answer, the rest the "why"), Cloze notes (one card
/// per note, every cN kept), Anki's own image occlusion (23.10+) and the older
/// Image Occlusion Enhanced add-on (one occlusion card per mask, the other
/// masks kept as its covers). Subdecks become sets (AnkiNoteText.plan), tags
/// are kept on every card, and each card's place in Anki's schedule can come
/// with it (AnkiProgress).
///
/// Built for AnKing-sized decks (~35,000 notes, thousands of pictures): the
/// collection is streamed to disk rather than inflated in memory, only the
/// pictures cards actually show are taken out of the archive, and only up to
/// a budget - the library keeps its pictures inside its own file, so thirty
/// thousand of them would make every save of it crawl. Callers run this off
/// the main actor.
enum ApkgImport {

    enum Failure: LocalizedError, Equatable {
        case notAPackage, noCollection, unreadable, empty, tooLarge
        var errorDescription: String? {
            switch self {
            case .notAPackage: return "That file isn\u{2019}t an Anki deck (.apkg) or collection (.colpkg)."
            case .noCollection: return "That Anki file has no cards in it."
            case .unreadable: return "That Anki file couldn\u{2019}t be read \u{2014} it may be damaged. Try exporting it again."
            case .empty: return "Nothing in that deck could be turned into cards."
            case .tooLarge: return "That Anki file is too large to open on this device."
            }
        }
    }

    struct Options {
        /// Pictures on ordinary cards. Occlusion cards always bring theirs -
        /// they are nothing without it.
        var includePictures = true
        /// The most picture bytes one import may add to the library.
        var pictureBudget = 48 << 20
        var maxSets = 60
        var maxCardsPerSet = 3_000
        /// Used for a deck Anki calls "Default".
        var fallbackName = "Anki deck"

        init() {}
    }

    /// What a package holds, ready for the preview and then for the library.
    struct Package {
        var sets: [AnkiNoteText.PlannedSet]
        var noteCount = 0
        var ankiCardCount = 0
        var madeCards = 0
        var skippedNotes = 0
        var pictureCount = 0
        var picturesLeftOut = 0
        var occlusionCardsLeftOut = 0
        var tagCount = 0
        var deckCount = 0
        var reviewedCards = 0
        var format = ""
        /// Picture files taken out of the package, by their Anki name.
        var media: [String: URL] = [:]
        /// Where those files are; `discard()` removes it.
        var folder: URL

        var cardCount: Int { sets.reduce(0) { $0 + $1.deck.cards.count } }

        func discard() { try? FileManager.default.removeItem(at: folder) }
    }

    /// Reads a package file. The URL must already be readable (security
    /// scope is the caller's).
    static func read(_ url: URL, options: Options = Options()) throws -> Package {
        let data: Data
        do { data = try Data(contentsOf: url, options: .alwaysMapped) } catch { throw Failure.unreadable }
        var options = options
        if options.fallbackName == "Anki deck" {
            let stem = url.deletingPathExtension().lastPathComponent
            if !stem.isEmpty { options.fallbackName = stem }
        }
        return try read(data: data, options: options)
    }

    static func read(data: Data, options: Options = Options()) throws -> Package {
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("anki-import-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        do {
            return try readPackage(data, work: work, options: options)
        } catch {
            try? FileManager.default.removeItem(at: work)
            throw error
        }
    }

    private static func readPackage(_ data: Data, work: URL, options: Options) throws -> Package {
        let database = work.appendingPathComponent("collection.sqlite")
        var archive: Archive?
        var format = ""
        if data.starts(with: Array("SQLite format 3".utf8)) {
            // a bare collection file, handed over as it is
            try data.write(to: database)
            format = "Anki collection"
        } else {
            let opened = Archive(data: data)
            guard !opened.entries.isEmpty else { throw Failure.notAPackage }
            if let entry = opened.entries["collection.anki21b"] {
                let packed = try opened.bytes(of: entry, limit: 256 << 20)
                do { try Zstd.decompress(packed, to: database) } catch { throw Failure.unreadable }
                format = "Anki 2.1.50 or later"
            } else if let entry = opened.entries["collection.anki21"] ?? opened.entries["collection.anki2"] {
                try opened.extract(entry, to: database)
                format = "Anki 2.1"
            } else {
                throw Failure.noCollection
            }
            archive = opened
        }

        // Anki 2.1.50+ leaves its collection in WAL mode, which a read-only
        // open can't read on Apple's SQLite without its -shm file: this is
        // our own copy, so mark it as a plain rollback-journal database
        CollectionReader.leaveWALMode(database)
        let reader = try CollectionReader(path: database.path)
        let media = MediaShelf(archive: archive, folder: work)
        var mapper = NoteMapper(reader: reader, media: media, options: options)
        try mapper.run()
        guard mapper.made > 0 else { throw Failure.empty }
        var package = try mapper.finish(format: format, folder: work)
        package.media = media.extracted
        return package
    }

    // MARK: - the archive

    /// The zip, with each entry's bytes read only when asked for.
    final class Archive {
        let data: Data
        var entries: [String: Zip.Entry] = [:]
        /// The media list: Anki's name for each picture, by entry name.
        lazy var manifest: [String: String] = readManifest()
        /// Real sizes where the list states them (the zstd entries' own sizes
        /// are compressed ones).
        var statedSizes: [String: Int] = [:]
        var modern: Bool { entries["collection.anki21b"] != nil }

        init(data: Data) {
            self.data = data
            for entry in Zip.directory(of: data) where entries[entry.name] == nil {
                entries[entry.name] = entry
            }
        }

        /// One entry whole, in memory: the small ones only.
        func bytes(of entry: Zip.Entry, limit: Int) throws -> Data {
            guard entry.dataEnd <= data.count else { throw Failure.unreadable }
            if entry.method == 0 {
                guard entry.compressed <= limit else { throw Failure.tooLarge }
                return data[entry.dataStart..<entry.dataEnd]
            }
            let limits = Zip.Limits(entryBytes: limit, totalBytes: limit, ratio: 1_100)
            let read = Zip.contents(of: entry, in: data, limits: limits, budget: limit)
            guard let body = read.body else { throw Failure.unreadable }
            return body
        }

        /// One entry to a file, a piece at a time.
        func extract(_ entry: Zip.Entry, to url: URL) throws {
            guard entry.dataEnd <= data.count else { throw Failure.unreadable }
            try? FileManager.default.removeItem(at: url)
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw Failure.unreadable }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            if entry.method == 0 {
                var at = entry.dataStart
                while at < entry.dataEnd {
                    let stop = min(at + (4 << 20), entry.dataEnd)
                    try handle.write(contentsOf: data[at..<stop])
                    at = stop
                }
                return
            }
            guard entry.method == 8 else { throw Failure.unreadable }
            try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                let slice = UnsafeRawBufferPointer(rebasing: raw[entry.dataStart..<entry.dataEnd])
                try ApkgImport.inflate(slice, to: handle, limit: 8 << 30)
            }
        }

        private func readManifest() -> [String: String] {
            guard let entry = entries["media"], let raw = try? bytes(of: entry, limit: 64 << 20) else { return [:] }
            if Zstd.isZstd(raw) {
                guard let plain = try? Zstd.decompress(raw, limit: 64 << 20) else { return [:] }
                let listed = ApkgImport.mediaEntries(plain)
                var names: [String: String] = [:]
                for item in listed {
                    names[item.zipName] = item.name
                    statedSizes[item.zipName] = item.size
                }
                return names
            }
            guard let object = try? JSONSerialization.jsonObject(with: raw) as? [String: String] else { return [:] }
            return object
        }
    }

    /// The newer media list: a protobuf `MediaEntries` - repeated entries of
    /// name (1), size (2), sha1 (3) and, rarely, the zip entry's name (255).
    /// An entry's name in the zip is otherwise its position in the list.
    static func mediaEntries(_ data: Data) -> [(zipName: String, name: String, size: Int)] {
        var found: [(zipName: String, name: String, size: Int)] = []
        let bytes = [UInt8](data)
        var reader = Protobuf(bytes: bytes[...])
        var index = 0
        while let field = reader.next() {
            defer { if field.number == 1 { index += 1 } }
            guard field.number == 1, let body = field.bytes else { continue }
            var inner = Protobuf(bytes: body)
            var name = ""
            var size = 0
            var zipName = String(index)
            while let part = inner.next() {
                switch part.number {
                case 1: name = String(decoding: part.bytes ?? [], as: UTF8.self)
                case 2: size = part.varint
                case 255: zipName = String(part.varint)
                default: break
                }
            }
            if !name.isEmpty { found.append((zipName, name, size)) }
        }
        return found
    }

    /// Raw deflate to a file, a chunk at a time.
    static func inflate(_ source: UnsafeRawBufferPointer, to handle: FileHandle, limit: Int) throws {
        guard let base = source.baseAddress, !source.isEmpty else { return }
        let chunk = 1 << 20
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer { buffer.deallocate() }
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        guard compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
                == COMPRESSION_STATUS_OK else { throw Failure.unreadable }
        defer { compression_stream_destroy(stream) }
        stream.pointee.src_ptr = base.assumingMemoryBound(to: UInt8.self)
        stream.pointee.src_size = source.count
        var produced = 0
        let finish = Int32(COMPRESSION_STREAM_FINALIZE.rawValue)
        while true {
            let unread = stream.pointee.src_size
            stream.pointee.dst_ptr = buffer
            stream.pointee.dst_size = chunk
            let status = compression_stream_process(stream, finish)
            let made = chunk - stream.pointee.dst_size
            produced += made
            if status == COMPRESSION_STATUS_ERROR { throw Failure.unreadable }
            if produced > limit { throw Failure.tooLarge }
            if made > 0 { try handle.write(contentsOf: Data(bytes: buffer, count: made)) }
            if status == COMPRESSION_STATUS_END { return }
            if made == 0 && stream.pointee.src_size == unread { return }
        }
    }

    // MARK: - pictures

    /// The package's pictures, taken out one at a time as cards ask for them.
    final class MediaShelf {
        let archive: Archive?
        let folder: URL
        private(set) var extracted: [String: URL] = [:]
        private var failed: Set<String> = []
        /// Anki's name for a picture → the zip entry holding it.
        private lazy var entryFor: [String: String] = {
            var map: [String: String] = [:]
            for (entry, name) in archive?.manifest ?? [:] { map[name] = entry }
            return map
        }()

        init(archive: Archive?, folder: URL) {
            self.archive = archive
            self.folder = folder.appendingPathComponent("media", isDirectory: true)
            try? FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
        }

        func has(_ name: String) -> Bool { entryFor[name] != nil }

        /// How big a picture really is, without taking it out.
        func size(of name: String) -> Int {
            guard let archive, let key = entryFor[name] else { return 0 }
            if let stated = archive.statedSizes[key], stated > 0 { return stated }
            return archive.entries[key]?.uncompressed ?? 0
        }

        /// The picture as a file, taken out of the archive the first time.
        func file(_ name: String) -> URL? {
            if let done = extracted[name] { return done }
            guard !failed.contains(name), let archive, let key = entryFor[name],
                  let entry = archive.entries[key] else { return nil }
            // named by position, never by the name in the package, which
            // could be "../../Documents/..."
            let ext = (name as NSString).pathExtension.lowercased()
            let safeExt = ext.allSatisfy { $0.isLetter || $0.isNumber } ? ext : "bin"
            let url = folder.appendingPathComponent("m\(extracted.count)").appendingPathExtension(safeExt)
            do {
                if archive.modern {
                    let packed = try archive.bytes(of: entry, limit: 64 << 20)
                    if Zstd.isZstd(packed) {
                        try Zstd.decompress(packed, to: url, limit: 64 << 20)
                    } else {
                        try packed.write(to: url)
                    }
                } else {
                    try archive.extract(entry, to: url)
                }
                extracted[name] = url
                return url
            } catch {
                failed.insert(name)
                return nil
            }
        }

        func text(_ name: String) -> String? {
            guard let url = file(name), let data = try? Data(contentsOf: url) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        func pixelSize(_ name: String) -> (w: Double, h: Double)? {
            guard let url = file(name), let handle = try? FileHandle(forReadingFrom: url) else { return nil }
            defer { try? handle.close() }
            guard let head = try? handle.read(upToCount: 64 * 1024) else { return nil }
            return AnkiNoteText.pixelSize(of: head)
        }
    }

    // MARK: - the collection

    struct NoteType {
        var name: String
        var cloze: Bool
        var fields: [String]
        var templates: [(front: String, back: String)]
    }

    /// The SQLite collection, read only.
    final class CollectionReader {
        let db: OpaquePointer
        var created = Date()
        var noteTypes: [Int64: NoteType] = [:]
        var decks: [Int64: String] = [:]

        init(path: String) throws {
            var handle: OpaquePointer?
            guard sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let handle else {
                if let handle { sqlite3_close_v2(handle) }
                throw Failure.unreadable
            }
            db = handle
            // Anki's own collation for names (decks, note types, tags):
            // without it any statement touching those tables fails
            sqlite3_create_collation_v2(handle, "unicase", SQLITE_UTF8, nil,
                                        CollectionReader.unicase, nil)
            do {
                try query("SELECT count(*) FROM notes") { _ in }
                try readCollection()
            } catch {
                throw Failure.unreadable
            }
        }

        deinit { sqlite3_close_v2(db) }

        /// Case-insensitive comparison, as Anki's "unicase" collation.
        static let unicase: @convention(c) (UnsafeMutableRawPointer?, Int32, UnsafeRawPointer?,
                                             Int32, UnsafeRawPointer?) -> Int32 = { _, count1, bytes1, count2, bytes2 in
            let first: String = CollectionReader.string(bytes1, count1)
            let second: String = CollectionReader.string(bytes2, count2)
            let order: ComparisonResult = first.caseInsensitiveCompare(second)
            if order == .orderedAscending { return -1 }
            if order == .orderedDescending { return 1 }
            return 0
        }

        private static func string(_ bytes: UnsafeRawPointer?, _ count: Int32) -> String {
            guard let bytes, count > 0 else { return "" }
            let buffer = UnsafeRawBufferPointer(start: bytes, count: Int(count))
            return String(decoding: buffer, as: UTF8.self)
        }

        /// Sets the header's write and read versions (bytes 18 and 19) to 1,
        /// rollback journal, so the file opens read-only without WAL files.
        static func leaveWALMode(_ url: URL) {
            guard let handle = try? FileHandle(forUpdating: url) else { return }
            defer { try? handle.close() }
            guard let head = try? handle.read(upToCount: 20), head.count == 20,
                  head.starts(with: Array("SQLite format 3".utf8)) else { return }
            let wal: Bool = head[18] == 2 || head[19] == 2
            guard wal else { return }
            try? handle.seek(toOffset: 18)
            try? handle.write(contentsOf: Data([1, 1]))
        }

        func tableExists(_ name: String) -> Bool {
            var found = false
            try? query("SELECT name FROM sqlite_master WHERE type='table' AND name='\(name)'") { _ in found = true }
            return found
        }

        private func readCollection() throws {
            try query("SELECT crt FROM col LIMIT 1") { row in
                let crt = row.int(0)
                if crt > 0 { self.created = Date(timeIntervalSince1970: TimeInterval(crt)) }
            }
            if tableExists("notetypes") {
                try readModernTypes()
                try query("SELECT id, name FROM decks") { row in
                    self.decks[row.int64(0)] = row.text(1)
                }
            } else {
                try readLegacyTypes()
            }
        }

        private func readModernTypes() throws {
            try query("SELECT id, name, config FROM notetypes") { row in
                let config = row.blob(2)
                var reader = Protobuf(bytes: config[...])
                var kind = 0
                while let field = reader.next() {
                    if field.number == 1 && field.bytes == nil { kind = field.varint }
                }
                self.noteTypes[row.int64(0)] = NoteType(name: row.text(1), cloze: kind == 1, fields: [], templates: [])
            }
            try query("SELECT ntid, ord, name FROM fields ORDER BY ntid, ord") { row in
                self.noteTypes[row.int64(0)]?.fields.append(row.text(2))
            }
            try query("SELECT ntid, ord, config FROM templates ORDER BY ntid, ord") { row in
                var reader = Protobuf(bytes: row.blob(2)[...])
                var front = "", back = ""
                while let field = reader.next() {
                    if field.number == 1 { front = String(decoding: field.bytes ?? [], as: UTF8.self) }
                    if field.number == 2 { back = String(decoding: field.bytes ?? [], as: UTF8.self) }
                }
                self.noteTypes[row.int64(0)]?.templates.append((front, back))
            }
        }

        private func readLegacyTypes() throws {
            var modelsJSON = "", decksJSON = ""
            try query("SELECT models, decks FROM col LIMIT 1") { row in
                modelsJSON = row.text(0)
                decksJSON = row.text(1)
            }
            if let models = (try? JSONSerialization.jsonObject(with: Data(modelsJSON.utf8))) as? [String: Any] {
                for (key, value) in models {
                    guard let model = value as? [String: Any], let id = Int64(key) else { continue }
                    let fields = (model["flds"] as? [[String: Any]] ?? [])
                        .sorted { ($0["ord"] as? Int ?? 0) < ($1["ord"] as? Int ?? 0) }
                        .compactMap { $0["name"] as? String }
                    let templates = (model["tmpls"] as? [[String: Any]] ?? [])
                        .sorted { ($0["ord"] as? Int ?? 0) < ($1["ord"] as? Int ?? 0) }
                        .map { (front: $0["qfmt"] as? String ?? "", back: $0["afmt"] as? String ?? "") }
                    let cloze: Bool = (model["type"] as? Int ?? 0) == 1
                    noteTypes[id] = NoteType(name: model["name"] as? String ?? "", cloze: cloze,
                                             fields: fields, templates: templates)
                }
            }
            if let decks = (try? JSONSerialization.jsonObject(with: Data(decksJSON.utf8))) as? [String: Any] {
                for (key, value) in decks {
                    guard let deck = value as? [String: Any], let id = Int64(key) else { continue }
                    self.decks[id] = deck["name"] as? String ?? ""
                }
            }
        }

        struct Row {
            let statement: OpaquePointer
            func int(_ i: Int32) -> Int { Int(sqlite3_column_int64(statement, i)) }
            func int64(_ i: Int32) -> Int64 { sqlite3_column_int64(statement, i) }
            func text(_ i: Int32) -> String {
                guard let c = sqlite3_column_text(statement, i) else { return "" }
                return String(cString: c)
            }
            func blob(_ i: Int32) -> [UInt8] {
                let count = Int(sqlite3_column_bytes(statement, i))
                guard count > 0, let p = sqlite3_column_blob(statement, i) else { return [] }
                return [UInt8](UnsafeRawBufferPointer(start: p, count: count))
            }
        }

        func query(_ sql: String, _ each: (Row) throws -> Void) throws {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
                throw Failure.unreadable
            }
            defer { sqlite3_finalize(statement) }
            while true {
                let step = sqlite3_step(statement)
                if step == SQLITE_DONE { return }
                guard step == SQLITE_ROW else { throw Failure.unreadable }
                try each(Row(statement: statement))
            }
        }
    }

    // MARK: - notes into cards

    /// One Anki card row, with its note.
    struct CardRow {
        var noteID: Int64
        var deckID: Int64
        var ord: Int
        var type: Int
        var queue: Int
        var due: Int
        var interval: Int
        var reps: Int
        var lapses: Int
        var model: Int64
        var fields: String
        var tags: String
    }

    struct NoteMapper {
        let reader: CollectionReader
        let media: MediaShelf
        let options: Options
        var decks: [Int64: AnkiNoteText.Deck] = [:]
        var deckOrder: [Int64] = []
        /// Pictures occlusion cards need: kept ahead of the rest in the budget.
        var needed: Set<String> = []
        var notes = 0
        var rows = 0
        var made = 0
        var skipped = 0
        var reviewed = 0
        var tags: Set<String> = []
        /// Which fields each template shows, worked out once per note type.
        var shown: [String: (front: [String], back: [String])] = [:]
        var clozeFields: [Int64: String] = [:]

        init(reader: CollectionReader, media: MediaShelf, options: Options) {
            self.reader = reader
            self.media = media
            self.options = options
        }

        mutating func run() throws {
            let sql = """
            SELECT c.nid, CASE WHEN c.odid != 0 THEN c.odid ELSE c.did END, c.ord, c.type, c.queue, c.due, \
            c.ivl, c.reps, c.lapses, n.mid, n.flds, n.tags FROM cards c JOIN notes n ON n.id = c.nid \
            ORDER BY c.nid, c.ord
            """
            var group: [CardRow] = []
            try reader.query(sql) { row in
                let card = CardRow(noteID: row.int64(0), deckID: row.int64(1), ord: row.int(2), type: row.int(3),
                                   queue: row.int(4), due: row.int(5), interval: row.int(6), reps: row.int(7),
                                   lapses: row.int(8), model: row.int64(9), fields: row.text(10), tags: row.text(11))
                if let first = group.first, first.noteID != card.noteID {
                    self.note(group)
                    group.removeAll(keepingCapacity: true)
                }
                group.append(card)
            }
            if !group.isEmpty { note(group) }
        }

        /// One note, with every card Anki made of it.
        mutating func note(_ cards: [CardRow]) {
            guard let first = cards.first else { return }
            notes += 1
            rows += cards.count
            let values = first.fields.components(separatedBy: "\u{1f}")
            guard let type = reader.noteTypes[first.model] else { skipped += 1; return }
            var named: [String: String] = [:]
            for (index, name) in type.fields.enumerated() where index < values.count {
                named[name] = values[index]
            }
            let noteTags = AnkiNoteText.tags(first.tags)
            tags.formUnion(noteTags)
            let before = made
            if type.fields.contains("Question Mask") && type.fields.contains("Image") {
                enhancedOcclusion(cards, named: named, type: type, tags: noteTags)
            } else if isOcclusion(type, named: named) {
                occlusion(cards, named: named, type: type, tags: noteTags)
            } else if type.cloze {
                cloze(cards, named: named, type: type, tags: noteTags)
            } else {
                basic(cards, named: named, type: type, tags: noteTags)
            }
            if made == before { skipped += 1 }
        }

        func isOcclusion(_ type: NoteType, named: [String: String]) -> Bool {
            guard type.cloze else { return false }
            if let field = named["Occlusion"], field.contains("image-occlusion:") { return true }
            return named.values.contains { $0.contains("image-occlusion:") }
        }

        // Basic, reversed, custom: the template says what is asked

        mutating func basic(_ cards: [CardRow], named: [String: String], type: NoteType, tags: [String]) {
            for row in cards {
                let names = fieldNames(type, model: row.model, ord: row.ord)
                let frontNames = names.front
                let backNames = names.back
                var pictures: [String] = []
                var frontLines: [String] = []
                for name in frontNames {
                    let plain = AnkiNoteText.plain(named[name] ?? "")
                    pictures += plain.images
                    if !plain.text.isEmpty { frontLines.append(plain.text) }
                }
                let front = frontLines.joined(separator: "\n")
                guard !front.isEmpty || !pictures.isEmpty else { continue }
                let frontPictures: [String] = pictures
                var answer: [String] = []
                var why: [String] = []
                for name in backNames {
                    let plain = AnkiNoteText.plain(named[name] ?? "")
                    pictures += plain.images
                    guard !plain.text.isEmpty else { continue }
                    if answer.isEmpty {
                        let split = AnkiNoteText.bullets(plain.text)
                        answer = split.bullets
                        if !split.rest.isEmpty { why.append(split.rest) }
                    } else {
                        why.append(plain.text)
                    }
                }
                if answer.isEmpty && pictures.isEmpty { continue }
                var card = AnkiCard(type: .qa, front: front.isEmpty ? "What is shown here?" : front,
                                    bullets: answer.isEmpty ? ["(see the picture)"] : answer)
                card.why = AnkiNoteText.clipped(why.joined(separator: "\n"))
                card.tags = tags.isEmpty ? nil : tags
                // a picture from the answer side stays hidden until revealed (audit #14)
                let side = AnkiCard.picture(front: frontPictures, back: Array(pictures.dropFirst(frontPictures.count)),
                                            available: { media.has($0) })
                if side.onBack { card.pictureOnBack = true }
                add(card, row: row, pictures: side.name.map { [$0] } ?? [])
            }
        }

        /// The fields a card's template shows on each side, from the cache.
        mutating func fieldNames(_ type: NoteType, model: Int64, ord: Int) -> (front: [String], back: [String]) {
            let key = "\(model)/\(ord)"
            if let known = shown[key] { return known }
            let template = type.templates.indices.contains(ord) ? type.templates[ord]
                : (type.templates.first ?? (front: "{{\(type.fields.first ?? "")}}", back: ""))
            let front = AnkiNoteText.fieldsShown(in: template.front, front: true)
            let back = AnkiNoteText.fieldsShown(in: template.back, front: false).filter { !front.contains($0) }
            shown[key] = (front, back)
            return (front, back)
        }

        // Cloze: a card per cN, as Anki makes them, each with its own schedule

        mutating func cloze(_ cards: [CardRow], named: [String: String], type: NoteType, tags: [String]) {
            guard let first = cards.first else { return }
            let template = type.templates.first ?? (front: "", back: "")
            let field: String
            if let known = clozeFields[first.model] {
                field = known
            } else {
                field = AnkiNoteText.clozeField(in: template.front) ?? type.fields.first ?? ""
                clozeFields[first.model] = field
            }
            let plain = AnkiNoteText.plain(named[field] ?? "")
            guard plain.text.contains("{{c"), plain.text.contains("::") else { return }
            var extras: [String] = []
            var why: [String] = []
            let backNames = fieldNames(type, model: first.model, ord: 0).back
            for name in backNames where name != field {
                let extra = AnkiNoteText.plain(named[name] ?? "")
                extras += extra.images
                if !extra.text.isEmpty && why.count < 2 { why.append(extra.text) }
            }
            // a picture in the sentence is the question's; one in "Back Extra" the answer's
            let side = AnkiCard.picture(front: plain.images, back: extras, available: { media.has($0) })
            let lead = cards.min { $0.ord < $1.ord } ?? first
            for (number, text) in AnkiFields.clozeCards(plain.text) {
                var card = AnkiCard(type: .cloze, clozeText: text)
                card.why = AnkiNoteText.clipped(why.joined(separator: "\n"))
                card.tags = tags.isEmpty ? nil : tags
                if side.onBack { card.pictureOnBack = true }
                // the schedule of Anki's card for this cN (ord counts from 0)
                let row = cards.first { $0.ord == number - 1 } ?? lead
                add(card, row: row, pictures: side.name.map { [$0] } ?? [])
            }
        }

        // Anki's own image occlusion: a cloze number per mask

        mutating func occlusion(_ cards: [CardRow], named: [String: String], type: NoteType, tags: [String]) {
            let picture = AnkiNoteText.plain(named["Image"] ?? "").images.first
                ?? named.values.lazy.compactMap { AnkiNoteText.plain($0).images.first }.first
            guard let picture, media.has(picture) else { return }
            let field = named["Occlusion"] ?? named.values.first { $0.contains("image-occlusion:") } ?? ""
            var shapes = AnkiNoteText.occlusions(field)
            if shapes.isEmpty, field.contains("image-occlusion:") {
                // written in pixels, by the earliest version
                shapes = AnkiNoteText.occlusions(field, pixelSize: media.pixelSize(picture))
            }
            guard !shapes.isEmpty else { return }
            var boxes: [Int: CardPicture.Cover] = [:]
            for (number, parts) in shapes {
                if let box = AnkiNoteText.union(parts) { boxes[number] = box }
            }
            let header = AnkiNoteText.plain(named["Header"] ?? "").text
            let extra = AnkiNoteText.plain(named["Back Extra"] ?? "").text
            let comments = AnkiNoteText.plain(named["Comments"] ?? "").text
            let why = [extra, comments].filter { !$0.isEmpty }.joined(separator: "\n")
            for row in cards {
                let number = row.ord + 1
                guard let target = boxes[number] else { continue }
                var card = AnkiCard(type: .occlusion, front: header)
                card.occlusion = target
                card.siblings = boxes.filter { $0.key != number }.sorted { $0.key < $1.key }.map { $0.value }
                card.why = AnkiNoteText.clipped(why)
                card.tags = tags.isEmpty ? nil : tags
                needed.insert(picture)
                add(card, row: row, pictures: [picture])
            }
        }

        // The Image Occlusion Enhanced add-on: an SVG mask per card

        mutating func enhancedOcclusion(_ cards: [CardRow], named: [String: String], type: NoteType,
                                        tags: [String]) {
            guard let picture = AnkiNoteText.plain(named["Image"] ?? "").images.first, media.has(picture),
                  let maskName = AnkiNoteText.plain(named["Question Mask"] ?? "").images.first,
                  let svg = media.text(maskName), let mask = AnkiNoteText.svgMask(svg) else { return }
            let header = AnkiNoteText.plain(named["Header"] ?? "").text
            var why: [String] = []
            for name in ["Footer", "Remarks", "Sources", "Extra 1", "Extra 2"] {
                let text = AnkiNoteText.plain(named[name] ?? "").text
                if !text.isEmpty { why.append(text) }
            }
            guard let row = cards.first else { return }
            var card = AnkiCard(type: .occlusion, front: header)
            card.occlusion = mask.target
            card.siblings = mask.others
            card.why = AnkiNoteText.clipped(why.joined(separator: "\n"))
            card.tags = tags.isEmpty ? nil : tags
            needed.insert(picture)
            add(card, row: row, pictures: [picture])
        }

        mutating func add(_ card: AnkiCard, row: CardRow, pictures: [String]) {
            var card = card
            if decks[row.deckID] == nil {
                deckOrder.append(row.deckID)
                decks[row.deckID] = AnkiNoteText.Deck(path: path(for: row.deckID))
            }
            guard var deck = decks[row.deckID] else { return }
            decks[row.deckID] = nil
            let shown = pictures.first { media.has($0) }
            if let shown {
                if let at = deck.pictures.firstIndex(of: shown) {
                    card.imageIndex = at
                } else {
                    card.imageIndex = deck.pictures.count
                    deck.pictures.append(shown)
                }
            }
            if let progress = AnkiProgress.from(type: row.type, queue: row.queue, due: row.due,
                                                interval: row.interval, reps: row.reps, lapses: row.lapses,
                                                created: reader.created) {
                deck.progress[card.id] = progress
                reviewed += 1
            }
            deck.cards.append(card)
            decks[row.deckID] = deck
            made += 1
        }

        func path(for deckID: Int64) -> [String] {
            let name = reader.decks[deckID] ?? ""
            var path = AnkiNoteText.deckPath(name)
            if path.isEmpty || path == ["Default"] { path = [options.fallbackName] }
            return path
        }

        /// The pictures kept within the budget, the rest let go, and the decks
        /// planned into sets.
        mutating func finish(format: String, folder: URL) throws -> Package {
            var all: [AnkiNoteText.Deck] = deckOrder.compactMap { decks[$0] }
            // what fits: occlusion pictures first, then the rest in order
            var kept: Set<String> = []
            var spent = 0
            var names: [String] = []
            for deck in all { names += deck.pictures }
            let ordered = names.filter { needed.contains($0) } + names.filter { !needed.contains($0) }
            for name in ordered where !kept.contains(name) {
                let isNeeded = needed.contains(name)
                guard isNeeded || options.includePictures else { continue }
                let size = media.size(of: name)
                guard spent + size <= options.pictureBudget else { continue }
                spent += size
                kept.insert(name)
            }
            var leftOut = Set(names).subtracting(kept).count
            var droppedCards = 0
            for index in all.indices {
                let result = keepOnly(kept, in: all[index])
                all[index] = result.deck
                droppedCards += result.dropped
            }
            // the kept pictures, out of the archive now, before the preview
            for name in kept where media.file(name) == nil { leftOut += 1 }
            var package = Package(sets: AnkiNoteText.plan(all, maxSets: options.maxSets,
                                                          maxCards: options.maxCardsPerSet),
                                  folder: folder)
            guard package.cardCount > 0 else { throw Failure.empty }
            package.noteCount = notes
            package.ankiCardCount = rows
            package.madeCards = package.cardCount
            package.skippedNotes = skipped
            package.pictureCount = kept.count
            package.picturesLeftOut = leftOut
            package.occlusionCardsLeftOut = droppedCards
            package.tagCount = tags.count
            package.deckCount = all.filter { !$0.cards.isEmpty }.count
            package.reviewedCards = all.reduce(0) { $0 + $1.progress.count }
            package.format = format
            return package
        }

        /// A deck with only the pictures in `kept`; an occlusion card whose
        /// picture went is left out, any other card just loses its picture.
        func keepOnly(_ kept: Set<String>, in deck: AnkiNoteText.Deck) -> (deck: AnkiNoteText.Deck, dropped: Int) {
            var out = AnkiNoteText.Deck(path: deck.path)
            var moved: [Int: Int] = [:]
            for (index, name) in deck.pictures.enumerated() where kept.contains(name) {
                moved[index] = out.pictures.count
                out.pictures.append(name)
            }
            var dropped = 0
            for card in deck.cards {
                var copy = card
                if let old = card.imageIndex { copy.imageIndex = moved[old] }
                if card.type == .occlusion && copy.imageIndex == nil { dropped += 1; continue }
                out.cards.append(copy)
                if let progress = deck.progress[card.id] { out.progress[card.id] = progress }
            }
            return (out, dropped)
        }
    }
}

/// The few protobuf wire-format pieces Anki's newer files use: varints and
/// length-delimited fields, read without a schema.
struct Protobuf {
    var bytes: ArraySlice<UInt8>

    struct Field {
        var number: Int
        var varint: Int
        var bytes: ArraySlice<UInt8>?
    }

    mutating func readVarint() -> Int? {
        var value = 0
        var shift = 0
        while let b = bytes.first {
            bytes = bytes.dropFirst()
            value |= Int(b & 0x7F) << shift
            if b & 0x80 == 0 { return value }
            shift += 7
            if shift > 63 { return nil }
        }
        return nil
    }

    mutating func next() -> Field? {
        guard !bytes.isEmpty, let key = readVarint() else { return nil }
        let number = key >> 3
        switch key & 7 {
        case 0:
            guard let v = readVarint() else { return nil }
            return Field(number: number, varint: v, bytes: nil)
        case 1:
            guard bytes.count >= 8 else { return nil }
            bytes = bytes.dropFirst(8)
            return Field(number: number, varint: 0, bytes: nil)
        case 2:
            guard let length = readVarint(), length >= 0, length <= bytes.count else { return nil }
            let body = bytes.prefix(length)
            bytes = bytes.dropFirst(length)
            return Field(number: number, varint: 0, bytes: body)
        case 5:
            guard bytes.count >= 4 else { return nil }
            bytes = bytes.dropFirst(4)
            return Field(number: number, varint: 0, bytes: nil)
        default:
            return nil
        }
    }
}

// The archive decoder projects onto this small adapter before the library
// constructs its own card type. Parsing never executes Anki's HTML or SVG.
struct AnkiCard {
    enum Kind { case qa, cloze, occlusion }

    var id = UUID()
    let type: Kind
    var front = ""
    var bullets: [String] = []
    var clozeText = ""
    var why = ""
    var tags: [String]?
    var imageIndex: Int?
    var pictureOnBack = false
    var occlusion: CardPicture.Cover?
    var siblings: [CardPicture.Cover]?

    static func picture(front: [String], back: [String], available: (String) -> Bool) -> (name: String?, onBack: Bool) {
        if let name = front.first(where: available) { return (name, false) }
        return (back.first(where: available), true)
    }
}

enum AnkiPackage {
    struct Deck {
        let set: MaterialSet
        let folder: String?
    }

    struct Incoming {
        var decks: [Deck] = []
        var reviews: [UUID: CardReview] = [:]
        var skipped = 0
        var picturesOmitted = 0
        var cardCount: Int { decks.reduce(0) { $0 + $1.set.material.count } }
    }

    static func read(_ url: URL) throws -> Incoming {
        var options = ApkgImport.Options()
        options.fallbackName = url.deletingPathExtension().lastPathComponent
        let package = try ApkgImport.read(url, options: options)
        defer { package.discard() }

        var result = Incoming(skipped: package.skippedNotes + package.occlusionCardsLeftOut, picturesOmitted: package.picturesLeftOut)
        let fileNames = package.media
        var cached: [String: Data] = [:]
        var failed: Set<String> = []
        var mediaBytes = 0
        for planned in package.sets {
            var cards: [RecallCard] = []
            for card in planned.deck.cards {
                var artwork: CardPicture?
                if let index = card.imageIndex, planned.deck.pictures.indices.contains(index) {
                    let name = planned.deck.pictures[index]
                    if cached[name] == nil, !failed.contains(name), let url = fileNames[name] {
                        if let bytes = try? Data(contentsOf: url, options: .mappedIfSafe),
                           let image = AnkiImage.jpeg(bytes) {
                            cached[name] = image
                        } else { failed.insert(name) }
                    }
                    if let image = cached[name], image.count <= options.pictureBudget - mediaBytes {
                        mediaBytes += image.count
                        artwork = .init(data: image, answerOnly: card.pictureOnBack,
                                        cover: card.occlusion, otherCovers: (card.siblings ?? []).filter(\.valid))
                    } else { result.picturesOmitted += 1 }
                }

                var converted: RecallCard?
                switch card.type {
                case .qa:
                    converted = RecallCard(id: card.id, front: card.front, back: card.bullets.joined(separator: "\n"),
                                           why: card.why, picture: artwork)
                case .cloze:
                    converted = RecallCard.cloze(card.clozeText, why: card.why)
                    converted?.id = card.id
                    converted?.picture = artwork
                case .occlusion:
                    if artwork?.cover?.valid == true {
                        converted = RecallCard(id: card.id, front: card.front.isEmpty ? "What’s hidden here?" : card.front,
                                               back: "Compare with the uncovered label.", why: card.why,
                                               picture: artwork, format: .occlusion)
                    }
                }
                guard let converted else { result.skipped += 1; continue }
                cards.append(converted)
                if let progress = planned.deck.progress[card.id] {
                    result.reviews[card.id] = CardReview(due: progress.due, minutes: progress.intervalDays * 1440,
                                                         suspended: progress.suspended)
                }
            }
            if !cards.isEmpty {
                result.decks.append(Deck(set: MaterialSet(title: planned.name, subject: planned.folder ?? "Anki",
                                                         material: .cards(cards), source: url.lastPathComponent),
                                         folder: planned.folder))
            }
        }
        guard !result.decks.isEmpty else { throw ApkgImport.Failure.empty }
        return result
    }
}

extension AnkiPackage {
    static func export(_ decks: [Deck], reviews: [UUID: CardReview]) throws -> URL {
        try AnkiExport.write(decks, reviews: reviews)
    }
}

private enum AnkiExport {
    private static let basic = 1_709_200_031
    private static let cloze = 1_709_200_032
    private static let occlusion = 1_709_200_033

    static func write(_ decks: [AnkiPackage.Deck], reviews: [UUID: CardReview]) throws -> URL {
        let decks = decks.filter { if case .cards(let cards) = $0.set.material { !cards.isEmpty } else { false } }
        guard !decks.isEmpty else { throw LibraryFileError.invalidSet }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("anki-export-\(UUID())", isDirectory: true)
        let work = root.appendingPathComponent("work", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let database = work.appendingPathComponent("collection.anki2")
        let manifest = work.appendingPathComponent("media")
        let name = decks.count == 1 ? decks[0].set.title : "Stethoscore decks"
        let cleaned = name.replacingOccurrences(of: "[^\\p{L}\\p{N} ._-]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        let destination = root.appendingPathComponent(cleaned.isEmpty ? "Stethoscore" : String(cleaned.prefix(80)))
            .appendingPathExtension("apkg")
        do {
            var media = Media(folder: work)
            try buildCollection(at: database, decks: decks, reviews: reviews, media: &media)
            let names = Dictionary(uniqueKeysWithValues: media.entries.enumerated().map { (String($0.offset), $0.element.name) })
            try JSONEncoder().encode(names).write(to: manifest)
            let entries = [("collection.anki2", database), ("media", manifest)] + media.entries.enumerated().map {
                (String($0.offset), $0.element.url)
            }
            try MiniZip.write(files: entries, to: destination)
            return destination
        } catch {
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }

    private static func buildCollection(at url: URL, decks: [AnkiPackage.Deck], reviews: [UUID: CardReview],
                                        media: inout Media) throws {
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            if let handle { sqlite3_close(handle) }
            throw LibraryFileError.exportFailed
        }
        defer { sqlite3_close_v2(handle) }
        try sql(handle, """
        PRAGMA journal_mode=OFF;
        CREATE TABLE col (id integer primary key, crt integer not null, mod integer not null, scm integer not null, ver integer not null, dty integer not null, usn integer not null, ls integer not null, conf text not null, models text not null, decks text not null, dconf text not null, tags text not null);
        CREATE TABLE notes (id integer primary key, guid text not null, mid integer not null, mod integer not null, usn integer not null, tags text not null, flds text not null, sfld integer not null, csum integer not null, flags integer not null, data text not null);
        CREATE TABLE cards (id integer primary key, nid integer not null, did integer not null, ord integer not null, mod integer not null, usn integer not null, type integer not null, queue integer not null, due integer not null, ivl integer not null, factor integer not null, reps integer not null, lapses integer not null, left integer not null, odue integer not null, odid integer not null, flags integer not null, data text not null);
        CREATE TABLE revlog (id integer primary key, cid integer not null, usn integer not null, ease integer not null, ivl integer not null, lastIvl integer not null, factor integer not null, time integer not null, type integer not null);
        CREATE TABLE graves (usn integer not null, oid integer not null, type integer not null);
        CREATE INDEX ix_notes_usn ON notes (usn);
        CREATE INDEX ix_cards_usn ON cards (usn);
        CREATE INDEX ix_revlog_usn ON revlog (usn);
        CREATE INDEX ix_cards_nid ON cards (nid);
        CREATE INDEX ix_cards_sched ON cards (did, queue, due);
        CREATE INDEX ix_revlog_cid ON revlog (cid);
        CREATE INDEX ix_notes_csum ON notes (csum);
        BEGIN;
        """)
        let now = Date()
        let current = Int(now.timeIntervalSince1970)
        let zero = Calendar.current.startOfDay(for: now)
        var nextID = current * 1000
        let paths = decks.map { deck -> String in
            guard let folder = deck.folder else { return deck.set.title }
            return "\(folder)::\(deck.set.title)"
        }
        var directory = ["1": deckObject(id: 1, name: "Default", now: current)]
        for path in paths {
            let parts = path.components(separatedBy: "::")
            for depth in 1...parts.count {
                let name = parts.prefix(depth).joined(separator: "::")
                let id = deckID(name)
                directory[String(id)] = deckObject(id: id, name: name, now: current)
            }
        }
        let first = paths.first.map(deckID) ?? 1
        let models = [
            String(basic): model(id: basic, name: "Stethoscore Basic", fields: ["Front", "Back", "Extra"], deck: first,
                                 front: "{{Front}}", back: "{{FrontSide}}<hr id=answer>{{Back}}<div>{{Extra}}</div>"),
            String(cloze): model(id: cloze, name: "Stethoscore Cloze", fields: ["Text", "Extra"], deck: first, cloze: true,
                                 front: "{{cloze:Text}}", back: "{{cloze:Text}}<hr id=answer>{{Extra}}"),
            String(occlusion): model(id: occlusion, name: "Stethoscore Image Occlusion",
                                     fields: ["Header", "Image", "Question Mask", "Answer Mask", "Extra 1"], deck: first,
                                     front: "{{Header}}<div class=picture>{{Image}}<div class=mask>{{Question Mask}}</div></div>",
                                     back: "{{Header}}<div class=picture>{{Image}}<div class=mask>{{Answer Mask}}</div></div><hr id=answer>{{Extra 1}}")
        ]
        let conf: [String: Any] = ["activeDecks": [first], "curDeck": first, "curModel": String(basic), "nextPos": 1,
                                   "newSpread": 0, "newBury": true, "sortType": "noteFld", "sortBackwards": false]
        let dconf: [String: Any] = ["1": ["id": 1, "name": "Default", "mod": 0, "usn": 0, "maxTaken": 60, "autoplay": true,
                                         "replayq": true, "timer": 0,
                                         "lapse": ["delays": [10], "leechFails": 8, "leechAction": 0, "minInt": 1, "mult": 0],
                                         "rev": ["perDay": 200, "ivlFct": 1, "maxIvl": 36500, "ease4": 1.3, "bury": true],
                                         "new": ["perDay": 20, "delays": [1, 10], "ints": [1, 4, 7],
                                                 "initialFactor": 2500, "bury": true, "order": 1]]]
        let col = try AnkiStatement(handle, "INSERT INTO col VALUES (1, ?, ?, ?, 11, 0, 0, 0, ?, ?, ?, ?, '{}')")
        try col.run([.int(Int(zero.timeIntervalSince1970)), .int(nextID), .int(nextID), .text(json(conf)),
                     .text(json(models)), .text(json(directory)), .text(json(dconf))])
        let notes = try AnkiStatement(handle, "INSERT INTO notes VALUES (?, ?, ?, ?, -1, '', ?, ?, ?, 0, '')")
        let rows = try AnkiStatement(handle, "INSERT INTO cards VALUES (?, ?, ?, 0, ?, -1, ?, ?, ?, ?, 2500, ?, 0, 0, 0, 0, 0, '')")
        for (deck, path) in zip(decks, paths) {
            guard case .cards(let cards) = deck.set.material else { continue }
            let did = deckID(path)
            for card in cards {
                let fields = try fields(card, media: &media)
                let front = fields.parts[0]
                let plain = AnkiFields.stripped(front)
                let checksum = Insecure.SHA1.hash(data: Data(plain.utf8)).prefix(4)
                    .reduce(0) { ($0 << 8) | Int($1) }
                nextID += 1
                let nid = nextID
                let guid = String(hash(card.id.uuidString), radix: 36)
                try notes.run([.int(nid), .text(guid), .int(fields.noteType), .int(current),
                               .text(fields.parts.joined(separator: "\u{1f}")), .text(plain), .int(checksum)])
                nextID += 1
                let review = reviews[card.id]
                let seconds = review?.due.timeIntervalSince(zero) ?? 0
                let due = review == nil ? nextID % 1_000_000 : Int(min(36_500, max(0, seconds / 86_400)))
                let length = Int(min(36_500, max(1, (review?.minutes ?? 0) / 1440)))
                try rows.run([.int(nextID), .int(nid), .int(did), .int(current),
                              .int(review == nil ? 0 : 2), .int(review?.suspended == true ? -1 : review == nil ? 0 : 2),
                              .int(due), .int(review == nil ? 0 : length), .int(review == nil ? 0 : 1)])
            }
        }
        try sql(handle, "COMMIT")
    }

    private static func fields(_ card: RecallCard, media: inout Media) throws -> (noteType: Int, parts: [String]) {
        let pictureTag = try card.picture.map { stored -> String in
            let ext = stored.data.starts(with: [0x89, 0x50, 0x4e, 0x47]) ? "png" :
                stored.data.starts(with: [0x47, 0x49, 0x46]) ? "gif" : "jpg"
            let name = try media.put(stored.data, extension: ext)
            return "<img src=\"\(name)\">"
        } ?? ""
        if let picture = card.picture, let target = picture.cover, target.valid {
            let others = picture.otherCovers.filter(\.valid)
            let key = card.id.uuidString.lowercased()
            let front = try media.put(mask(target: target, others: others), name: "mask-\(key)-front.svg")
            let back = try media.put(mask(target: nil, others: others), name: "mask-\(key)-back.svg")
            let notes = [card.back, card.why].filter { !$0.trimmed.isEmpty }.map(html).joined(separator: "<br>")
            return (occlusion, [html(card.front), pictureTag, "<img src=\"\(front)\">", "<img src=\"\(back)\">", notes])
        }
        let onBack = card.picture?.answerOnly == true
        if card.kind == .cloze, let sentence = clozeSentence(front: card.front, back: card.back) {
            return (cloze, [html(sentence) + (onBack ? "" : pictureTag), html(card.why) + (onBack ? pictureTag : "")])
        }
        return (basic, [html(card.front) + (onBack ? "" : pictureTag), html(card.back) + (onBack ? pictureTag : ""), html(card.why)])
    }

    private static func clozeSentence(front: String, back: String) -> String? {
        let parts = front.components(separatedBy: "____")
        guard parts.count > 1, parts.count <= 40,
              let regex = try? NSRegularExpression(pattern: "\\A" + parts.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "(.+?)") + "\\z",
                                                     options: .dotMatchesLineSeparators),
              let match = regex.firstMatch(in: back, range: NSRange(back.startIndex..., in: back)) else { return nil }
        let raw = back as NSString
        var result = parts[0]
        for index in 1..<parts.count {
            let answer = raw.substring(with: match.range(at: index))
            guard !answer.contains("{{"), !answer.contains("}}") else { return nil }
            result += "{{c1::\(answer)}}" + parts[index]
        }
        return result
    }

    private static func mask(target: CardPicture.Cover?, others: [CardPicture.Cover]) -> Data {
        func box(_ region: CardPicture.Cover, target: Bool) -> String {
            let style = target ? "qshape" : "oshape"
            let tint = target ? "#23536f" : "#252b30"
            return "<rect class=\"\(style)\" x=\"\(region.x * 1000)\" y=\"\(region.y * 1000)\" width=\"\(region.w * 1000)\" height=\"\(region.h * 1000)\" fill=\"\(tint)\"/>"
        }
        let shapes = others.map { box($0, target: false) }.joined() + (target.map { box($0, target: true) } ?? "")
        return Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1000\" height=\"1000\" viewBox=\"0 0 1000 1000\" preserveAspectRatio=\"none\">\(shapes)</svg>".utf8)
    }

    private static func html(_ text: String) -> String {
        AnkiFields.bold(text.replacingOccurrences(of: "\u{1f}", with: " "))
            .replacingOccurrences(of: "\n", with: "<br>")
    }

    private static func model(id: Int, name: String, fields: [String], deck: Int, cloze: Bool = false,
                              front: String, back: String) -> [String: Any] {
        let template: [String: Any] = ["name": "Card 1", "ord": 0, "qfmt": front, "afmt": back, "bqfmt": "", "bafmt": "", "did": NSNull()]
        let names: [[String: Any]] = fields.enumerated().map {
            ["name": $1, "ord": $0, "sticky": false, "rtl": false, "font": "Arial", "size": 20, "media": []]
        }
        return ["id": id, "name": name, "type": cloze ? 1 : 0, "mod": 0, "usn": 0, "sortf": 0, "did": deck,
                "tmpls": [template], "flds": names, "req": [[0, "any", [0]]], "tags": [], "vers": [],
                "css": ".card {font: 20px Arial; text-align:center} img{max-width:100%} .picture{position:relative;display:inline-block} .picture img{display:block} .mask{position:absolute;inset:0} .mask img{width:100%;height:100%}",
                "latexPre": "", "latexPost": "", "latexsvg": false]
    }

    private static func deckObject(id: Int, name: String, now: Int) -> [String: Any] {
        ["id": id, "name": name, "desc": "Exported from Stethoscore.", "mod": now, "usn": 0, "collapsed": false, "dyn": 0,
         "newToday": [0, 0], "revToday": [0, 0], "lrnToday": [0, 0], "timeToday": [0, 0], "conf": 1,
         "extendNew": 10, "extendRev": 50, "browserCollapsed": false]
    }

    private static func deckID(_ name: String) -> Int {
        name == "Default" ? 1 : 1000 + Int(hash(name) & 0x000f_ffff_ffff_ffff)
    }

    private static func hash(_ value: String) -> UInt64 {
        value.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }

    private static func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
    }

    private static func sql(_ db: OpaquePointer, _ command: String) throws {
        guard sqlite3_exec(db, command, nil, nil, nil) == SQLITE_OK else { throw LibraryFileError.exportFailed }
    }

    private struct Media {
        let folder: URL
        var entries: [(name: String, url: URL)] = []
        var written: Set<String> = []

        mutating func put(_ data: Data, extension ext: String) throws -> String {
            let digest = SHA256.hash(data: data).prefix(12).map { String(format: "%02x", $0) }.joined()
            return try put(data, name: "picture-\(digest).\(ext)")
        }

        mutating func put(_ data: Data, name: String) throws -> String {
            if !written.contains(name) {
                let url = folder.appendingPathComponent("file-\(entries.count)")
                try data.write(to: url)
                written.insert(name)
                entries.append((name, url))
            }
            return name
        }
    }
}

private final class AnkiStatement {
    enum Value { case int(Int), text(String) }
    private let statement: OpaquePointer
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(_ db: OpaquePointer, _ command: String) throws {
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(db, command, -1, &prepared, nil) == SQLITE_OK, let prepared else {
            throw LibraryFileError.exportFailed
        }
        statement = prepared
    }

    deinit { sqlite3_finalize(statement) }

    func run(_ values: [Value]) throws {
        defer { sqlite3_reset(statement); sqlite3_clear_bindings(statement) }
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .int(let number): sqlite3_bind_int64(statement, index, Int64(number))
            case .text(let text): sqlite3_bind_text(statement, index, text, -1, Self.transient)
            }
        }
        guard sqlite3_step(statement) == SQLITE_DONE else { throw LibraryFileError.exportFailed }
    }
}

private enum AnkiImage {
    static func jpeg(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        for side in [1400, 1080, 800] {
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: side
            ] as CFDictionary) else { return nil }
            let buffer = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.80] as CFDictionary)
            if CGImageDestinationFinalize(destination), buffer.length <= 360_000 { return buffer as Data }
        }
        return nil
    }
}
