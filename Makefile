# BatteryStatus
APP     := build/BatteryStatus.app
DEST    := $(HOME)/Applications
PREFIX  ?= $(HOME)/.local

.PHONY: build test app run install uninstall cli install-cli clean identities

build:            ## Debug build (App + batt)
	swift build

test:             ## Run unit tests
	swift test

app:              ## Build release build/BatteryStatus.app (ad-hoc, or local dev cert via .env.local)
	scripts/build-app.sh

run: app          ## Build and open build/BatteryStatus.app
	open $(APP)

install: app      ## Install to ~/Applications and launch
	@BID="$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$(APP)/Contents/Info.plist" 2>/dev/null || echo local.batterystatus.app)"; \
	osascript -e "tell application id \"$$BID\" to quit" >/dev/null 2>&1 || true
	mkdir -p $(DEST)
	rm -rf $(DEST)/BatteryStatus.app
	cp -R $(APP) $(DEST)/
	open $(DEST)/BatteryStatus.app
	@echo "Installed to $(DEST)/BatteryStatus.app"

uninstall:        ## Quit and remove ~/Applications/BatteryStatus.app
	@BID="$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$(DEST)/BatteryStatus.app/Contents/Info.plist" 2>/dev/null || echo local.batterystatus.app)"; \
	osascript -e "tell application id \"$$BID\" to quit" >/dev/null 2>&1 || true
	rm -rf $(DEST)/BatteryStatus.app

identities:       ## List local code-signing certificates available for SIGN_IDENTITY
	security find-identity -v -p codesigning

cli:              ## Build release batt CLI
	swift build -c release --product batt
	@echo "$$(swift build -c release --show-bin-path)/batt"

install-cli: cli  ## Install batt to $(PREFIX)/bin
	mkdir -p $(PREFIX)/bin
	cp "$$(swift build -c release --show-bin-path)/batt" $(PREFIX)/bin/batt
	@echo "Installed $(PREFIX)/bin/batt"

clean:
	rm -rf .build build
