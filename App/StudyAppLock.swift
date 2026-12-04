import LocalAuthentication
import SwiftUI
import UIKit

@Observable @MainActor
final class StudyAppLock {
    private let key = "stethoscore.appLock"
    private var context: LAContext?
    private(set) var enabled: Bool
    private(set) var locked: Bool
    private(set) var authenticating = false
    private(set) var message: String?

    init() {
        let setting = UserDefaults.standard.bool(forKey: key)
        enabled = setting
        locked = setting
    }

    func authenticate() async {
        guard enabled, locked else { return }
        if await verify() { locked = false }
    }

    func setEnabled(_ enabled: Bool) async {
        guard self.enabled != enabled, await verify() else { return }
        self.enabled = enabled
        locked = false
        UserDefaults.standard.set(enabled, forKey: key)
    }

    func protect() {
        guard enabled else { return }
        locked = true
        context?.invalidate()
    }

    private func verify() async -> Bool {
        guard !authenticating else { return false }
        authenticating = true
        message = nil
        let evaluation = LAContext()
        context = evaluation
        defer {
            context = nil
            authenticating = false
        }
        var failure: NSError?
        guard evaluation.canEvaluatePolicy(.deviceOwnerAuthentication, error: &failure) else {
            message = "Set a device passcode in iOS Settings to use App Lock."
            return false
        }
        do {
            return try await evaluation.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock your Stethoscore library.")
        } catch let error as LAError {
            if ![.userCancel, .systemCancel, .appCancel].contains(error.code) {
                message = "Couldn't unlock. Try Face ID or your device passcode again."
            }
        } catch {
            message = "Couldn't unlock. Try again."
        }
        return false
    }
}

struct StudyLockScreen: View {
    let lock: StudyAppLock
    let interactive: Bool

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            StudyArtwork(artwork: .account, placement: .hero)
            Text("Stethoscore is locked").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if let message = lock.message, interactive {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            if interactive {
                StudyActionArea {
                    Button("Unlock", systemImage: "lock.open") { Task { await lock.authenticate() } }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(lock.authenticating)
                        .accessibilityIdentifier("appLock.unlock")
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudyTheme.menu.canvas.ignoresSafeArea())
        .studyTheme(.menu)
    }
}

/// A separate window covers any sheets as well as the main navigation stack.
struct StudyPrivacyShield: UIViewRepresentable {
    let visible: Bool
    let interactive: Bool
    let lock: StudyAppLock

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> Anchor { Anchor() }

    func updateUIView(_ view: Anchor, context: Context) {
        let coordinator = context.coordinator
        let update = { (scene: UIWindowScene) in
            coordinator.show(in: scene, visible: visible, interactive: interactive, lock: lock)
        }
        view.attached = update
        if let scene = view.window?.windowScene { update(scene) }
    }

    static func dismantleUIView(_ view: Anchor, coordinator: Coordinator) {
        view.attached = nil
        coordinator.hide()
    }

    final class Anchor: UIView {
        var attached: ((UIWindowScene) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene { attached?(scene) }
        }
    }

    @MainActor
    final class Coordinator {
        private var window: UIWindow?
        private weak var previousKey: UIWindow?

        func show(in scene: UIWindowScene, visible: Bool, interactive: Bool, lock: StudyAppLock) {
            guard visible else { hide(); return }
            let cover = StudyLockScreen(lock: lock, interactive: interactive)
            if let existing = window, let hosting = existing.rootViewController as? UIHostingController<StudyLockScreen> {
                hosting.rootView = cover
            } else {
                let window = UIWindow(windowScene: scene)
                previousKey = scene.keyWindow
                window.windowLevel = .alert + 1
                let hosting = UIHostingController(rootView: cover)
                window.rootViewController = hosting
                hosting.view.accessibilityViewIsModal = true
                self.window = window
            }
            window?.isHidden = false
            if interactive && window?.isKeyWindow == false { window?.makeKey() }
        }

        func hide() {
            guard let window else { return }
            let wasKey = window.isKeyWindow
            window.isHidden = true
            self.window = nil
            if wasKey { previousKey?.makeKey() }
            previousKey = nil
        }
    }
}
