import Observation
import Sparkle
import os

/// What `Updates` needs from Sparkle. Tests pass a stand-in that has no network.
@MainActor
protocol UpdateEngine: AnyObject {
    var checksAutomatically: Bool { get set }
    var downloadsAutomatically: Bool { get set }
    var canCheck: Bool { get }
    /// Called after any of the three above has changed.
    var onChange: (() -> Void)? { get set }
    func start() throws
    func check()
}

/// The "Check for updates" choice in About and the menu item. Sparkle keeps the choice itself, in the app's defaults.
@MainActor @Observable
final class Updates {
    private let engine: UpdateEngine
    private var isSwitching = false
    private var choice = false
    private(set) var canCheck = false

    init(engine: UpdateEngine) {
        self.engine = engine
        engine.onChange = { [weak self] in self?.read() }
        // Settings that disagree at launch go off, as if the choice had been on until now.
        choice = engine.checksAutomatically
        read()
    }

    /// One choice for the user, two settings in Sparkle: checking and downloading.
    var isOn: Bool {
        get { choice }
        set {
            // Sparkle reports each setting as it changes. In between, the two don't agree yet.
            isSwitching = true
            engine.checksAutomatically = newValue
            if newValue { engine.downloadsAutomatically = true }
            isSwitching = false
            read()
        }
    }

    /// Without a public key Sparkle refuses to start. The app works on, only the menu item stays disabled.
    func start() {
        do {
            try engine.start()
        } catch {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "updates")
                .error("Updates are off: \(error.localizedDescription, privacy: .public)")
        }
    }

    func check() { engine.check() }

    private func read() {
        guard !isSwitching else { return }
        let checks = engine.checksAutomatically, downloads = engine.downloadsAutomatically
        // Sparkle's update window has a checkbox of its own, only for downloading. When the user unticks it there,
        // "New versions download automatically" is no longer true, so the whole choice goes off.
        // Only when it was on, though. Otherwise another copy of the app is switching it on, and its second setting
        // hasn't arrived yet. Writing now would undo that, so wait for the next change.
        if checks && !downloads && choice {
            isOn = false
            return
        }
        choice = checks && downloads
        canCheck = engine.canCheck
    }
}

/// Sparkle's place in a Debug build. Never checks, and keeps the choice only until the app quits.
@MainActor
final class DebugEngine: UpdateEngine {
    var checksAutomatically = true { didSet { onChange?() } }
    var downloadsAutomatically = true { didSet { onChange?() } }
    let canCheck = false
    var onChange: (() -> Void)?
    func start() {}
    func check() {}
}

/// Sparkle with its standard windows. `SPUStandardUpdaterController` would show an alert when it can't start.
@MainActor
final class SparkleEngine: UpdateEngine {
    private let updater: SPUUpdater
    private var observations: [NSKeyValueObservation] = []
    var onChange: (() -> Void)?

    /// Sparkle keeps its settings under the bundle's id. Tests pass a bundle of their own.
    init(bundle: Bundle = .main) {
        updater = SPUUpdater(
            hostBundle: bundle, applicationBundle: bundle,
            userDriver: SPUStandardUserDriver(hostBundle: bundle, delegate: nil), delegate: nil)
        observations = [
            updater.observe(\.automaticallyChecksForUpdates) { [weak self] _, _ in self?.changed() },
            updater.observe(\.automaticallyDownloadsUpdates) { [weak self] _, _ in self?.changed() },
            updater.observe(\.canCheckForUpdates) { [weak self] _, _ in self?.changed() },
        ]
    }

    /// Not right away. When another copy of the app switches the checks on, Sparkle here reports that first and
    /// only then works out the downloads again. In between it looks as if the user had switched the downloads off.
    private nonisolated func changed() {
        DispatchQueue.main.async { [weak self] in self?.onChange?() }
    }

    var checksAutomatically: Bool {
        get { updater.automaticallyChecksForUpdates }
        set { updater.automaticallyChecksForUpdates = newValue }
    }

    var downloadsAutomatically: Bool {
        get { updater.automaticallyDownloadsUpdates }
        set { updater.automaticallyDownloadsUpdates = newValue }
    }

    var canCheck: Bool { updater.canCheckForUpdates }

    func start() throws { try updater.start() }

    func check() { updater.checkForUpdates() }
}
