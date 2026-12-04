import Foundation

let lensText = """
1. Which chamber pumps blood into the pulmonary trunk?
A. Right ventricle
B. Left atrium
C. Left ventricle
D. Right atrium

2. What joins muscle to bone?
A. Cartilage
B. Tendon
C. Ligament
D. Bone marrow
"""
let captures = QuestionDetector.pasted(lensText)
precondition(captures.count == 2 && captures[0].options.count == 4 && captures[1].options.count == 4)
precondition(captures[0].fullText.contains("Right ventricle") && !captures[0].fullText.contains("Tendon"))
precondition(QuestionDetector.pasted(" \n ").isEmpty)
precondition(LookalikeSide.swiped(width: -102, height: 10) == .a)
precondition(LookalikeSide.swiped(width: 11, height: -122) == .both)
precondition(LookalikeSide.swiped(width: 110, height: 2) == .b)

var twinClock = Calendar(identifier: .gregorian)
twinClock.timeZone = TimeZone(secondsFromGMT: 0)!
let twinNow = Date(timeIntervalSince1970: 1704150000)
let sourceQuestion = Question(stem: "Which chamber pumps blood into the pulmonary trunk?",
                              options: ["Left atrium", "Right ventricle", "Left ventricle"], key: 1, explanation: "Blood leaves the right ventricle.")
let newQuestion = Question(stem: "Deoxygenated blood leaves which lower chamber to reach both lungs?",
                           options: sourceQuestion.options, key: 1, explanation: sourceQuestion.explanation)
let sureTwin = ScheduledTwin(question: newQuestion, parentID: sourceQuestion.id, subject: "Anatomy",
                             confidence: .sure, now: twinNow, calendar: twinClock)
let guessedTwin = ScheduledTwin(question: newQuestion, parentID: sourceQuestion.id, subject: "Anatomy",
                                confidence: .guess, now: twinNow, calendar: twinClock)
let unsureTwin = ScheduledTwin(question: newQuestion, parentID: sourceQuestion.id, subject: "Anatomy",
                               confidence: nil, now: twinNow, calendar: twinClock)
let nextDay = twinClock.date(byAdding: .day, value: 1, to: twinClock.startOfDay(for: twinNow))!
precondition(sureTwin.due == nextDay)
precondition(guessedTwin.due.timeIntervalSince(nextDay) == 2 * 86_400)
precondition(unsureTwin.due.timeIntervalSince(nextDay) == 86_400)
var twinState = ActivitySnapshot()
precondition(twinState.schedule(sureTwin) && !twinState.schedule(guessedTwin))
precondition(twinState.dueTwins(at: twinNow).isEmpty && twinState.dueTwins(at: nextDay).count == 1)
twinState.answerTwin(sureTwin.id, correct: false, at: nextDay)
precondition(twinState.dueTwins(at: nextDay).isEmpty)
twinState.answerTwin(sureTwin.id, correct: false, at: unsureTwin.due)
precondition(twinState.pendingTwin(for: sourceQuestion.id) == nil && twinState.twins?.first?.attempts == 2)
twinState.mergeTwins([sureTwin])
precondition(twinState.twins?.first?.completed == true)
precondition(CoachingHint.accepted("Think about which direction blood flows after leaving the heart.", for: sourceQuestion) != nil)
precondition(CoachingHint.accepted("The clue points to option B.", for: sourceQuestion) == nil)
precondition(CoachingHint.accepted("Think about the right ventricle.", for: sourceQuestion) == nil)

let proofQuestions = (0..<6).map { index in
    Question(stem: "Question \(index)", options: ["A", "B"], key: 0, explanation: "")
}
var secondTry = StudySession(proofQuestions, repeatsMisses: true)
for index in 0..<4 {
    precondition(secondTry.position == index && !secondTry.isSecondTry)
    secondTry.choose(index == 0 ? 1 : 0)
    secondTry.check()
    secondTry.advance()
}
precondition(secondTry.isSecondTry && secondTry.current?.id == proofQuestions[0].id)
precondition(secondTry.optionOrder == [1, 0] && secondTry.score == 3 && secondTry.checked.count == 4)
secondTry.choose(0)
secondTry.check()
precondition(secondTry.revealed && secondTry.score == 3)
let resumedRetry = try JSONDecoder().decode(StudySession.Resume.self, from: JSONEncoder().encode(secondTry.resume))
secondTry = StudySession(proofQuestions, resume: resumedRetry, repeatsMisses: true)
precondition(secondTry.isSecondTry && secondTry.revealed && secondTry.selection == 0)
secondTry.advance()
precondition(!secondTry.isSecondTry && secondTry.current?.id == proofQuestions[4].id)
var lastRetry = StudySession([proofQuestions[0]], repeatsMisses: true)
lastRetry.choose(1)
lastRetry.check()
precondition(lastRetry.hasMoreAfterAnswer)
lastRetry.advance()
precondition(lastRetry.isSecondTry && lastRetry.position == 1 && lastRetry.misses.count == 1)
lastRetry.choose(1)
lastRetry.check()
precondition(!lastRetry.hasMoreAfterAnswer)
lastRetry.advance()
precondition(lastRetry.current == nil && lastRetry.score == 0)

let shareSource = SharedSet(mode: .questions, title: "Anatomy", subject: "Cardiology", questions: [
    Question(stem: "Test question", options: ["A", "B"], key: 0, explanation: "Why", image: Data([1, 2]))
])
let convertedShare = StudySetConversion.rearrange(shareSource, target: .cards)
precondition(convertedShare?.title == "Anatomy · Cards" && convertedShare?.subject == "Cardiology")
if case .cards(let cards) = convertedShare?.material {
    precondition(cards.first?.picture?.data == Data([1, 2]) && cards.first?.back == "A")
} else { preconditionFailure("Cards were not created") }
let stationSource = SharedSet(mode: .osce, title: "Station", subject: "Skills", material: .osce([
    SkillStation(title: "Greet the patient", steps: ["Introduce yourself", "Confirm identity", "Explain the exam"])
]))
let orderShare = StudySetConversion.rearrange(stationSource, target: .cards)
if case .cards(let cards) = orderShare?.material {
    precondition(cards.count == 3 && cards[1].front.contains("Introduce yourself") && cards[1].back == "Confirm identity")
} else { preconditionFailure("Order cards were not created") }
precondition(StudySetConversion.material(from: shareSource, notes: "Original notes") == "Original notes")
precondition(StudySetConversion.material(from: shareSource, notes: nil).contains("Answer: A"))

let first = Question(stem: "First", options: ["A", "B"], key: 0, explanation: "")
let second = Question(stem: "Second", options: ["A", "B"], key: 1, explanation: "")
var run = StudySession([first, second])
run.choose(-1)
run.check()
run.advance()
precondition(run.position == 0 && run.checked.isEmpty)
run.choose(1)
run.check()
run.choose(0)
run.check()
precondition(run.revealed && run.checked == [1])
run.advance()
precondition(run.selection == nil && run.current == second)
run.choose(1)
run.check()
run.advance()
precondition(run.current == nil && run.score == 1 && run.misses == [first])
var retry = StudySession(run.misses)
retry.choose(0)
retry.check()
retry.advance()
precondition(retry.score == 1 && retry.misses.isEmpty)
precondition(StudySession([]).current == nil)
let restored = try JSONDecoder().decode([Question].self, from: JSONEncoder().encode([first, second]))
precondition(restored == [first, second])
print("Study session and question coding checks passed.")

let transcriptFixture = """
Buffers help stabilize the blood while bicarbonate remains available in the plasma.
The amount of bicarbonate available changes as buffers take up hydrogen ions.
Pulmonary ventilation changes the amount of carbon dioxide in the blood.
Changes in ventilation affect pulmonary gas exchange across the alveoli.
The alveoli provide a large surface for diffusion across thin membranes.
Oxygen moves into plasma by diffusion before binding to hemoglobin in red cells.
Hemoglobin carries most of the oxygen transported around the body.
""".components(separatedBy: .newlines)
let transcriptID = UUID(uuidString: "00112233-4455-6677-8899-aabbccddeeff")!
let warmUp = TranscriptWarmUp.questions(from: transcriptFixture, seed: transcriptID)
precondition((1...5).contains(warmUp.count))
precondition(Set(warmUp.map { $0.options[$0.key] }).count == warmUp.count)
for item in warmUp {
    precondition(item.stem.contains("_____"))
    precondition(transcriptFixture.contains(item.explanation))
    precondition(Set(item.options).count == 5 && item.options.indices.contains(item.key))
    precondition(item.options.allSatisfy { transcriptFixture.joined(separator: " ").localizedCaseInsensitiveContains($0) })
}
let warmUpAgain = TranscriptWarmUp.questions(from: transcriptFixture, seed: transcriptID)
precondition(warmUp.map(\.key) == warmUpAgain.map(\.key) && warmUp.map(\.options) == warmUpAgain.map(\.options))
precondition(TranscriptWarmUp.questions(from: ["Very short line."], seed: transcriptID).isEmpty)
let oldActivity = try JSONDecoder().decode(ActivitySnapshot.self, from: JSONEncoder().encode(ActivitySnapshot()))
precondition(oldActivity.seenTranscriptWarmUps == nil)
print("Transcript warm-up grounding and activity compatibility checks passed.")

let now = Date(timeIntervalSince1970: 1_000_000)
precondition(RecallRating.good.minutes(prior: 10, now: now, exam: nil) == 1440)
precondition(RecallRating.easy.minutes(prior: 5760, due: now.addingTimeInterval(4320 * 60), now: now, exam: nil) == 5760)
precondition(RecallRating.easy.minutes(prior: 0, now: now, exam: now.addingTimeInterval(1440 * 60)) == 720)
var interrupted = StudySession([first, second])
interrupted.choose(1)
interrupted.check()
let resumed = StudySession([first, second], resume: interrupted.resume)
precondition(resumed.revealed && resumed.selection == 1 && resumed.misses == [first])
precondition(!StudySession([second, first], resume: interrupted.resume).revealed)

let legacy = """
{"name":"Recall","kind":"anki","cards":[{"type":"qa","front":"Prompt","bullets":["Answer"]},{"type":"cloze","clozeText":"A {{c1::tendon}} attaches muscle to bone."},{"type":"occlusion","imageIndex":0,"occlusion":{"x":0.1,"y":0.1,"w":0.2,"h":0.2}}],"images":["AA=="]}
"""
let migrated = SharedSet.decode(Data(legacy.utf8))
precondition(migrated?.count == 3 && migrated?.omitted == 0)
if case .cards(let cards) = migrated?.material {
    precondition(cards[1].front == "A ____ attaches muscle to bone.")
    precondition(cards[2].picture?.cover?.valid == true)
} else { preconditionFailure("Expected cards from a legacy deck") }


let cloze = RecallCard.cloze("Blood leaves the {{right ventricle}} through the {{pulmonary valve}}.")
precondition(cloze?.front == "Blood leaves the ____ through the ____.")
precondition(cloze?.back == "Blood leaves the right ventricle through the pulmonary valve.")
precondition(cloze?.kind == .cloze && RecallCard.cloze("No blanks") == nil)
let diagram = Data([1, 2, 3])
let regions = [CardPicture.Cover(x: 0.1, y: 0.1, w: 0.2, h: 0.15),
               CardPicture.Cover(x: 0.5, y: 0.4, w: 0.2, h: 0.15)]
let diagramCards = RecallCard.occlusions(image: diagram, covers: regions)
precondition(diagramCards.count == 2 && diagramCards.allSatisfy { $0.kind == .occlusion })
precondition(diagramCards[0].picture?.cover == regions[0] && diagramCards[0].picture?.otherCovers == [regions[1]])
if let deck = migrated?.material {
    let roundTrip = try JSONDecoder().decode(Material.self, from: JSONEncoder().encode(deck))
    precondition(roundTrip.count == 3 && roundTrip.mode == .cards)
}
let retiredReading = #"{"book":{"_0":[{"title":"Filtration","text":"Lecture notes"}]}}"#
let retiredMaterial = try JSONDecoder().decode(Material.self, from: Data(retiredReading.utf8))
precondition(retiredMaterial.mode == .audio && retiredMaterial.searchText == "Filtration\n\nLecture notes")

if case .cases(let patients) = StudyExamples.materials.last?.material {
    let patient = patients[0]
    var run = PatientAttempt(findings: Set(patient.actions.map(\.id)), ranked: [patient.correctDiagnosis],
                             next: patient.correctStep, actionOrder: patient.actions.map(\.id))
    precondition(patient.total(run) == 100)
    for action in patient.actions where action.mustNotMiss { run.findings.remove(action.id) }
    precondition(patient.total(run) == 60)
    var stable = PatientAttempt(ranked: [1], next: 1)
    patient.perform(patient.actions[3], in: &stable)
    precondition(!stable.finished)
    patient.finish(&stable)
    precondition(stable.outcome == .needsReview && stable.finished)

    let urgent = patients[1]
    var slow = PatientAttempt()
    urgent.perform(urgent.actions[2], in: &slow)
    precondition(slow.outcome == .fatalDelay && slow.finished)
    var unsafe = PatientAttempt(ranked: [0], next: 1)
    urgent.perform(urgent.actions[0], in: &unsafe)
    urgent.finish(&unsafe)
    precondition(unsafe.outcome == .fatalDecision)
    var timely = PatientAttempt(ranked: [0], next: 0)
    urgent.perform(urgent.actions[0], in: &timely)
    urgent.perform(urgent.actions[2], in: &timely)
    urgent.finish(&timely)
    precondition(timely.outcome == .managed)
} else { preconditionFailure("Expected an educational case") }
print("Original mode rules and compatible set import checks passed.")

struct AccuracyVector: Decodable {
    struct MCQ: Decodable { let stem: String; let options: [String]; let key: Int; let explanation: String }
    let text: String?
    let mcq: MCQ?
    let has: [String]?
    let not: [String]?
}
let vectors = try JSONDecoder().decode([AccuracyVector].self,
    from: Data(contentsOf: URL(fileURLWithPath: "Server/verification/rule-vectors.json")))
for (index, vector) in vectors.enumerated() {
    let item: AccuracyItem
    if let mcq = vector.mcq {
        item = AccuracyItem(Question(stem: mcq.stem, options: mcq.options, key: mcq.key, explanation: mcq.explanation), source: nil)
    } else {
        item = AccuracyItem(kind: .fact, parts: [vector.text ?? ""], source: nil)
    }
    let hits = AccuracyRules.hits(item)
    for expected in vector.has ?? [] {
        precondition(hits.contains { $0.rule + ":" + $0.severity == expected }, "Accuracy vector \(index + 1) missing \(expected)")
    }
    for excluded in vector.not ?? [] {
        precondition(!hits.contains { $0.rule == excluded || $0.rule + ":" + $0.severity == excluded },
                     "Accuracy vector \(index + 1) unexpectedly produced \(excluded)")
    }
}
precondition(VerificationReport.offline(AccuracyItem(first, source: nil)).grade == .unchecked)
print("On-device accuracy passed \(vectors.count) original rule vectors.")

let completedAccuracy = VerificationReport(version: VerificationReport.serverVersion, grade: .verified,
                                            risk: 1, issues: [], fromLecture: false, complete: true,
                                            layers: [], references: [])
let partialAccuracy = VerificationReport(version: VerificationReport.serverVersion, grade: .check,
                                          risk: 1, issues: [], fromLecture: false, complete: false,
                                          layers: [], references: [])
precondition(completedAccuracy.displayGrade == .check && completedAccuracy.displayTitle == "Opus reviewed")
precondition(partialAccuracy.displayTitle == "Check this")
precondition(!LibraryAccuracyPolicy.shouldCheck(SavedVerification(report: completedAccuracy, date: now), at: now))
precondition(LibraryAccuracyPolicy.shouldCheck(SavedVerification(report: completedAccuracy, date: now),
    at: now.addingTimeInterval(LibraryAccuracyPolicy.reportLifetime)))
precondition(!LibraryAccuracyPolicy.shouldCheck(SavedVerification(report: partialAccuracy, date: now), at: now))
precondition(LibraryAccuracyPolicy.shouldCheck(SavedVerification(report: partialAccuracy, date: now),
    at: now.addingTimeInterval(LibraryAccuracyPolicy.retryIncomplete)))
precondition(LibraryAccuracyPolicy.shouldCheck(nil, at: now))
precondition(LibraryAccuracyPolicy.nextKeys(["b", "e", "a", "c", "d"], after: "c") == ["d", "e", "a", "b"])
precondition(LibraryAccuracyPolicy.nextKeys(["c", "a"], after: "c") == ["a", "c"])
print("Library scan rotation, retries, and Opus-only grade limits passed.")

let firstRating = CardSchedule.next(.good, prior: nil, now: now, exam: nil, fsrs: true)
precondition(firstRating.minutes == 10 && firstRating.memory != nil)
let graduated = CardSchedule.next(.good, prior: firstRating, now: firstRating.due, exam: nil, fsrs: true)
precondition(graduated.minutes >= 1440 && graduated.introducedAt == now)
let upgraded = CardSchedule.next(.hard, prior: CardReview(due: now, minutes: 1440), now: now, exam: nil, fsrs: true)
precondition(upgraded.memory != nil && upgraded.minutes >= 1440)
let classic = CardSchedule.next(.good, prior: upgraded, now: upgraded.due, exam: nil, fsrs: false)
precondition(classic.memory == nil)
let suite = "card-limits-" + UUID().uuidString
let settings = UserDefaults(suiteName: suite)!
defer { settings.removePersistentDomain(forName: suite) }
settings.set(1, forKey: CardSchedule.newKey)
settings.set(1, forKey: CardSchedule.reviewKey)
var allowance = CardSchedule.Allowance(reviews: [UUID(): firstRating], at: now, defaults: settings)
precondition(!allowance.take(nil) && allowance.take(firstRating))
precondition(allowance.take(graduated) && !allowance.take(upgraded))
var tomorrow = CardSchedule.Allowance(reviews: [UUID(): firstRating], at: now.addingTimeInterval(86400), defaults: settings)
precondition(tomorrow.take(nil))
print("FSRS migration, graduation and daily limits passed.")

let testPaper = ExamPaper(id: UUID(), title: "Practice", examName: "General revision", intendedCount: 2,
    passMark: nil, penalty: 0, sections: [
        .init(title: "First", items: [.init(question: first, subject: "Anatomy", optionOrder: [1, 0])], seconds: 120),
        .init(title: "Second", items: [.init(question: second, subject: "Clinical skills", optionOrder: [0, 1])], seconds: 120)
    ])
let examTemporary = FileManager.default.temporaryDirectory.appendingPathComponent("exam-test-\(UUID())")
defer { try? FileManager.default.removeItem(at: examTemporary) }
let examStore = ExamSittingStore(directory: examTemporary)
var sitting = ExamSitting(paper: testPaper)
try examStore.start(sitting)
let previousCheckpoint = sitting.checkpoint
sitting.choose(0)
sitting.toggleFlag()
sitting.elapse(30, now: now)
try examStore.save(sitting.checkpoint, replacing: previousCheckpoint)
let fromDisk = try examStore.load()
precondition(fromDisk == sitting && fromDisk?.checkpoint.remaining == 90 && fromDisk?.current.optionOrder == [1, 0])
let firstEnd = sitting.checkpoint
sitting.closeSection(at: now)
precondition(sitting.checkpoint.onBreak && sitting.checkpoint.section == 1)
sitting.choose(1)
precondition(sitting.checkpoint.selected[second.id] == nil)
sitting.beginSection()
sitting.choose(1)
sitting.closeSection(at: now.addingTimeInterval(60))
try examStore.save(sitting.checkpoint, replacing: firstEnd)
precondition(sitting.result.correct == 2 && sitting.finished)
print("Exact mock, section locking and checkpoint resume passed.")

let shareQuestion = Question(stem: "Identify the valve", options: ["Aortic", "Pulmonary"], key: 0,
                             explanation: "It is in the systemic outflow tract.", image: Data([1, 2, 3]))
let shareArchive = SharedSet(mode: .questions, title: "Study quiz", subject: "Anatomy", questions: [shareQuestion])
let quizRoundTrip = try SharedSet.decode(JSONEncoder().encode(shareArchive))
precondition(quizRoundTrip?.title == "Study quiz" && quizRoundTrip?.questions?.first?.image == shareQuestion.image)
precondition(quizRoundTrip?.questions?.first?.id != shareQuestion.id)
print("Portable quiz export includes the question and image.")

let sourceCards = [
    RecallCard(front: "What connects muscle to bone?", back: "Tendon"),
    RecallCard(front: "Which tissue covers joint surfaces?", back: "Cartilage"),
    RecallCard(front: "Which organ pumps blood?", back: "Heart"),
    RecallCard(front: "What connects one bone to another?", back: "Ligament"),
    RecallCard.cloze("An {{artery}} carries blood away from an organ that pumps it.")!,
    RecallCard.cloze("The {{optic nerve}} and the {{oculomotor nerve}} enter the orbit.")!,
    RecallCard(front: "What does this picture show?", back: "Aorta", picture: CardPicture(data: Data([0xff]), answerOnly: false, otherCovers: []))
]
let deckQuiz = DeckQuiz.build(from: sourceCards)
precondition(deckQuiz.questions.count == 5 && deckQuiz.skippedCount == 2)
let answers = Set(["Tendon", "Cartilage", "Heart", "Ligament", "artery"])
precondition(deckQuiz.questions.allSatisfy { Set($0.options).isSubset(of: answers) && Set($0.options).count == 4 })
let clozeQuestion = deckQuiz.questions.first { $0.stem.contains("____") }!
precondition(clozeQuestion.options[clozeQuestion.key] == "artery")
precondition(DeckQuiz.build(from: Array(sourceCards.prefix(3))).questions.isEmpty)
let fiveChoices = DeckQuiz.build(from: sourceCards, choiceCount: 5)
precondition(!fiveChoices.questions.isEmpty && fiveChoices.questions.allSatisfy { $0.options.count == 5 })

var mistakes = ActivitySnapshot()
let later = now.addingTimeInterval(60)
mistakes.events.append(AnswerEvent(questionID: first.id, subject: "Anatomy", correct: false, confidence: .maybe, date: later))
mistakes.events.append(AnswerEvent(questionID: first.id, subject: "Anatomy", correct: true, confidence: nil, date: now))
mistakes.setMistake(.misread, for: first.id, now: later)
precondition(mistakes.latestAnswers[first.id]?.mistake == .misread)
let restoredMistakes = try JSONDecoder().decode(ActivitySnapshot.self, from: JSONEncoder().encode(mistakes))
precondition(restoredMistakes.latestAnswers[first.id]?.mistake == .misread)
mistakes.events.append(AnswerEvent(questionID: first.id, subject: "Anatomy", correct: true, confidence: .sure, date: later.addingTimeInterval(1)))
mistakes.setMistake(.outOfTime, for: first.id)
precondition(mistakes.latestAnswers[first.id]?.correct == true && mistakes.latestAnswers[first.id]?.mistake == nil)
let old = Data("""
{"questionID":"\(first.id.uuidString)","subject":"Anatomy","correct":false,"date":0}
""".utf8)
let oldEvent = try JSONDecoder().decode(AnswerEvent.self, from: old)
precondition(oldEvent.mistake == nil && oldEvent.mistakeUpdatedAt == nil)
let report = StudyIssue(card: RecallCard(front: String(repeating: "🧠", count: 1500), back: "Optic nerve"))
precondition(report.message(reason: .wrongAnswer, note: "Check the label", includeItem: true).utf16.count <= 2000)
precondition(!report.message(reason: .unclear, note: "Check the label", includeItem: false).contains("🧠"))
print("Card-to-quiz options, mistake history migration, and item reporting passed.")

precondition(StudyAssistant.validatedHTTPSOrigin(" https://study.stethoscore.org/ ")?.absoluteString == "https://study.stethoscore.org")
precondition(StudyAssistant.validatedHTTPSOrigin("http://study.stethoscore.org") == nil)
precondition(StudyAssistant.validatedHTTPSOrigin("https://user:pass@study.stethoscore.org") == nil)
precondition(StudyAssistant.validatedHTTPSOrigin("https://study.stethoscore.org/path") == nil)
precondition(StudyAssistant.validatedHTTPSOrigin("https://study.stethoscore.org?q=1") == nil)
precondition(VerificationReport.serverVersion == "red-pen-82a00b1.3")
let sampleExam = ExamCatalog.all[0]
let mcqContext = ExamGenerationContext(sampleExam, mode: .questions)
let osceContext = ExamGenerationContext(sampleExam, mode: .osce)
precondition(mcqContext.mcqStyle != nil && !mcqContext.mcqStyle!.isEmpty)
precondition(osceContext.mcqStyle == nil && osceContext.stationStyle != nil)
print("HTTPS origin validation, exam mcqStyle context, and verification version parity passed.")

