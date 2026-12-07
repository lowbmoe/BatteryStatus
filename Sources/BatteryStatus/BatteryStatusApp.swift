import AppKit
import BatteryCore
import Darwin
import Observation
import SwiftUI

@MainActor
@Observable
final class AppRouter {
    var detailSection: DetailSection

    init(detailSection: DetailSection = .live) {
        self.detailSection = detailSection
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var reopenObserver: NSObjectProtocol?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Menu-bar-only app, also when launched without the bundle's Info.plist (swift run).
        NSApp.setActivationPolicy(.accessory)
        reopenObserver = DistributedNotificationCenter.default().addObserver(
            forName: .batteryStatusReopen, object: nil, queue: .main
        ) { _ in
            NotificationCenter.default.post(name: .openDetailsWindow, object: nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NotificationCenter.default.post(name: .openDetailsWindow, object: nil)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let reopenObserver {
            DistributedNotificationCenter.default().removeObserver(reopenObserver)
        }
        BatteryStatusApp.instanceLock?.release()
        BatteryStatusApp.instanceLock = nil
    }
}

@main
struct BatteryStatusApp: App {
    /// Held for the lifetime of the primary process so the kernel keeps `instance.lock`.
    static var instanceLock: SingleInstanceLock?

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var monitor: PowerMonitor
    @State private var router = AppRouter()

    init() {
        Self.detachFromTerminalIfBundled()
        Self.enforceSingleInstance()
        Self.migrateLegacySettings()
        let saved = UserDefaults.standard.double(forKey: SettingsKey.sampleInterval)
        let monitor = PowerMonitor(sampleInterval: [1, 2, 5].contains(saved) ? saved : 1)
        monitor.start()
        _monitor = State(initialValue: monitor)
        #if DEBUG
        SnapshotRenderer.scheduleIfRequested(monitor: monitor)
        StateTracer.startIfRequested(monitor: monitor)
        #endif
    }

    /// Ensures only one live BatteryStatus menu-bar instance runs at a time, even when launched
    /// from multiple app paths (Downloads, DMG, build/, ~/Applications, /Applications), `open -n`,
    /// or `swift run`. Activates the existing instance and exits cleanly before creating UI.
    private static func enforceSingleInstance() {
        let args = Set(CommandLine.arguments.dropFirst())
        guard args.isDisjoint(with: ["--render-snapshots", "--trace-state"]) else { return }

        let myPID = getpid()
        func existingBundlePeer() -> NSRunningApplication? {
            let bundleID = (Bundle.main.bundleIdentifier?.isEmpty == false)
                ? Bundle.main.bundleIdentifier!
                : "local.batterystatus.app"
            return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first { $0.processIdentifier != myPID && !$0.isTerminated }
        }

        func handOffAndExit(existingPID: pid_t?) -> Never {
            DistributedNotificationCenter.default().postNotificationName(
                .batteryStatusReopen, object: nil, userInfo: nil, deliverImmediately: true)
            let peer = existingPID.flatMap { NSRunningApplication(processIdentifier: $0) } ?? existingBundlePeer()
            peer?.activate(options: [.activateAllWindows])
            Darwin.exit(0)
        }

        switch SingleInstanceLock.tryAcquire() {
        case let .acquired(lock):
            // Also catch an already-running older build that predates `instance.lock`.
            if let peer = existingBundlePeer() {
                lock.release()
                handOffAndExit(existingPID: peer.processIdentifier)
            }
            Self.instanceLock = lock
        case let .alreadyRunning(holderPID):
            handOffAndExit(existingPID: holderPID)
        case .unavailable:
            if let peer = existingBundlePeer() {
                handOffAndExit(existingPID: peer.processIdentifier)
            }
        }
    }

    /// If the bundled executable (`BatteryStatus.app/Contents/MacOS/BatteryStatus`) was launched
    /// directly from a terminal (or opened via Terminal.app), hand off to LaunchServices so the
    /// app runs detached in the menu bar without holding a terminal window open.
    private static func detachFromTerminalIfBundled() {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension == "app" else { return }
        guard isatty(STDIN_FILENO) != 0 || isatty(STDOUT_FILENO) != 0 else { return }
        let args = Set(CommandLine.arguments.dropFirst())
        guard args.isDisjoint(with: ["--render-snapshots", "--trace-state", "--foreground"]) else { return }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = [bundleURL.path]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        if (try? task.run()) != nil {
            task.waitUntilExit()
            Darwin.exit(0)
        }
    }

    private static func migrateLegacySettings() {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: SettingsKey.menuBarMode) == "percentAndPower" {
            defaults.set(MenuBarMode.system.rawValue, forKey: SettingsKey.menuBarMode)
            defaults.set(true, forKey: SettingsKey.showMenuBarPercent)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(monitor: monitor)
                .environment(\.locale, AppLocale.display)
        } label: {
            MenuBarLabelHost(monitor: monitor)
        }
        .menuBarExtraStyle(.window)

        Window("Battery Status · Details", id: WindowID.details) {
            DetailsView(monitor: monitor, router: router)
                .environment(\.locale, AppLocale.display)
        }
        .defaultSize(width: 820, height: 600)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Settings {
            SettingsView(monitor: monitor)
                .environment(\.locale, AppLocale.display)
        }
    }
}

/// Always-mounted wrapper inside `MenuBarExtra`'s label so reopen signals from a second
/// launch attempt can open or focus the existing Details window.
private struct MenuBarLabelHost: View {
    let monitor: PowerMonitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MenuBarLabel(monitor: monitor)
            .onReceive(NotificationCenter.default.publisher(for: .openDetailsWindow)) { _ in
                NSApp.activate()
                openWindow(id: WindowID.details)
            }
    }
}

/// English UI locale regardless of the system region.
enum AppLocale {
    static let display = Locale(identifier: "en_US")
}

enum WindowID {
    static let details = "details"
}

extension Notification.Name {
    static let batteryStatusReopen = Notification.Name("local.batterystatus.app.reopen")
    static let openDetailsWindow = Notification.Name("local.batterystatus.app.openDetails")
}
