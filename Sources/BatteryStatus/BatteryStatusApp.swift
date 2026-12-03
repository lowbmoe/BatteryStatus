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
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Menu-bar-only app, also when launched without the bundle's Info.plist (swift run).
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct BatteryStatusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var monitor: PowerMonitor
    @State private var router = AppRouter()

    init() {
        Self.detachFromTerminalIfBundled()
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
            MenuBarLabel(monitor: monitor)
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

/// English UI locale regardless of the system region.
enum AppLocale {
    static let display = Locale(identifier: "en_US")
}

enum WindowID {
    static let details = "details"
}
