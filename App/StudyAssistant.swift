import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum StudyTask: String, Codable {
    case ask, explain, generate

    var title: String {
        switch self {
        case .ask: return "Study assistant"
        case .explain: return "Answer tutor"
        case .generate: return "Generate a set"
        }
    }
}

struct AssistantLaunch: Identifiable {
    let id = UUID()
    let task: StudyTask
    var prompt = ""
    var context = ""
}

struct TutorAnswer: Decodable {
    let explanation: String
    let recallQuestion: String
    let recallAnswer: String
}

struct StudyReply: Decodable {
    let model: String
    let tier: String?
    let orchestratorModel: String?
    let reviewModel: String?
    let answer: TutorAnswer?
    let draft: GeneratedDraft?
    let verification: [VerificationReport]?
    let held: [HeldDraft]?
    let appliedMCQOptions: Bool?
    let appliedCustomInstructions: Bool?
    let appliedCardFormat: String?
    let appliedClinicalPriority: Bool?
    let appliedExamContext: String?
    let coverage: MCQCoverage?
}

struct MCQCoverage: Decodable {
    let draftedCount: Int
    let requestedCount: Int?
}

enum MCQDifficulty: String, CaseIterable, Codable {
    case easy = "foundation", medium = "exam", hard = "challenge"

    var title: String {
        switch self {
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
        }
    }

    var description: String {
        switch self {
        case .easy: "Recall core facts and practise one-step reasoning."
        case .medium: "Apply what you know to exam-style questions."
        case .hard: "Connect several clues and distinguish close answers."
        }
    }
}

struct MCQGenerationOptions: Codable {
    let count: Int?
    let difficulty: MCQDifficulty
    let customPrompt: String?
    var conceptCoverage = true
    static let promptLimit = 16_000
}

enum CardGenerationFormat: String, Identifiable, CaseIterable, Codable {
    case question = "qa", cloze, occlusion, mixed
    var id: Self { self }

    var title: String {
        switch self {
        case .question: "Q&A"
        case .cloze: "Cloze deletion"
        case .occlusion: "Image occlusion"
        case .mixed: "Mixed"
        }
    }
}

struct StudyServiceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct ExamGenerationContext: Codable {
    let id: String
    let name: String
    let conventions: String
    let leadIns: String
    let choiceCount: Int
    let minimumStemWords: Int
    let maximumStemWords: Int
    let mcqStyle: String?
    let stationStyle: String?

    init(_ exam: TargetExam, mode: StudyMode?) {
        id = exam.id
        name = exam.name
        conventions = exam.conventions
        leadIns = exam.leadIns
        choiceCount = exam.options
        minimumStemWords = exam.stemWords.lowerBound
        maximumStemWords = exam.stemWords.upperBound
        mcqStyle = (mode == nil || mode == .questions) ? exam.family.mcqStyle : nil
        stationStyle = mode == .osce ? exam.family.osceStyle : nil
    }
}

enum StudyAIPrivacy {
    static let consentKey = "study.ai-sharing.v1"
    static var allowed: Bool { UserDefaults.standard.bool(forKey: consentKey) }

    #if canImport(UIKit)
    @MainActor private static var asking = false
    #endif

    @MainActor
    static func authorize() async throws {
        if allowed { return }
        #if canImport(UIKit)
        guard !asking else { throw StudyServiceError(message: "Finish the AI sharing prompt and try again.") }
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .compactMap(\.keyWindow).first
        guard var presenter = window?.rootViewController else {
            throw StudyServiceError(message: "Open Stethoscore to review AI sharing.")
        }
        while let next = presenter.presentedViewController { presenter = next }
        guard presenter.viewIfLoaded?.window != nil, !presenter.isBeingDismissed,
              !(presenter is UIAlertController) else {
            throw StudyServiceError(message: "Close the current dialog and try again.")
        }
        asking = true
        defer { asking = false }
        let accepted: Bool = await withCheckedContinuation { choice in
            let alert = UIAlertController(title: "Share study material with AI?",
                message: """
                AI tools send the text, images, transcripts or answers needed for your request through Stethoscore’s server to Anthropic. Accuracy checks may also look up medical references.

                Use study material only. Leave out patient details and anything private. You can turn sharing off in Settings → Privacy and AI.
                """, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Not now", style: .cancel) { _ in choice.resume(returning: false) })
            alert.addAction(UIAlertAction(title: "Allow AI sharing", style: .default) { _ in
                UserDefaults.standard.set(true, forKey: consentKey)
                choice.resume(returning: true)
            })
            presenter.present(alert, animated: true)
        }
        guard accepted else {
            throw StudyServiceError(message: "AI sharing is off. You can keep studying offline.")
        }
        try Task.checkCancellation()
        #else
        throw StudyServiceError(message: "Open Stethoscore to review AI sharing.")
        #endif
    }
}

enum StudyAITier: String, CaseIterable, Identifiable {
    case auto, free, paid
    var id: Self { self }

    var title: String {
        switch self {
        case .auto: "Automatic"
        case .free: "Free (Instant MedGemma 2)"
        case .paid: "Pro (Neon · Parallel 3.5 Flash-Lite)"
        }
    }

    var detail: String {
        switch self {
        case .auto: "Uses Pro when available and falls back to the instant free tier automatically."
        case .free: "Runs local MedGemma 2 instantly with up to 40 questions, 40 cards, or 10 cases."
        case .paid: "Gemini 4 Neon orchestrates parallel Gemini 3.5 Flash-Lite workers and reviews every draft."
        }
    }
}

enum StudyAssistant {
    static let generationModel = "gemini-3.5-flash-lite"
    static let orchestratorModel = "gemini-4-neon"
    static let reviewModel = "gemini-4-neon"
    static let displayName = "Gemini 4 Neon + 3.5 Flash-Lite"
    static let inputLimit = 16_000
    static let customServerOriginKey = "stethoscore.customServerOrigin"
    static let tierKey = "stethoscore.aiTier"

    static var selectedTier: StudyAITier {
        get { StudyAITier(rawValue: UserDefaults.standard.string(forKey: tierKey) ?? "") ?? .auto }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: tierKey) }
    }

    static func applyTierHeaders(_ request: inout URLRequest) {
        let tier = selectedTier
        if tier != .auto {
            request.setValue(tier.rawValue, forHTTPHeaderField: "X-Study-Tier")
        }
    }

    static func isSupportedModel(_ model: String, tier: String?) -> Bool {
        if model == generationModel || model == orchestratorModel { return true }
        guard tier == "free" else { return false }
        return !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    struct Request: Codable {
        let task: StudyTask
        let input: String
        let mode: StudyMode?
        let mcq: MCQGenerationOptions?
        let customInstructions: String?
        let cardFormat: CardGenerationFormat?
        let images: [Data]?
        let prioritizedCases: Bool?
        let examContext: ExamGenerationContext?
    }
    private struct Failure: Decodable { let error: String }

    static func validatedHTTPSOrigin(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        guard !trimmed.isEmpty, let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.path.isEmpty || components.path == "/" else { return nil }
        return components.url
    }

    @discardableResult
    static func setCustomServerOrigin(_ raw: String) throws -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: customServerOriginKey)
            return nil
        }
        guard let url = validatedHTTPSOrigin(trimmed) else {
            throw StudyServiceError(message: "Enter a valid HTTPS server origin (for example https://study.example.org).")
        }
        UserDefaults.standard.set(url.absoluteString.replacingOccurrences(of: "/+$", with: "", options: .regularExpression),
                                  forKey: customServerOriginKey)
        return url
    }

    static var resolvedBaseURL: URL? {
        #if DEBUG && targetEnvironment(simulator)
        if let testURL = ProcessInfo.processInfo.environment["STUDY_TEST_SERVER"],
           let url = URL(string: testURL), url.scheme == "http", url.host == "127.0.0.1" {
            return url
        }
        #endif
        if let custom = UserDefaults.standard.string(forKey: customServerOriginKey),
           let url = validatedHTTPSOrigin(custom) {
            return url
        }
        if let address = Bundle.main.object(forInfoDictionaryKey: "StudyAPIBaseURL") as? String,
           let url = validatedHTTPSOrigin(address) {
            return url
        }
        return nil
    }

    static func endpoint(_ path: String) throws -> URL {
        guard let url = resolvedBaseURL else {
            throw StudyServiceError(message: "The shared study server hasn’t been connected to this build yet. You can still practise your saved sets.")
        }
        return url.appendingPathComponent(path)
    }

    static func authorizedEndpoint(_ path: String, askForPermission: Bool = true) async throws -> URL {
        let url = try endpoint(path)
        if askForPermission { try await StudyAIPrivacy.authorize() }
        guard StudyAIPrivacy.allowed else {
            throw StudyServiceError(message: "Allow AI sharing in Settings → Privacy and AI to use this tool.")
        }
        return url
    }

    static func send(task: StudyTask, input: String, mode: StudyMode? = nil,
                     mcq: MCQGenerationOptions? = nil, customInstructions: String? = nil,
                     cardFormat: CardGenerationFormat? = nil, images: [Data] = []) async throws -> StudyReply {
        guard input.utf16.count <= inputLimit else {
            throw StudyServiceError(message: "Try a shorter excerpt. Each request can contain up to 16,000 characters.")
        }
        var request = URLRequest(url: try await authorizedEndpoint("v1/study"))
        request.httpMethod = "POST"
        request.timeoutInterval = mcq == nil && images.isEmpty ? 115 : 610
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyTierHeaders(&request)
        let payload = payload(task: task, input: input, mode: mode, mcq: mcq,
                              customInstructions: customInstructions, cardFormat: cardFormat, images: images)
        request.httpBody = try JSONEncoder().encode(payload)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw StudyServiceError(message: failure?.error ?? "The study server couldn’t complete this request. Try again shortly.")
        }
        return try validated(JSONDecoder().decode(StudyReply.self, from: data), for: payload)
    }

    static func payload(task: StudyTask, input: String, mode: StudyMode?, mcq: MCQGenerationOptions? = nil,
                        customInstructions: String? = nil, cardFormat: CardGenerationFormat? = nil, images: [Data] = []) -> Request {
        let examContext = task == .generate ? StudyExamSettings.selected().map { ExamGenerationContext($0, mode: mode) } : nil
        return Request(task: task, input: input, mode: mode, mcq: mcq, customInstructions: customInstructions,
                       cardFormat: cardFormat, images: images.isEmpty ? nil : images,
                       prioritizedCases: mode == .cases && task == .generate ? true : nil, examContext: examContext)
    }

    static func validated(_ reply: StudyReply, for request: Request) throws -> StudyReply {
        guard isSupportedModel(reply.model, tier: reply.tier) else {
            throw StudyServiceError(message: "The server didn’t confirm a supported study model.")
        }
        if request.task == .generate {
            guard reply.draft != nil else { throw StudyServiceError(message: "The server did not return a draft.") }
            if let examContext = request.examContext, reply.appliedExamContext != examContext.id {
                throw StudyServiceError(message: "The shared study server needs an update to use your selected exam.")
            }
            if request.mcq != nil, reply.appliedMCQOptions != true || reply.coverage == nil {
                throw StudyServiceError(message: "The shared study server needs an update to use these question settings.")
            }
            if request.customInstructions != nil, reply.appliedCustomInstructions != true {
                throw StudyServiceError(message: "The shared study server needs an update to use custom instructions.")
            }
            if let cardFormat = request.cardFormat, reply.appliedCardFormat != cardFormat.rawValue {
                throw StudyServiceError(message: "The shared study server needs an update to generate these cards.")
            }
            if request.mode == .cases, reply.appliedClinicalPriority != true {
                throw StudyServiceError(message: "The shared study server needs an update to generate prioritization cases.")
            }
        } else if reply.answer == nil {
            throw StudyServiceError(message: "The explanation was incomplete. Please try again.")
        }
        return reply
    }
    static func check(_ item: AccuracyItem) async throws -> VerificationReport {
        try await accuracyRequest("v1/accuracy", body: item)
    }

    static func checkBatch(_ items: [AccuracyItem], askForPermission: Bool = true) async throws -> [VerificationReport] {
        struct Batch: Encodable { let items: [AccuracyItem] }
        struct Reply: Decodable { let reports: [VerificationReport] }
        let reply: Reply = try await accuracyRequest("v1/accuracy/batch", body: Batch(items: items), askForPermission: askForPermission)
        guard reply.reports.count == items.count else {
            throw StudyServiceError(message: "The server returned an incomplete batch. Try again.")
        }
        return reply.reports
    }

    private static func accuracyRequest<Body: Encodable, Reply: Decodable>(_ path: String, body: Body, askForPermission: Bool = true) async throws -> Reply {
        var request = URLRequest(url: try await authorizedEndpoint(path, askForPermission: askForPermission))
        request.httpMethod = "POST"
        request.timeoutInterval = 50
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyTierHeaders(&request)
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw StudyServiceError(message: failure?.error ?? "The accuracy check couldn’t finish.")
        }
        return try JSONDecoder().decode(Reply.self, from: data)
    }

}
