import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct ClinicalStudyReply: Decodable {
    let model: String
    let tier: String?
    let reviewModel: String?
    let duels: [LookalikePair]?
    let scripts: [IllnessScript]?
    let lens: LensWorkedAnswer?
    let verification: [VerificationReport]?
    let heldCount: Int?
}

struct LensWorkedAnswer: Decodable {
    let answered: Bool
    let answer: String
    let correctIndex: Int
    let explanation: String
    let optionNotes: [String]
    let steps: [String]
    let keyPoints: [String]

    var rationale: String { [explanation, steps.joined(separator: "\n"), keyPoints.joined(separator: "\n")]
        .filter { !$0.isEmpty }.joined(separator: "\n\n") }

    func question(from capture: DetectedQuestion) -> Question? {
        let choices = capture.options.map(\.text)
        guard answered, choices.indices.contains(correctIndex) else { return nil }
        return Question(stem: capture.stem, options: choices, key: correctIndex, explanation: rationale)
    }
}

enum ClinicalStudyService {
    private struct Request: Encodable {
        let task: String
        let material: String
        let type: LensQuestionType?
        let options: [String]?
    }

    private struct Failure: Decodable { let error: String }

    static func generate(_ tool: ReasoningTool, material: String) async throws -> ClinicalStudyReply {
        try await send(Request(task: tool.rawValue, material: material, type: nil, options: nil))
    }

    static func answer(_ question: DetectedQuestion) async throws -> ClinicalStudyReply {
        try await send(Request(task: "lens", material: question.stem, type: question.type,
                               options: question.options.map(\.text)))
    }

    private static func send(_ input: Request) async throws -> ClinicalStudyReply {
        let limit = input.task == "lens" ? 7000 : StudyAssistant.inputLimit
        guard !input.material.trimmed.isEmpty, input.material.utf16.count <= limit else {
            throw StudyServiceError(message: "Use a shorter excerpt of study material.")
        }
        var request = URLRequest(url: try await StudyAssistant.authorizedEndpoint("v1/clinical-study"))
        request.httpMethod = "POST"
        request.timeoutInterval = 115
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        StudyAssistant.applyTierHeaders(&request)
        request.httpBody = try JSONEncoder().encode(input)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw StudyServiceError(message: failure?.error ?? "The study server couldn’t complete this request.")
        }
        let reply = try JSONDecoder().decode(ClinicalStudyReply.self, from: data)
        guard StudyAssistant.isSupportedModel(reply.model, tier: reply.tier) else {
            throw StudyServiceError(message: "The server didn’t confirm a supported study model.")
        }
        return reply
    }
}
