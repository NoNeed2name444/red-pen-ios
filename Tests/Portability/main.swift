import Foundation

let picture = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR4nO3NQQEAAATAQISlfwMl+N0C7DJ64rN6vQMAAAAAAAAAAIDDFkRkAQ3S9M3jAAAAAElFTkSuQmCC")!
let basic = RecallCard(front: "Which chamber sends blood to the lungs?", back: "Right ventricle")
let cloze = RecallCard.cloze("The {{aortic valve}} opens into the aorta.")!
let occluded = RecallCard.occlusions(image: picture, covers: [
    CardPicture.Cover(x: 0.1, y: 0.1, w: 0.2, h: 0.2),
    CardPicture.Cover(x: 0.5, y: 0.5, w: 0.2, h: 0.2)
])
let material = MaterialSet(title: "Circulation", subject: "Anatomy", material: .cards([basic, cloze] + occluded))
let output = try AnkiPackage.export([.init(set: material, folder: "Term 1")], reviews: [:])
defer { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
let restored = try AnkiPackage.read(output)
let cards = restored.decks.flatMap { deck -> [RecallCard] in
    if case .cards(let cards) = deck.set.material { return cards }
    return []
}
precondition(restored.decks.contains { $0.folder == "Term 1" })
precondition(cards.contains { $0.kind == .question && $0.back == "Right ventricle" })
precondition(cards.contains { $0.kind == .cloze && $0.back.contains("aortic valve") })
precondition(cards.filter { $0.kind == .occlusion && $0.picture?.otherCovers.count == 1 }.count == 2)
print("Anki folder, Q&A, cloze and image occlusion export/import passed.")

let backupWorkspace = FileManager.default.temporaryDirectory.appendingPathComponent("legacy-media-\(UUID())")
try FileManager.default.createDirectory(at: backupWorkspace, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: backupWorkspace) }
let quizOwner = UUID()
let recordingOwner = UUID()
let unrelatedOwner = UUID()
let documentBytes = Data("Respiratory physiology".utf8)
let document = StudySourceDocument.make(named: "Lecture notes.txt", extension: "txt", bytes: documentBytes)!
let attachment = backupWorkspace.appendingPathComponent("notes.txt")
try documentBytes.write(to: attachment)
let audioBytes = Data([0x52, 0x49, 0x46, 0x46])
let audio = backupWorkspace.appendingPathComponent("lecture.wav")
try audioBytes.write(to: audio)
let archivePath = backupWorkspace.appendingPathComponent("original.stethobackup")
try MiniZip.write(files: [
    ("files/sources/\(document.id)", attachment),
    ("files/lectures/\(recordingOwner.uuidString).wav", audio),
    ("files/lectures/\(unrelatedOwner.uuidString).wav", audio),
    ("files/lectures/\(recordingOwner.uuidString).json", attachment)
], to: archivePath)
let source = try JSONDecoder().decode(LegacySourceReference.self, from: Data("""
{"name":"Lecture notes","kind":"text","fileBlob":"\((document.id as NSString).deletingPathExtension)"}
""".utf8))
precondition(source.document == document)
let segments = try JSONDecoder().decode([LegacyTranscriptLine].self, from: Data("""
[{"text":"🫁 Lungs and lungs","start":1.5,"words":[{"text":"Lungs","start":1.5},{"text":"lungs","start":2.1}]},
 {"text":"Alveoli","start":3,"words":[{"text":"Alveoli","start":3}]}]
""".utf8))
let timedBlocks = LegacyTranscriptLine.blocks(segments, transcript: ["🫁 Lungs and lungs", "Alveoli"])
precondition(timedBlocks.count == 2 && timedBlocks[0].words.map(\.offset) == [3, 13])
precondition(LegacyTranscriptLine.blocks(segments, transcript: ["Edited transcript"]).isEmpty)
let contents = try Data(contentsOf: archivePath)
let files = try LegacyBackupAssets.read(contents, sources: [.init(owner: quizOwner, files: [document])],
    recordings: [.init(owner: recordingOwner, blocks: timedBlocks)])
let manifest = files["sources/\(quizOwner.uuidString)/index.json"]!
let documents = StudySourceFiles.documents(in: manifest)
precondition(documents == [document])
let prefix = "audio/\(recordingOwner.uuidString)"
let lecture = try JSONDecoder().decode(RecordedLecture.self, from: files[prefix + "-audio.json"]!)
precondition(lecture.valid && lecture.blocks[1].time == 3 && lecture.extensionName == "wav")
precondition(files[prefix + ".wav"] == audioBytes && files.count == 4)
precondition(StudySourceFiles.archiveOwner("sources/\(quizOwner.uuidString)/../notes.txt") == nil)
precondition(StudySourceFiles.archiveOwner("sources/\(quizOwner.uuidString)/.hidden.pdf") == nil)
let store = backupWorkspace.appendingPathComponent("source-store")
try StudySourceFiles.put([(document, Data("tampered".utf8))], owner: quizOwner, in: store)
precondition(StudySourceFiles.available(quizOwner, in: store).isEmpty)
try StudySourceFiles.put([(document, documentBytes), (document, documentBytes)], owner: quizOwner, in: store)
precondition(StudySourceFiles.available(quizOwner, in: store) == [document])
print("Legacy documents, content integrity, original recording selection and word timing passed.")

let wordXML = backupWorkspace.appendingPathComponent("word.xml")
try Data("<w:p><w:del><w:t>Old</w:t></w:del><w:r><w:t>Visible &amp; current</w:t></w:r></w:p>".utf8).write(to: wordXML)
let docx = backupWorkspace.appendingPathComponent("lecture.docx")
try MiniZip.write(files: [("word/document.xml", wordXML)], to: docx)
precondition(OfficeStudyText.read(try! Data(contentsOf: docx), ext: "docx") == "Visible & current")
let slide2 = backupWorkspace.appendingPathComponent("slide2.xml")
let slide10 = backupWorkspace.appendingPathComponent("slide10.xml")
try Data("<a:tbl><a:t dirty=\"0\">Second slide</a:t></a:tbl>".utf8).write(to: slide2)
try Data("<a:t>Last slide</a:t>".utf8).write(to: slide10)
let pptx = backupWorkspace.appendingPathComponent("lecture.pptx")
try MiniZip.write(files: [("ppt/slides/slide10.xml", slide10), ("ppt/slides/slide2.xml", slide2)], to: pptx)
precondition(OfficeStudyText.read(try! Data(contentsOf: pptx), ext: "pptx") == "Slide 2\nSecond slide\n\nSlide 10\nLast slide")
let prefDomain = "StudyBackupTest.\(UUID())"
let defaults = UserDefaults(suiteName: prefDomain)!
defer { defaults.removePersistentDomain(forName: prefDomain) }
defaults.set(60, forKey: "dailyGoal")
let plist = try PropertyListSerialization.data(fromPropertyList: [
    "stethoscore.dailyGoal": 25, "exam.primary": "plab1", "exam.secondary": "step1",
    "exam.date": 1_800_000_000.0, "review.scheduler": "fsrs", "review.newPerDay": 17
], format: .binary, options: 0)
BackupStudyPreferences(original: plist)?.restoreMissing(in: defaults, knownExams: ["plab1", "step1"])
precondition(defaults.integer(forKey: "dailyGoal") == 60 && defaults.integer(forKey: "review.newPerDay") == 17)
precondition(defaults.string(forKey: "exam.primary") == "plab1" && defaults.bool(forKey: "review.useFSRS"))
print("Word and PowerPoint text extraction and non-overwriting study preferences passed.")
