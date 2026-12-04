import AuthenticationServices
import StoreKit
import SwiftData
import SwiftUI
import UIKit

enum StudyAuthTab: String, CaseIterable, Identifiable {
    case signUp = "Sign up"
    case signIn = "Sign in"
    case pair = "Pair code"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .signUp: "person.crop.circle.badge.plus"
        case .signIn: "person.crop.circle.badge.checkmark"
        case .pair: "link"
        }
    }
}

struct StudyAuthStudio: View {
    var embeddedInOnboarding = false
    var onAuthenticated: ((AccountAPI.Credential) -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(StudyHistory.self) private var history
    @Environment(\.studyTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var authTabNamespace
    @FocusState private var focus: Field?

    private enum Field { case displayName, email, password }

    @State private var activeTab: StudyAuthTab = .signUp
    @State private var movingBack = false
    @State private var credential: AccountAPI.Credential?
    @State private var configuration: AccountAPI.Configuration?
    @State private var challenge: AccountAPI.Challenge?
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var studyStage = "Clinical clerkship"
    @State private var deviceCode = ""
    @State private var showServerSheet = false
    @State private var serverInput = UserDefaults.standard.string(forKey: StudyAssistant.customServerOriginKey) ?? ""
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?

    private let stages = ["Pre-clinical", "Clinical clerkship", "Board prep", "Resident"]

    private var passwordScore: Int {
        var score = 0
        if password.count >= 8 { score += 1 }
        if password.count >= 12 { score += 1 }
        if password.range(of: "[A-Z]", options: .regularExpression) != nil &&
           password.range(of: "[a-z]", options: .regularExpression) != nil { score += 1 }
        if password.range(of: "[0-9\\W]", options: .regularExpression) != nil { score += 1 }
        return score
    }

    private var passwordLabel: String {
        switch passwordScore {
        case 0: "8+ characters"
        case 1: "Fair strength"
        case 2: "Good strength"
        case 3: "Strong"
        default: "Very strong"
        }
    }

    private var normalizedCode: String {
        deviceCode.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.uppercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let credential {
                signedInBadge(credential)
            } else {
                segmentedTabPicker
                ZStack(alignment: .topLeading) {
                    Group {
                        switch activeTab {
                        case .signUp: signUpForm
                        case .signIn: signInForm
                        case .pair: pairForm
                        }
                    }
                    .id(activeTab)
                    .transition(StudyMotion.page(backwards: movingBack, reduceMotion: reduceMotion))
                }
                .clipped()

                if let error {
                    accountMessage(error, icon: "exclamationmark.circle")
                } else if let notice {
                    accountMessage(notice, icon: "checkmark.circle.fill")
                }
                appleAndServerFooter
            }
        }
        .sheet(isPresented: $showServerSheet) { serverSettings }
        .task { await refreshState() }
    }

    private func accountMessage(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.footnote)
            .foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background { StudySurface(depth: .recessed, radius: StudyCornerRadius.field) }
    }

    private func signedInBadge(_ active: AccountAPI.Credential) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                StudySymbol(name: "checkmark.seal.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(active.profile?.displayName ?? active.profile?.email ?? "Signed in")
                        .font(.headline)
                    Text([active.profile?.studyStage, active.isLocalOnly ? "Encrypted on this device" : "Cloud sync ready"]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(StudyPalette.secondaryInk)
                }
                Spacer(minLength: 4)
            }
            if embeddedInOnboarding {
                Button("Sign out or switch account", systemImage: "arrow.left.arrow.right") {
                    try? AccountCredentials.clear()
                    withAnimation(reduceMotion ? nil : StudyMotion.selection) { credential = nil }
                }
                .buttonStyle(StudyButtonStyle(compact: true))
            }
        }
        .studyPanel(depth: .recessed)
    }

    private var segmentedTabPicker: some View {
        HStack(spacing: 6) {
            ForEach(StudyAuthTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    guard !isSelected else { return }
                    error = nil
                    notice = nil
                    focus = nil
                    let tabs = StudyAuthTab.allCases
                    movingBack = (tabs.firstIndex(of: tab) ?? 0) < (tabs.firstIndex(of: activeTab) ?? 0)
                    withAnimation(reduceMotion ? nil : StudyMotion.navigation) { activeTab = tab }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol).font(.caption.weight(.semibold))
                        Text(tab.rawValue).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? theme.ink : StudyPalette.secondaryInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 6)
                    .background {
                        if isSelected {
                            StudySurface(depth: .raised, radius: 14, fill: theme.surface,
                                         outline: theme.rim.opacity(0.82), strongOutline: true)
                                .matchedGeometryEffect(id: "auth.mode.pill", in: authTabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("account.tab.\(tab.rawValue.lowercased().replacingOccurrences(of: " ", with: ""))")
            }
        }
        .padding(5)
        .background { StudySurface(depth: .recessed, radius: 18, fill: theme.canvas, outline: theme.rim.opacity(0.36)) }
    }

    private var signUpForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Name (optional)", text: $displayName)
                .textContentType(.name)
                .recessedStudyField()
                .focused($focus, equals: .displayName)
                .submitLabel(.next)
                .onSubmit { focus = .email }
                .accessibilityIdentifier("account.displayName")

            emailAndPasswordFields(newPassword: true)

            if !password.isEmpty {
                HStack(spacing: 9) {
                    HStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { index in
                            Capsule()
                                .fill(index < passwordScore ? theme.ink : theme.rim.opacity(0.24))
                                .frame(width: 14, height: 4)
                        }
                    }
                    .accessibilityHidden(true)
                    Text(passwordLabel).font(.caption).foregroundStyle(StudyPalette.secondaryInk)
                }
                .padding(.horizontal, 4)
                .animation(reduceMotion ? nil : StudyMotion.selection, value: passwordScore)
            }

            Picker("Study stage", selection: $studyStage) {
                ForEach(stages, id: \.self) { stage in Text(stage).tag(stage) }
            }
            .pickerStyle(.menu)
            .tint(theme.ink)
            .frame(minHeight: 44, alignment: .leading)
            .accessibilityIdentifier("account.studyStage")

            Button(busy ? "Creating account…" : "Create study account", systemImage: "person.crop.circle.badge.plus") {
                submitCredentials(registering: true)
            }
            .buttonStyle(StudyButtonStyle(prominent: true))
            .disabled(!canSubmit)
            .accessibilityIdentifier("account.register")
        }
    }

    private var signInForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            emailAndPasswordFields(newPassword: false)

            Button(busy ? "Signing in…" : "Sign in", systemImage: "arrow.right.circle") {
                submitCredentials(registering: false)
            }
            .buttonStyle(StudyButtonStyle(prominent: true))
            .disabled(!canSubmit)
            .accessibilityIdentifier("account.login")
        }
    }

    private var canSubmit: Bool {
        !busy && !email.trimmed.isEmpty && password.count >= 8
    }

    @ViewBuilder
    private func emailAndPasswordFields(newPassword: Bool) -> some View {
        TextField("Email", text: $email)
            .keyboardType(.emailAddress)
            .textContentType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .recessedStudyField()
            .focused($focus, equals: .email)
            .submitLabel(.next)
            .onSubmit { focus = .password }
            .accessibilityIdentifier("account.email")

        HStack(spacing: 8) {
            Group {
                if showPassword {
                    TextField("Password (8+ characters)", text: $password)
                } else {
                    SecureField("Password (8+ characters)", text: $password)
                }
            }
            .textContentType(newPassword ? .newPassword : .password)
            .focused($focus, equals: .password)
            .submitLabel(.go)
            .onSubmit { submitCredentials(registering: newPassword) }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Button {
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.ink)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPassword ? "Hide password" : "Show password")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .background { StudySurface(depth: .recessed, radius: StudyCornerRadius.field) }
        .accessibilityIdentifier("account.password")
    }

    private var pairForm: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Get a 12-character code from Settings › Account on a signed-in device.")
                .font(.footnote)
                .foregroundStyle(StudyPalette.secondaryInk)
            TextField("Code from another device", text: $deviceCode)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .recessedStudyField()
                .accessibilityIdentifier("account.pairCode")
            Button("Join with code", systemImage: "link") {
                redeemCode()
            }
            .buttonStyle(StudyButtonStyle(prominent: true))
            .disabled(busy || normalizedCode.count != 12)
        }
    }

    @ViewBuilder
    private var appleAndServerFooter: some View {
        if configuration?.signInWithApple == true, let challenge {
            SignInWithAppleButton(.continue, onRequest: { request in
                request.nonce = challenge.nonce
            }, onCompletion: { result in
                completeAppleSignIn(result, challenge: challenge)
            })
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .disabled(busy)
            .accessibilityIdentifier("account.signIn")
        }

        Button {
            focus = nil
            error = nil
            showServerSheet = true
        } label: {
            Label(AccountAPI.base == nil ? "Sync server settings" : "Manage sync server", systemImage: "icloud.and.arrow.up")
                .font(.footnote.weight(.medium))
                .foregroundStyle(theme.ink)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("account.syncServer")
    }

    private var serverSettings: some View {
        NavigationStack {
            StudyPage(title: "Sync server") {
                Text(AccountAPI.base == nil ? "Your account stays on this device until you connect a sync server." : "The app uses this server to sync your library.")
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.secondaryInk)
                TextField("https://your-stethoscore-server.org", text: $serverInput)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .recessedStudyField()
                    .accessibilityIdentifier("account.serverOrigin")
                if let error { accountMessage(error, icon: "exclamationmark.circle") }
                Button("Save server", systemImage: "checkmark.shield", action: saveServerOrigin)
                    .buttonStyle(StudyButtonStyle(prominent: true))
                if !serverInput.trimmed.isEmpty {
                    Button("Use local mode") {
                        serverInput = ""
                        saveServerOrigin()
                    }
                    .buttonStyle(StudyButtonStyle(compact: true))
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        error = nil
                        serverInput = UserDefaults.standard.string(forKey: StudyAssistant.customServerOriginKey) ?? ""
                        showServerSheet = false
                    }
                }
            }
        }
        .studyTheme(theme)
    }

    private func saveServerOrigin() {
        do {
            try StudyAssistant.setCustomServerOrigin(serverInput)
            notice = AccountAPI.base == nil ? "Using encrypted local account storage." : "Sync server connected."
            error = nil
            showServerSheet = false
            Task { await refreshState() }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func refreshState() async {
        credential = try? AccountCredentials.load()
        guard credential == nil, AccountAPI.base != nil else { return }
        do {
            let server = try await AccountAPI.configuration()
            configuration = server
            challenge = server.signInWithApple ? try await AccountAPI.challenge() : nil
        } catch {
            configuration = nil
        }
    }

    private func submitCredentials(registering: Bool) {
        guard canSubmit else { return }
        focus = nil
        busy = true
        error = nil
        notice = nil
        let trimmedEmail = email.trimmed
        let currentPassword = password
        let name = displayName.trimmed
        let stage = studyStage
        Task {
            defer { busy = false }
            do {
                let authenticated = registering
                    ? try await AccountAPI.register(email: trimmedEmail, password: currentPassword, displayName: name, studyStage: stage)
                    : try await AccountAPI.login(email: trimmedEmail, password: currentPassword)
                try finishAuthentication(authenticated)
                password = ""
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func redeemCode() {
        guard !busy else { return }
        busy = true
        error = nil
        notice = nil
        let code = normalizedCode
        Task {
            defer { busy = false }
            do {
                let authenticated = try await AccountAPI.redeem(code)
                try finishAuthentication(authenticated)
                deviceCode = ""
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func completeAppleSignIn(_ result: Result<ASAuthorization, Error>, challenge: AccountAPI.Challenge) {
        switch result {
        case .failure(let failure):
            if (failure as? ASAuthorizationError)?.code != .canceled { error = failure.localizedDescription }
        case .success(let authorization):
            guard let appleCred = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let identity = appleCred.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
                  let code = appleCred.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
                error = "Apple didn’t provide a complete sign-in. Try again."
                return
            }
            busy = true
            error = nil
            Task {
                defer { busy = false }
                self.challenge = nil
                do {
                    let authenticated = try await AccountAPI.signIn(challenge: challenge.id, identity: identity, code: code)
                    try finishAuthentication(authenticated)
                } catch {
                    self.challenge = try? await AccountAPI.challenge()
                    self.error = error.localizedDescription
                }
            }
        }
    }

    private func finishAuthentication(_ authenticated: AccountAPI.Credential) throws {
        do { try AccountCredentials.save(authenticated) }
        catch {
            Task { try? await AccountAPI.signOut(authenticated) }
            throw error
        }
        withAnimation(reduceMotion ? nil : StudyMotion.selection) {
            credential = authenticated
            notice = authenticated.isLocalOnly
                ? "Profile encrypted in Keychain on this device."
                : "Signed in and ready to sync."
        }
        onAuthenticated?(authenticated)
    }
}

struct AccountScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(StudyHistory.self) private var history
    private var theme: StudyTheme { .menu }
    @Environment(\.scenePhase) private var scenePhase
    @State private var credential: AccountAPI.Credential?
    @State private var pair: AccountAPI.Pairing?
    @State private var lastSync: Date?
    @State private var conflict: AccountSync.Conflict?
    @State private var showConflict = false
    @State private var deleting = false
    @State private var clearing = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var subscribed = false
    @State private var diagnosticsEnabled = false
    @State private var rhythm: CardiacRhythmKind = .sinus

    var body: some View {
        StudyPage(title: "Account", artwork: credential == nil ? nil : .account) {
            if let error { status(error, icon: "exclamationmark.circle") }
            if let notice { status(notice, icon: "checkmark.circle") }
            accountPanel
            if !StudySubscriptions.productIDs.isEmpty { subscriptions }
            NavigationLink {
                SupportScreen()
            } label: {
                StudyRow(title: "Support", detail: "Report a problem or send feedback", icon: "bubble.left")
            }
            .buttonStyle(StudyButtonStyle())
            .accessibilityIdentifier("account.support")
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Collect diagnostics", isOn: $diagnosticsEnabled)
                    .font(.subheadline.weight(.semibold))
                Text("Crash and hang counts stay on this device until you attach them to a report.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }.studyPanel(depth: .recessed)
        }
        .studyTheme(.menu)
        .task {
            diagnosticsEnabled = SupportDiagnostics.shared.enabled
            SupportDiagnostics.shared.activate()
            await load()
        }
        .onChange(of: diagnosticsEnabled) { _, enabled in SupportDiagnostics.shared.setEnabled(enabled) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { subscribed = await StudySubscriptions.entitlement() }
            }
        }
        .confirmationDialog("Delete your account?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete account", role: .destructive, action: deleteAccount)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your synced library and signs out every linked device. The current device’s linked library is erased too. Manage App Store billing separately.")
        }
        .confirmationDialog("Clear this device’s library?", isPresented: $clearing, titleVisibility: .visible) {
            Button("Clear library", role: .destructive) {
                perform {
                    try AccountSync.eraseDeviceLibrary(in: context, history: history)
                    lastSync = nil
                    notice = "Device library cleared."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Export a backup first if you want a copy of your sets and activity. This action changes only this device.")
        }
        .confirmationDialog("Choose which library to sync", isPresented: $showConflict, titleVisibility: .visible) {
            Button("Merge libraries") { resolve(.merge) }
            Button("Use synced library", role: .destructive) { resolve(.download) }
            Button("Use this device", role: .destructive) { resolve(.upload) }
            Button("Cancel", role: .cancel) { conflict = nil }
        } message: {
            Text("Both libraries contain changes. Merging adds both collections and keeps this device’s version where the same item appears twice.")
        }
    }

    private var accountPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if busy { ProgressView("Working…").font(.subheadline) }
            if let credential {
                StudyHeading(title: "Your account", icon: "person.crop.circle", font: .headline)
                linkedOptions(credential)
            } else {
                StudyArtworkHeader(artwork: .account, placement: .compact) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Study account").font(.headline).accessibilityAddTraits(.isHeader)
                        Text("Sign in to sync your study library across devices.")
                            .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                    }
                }
                StudyAuthStudio { authenticated in
                    self.credential = authenticated
                    self.lastSync = AccountSync.lastSync(for: authenticated.accountId)
                    if let owner = AccountSync.libraryOwner, owner != authenticated.accountId {
                        self.notice = "This device still has another account’s library. Export it or clear it before syncing."
                    }
                }
                if AccountSync.libraryOwner != nil {
                    Button("Clear this device’s library", systemImage: "trash", role: .destructive) { clearing = true }
                        .font(.footnote).padding(.vertical, 6).disabled(busy)
                }
                if let privacy = AccountAPI.base?.appendingPathComponent("privacy") {
                    Link("Privacy policy", destination: privacy).font(.footnote)
                }
            }
        }
        .studyPanel()
    }

    @ViewBuilder private func linkedOptions(_ credential: AccountAPI.Credential) -> some View {
        if let profile = credential.profile {
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.displayName ?? profile.email).font(.headline)
                Text([profile.email, profile.studyStage].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            .studyPanel(depth: .recessed)
        }
        if credential.isLocalOnly {
            Text("Stored in encrypted local Keychain mode. Connect an HTTPS Stethoscore server to enable multi-device cloud sync.")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
        } else {
            Text(lastSync.map { "Last synced \($0.formatted(.relative(presentation: .named)))." } ?? "Ready to sync.")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            Button("Sync now", systemImage: "arrow.triangle.2.circlepath") {
                perform {
                    switch try await AccountSync.synchronize(credential, context: context, history: history) {
                    case .complete(let time): lastSync = time; notice = "Library synced."
                    case .conflict(let pending): conflict = pending; showConflict = true
                    }
                }
            }
            .buttonStyle(StudyButtonStyle(prominent: true)).disabled(busy)
            .accessibilityIdentifier("account.sync")
            Button {
                perform { pair = try await AccountAPI.pairingCode(credential) }
            } label: {
                StudyRow(title: "Pair another device", icon: "iphone.and.arrow.right.inward", artwork: .devicePair)
            }
            .buttonStyle(StudyButtonStyle()).disabled(busy)
            .accessibilityIdentifier("account.pair")
            if let pair {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pair.displayCode).font(.title3.monospaced().bold()).textSelection(.enabled)
                        .accessibilityIdentifier("account.issuedCode")
                    Text("Enter this code on your other device. It expires at \(pair.expiration.formatted(date: .omitted, time: .shortened)).")
                        .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                }.studyPanel(depth: .recessed)
            }
        }
        Menu("Manage account", systemImage: "ellipsis.circle") {
            Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right") { signOut(credential) }
            Button("Clear this device’s library", systemImage: "trash", role: .destructive) { clearing = true }
        }
        .buttonStyle(StudyButtonStyle()).disabled(busy)
        Button("Delete account", systemImage: "trash", role: .destructive) { deleting = true }
            .font(.subheadline).disabled(busy)
            .accessibilityIdentifier("account.delete")
    }

    private var subscriptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudyHeading(title: "Subscription", icon: "creditcard", font: .headline)
            Text(subscribed ? "Active" : "Inactive")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            Button("Manage subscription", systemImage: "gearshape") {
                perform {
                    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                        .first(where: { $0.activationState == .foregroundActive }) else { return }
                    try await AppStore.showManageSubscriptions(in: scene)
                    subscribed = await StudySubscriptions.entitlement()
                }
            }.buttonStyle(StudyButtonStyle()).disabled(busy)
            Button("Restore purchases", systemImage: "arrow.clockwise") {
                perform {
                    try await AppStore.sync()
                    subscribed = await StudySubscriptions.entitlement()
                    notice = subscribed ? "Subscription restored." : "No active purchase found."
                }
            }.buttonStyle(StudyButtonStyle()).disabled(busy)
        }.studyPanel()
    }

    private func status(_ message: String, icon: String) -> some View {
        Label(message, systemImage: icon)
            .font(.subheadline).foregroundStyle(theme.ink).studyPanel(depth: .recessed)
    }

    private func load() async {
        do {
            credential = try AccountCredentials.load()
            if let current = credential {
                lastSync = AccountSync.lastSync(for: current.accountId)
                if let updatedProfile = try await AccountAPI.validate(current), updatedProfile != current.profile {
                    var refreshed = current
                    refreshed.profile = updatedProfile
                    try? AccountCredentials.save(refreshed)
                    credential = refreshed
                }
            }
        } catch {
            handle(error)
        }
        if !StudySubscriptions.productIDs.isEmpty {
            subscribed = await StudySubscriptions.entitlement()
        }
    }

    private func signOut(_ credential: AccountAPI.Credential) {
        perform {
            try await AccountAPI.signOut(credential)
            try clearCredential()
            notice = "Signed out. Your local library is still available."
        }
    }

    private func deleteAccount() {
        guard let credential else { return }
        perform {
            try await AccountAPI.delete(credential)
            if AccountSync.libraryOwner == credential.accountId {
                do { try AccountSync.eraseDeviceLibrary(in: context, history: history) }
                catch { try? clearCredential(); throw error }
            }
            try clearCredential()
            notice = "Account deleted."
        }
    }

    private func clearCredential() throws {
        credential = nil
        lastSync = nil
        pair = nil
        try AccountCredentials.clear()
    }

    private func resolve(_ resolution: AccountSync.Resolution) {
        guard let credential, let conflict else { return }
        self.conflict = nil
        perform {
            lastSync = try await AccountSync.resolve(conflict, using: resolution, credential: credential,
                                                     context: context, history: history)
            notice = "Library synced."
        }
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = nil
        notice = nil
        Task {
            defer { busy = false }
            do { try await action() }
            catch { handle(error) }
        }
    }

    private func handle(_ failure: Error) {
        if let server = failure as? AccountAPI.ResponseError, server.status == 401, credential != nil {
            try? clearCredential()
        }
        error = failure.localizedDescription
    }
}

struct SupportScreen: View {
    private var theme: StudyTheme { .menu }
    @FocusState private var editing: Bool
    @State private var category: AccountAPI.ReportCategory
    @State private var message = ""
    @State private var attachDiagnostics = false
    @State private var ticketId: String?
    @State private var sending = false
    @State private var error: String?

    init(category: AccountAPI.ReportCategory = .feedback) {
        _category = State(initialValue: category)
    }

    var body: some View {
        VStack(spacing: 0) {
            StudyPage(title: "Support", artwork: .support, artPlacement: .active) {
                if let ticketId {
                    StudyHeading(title: "Report sent", icon: "checkmark.circle", font: .headline)
                    Text("Reference \(ticketId)").font(.subheadline.monospaced()).textSelection(.enabled)
                    Button("Write another report", systemImage: "square.and.pencil") {
                        message = ""
                        self.ticketId = nil
                    }.buttonStyle(StudyButtonStyle())
                } else {
                    Picker("About", selection: $category) {
                        ForEach(AccountAPI.ReportCategory.allCases) { item in Text(item.title).tag(item) }
                    }.studyPanel()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Message").font(.subheadline.weight(.semibold))
                        TextField("Tell us what happened", text: $message, axis: .vertical)
                            .lineLimit(4...10).recessedStudyField().focused($editing)
                            .accessibilityIdentifier("support.message")
                        Text("Leave out patient details and contact information.")
                            .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                    }
                    Toggle("Include technical details", isOn: $attachDiagnostics).studyPanel(depth: .recessed)
                    if let error {
                        Label(error, systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(theme.ink)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            if ticketId == nil {
                StudyActionArea {
                    Button(sending ? "Sending…" : "Send report", systemImage: "paperplane") { submit() }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(sending || !(3...2000).contains(message.trimmed.count))
                        .accessibilityIdentifier("support.send")
                }
            }
        }
        .background(theme.canvas.ignoresSafeArea())
    }

    private func submit() {
        guard !sending else { return }
        editing = false
        error = nil
        sending = true
        let category = category
        let message = message.trimmed
        let diagnostics = attachDiagnostics ? SupportDiagnostics.shared.summary() : nil
        Task {
            defer { sending = false }
            do { ticketId = try await AccountAPI.report(category: category, message: message, diagnostics: diagnostics) }
            catch { self.error = error.localizedDescription }
        }
    }
}

struct StudyPrivacyScreen: View {
    @Environment(LibraryAccuracyScanner.self) private var scanner
    @AppStorage(StudyAIPrivacy.consentKey) private var allowed = false
    @AppStorage(StudyAssistant.tierKey) private var tierRaw = StudyAITier.auto.rawValue
    @State private var error: String?

    private var selectedTier: StudyAITier {
        StudyAITier(rawValue: tierRaw) ?? .auto
    }

    var body: some View {
        StudyPage(title: "Privacy and AI", artwork: .privacy, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 12) {
                StudyHeading(title: "AI sharing", icon: "sparkles", font: .headline)
                Text(allowed ? "AI sharing is on." : "AI sharing is off.")
                    .font(.subheadline.weight(.semibold))
                Text("Generation, tutoring and accuracy checks send selected study material through Stethoscore to Anthropic (Pro: Claude Haiku 5.5 and Opus 5.5) or to Google Gemini and Cloudflare Workers AI on the free tier. Google’s free tier may use submitted prompts to improve Google products. Accuracy checks may look up medical references. Use study material without patient details.")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                if allowed {
                    Button("Turn off AI sharing", systemImage: "hand.raised") {
                        allowed = false
                        scanner.isEnabled = false
                        GenerationQueue.shared.pausePendingUploads()
                    }.buttonStyle(StudyButtonStyle())
                    Text("Turning off sharing pauses uploads that have yet to reach the server. Drafts already sent may finish. You can remove them from Home.")
                        .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                } else if AccountAPI.base != nil {
                    Button("Review AI sharing", systemImage: "hand.raised") {
                        error = nil
                        Task {
                            do { try await StudyAIPrivacy.authorize() }
                            catch { self.error = error.localizedDescription }
                        }
                    }.buttonStyle(StudyButtonStyle())
                }
                if let error {
                    Label(error, systemImage: "info.circle").font(.footnote)
                }
            }.studyPanel()

            VStack(alignment: .leading, spacing: 12) {
                StudyHeading(title: "AI tier", icon: "slider.horizontal.3", font: .headline)
                Picker("AI tier", selection: $tierRaw) {
                    ForEach(StudyAITier.allCases) { tier in
                        Text(tier.title).tag(tier.rawValue)
                    }
                }
                .pickerStyle(.menu)
                Text(selectedTier.detail)
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }.studyPanel()

            VStack(alignment: .leading, spacing: 12) {
                StudyHeading(title: "Your study data", icon: "lock.shield", font: .headline)
                Text("Saved sets and progress stay on this device until you sync, share or export them. Account sync is optional.")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                if let policy = AccountAPI.base?.appendingPathComponent("privacy") {
                    Link(destination: policy) { Label("Privacy policy", systemImage: "arrow.up.right.square") }
                }
                Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) {
                    Label("Terms of use", systemImage: "arrow.up.right.square")
                }
                if let support = AccountAPI.base?.appendingPathComponent("support") {
                    Link(destination: support) { Label("Help and contact", systemImage: "arrow.up.right.square") }
                }
            }.studyPanel()
        }
        .studyTheme(.menu)
    }
}
