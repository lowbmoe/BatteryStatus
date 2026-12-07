# BatteryStatus

macOS menu bar utility and CLI (`batt`) for real-time system power, charger input, battery charge/discharge wattage, USB-PD & physical port telemetry, and battery health on Apple Silicon Macs.

## Features

- **Menu bar**: Live wattage readout refreshed every second with composable **Show icon**, **Show percentage**, and **Power** metric options (`Auto`, `System`, `Charger`, `Battery`), plus a live preview. Hide the icon to display pure `±W` beside macOS's battery icon (`⌘`-drag to position), or enable icon + percentage as a full replacement.
- **Popover panel**:
  - Power state, charge level, battery temperature, and time remaining
  - Fixed-height power flow breakdown (`System`, `Battery`, `Other Loss` while plugged in; `Charger` + `Battery Assist` when underpowered)
  - 10-minute power history chart (**Power Flow** or **Split Tracks**) and one-click **24-hour battery percentage** switcher (`Power` | `Battery`)
  - Charger summary (name, rating, live `V × A`, negotiated USB-PD contract, physical port, CC1/CC2 orientation, PD revision, and PMU budget)
  - Battery summary (Apple & actual health, cycle count, per-cell voltages, and cell imbalance)
- **Details window**:
  - **Live Power**: 1-hour chart with per-minute table toggle, voltage/current, time estimates, and plug-in session stats
  - **Battery Level (24h)**: persistent 24-hour (`1h / 6h / 12h / 24h`) battery percentage timeline backfilled with macOS `powerd` sleep/DarkWake logs, separating active battery drain (`%/h`), sleep standby drain (`%/h`), live charging, and unobserved sleep charging (modeled with a Li-ion CC/CV taper + hold plateau)
  - **Charger**:
    - *Live Input*: input power, `V × A`, voltage drop/sag vs. negotiated voltage, load vs. rating & PMU budget, conversion efficiency & loss, main rail `PPBUS` (`VP0R`), charger IC temp (`TCHP`), and session stats
    - *Power Limits & Controller*: `PowerDistribution` IPD budget, PMU limits (`CHI1`/`CHA1`), hardware input ceiling (`CHIM`), live charger target (`CHBV`/`CHBI`), gas-gauge request (`B0RV`/`B0RI`), charging/slow-charging/thermal-limit status
    - *Adapter Identity*: name, manufacturer, USB-PD `SOP` product type (`Power Brick`, hub, etc.), VID/PID (resolved against the embedded 13,900+ entry USB-IF vendor database), `bcdDevice`, family code, serial, and partner battery (when supported)
    - *USB-PD Negotiation & Profiles*: active contract, physical port (`USB-C #1–#3`, `MagSafe 3`) + CC1/CC2 orientation, detected source modes (`USB-PD` / `Type-C Rp` / `BrickID`), PDO #1 capability flags, and 1–13 slot SPR/EPR profile table
    - *Power Output (Mac as Source) & Cable eMarker*: when supplying outgoing USB-C power (even on battery), displays live outgoing `V × A` / `W`, negotiated VBUS contract & wake/sleep power pools (`PowerOutDetails`), port roles (`Source · DFP · VCONN`), connected USB device name & link speed, and decoded USB-PD `SOP'`/`SOP''` cable eMarker specs (Passive/Active, 3A/5A, 20V–50V / 240W EPR, USB speed up to USB4 Gen 4, latency length, cable vendor VID/PID)
    - *Port Controller Diagnostics & Physical Ports*: firmware version, input FET state, `Status Reg` / `Data Status Reg`, attach/detach & error counters, and an overview of every physical USB-C / MagSafe port (Power In, Power Out, Connected, Idle)
  - **Battery**: charge metrics, three health metrics, temperatures, per-cell voltages, gas gauge & cell vendor (`ManufacturerData`), and decoded `NotChargingReason` bitmask
  - **Health Trend**: daily battery health log and trend chart
  - **Raw Data**: searchable, copyable dump of SMC, IOPS, `IOPort`, `system_profiler`, and `AppleSmartBattery` keys with inline descriptions
  - **Settings**: menu bar options, chart style switcher, refresh interval, Launch at Login, and Health Log access
- **CLI (`batt`)**: one-shot summary, `--watch` live stream, `--json`, `--raw` (with key descriptions), and `--fast`.

## Requirements

- Apple Silicon MacBook running macOS 15 or later
- Xcode 16 or later (Swift 6) to build from source

## Build & Install

```sh
make app          # Build release build/BatteryStatus.app (with AppIcon, ad-hoc signed)
make install      # Install to ~/Applications and launch (required for Launch at Login)
make run          # Build and open build/BatteryStatus.app
make test         # Run unit tests
make install-cli  # Install batt to ~/.local/bin (override with PREFIX=...)
```

BatteryStatus runs as a menu bar agent (`LSUIElement`) without a Dock icon or Terminal window. Quit from the bottom-right button in the popover panel.

### Personal Dev Signing (Optional)

By default `make app` ad-hoc signs the bundle (`--sign -`). For a stable code identity across rebuilds (recommended for **Launch at Login**), you can sign locally with your own Apple Development or Developer ID certificate without storing any personal identifiers in Git:

```sh
make identities   # List local code-signing certificates (use the 40-char SHA-1 or name)
```

Create a gitignored `.env.local` in the repo root (or pass the variables inline):

```sh
SIGN_IDENTITY=YOUR_40_CHAR_CERT_SHA1_OR_NAME
# Optional: override CFBundleIdentifier for your personal build
# BUNDLE_ID=com.example.batterystatus
# Optional: enable Apple TSA timestamping (for Developer ID notarization)
# TIMESTAMP=1
```

Then run `make install` as usual. Pass `SIGN_IDENTITY=- make app` (or `NO_LOCAL_ENV=1`) to force an ad-hoc build.

## Settings

Configure under **Details › Settings** (or `⌘,` when Details is focused):

### Menu Bar

| Option | Behavior |
|---|---|
| **Show icon** | Show/hide the status symbol beside the wattage readout |
| **Show percentage** | Prefix the battery percentage (e.g. `72% · 18.4W`) |
| **Power: Auto** (default) | Charger input power on AC; system power on battery |
| **Power: System Power** | Total system draw |
| **Power: Charger Input Power** | Charger input draw (`Unplugged` on battery) |
| **Power: Battery Power** | Signed battery flow (`+` charging, `−` discharging) |

When plugged in while the battery is still discharging (charger underpowered for current load), the status symbol switches to a warning triangle.

### Charts

| Style | Behavior |
|---|---|
| **Power Flow** (default) | All-positive (`≥ 0 W`) stacked energy flow bands: System + Charging on AC, or Charger + Battery Assist when underpowered |
| **Split Tracks** | Synchronized two-track view: `System` & `Charger` (`≥ 0 W`) on top, signed `±Battery` below with zero-crossing highlighting |

## Telemetry Sources

| Metric | Source | Refresh |
|---|---|---|
| System power | SMC `PSTR` | 1 s |
| Charger power / voltage / current | SMC `PDTR` / `VD0R` / `ID0R` | 1 s |
| Main bus rail (`PPBUS`) & charger IC temp | SMC `VP0R`, `TCHP` | 1 s |
| Charger target / limits & gauge request | SMC `CHBI`, `CHBV`, `CHIM`, `B0RI`, `B0RV` | 1 s |
| Battery power (+ chg, − dis), voltage, current | SMC `B0AP`, `B0AV`, `B0AC` | 1 s |
| Battery temps, cell voltages, true SoC, remaining mAh | SMC `TB0T`–`TB2T`, `SBA1`–`SBA3`, `SBAS`, `SBAR` | 1 s |
| Capacity, cycles, `PowerDistribution`, `PowerOutDetails`, `ChargerData`, `PortControllerInfo`, `FedDetails` | IORegistry `AppleSmartBattery` | ~30 s / on change |
| Physical ports, CC orientation, `Status Reg`, USB-PD `SOP` / `SOP'` / `SOP''` eMarker & USB link | IORegistry `IOPort` (`AppleHPM`) | ~30 s / on change |
| Per-port Type-C Rp & BrickID currents | SMC `D<p>Rp`, `D<p>BI` | ~30 s / on change |
| System time estimate & adapter details | IOPS (`IOPSCopyPowerSourcesInfo` / `IOPSCopyExternalPowerAdapterDetails`) | On change |
| Apple Maximum Capacity & condition | `system_profiler SPPowerDataType` | Launch, plug-in, every 6 h |

- All reads are strictly local and read-only (no root privileges, no SMC writes, no network requests).
- Numeric readouts use a 3-second rolling average; charts plot raw 1-second samples.
- Power states use a ±0.5 W deadband: `Charging`, `Plugged In · Not Charging`, `Weak Charger · Battery Assist`, and `On Battery`.
- **Other Loss** = `max(charger input − system load − battery charge, 0)` (shown consistently while plugged in).
- **Displayed Charge** is the macOS UI percentage; **True Charge** is remaining capacity ÷ full charge capacity (SMC `SBAS`).
- Rolling 7-day battery percentage records are stored in `~/Library/Application Support/BatteryStatus/charge-log.jsonl` (and seamlessly merged with read-only `/var/log/powermanagement/*.asl` sleep/DarkWake checkpoints).
- Daily health records are stored in `~/Library/Application Support/BatteryStatus/health-log.jsonl`.

### Health Metrics

| Metric | Definition |
|---|---|
| Apple Maximum Capacity | Reported by `system_profiler` (matches **System Settings › Battery**) |
| Measured Health | Full charge capacity ÷ design capacity |
| Nominal Health | Nominal charge capacity ÷ design capacity |

## CLI (`batt`)

```sh
batt              # Print a one-shot summary
batt --watch      # Stream live power lines (-i <sec> sets interval; Ctrl-C to stop)
batt --json       # Output one full snapshot as JSON
batt --raw        # Print all raw key-value pairs (SMC / IOPS / IOPort / AppleSmartBattery)
batt --fast       # Skip system_profiler (~1 s faster, omits Apple Maximum Capacity)
```

## Uninstall

Disable **Launch at login** in Settings if enabled, then:

```sh
make uninstall                                       # Quit and remove ~/Applications/BatteryStatus.app
rm -rf ~/Library/Application\ Support/BatteryStatus  # Remove health log
defaults delete local.batterystatus.app              # Remove preferences
```

## Development

```text
Sources/BatteryCore/        Core library: SMC reader, IORegistry / IOPort / IOPS / system_profiler
                            parsers, USB-PD decoder, power flow state machine, history, health log
Sources/BatteryStatus/      Menu bar app (SwiftUI)
Sources/batt/               CLI tool
Tests/BatteryCoreTests/     Unit tests and anonymized fixtures
Resources/Info.plist        App bundle Info.plist (LSUIElement)
Resources/AppIcon.icns      Generated macOS app icon
scripts/build-app.sh           Release bundle builder and ad-hoc signer
scripts/generate-icon.swift    Procedural app icon generator
scripts/update-usb-vendors.swift Official USB-IF vendor database updater
```

Render light/dark UI snapshots for all views and synthetic power states (Debug builds only):

```sh
swift build && .build/debug/BatteryStatus --render-snapshots /tmp/snaps
```

## License

Apache License 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE).
