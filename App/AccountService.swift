import CryptoKit
import Foundation
import MetricKit
import Observation
import Security
import StoreKit
import SwiftData

private struct AccountServiceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum AccountAPI {
    struct Profile: Codable, Equatable {
        let email: String
        var displayName: String? = nil
        var studyStage: String? = nil
    }

    struct Configuration: Decodable {
        let signInWithApple: Bool
        let passwordAuth: Bool
        let pairing: Bool
        let support: Bool

        private enum CodingKeys: String, CodingKey {
            case signInWithApple, passwordAuth, pairing, support
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            signInWithApple = try c.decode(Bool.self, forKey: .signInWithApple)
            passwordAuth = try c.decodeIfPresent(Bool.self, forKey: .passwordAuth) ?? false
            pairing = try c.decode(Bool.self, forKey: .pairing)
            support = try c.decode(Bool.self, forKey: .support)
        }
    }

    struct Challenge: Decodable { let id: String; let nonce: String }

    struct Credential: Codable, Equatable {
        let token: String
        let accountId: String
        let expires: Double
        var profile: Profile? = nil
        var localOnly: Bool? = nil

        var expired: Bool { Date().timeIntervalSince1970 * 1000 >= expires }
        var isLocalOnly: Bool { localOnly == true }
    }

    struct Pairing: Decodable {
        let code: String
        let expires: Double

        var expiration: Date { Date(timeIntervalSince1970: expires / 1000) }
        var displayCode: String {
            code.enumerated().reduce(into: "") { result, item in
                if item.offset > 0 && item.offset.isMultiple(of: 4) { result.append("-") }
                result.append(item.element)
            }
        }
    }

    struct CloudLibrary: Decodable { let revision: Int; let payload: Data? }

    struct Diagnostics: Encodable {
        let appVersion: String
        let systemVersion: String
        let crashCount: Int
        let hangCount: Int
    }

    enum ReportCategory: String, CaseIterable, Identifiable, Encodable {
        case question, app, feedback
        var id: Self { self }
        var title: String {
            switch self {
            case .question: "Question issue"
            case .app: "App problem"
            case .feedback: "Feedback"
            }
        }
    }

    private struct Empty: Codable {}
    private struct Failure: Decodable { let error: String }
    private struct Revision: Decodable { let revision: Int }
    private struct AccountSummary: Decodable { let accountId: String; let profile: Profile? }

    struct ResponseError: LocalizedError {
        let status: Int
        let message: String
        var errorDescription: String? { message }
    }

    static var base: URL? { StudyAssistant.resolvedBaseURL }

    static func configuration() async throws -> Configuration {
        try await request("v1/account/config", "GET", body: nil as Empty?)
    }

    static func register(email: String, password: String, displayName: String, studyStage: String) async throws -> Credential {
        struct Body: Encodable { let email: String; let password: String; let displayName: String; let studyStage: String }
        if base == nil {
            return try LocalStudentVault.register(email: email, password: password, displayName: displayName, studyStage: studyStage)
        }
        return try await request("v1/account/register", "POST",
                                 body: Body(email: email, password: password, displayName: displayName, studyStage: studyStage))
    }

    static func login(email: String, password: String) async throws -> Credential {
        struct Body: Encodable { let email: String; let password: String }
        if base == nil {
            return try LocalStudentVault.login(email: email, password: password)
        }
        return try await request("v1/account/login", "POST", body: Body(email: email, password: password))
    }

    static func challenge() async throws -> Challenge {
        try await request("v1/account/apple/challenge", "POST", body: Empty())
    }

    static func signIn(challenge: String, identity: String, code: String) async throws -> Credential {
        struct Body: Encodable { let challengeId: String; let identityToken: String; let authorizationCode: String }
        return try await request("v1/account/apple", "POST", body: Body(challengeId: challenge, identityToken: identity, authorizationCode: code))
    }

    @discardableResult
    static func validate(_ credential: Credential) async throws -> Profile? {
        if credential.isLocalOnly { return credential.profile }
        let summary: AccountSummary = try await request("v1/account", "GET", body: nil as Empty?, credential: credential)
        return summary.profile
    }

    static func signOut(_ credential: Credential) async throws {
        if credential.isLocalOnly { return }
        let _: Empty = try await request("v1/account/session/end", "POST", body: Empty(), credential: credential)
    }

    static func delete(_ credential: Credential) async throws {
        if credential.isLocalOnly {
            try LocalStudentVault.delete(email: credential.profile?.email)
            return
        }
        let _: Empty = try await request("v1/account", "DELETE", body: nil as Empty?, credential: credential)
    }

    static func pairingCode(_ credential: Credential) async throws -> Pairing {
        try await request("v1/account/pair", "POST", body: Empty(), credential: credential)
    }

    static func redeem(_ code: String) async throws -> Credential {
        struct Body: Encodable { let code: String }
        return try await request("v1/account/pair/redeem", "POST", body: Body(code: code))
    }

    static func download(_ credential: Credential) async throws -> CloudLibrary {
        try await request("v1/account/library", "GET", body: nil as Empty?, credential: credential)
    }

    static func upload(_ payload: Data, revision: Int, credential: Credential) async throws -> Int {
        struct Body: Encodable { let revision: Int; let payload: Data }
        let reply: Revision = try await request("v1/account/library", "PUT", body: Body(revision: revision, payload: payload),
                                                credential: credential)
        return reply.revision
    }

    static func report(category: ReportCategory, message: String, diagnostics: Diagnostics?) async throws -> String {
        struct Body: Encodable { let category: ReportCategory; let message: String; let diagnostics: Diagnostics? }
        struct Ticket: Decodable { let ticketId: String }
        let saved = try? AccountCredentials.load()
        let activeCredential = saved?.isLocalOnly == true ? nil : saved
        let ticket: Ticket = try await request("v1/support", "POST", body: Body(category: category, message: message, diagnostics: diagnostics),
                                              credential: activeCredential)
        return ticket.ticketId
    }

    private static func request<Body: Encodable, Reply: Decodable>(_ path: String, _ method: String,
                  body: Body?, credential: Credential? = nil) async throws -> Reply {
        guard let base else { throw AccountServiceError(message: "Account service isn’t connected to this build.") }
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = method
        request.timeoutInterval = 45
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let body {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            request.httpBody = try encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let credential, !credential.isLocalOnly {
            request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 500
        guard status == 200 else {
            let error = try? JSONDecoder().decode(Failure.self, from: data)
            throw ResponseError(status: status, message: error?.error ?? "The account service couldn’t finish.")
        }
        return try JSONDecoder().decode(Reply.self, from: data)
    }
}

private enum LocalStudentVault {
    struct StoredRecord: Codable {
        let accountId: String
        let salt: Data
        let verifier: Data
        let profile: AccountAPI.Profile
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "app.stethoscore.rebuild",
         kSecAttrAccount as String: "study-local-vault"]
    }

    private static func loadMap() -> [String: StoredRecord] {
        var req = query
        req[kSecReturnData as String] = true
        req[kSecMatchLimit as String] = kSecMatchLimitOne
        var raw: CFTypeRef?
        guard SecItemCopyMatching(req as CFDictionary, &raw) == errSecSuccess,
              let data = raw as? Data,
              let decoded = try? JSONDecoder().decode([String: StoredRecord].self, from: data) else { return [:] }
        return decoded
    }

    private static func saveMap(_ map: [String: StoredRecord]) throws {
        let data = try JSONEncoder().encode(map)
        let attrs: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var item = query.merging(attrs) { current, _ in current }
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw AccountServiceError(message: "Couldn’t save your profile to Keychain.")
        }
    }

    private static func deriveVerifier(password: String, salt: Data) -> Data {
        var digest = Data(password.precomposedStringWithCompatibilityMapping.utf8)
        let key = SymmetricKey(data: salt)
        for _ in 0..<4_096 {
            let mac = HMAC<SHA256>.authenticationCode(for: digest, using: key)
            digest = Data(mac)
        }
        return digest
    }

    private static func validEmail(_ raw: String) throws -> String {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard email.count <= 254, parts.count == 2, !parts[0].isEmpty,
              parts[1].contains("."), !parts[1].hasPrefix("."), !parts[1].hasSuffix(".") else {
            throw AccountServiceError(message: "Enter a valid email address.")
        }
        return email
    }

    static func register(email rawEmail: String, password: String, displayName: String, studyStage: String) throws -> AccountAPI.Credential {
        let email = try validEmail(rawEmail)
        guard (8...128).contains(password.count) else {
            throw AccountServiceError(message: "Use a password between 8 and 128 characters.")
        }
        var map = loadMap()
        if map[email] != nil {
            throw AccountServiceError(message: "An account with this email already exists on this device. Sign in instead.")
        }
        var saltBytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, saltBytes.count, &saltBytes)
        let salt = Data(saltBytes)
        let verifier = deriveVerifier(password: password, salt: salt)
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanStage = studyStage.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = AccountAPI.Profile(email: email,
                                         displayName: cleanName.isEmpty ? nil : String(cleanName.prefix(80)),
                                         studyStage: cleanStage.isEmpty ? nil : String(cleanStage.prefix(40)))
        let accountId = SHA256.hash(data: Data(("local:" + email).utf8)).map { String(format: "%02x", $0) }.joined()
        map[email] = StoredRecord(accountId: accountId, salt: salt, verifier: verifier, profile: profile)
        try saveMap(map)
        return issueLocalSession(accountId: accountId, profile: profile)
    }

    static func login(email rawEmail: String, password: String) throws -> AccountAPI.Credential {
        let email = try validEmail(rawEmail)
        guard (8...128).contains(password.count) else {
            throw AccountServiceError(message: "Incorrect email or password.")
        }
        let map = loadMap()
        guard let record = map[email] else {
            _ = deriveVerifier(password: password, salt: Data(repeating: 0x5A, count: 16))
            throw AccountServiceError(message: "Incorrect email or password.")
        }
        let candidate = deriveVerifier(password: password, salt: record.salt)
        guard candidate == record.verifier else {
            throw AccountServiceError(message: "Incorrect email or password.")
        }
        return issueLocalSession(accountId: record.accountId, profile: record.profile)
    }

    static func delete(email: String?) throws {
        guard let email else { return }
        var map = loadMap()
        map.removeValue(forKey: email.lowercased())
        try saveMap(map)
    }

    private static func issueLocalSession(accountId: String, profile: AccountAPI.Profile) -> AccountAPI.Credential {
        var tokenBytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, tokenBytes.count, &tokenBytes)
        let token = Data(tokenBytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let expires = (Date().timeIntervalSince1970 + 180 * 24 * 3600) * 1000
        return AccountAPI.Credential(token: token, accountId: accountId, expires: expires, profile: profile, localOnly: true)
    }
}

enum AccountCredentials {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "app.stethoscore.rebuild",
         kSecAttrAccount as String: "study-account"]
    }

    static func load() throws -> AccountAPI.Credential? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var raw: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &raw)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = raw as? Data else {
            throw AccountServiceError(message: "Couldn’t read the account from Keychain.")
        }
        let credential = try JSONDecoder().decode(AccountAPI.Credential.self, from: data)
        return credential.expired ? nil : credential
    }

    static func save(_ credential: AccountAPI.Credential) throws {
        let data = try JSONEncoder().encode(credential)
        let attributes: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query.merging(attributes) { current, _ in current }
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw AccountServiceError(message: "Couldn’t save the account to Keychain.") }
    }

    static func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AccountServiceError(message: "Couldn’t clear the account from Keychain.")
        }
    }
}

@MainActor
enum AccountSync {
    struct Conflict {
        let revision: Int
        let remote: LibraryBackup
        let localDigest: String
    }
    enum Resolution: Equatable { case merge, upload, download }
    enum Result { case complete(Date), conflict(Conflict) }
    private struct Stamp: Codable {
        let owner: String
        let revision: Int
        let localDigest: String
        let date: Date
    }

    private static let ownershipKey = "stethoscore.sync-owner"
    private static let syncStampKey = "stethoscore.sync-stamp"

    static var libraryOwner: String? { UserDefaults.standard.string(forKey: ownershipKey) }

    static func lastSync(for account: String) -> Date? {
        guard let stamp, stamp.owner == account else { return nil }
        return stamp.date
    }

    private static var stamp: Stamp? {
        guard let data = UserDefaults.standard.data(forKey: syncStampKey) else { return nil }
        return try? JSONDecoder().decode(Stamp.self, from: data)
    }

    static func synchronize(_ credential: AccountAPI.Credential, context: ModelContext, history: StudyHistory) async throws -> Result {
        try checkOwner(credential)
        let cloud = try await AccountAPI.download(credential)
        let local = try LibraryBackup.capture(in: context, activity: history.snapshot)
        let payload = try encode(local)
        let digest = try fingerprint(payload)
        let prior = stamp?.owner == credential.accountId ? stamp : nil
        let revision: Int
        if let prior, prior.localDigest == digest && prior.revision == cloud.revision {
            revision = prior.revision
        } else if cloud.payload == nil || prior?.revision == cloud.revision {
            UserDefaults.standard.set(credential.accountId, forKey: ownershipKey)
            revision = try await AccountAPI.upload(payload, revision: cloud.revision, credential: credential)
        } else if let remote = try backup(cloud) {
            let emptyDigest = try fingerprint(encode(.empty))
            let initialEmpty = prior == nil && digest == emptyDigest
            if prior?.localDigest == digest || initialEmpty {
                try remote.replace(into: context, history: history)
                let refreshed = try LibraryBackup.capture(in: context, activity: history.snapshot)
                return .complete(try remember(credential, revision: cloud.revision, localDigest: fingerprint(encode(refreshed))))
            }
            return .conflict(Conflict(revision: cloud.revision, remote: remote, localDigest: digest))
        } else {
            throw AccountServiceError(message: "The synced library couldn’t be read.")
        }
        return .complete(try remember(credential, revision: revision, localDigest: digest))
    }

    static func resolve(_ conflict: Conflict, using resolution: Resolution, credential: AccountAPI.Credential,
                        context: ModelContext, history: StudyHistory) async throws -> Date {
        try checkOwner(credential)
        let latest = try await AccountAPI.download(credential)
        let local = try LibraryBackup.capture(in: context, activity: history.snapshot)
        guard latest.revision == conflict.revision, try fingerprint(encode(local)) == conflict.localDigest else {
            throw AccountServiceError(message: "The library changed. Run sync again to review the latest copy.")
        }
        UserDefaults.standard.set(credential.accountId, forKey: ownershipKey)
        switch resolution {
        case .merge: try conflict.remote.merge(into: context, history: history)
        case .download: try conflict.remote.replace(into: context, history: history)
        case .upload: break
        }
        let result = try LibraryBackup.capture(in: context, activity: history.snapshot)
        let payload = try encode(result)
        let revision: Int
        if resolution == .download { revision = latest.revision }
        else { revision = try await AccountAPI.upload(payload, revision: latest.revision, credential: credential) }
        return try remember(credential, revision: revision, localDigest: fingerprint(payload))
    }

    static func eraseDeviceLibrary(in context: ModelContext, history: StudyHistory) throws {
        try GenerationQueue.shared.eraseDevice()
        try LibraryBackup.empty.replace(into: context, history: history)
        for url in [RecordedLecture.directory, StudySourceFiles.directory, VoiceLocalFiles.history, ExamSittingStore().directory]
        where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        UserDefaults.standard.removeObject(forKey: ownershipKey)
        UserDefaults.standard.removeObject(forKey: syncStampKey)
    }

    private static func checkOwner(_ credential: AccountAPI.Credential) throws {
        if let libraryOwner, libraryOwner != credential.accountId {
            throw AccountServiceError(message: "This library is linked to another account. Export a backup or clear this device before linking a different account.")
        }
    }

    private static func backup(_ cloud: AccountAPI.CloudLibrary) throws -> LibraryBackup? {
        try cloud.payload.map { try JSONDecoder().decode(LibraryBackup.self, from: $0).validated() }
    }

    private static func remember(_ credential: AccountAPI.Credential, revision: Int, localDigest: String) throws -> Date {
        let date = Date.now
        let stamp = Stamp(owner: credential.accountId, revision: revision, localDigest: localDigest, date: date)
        UserDefaults.standard.set(credential.accountId, forKey: ownershipKey)
        UserDefaults.standard.set(try JSONEncoder().encode(stamp), forKey: syncStampKey)
        return date
    }

    private static func encode(_ backup: LibraryBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(backup)
    }

    private static func fingerprint(_ data: Data) throws -> String {
        // Export time and unordered UUID-keyed fields have no effect on library identity.
        guard var archive = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AccountServiceError(message: "Couldn’t read the local library.")
        }
        archive.removeValue(forKey: "created")
        if var activity = archive["activity"] as? [String: Any] {
            for field in ["reviews", "positions", "stations", "patients", "quizzes", "rules"] {
                guard let values = activity[field] as? [Any], values.count.isMultiple(of: 2) else { continue }
                let pairs = stride(from: 0, to: values.count, by: 2).map { [values[$0], values[$0 + 1]] }
                activity[field] = pairs.sorted { ($0[0] as? String ?? "") < ($1[0] as? String ?? "") }
            }
            if let flags = activity["flags"] as? [String] { activity["flags"] = flags.sorted() }
            if var patients = activity["patients"] as? [[Any]] {
                for index in patients.indices {
                    guard var attempt = patients[index][1] as? [String: Any],
                          let findings = attempt["findings"] as? [String] else { continue }
                    attempt["findings"] = findings.sorted()
                    patients[index][1] = attempt
                }
                activity["patients"] = patients
            }
            archive["activity"] = activity
        }
        let canonical = try JSONSerialization.data(withJSONObject: archive, options: [.sortedKeys])
        return SHA256.hash(data: canonical).map { String(format: "%02x", $0) }.joined()
    }
}

enum StudySubscriptions {
    static var productIDs: [String] {
        let raw = Bundle.main.object(forInfoDictionaryKey: "StudySubscriptionProductIDs") as? String ?? ""
        return raw.components(separatedBy: ",").map { $0.trimmed }.filter { !$0.isEmpty && !$0.hasPrefix("$(") }
    }

    static func entitlement() async -> Bool {
        let ids = productIDs
        guard !ids.isEmpty else { return false }
        for await result in Transaction.currentEntitlements {
            if case .verified(let product) = result, product.productType == .autoRenewable,
               ids.contains(product.productID), product.revocationDate == nil { return true }
        }
        return false
    }
}

final class SupportDiagnostics: NSObject, MXMetricManagerSubscriber {
    static let shared = SupportDiagnostics()
    private let optInKey = "stethoscore.diagnostics-opt-in"
    private let crashesKey = "stethoscore.diagnostic-crashes"
    private let hangsKey = "stethoscore.diagnostic-hangs"
    private let defaults = UserDefaults.standard
    private var registered = false

    @MainActor var enabled: Bool { defaults.bool(forKey: optInKey) }

    @MainActor func activate() {
        if enabled && !registered {
            MXMetricManager.shared.add(self)
            registered = true
        } else if !enabled && registered {
            MXMetricManager.shared.remove(self)
            registered = false
        }
    }

    @MainActor func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: optInKey)
        if !enabled {
            defaults.removeObject(forKey: crashesKey)
            defaults.removeObject(forKey: hangsKey)
        }
        activate()
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        guard defaults.bool(forKey: optInKey) else { return }
        defaults.set(min(10_000, payloads.reduce(0) { $0 + ($1.crashDiagnostics?.count ?? 0) }), forKey: crashesKey)
        defaults.set(min(10_000, payloads.reduce(0) { $0 + ($1.hangDiagnostics?.count ?? 0) }), forKey: hangsKey)
    }

    @MainActor func summary() -> AccountAPI.Diagnostics {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return .init(appVersion: version, systemVersion: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)",
                     crashCount: defaults.integer(forKey: crashesKey), hangCount: defaults.integer(forKey: hangsKey))
    }
}
