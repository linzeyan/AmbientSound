# Ambient Sound — SwiftUI iOS app
#
# Quick start after clone:
#   make setup      # install xcodegen (if needed) + generate AmbientSound.xcodeproj
#   make test       # run the unit test suite (boots a simulator if none is running)
#   make run        # build, install, and launch the app on a simulator
#
# AmbientSound.xcodeproj is generated from project.yml via xcodegen — it is not
# hand-edited and not committed. Edit project.yml, then `make generate`.

PROJECT   := AmbientSound.xcodeproj
SCHEME    := AmbientSound
CONFIGURATION := Debug
DERIVED   := build
APP       := $(DERIVED)/Build/Products/$(CONFIGURATION)-iphonesimulator/$(SCHEME).app
ARCHIVE   := $(DERIVED)/$(SCHEME).xcarchive
EXPORT    := $(DERIVED)/export
BUNDLE_ID := com.zeyanlin.ambientsound
TEAM_ID   := NKJSLB6HBR
SIMULATOR ?= iPhone 17
IPAD      ?= iPad Pro 13-inch (M5)

.DEFAULT_GOAL := help
.PHONY: help setup generate build test run run-iphone run-ipad open release archive ipa package clean

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

# --- Setup / housekeeping ---

setup: ## install xcodegen (if needed) and generate the Xcode project
	@which xcodegen > /dev/null || brew install xcodegen
	$(MAKE) generate

generate: ## regenerate AmbientSound.xcodeproj from project.yml (source of truth)
	xcodegen generate

clean: ## Remove build artifacts
	rm -rf $(DERIVED)
	@xcodebuild -project $(PROJECT) -scheme $(SCHEME) clean >/dev/null 2>&1 || true

# --- App: requires the iOS simulator runtime ---

build: generate ## Compile the app for the simulator
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) \
		-destination 'generic/platform=iOS Simulator' \
		-derivedDataPath $(DERIVED) build

test: generate ## Run unit tests (XCTest)
	@# Tests need a concrete simulator; the generic destination is build-only.
	xcodebuild test -project $(PROJECT) \
		-scheme $(SCHEME) \
		-configuration $(CONFIGURATION) \
		-derivedDataPath $(DERIVED) \
		-destination 'platform=iOS Simulator,name=$(SIMULATOR)' \
		-enableCodeCoverage YES

run: build ## Build, then install & launch on BOTH the iPhone and iPad simulators
	@# Target devices by name (not "booted") so both can run side by side.
	@xcrun simctl boot "$(SIMULATOR)" 2>/dev/null || true
	@xcrun simctl boot "$(IPAD)" 2>/dev/null || true
	open -a Simulator
	xcrun simctl install "$(SIMULATOR)" "$(APP)"
	xcrun simctl launch "$(SIMULATOR)" $(BUNDLE_ID)
	xcrun simctl install "$(IPAD)" "$(APP)"
	xcrun simctl launch "$(IPAD)" $(BUNDLE_ID)

run-iphone: build ## Build, then install & launch on the iPhone simulator only
	@xcrun simctl boot "$(SIMULATOR)" 2>/dev/null || true
	open -a Simulator
	xcrun simctl install "$(SIMULATOR)" "$(APP)"
	xcrun simctl launch "$(SIMULATOR)" $(BUNDLE_ID)

run-ipad: build ## Build, then install & launch on the iPad simulator only
	@xcrun simctl boot "$(IPAD)" 2>/dev/null || true
	open -a Simulator
	xcrun simctl install "$(IPAD)" "$(APP)"
	xcrun simctl launch "$(IPAD)" $(BUNDLE_ID)

open: generate ## Open the project in Xcode
	open $(PROJECT)

# --- Release: signed App Store build (needs Xcode signed in to your Apple ID) ---

release: archive ipa ## Archive + export an uploadable .ipa

archive: generate ## Archive a signed Release build (auto signing)
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) \
		-configuration Release \
		-destination 'generic/platform=iOS' \
		-archivePath $(ARCHIVE) \
		-allowProvisioningUpdates \
		archive

ipa: ## Export an uploadable .ipa from the archive (run `make archive` first)
	@# Force the system rsync first: a Homebrew rsync in PATH breaks the IPA
	@# packaging step with "Copy failed" (extended-attributes incompatibility).
	PATH="/usr/bin:/bin:/usr/sbin:/sbin:$$PATH" xcodebuild -exportArchive \
		-archivePath $(ARCHIVE) \
		-exportOptionsPlist exportOptions.plist \
		-exportPath $(EXPORT) \
		-allowProvisioningUpdates
	@echo "IPA → $(EXPORT)/$(SCHEME).ipa  (upload via Transporter)"

package: archive ipa ## Archive + export an uploadable .ipa — needs a real teamID in exportOptions.plist