import AppKit
import BatteryCore
import SwiftUI

struct SettingsView: View {
    let monitor: PowerMonitor
    var embedded = false
    @AppStorage(SettingsKey.menuBarMode) private var mode: MenuBarMode = .auto
    @AppStorage(SettingsKey.showMenuBarIcon) private var showIcon = true
    @AppStorage(SettingsKey.showMenuBarPercent) private var showPercent = false
    @AppStorage(SettingsKey.chartStyle) private var chartStyle: PowerChartStyle = .flow
    @AppStorage(SettingsKey.sampleInterval) private var interval: Double = 1
    @State private var launchAtLogin = LoginItem.status == .enabled
    @State private var loginStatus = LoginItem.statusText
    @State private var loginError: String?

    var body: some View {
        let preview = MenuBarLabel.content(monitor.display, mode: mode, showPercent: showPercent)
        let form = Form {
            Section("Menu Bar") {
                Toggle("Show icon", isOn: $showIcon)
                Toggle("Show percentage", isOn: $showPercent)
                Picker("Power", selection: $mode) {
                    ForEach(MenuBarMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.radioGroup)
                LabeledContent("Preview") {
                    Group {
                        if showIcon {
                            Label {
                                Text(preview.text).monospacedDigit()
                            } icon: {
                                Image(systemName: preview.symbol)
                            }
                            .labelStyle(.titleAndIcon)
                        } else {
                            Text(preview.text).monospacedDigit()
                        }
                    }
                    .font(.callout)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                }
                Text("Hold ⌘ and drag the status bar item to position it beside the system battery icon, or hide the system battery icon and enable Show icon + Show percentage here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Charts") {
                Picker("Power history style", selection: $chartStyle) {
                    ForEach(PowerChartStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.radioGroup)
            }

            Section("Refresh") {
                Picker("Live update interval", selection: $interval) {
                    Text("1 sec").tag(1.0)
                    Text("2 sec").tag(2.0)
                    Text("5 sec").tag(5.0)
                }
                .pickerStyle(.segmented)
                Text("Sensors update roughly once per second; longer intervals use less power.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                LabeledContent("Status", value: loginStatus)
                if let loginError {
                    Label(loginError, systemImage: "exclamationmark.triangle.fill")
                        .labelStyle(WarningLabelStyle())
                        .font(.caption)
                }
            }

            Section("Data") {
                LabeledContent("Charge History Log") {
                    Button("Reveal in Finder") {
                        revealLog(ChargeLog.defaultURL)
                    }
                }
                LabeledContent("Health Log") {
                    Button("Reveal in Finder") {
                        revealLog(HealthLog.defaultURL)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: interval) { _, newValue in
            monitor.sampleInterval = newValue
        }
        .onChange(of: launchAtLogin) { _, enabled in
            do {
                try LoginItem.setEnabled(enabled)
                loginError = nil
            } catch {
                loginError = error.localizedDescription
            }
            loginStatus = LoginItem.statusText
            let actual = LoginItem.status == .enabled
            if actual != launchAtLogin { launchAtLogin = actual }
        }

        if embedded {
            form.navigationTitle("Settings")
        } else {
            form
                .frame(width: 480)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func revealLog(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent().deletingLastPathComponent())
        }
    }
}
