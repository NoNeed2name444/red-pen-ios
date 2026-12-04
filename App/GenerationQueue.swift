import Foundation
import Observation
import UIKit

struct GenerationSetup: Codable {
    let payload: StudyAssistant.Request
    var name = ""
    var subject = ""
    var filename: String?
    var document: StudySourceDocument?
    var documentBytes: Data?
    var folder: UUID?
    var sourceOwner: UUID?
    var presets: Set<String> = []
    var customText = ""
}

struct GenerationTicket: Codable, Identifiable {
    enum Phase: String, Codable {
        case uploading, queued, writing, checking, ready, failed, removing

        var label: String {
            switch self {
            case .uploading: "Sending material"
            case .queued: "Queued"
            case .writing: "Writing draft"
            case .checking: "Checking accuracy"
            case .ready: "Draft ready"
            case .failed: "Needs attention"
            case .removing: "Removing draft"
            }
        }
    }
    let id: UUID
    let token: String
    let created: Date
    let mode: StudyMode
    var title: String
    let endpoint: URL
    var phase: Phase
    var message: String?
    var accepted = false

    func request(_ method: String) -> URLRequest {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if method == "PUT" {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            StudyAssistant.applyTierHeaders(&request)
        }
        return request
    }
}

private struct JobEnvelope: Decodable {
    let state: String?
    let error: String?
    let result: StudyReply?
}

@MainActor @Observable
final class GenerationQueue {
    static let shared = GenerationQueue()
    static let sessionID = "app.stethoscore.generation.upload"
    private let root = URL.applicationSupportDirectory.appendingPathComponent("GenerationQueue", isDirectory: true)
    private(set) var tickets: [GenerationTicket] = []
    @ObservationIgnored private var observers: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var foregroundScenes = Set<UUID>()
    private var active: Bool { !foregroundScenes.isEmpty }
    @ObservationIgnored var backgroundCompletion: (() -> Void)?
    @ObservationIgnored private lazy var transfers: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        config.isDiscretionary = false
        config.sessionSendsLaunchEvents = true
        config.timeoutIntervalForResource = 86400
        return URLSession(configuration: config, delegate: GenerationTransferDelegate(), delegateQueue: .main)
    }()

    private init() {
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        tickets = files.compactMap { try? decode(GenerationTicket.self, at: $0.appendingPathComponent("ticket")) }
            .sorted { $0.created < $1.created }
    }

    private func file(_ id: UUID, _ name: String) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true).appendingPathComponent(name)
    }
    private func decode<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        try PropertyListDecoder().decode(type, from: Data(contentsOf: url))
    }
    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func ticket(_ id: UUID?) -> GenerationTicket? { tickets.first { $0.id == id } }
    var visible: [GenerationTicket] { tickets.filter { $0.phase != .removing } }
    func setup(_ id: UUID) throws -> GenerationSetup { try decode(GenerationSetup.self, at: file(id, "setup")) }

    func result(_ id: UUID, for payload: StudyAssistant.Request) throws -> StudyReply {
        let envelope = try JSONDecoder().decode(JobEnvelope.self, from: Data(contentsOf: file(id, "result")))
        guard let result = envelope.result else { throw StudyServiceError(message: "The draft is incomplete.") }
        return try StudyAssistant.validated(result, for: payload)
    }

    func enqueue(_ setup: GenerationSetup) async throws -> UUID {
        let id = UUID()
        let endpoint = try await StudyAssistant.authorizedEndpoint("v1/generation-jobs/" + id.uuidString.lowercased())
        guard let mode = setup.payload.mode else { throw StudyServiceError(message: "Choose a study mode.") }
        let title = [setup.name, setup.filename ?? "", String(setup.payload.input.prefix(52))]
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? mode.title
        let work = GenerationTicket(id: id, token: UUID().uuidString + UUID().uuidString, created: .now,
                                    mode: mode, title: title, endpoint: endpoint, phase: .uploading)
        let folder = file(id, "setup").deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var excluded = URLResourceValues()
            excluded.isExcludedFromBackup = true
            var directory = folder
            try directory.setResourceValues(excluded)
            try write(PropertyListEncoder().encode(setup), to: file(id, "setup"))
            try write(JSONEncoder().encode(setup.payload), to: file(id, "upload"))
            try write(PropertyListEncoder().encode(work), to: file(id, "ticket"))
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        tickets.append(work)
        upload(work)
        observe(id)
        return id
    }

    private func upload(_ work: GenerationTicket) {
        let task = transfers.uploadTask(with: work.request("PUT"), fromFile: file(work.id, "upload"))
        task.taskDescription = work.id.uuidString
        task.resume()
    }

    func reconnectTransfers() { _ = transfers }
    func foreground(_ scene: UUID, active value: Bool) {
        if value { foregroundScenes.insert(scene) } else { foregroundScenes.remove(scene) }
        if active {
            reconnectTransfers()
            for work in tickets { observe(work.id) }
        } else {
            for task in observers.values { task.cancel() }
            observers.removeAll()
        }
    }

    private func update(_ work: GenerationTicket) throws {
        guard let i = tickets.firstIndex(where: { $0.id == work.id }) else { return }
        try write(PropertyListEncoder().encode(work), to: file(work.id, "ticket"))
        tickets[i] = work
    }

    func transferEnded(_ id: UUID, status: Int?, error: String?, message: String?) {
        guard var work = ticket(id), work.phase == .uploading else { return }
        if let status, (200..<300).contains(status) {
            work.accepted = true
            work.phase = .queued
            work.message = nil
        } else if let status, (400..<500).contains(status), status != 429, status != 408 {
            work.phase = .failed
            work.message = message ?? "The shared server could not accept this draft (HTTP \(status))."
        } else {
            work.message = message ?? (error == nil ? "Waiting for the shared server. Your material is saved." : "Waiting for a connection. Your material is saved.")
        }
        try? update(work)
        observe(id)
    }

    private func observe(_ id: UUID) {
        guard active, observers[id] == nil, let work = ticket(id), ![.ready, .failed].contains(work.phase) else { return }
        observers[id] = Task {
            var delay = 1
            while !Task.isCancelled, let work = ticket(id), ![.ready, .failed].contains(work.phase) {
                do {
                    let waiting = try await reconcile(work)
                    delay = waiting ? min(delay * 2, 30) : 2
                } catch {
                    guard !Task.isCancelled else { return }
                    let message = "Reconnecting. You can keep studying."
                    if var current = ticket(id), current.message != message, current.phase != .removing {
                        current.message = message
                        try? update(current)
                    }
                    delay = min(delay * 2, 30)
                }
                try? await Task.sleep(for: .seconds(delay))
            }
            if !Task.isCancelled { observers[id] = nil }
        }
    }

    private func reconcile(_ previous: GenerationTicket) async throws -> Bool {
        let removing = previous.phase == .removing
        let (data, raw) = try await URLSession.shared.data(for: previous.request(removing ? "DELETE" : "GET"))
        try Task.checkCancellation()
        guard let http = raw as? HTTPURLResponse, var work = ticket(previous.id),
              (work.phase == .removing) == removing else { return false }
        if removing {
            if [200, 404, 410].contains(http.statusCode) {
                try removeLocal(work.id)
                return false
            }
            return true
        }
        if [.ready, .failed].contains(work.phase) { return false }
        if http.statusCode == 404 && !work.accepted {
            guard StudyAIPrivacy.allowed else { return true }
            let uploads = await transfers.allTasks
            guard !Task.isCancelled, ticket(work.id)?.phase == .uploading else { return false }
            if StudyAIPrivacy.allowed, !uploads.contains(where: { $0.taskDescription == work.id.uuidString }) { upload(work) }
            return true
        }
        if [404, 410].contains(http.statusCode) {
            work.phase = .failed
            work.message = "This draft is no longer on the server. Your source is saved for another attempt."
        } else if [401, 403].contains(http.statusCode) {
            work.phase = .failed
            work.message = "The server could not open this draft. Your source is available to retry."
        } else if http.statusCode == 200 {
            guard let response = try? JSONDecoder().decode(JobEnvelope.self, from: data) else {
                work.phase = .failed
                work.message = "The server returned an unreadable draft. Your source is saved."
                try update(work)
                return false
            }
            guard let value = response.state, let phase = GenerationTicket.Phase(rawValue: value) else { return true }
            work.accepted = true
            if phase == .ready { try write(data, to: file(work.id, "result")) }
            if work.phase == phase && work.message == response.error { return false }
            work.phase = phase
            work.message = response.error
        } else { return true }
        try update(work)
        return false
    }

    func discard(_ id: UUID) throws {
        guard var work = ticket(id) else { return }
        work.phase = .removing
        work.title = "Removing draft"
        work.message = nil
        try update(work)
        for name in ["setup", "upload", "result"] {
            let url = file(id, name)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
        Task {
            let tasks = await transfers.allTasks
            for task in tasks where task.taskDescription == id.uuidString { task.cancel() }
            observe(id)
        }
    }

    private func removeLocal(_ id: UUID) throws {
        try FileManager.default.removeItem(at: file(id, "ticket").deletingLastPathComponent())
        tickets.removeAll { $0.id == id }
    }

    func pausePendingUploads() {
        let pending = Set(tickets.filter { !$0.accepted }.map { $0.id.uuidString })
        guard !pending.isEmpty else { return }
        Task {
            let tasks = await transfers.allTasks
            guard !StudyAIPrivacy.allowed else { return }
            for task in tasks where task.taskDescription.map(pending.contains) == true {
                task.cancel()
            }
        }
    }

    func eraseDevice() throws {
        for work in tickets { try discard(work.id) }
    }
}

private final class GenerationTransferDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    // The session dispatches every delegate callback on its serial main queue.
    private var replies: [Int: Data] = [:]
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if (replies[dataTask.taskIdentifier]?.count ?? 0) < 4096 {
            replies[dataTask.taskIdentifier, default: Data()].append(data.prefix(4096))
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let data = replies.removeValue(forKey: task.taskIdentifier)
        guard let name = task.taskDescription, let id = UUID(uuidString: name) else { return }
        let message = data.flatMap { try? JSONDecoder().decode(JobEnvelope.self, from: $0).error }
        let status = (task.response as? HTTPURLResponse)?.statusCode
        MainActor.assumeIsolated { GenerationQueue.shared.transferEnded(id, status: status, error: error?.localizedDescription, message: message) }
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            let queue = GenerationQueue.shared
            queue.backgroundCompletion?()
            queue.backgroundCompletion = nil
        }
    }
}
