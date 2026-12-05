SHELL := /bin/bash

PROJECT := VirtualTabletPad.xcodeproj
SCHEME := MacHost
MAC_PRODUCT := VirtualTabletPad.app
CONFIG ?= Release
DERIVED ?= /tmp/VirtualTabletPadBuild
UPLOADS ?= $(CURDIR)/build/vpad_uploads
XCODEGEN ?= $(if $(shell command -v xcodegen 2>/dev/null),$(shell command -v xcodegen 2>/dev/null),$(error xcodegen is not installed. Please install it with 'brew install xcodegen'))

# Prefer a local Apple Development certificate so macOS preserves Accessibility
# and Keychain trust across rebuilds; fall back to ad-hoc ("-") in CI or when
# no local certificate exists.
ifeq ($(CI),)
MAC_SIGN_IDENTITY ?= $(or $(shell security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -n1),-)
MAC_TEAM ?= $(if $(filter -,$(MAC_SIGN_IDENTITY)),,$(shell security find-certificate -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null | sed -n 's/.*OU=\([^/]*\).*/\1/p' | head -n1))
else
MAC_SIGN_IDENTITY ?= -
MAC_TEAM ?=
endif

IPAD_CONFIG ?= Debug
IPAD_DERIVED ?= /tmp/VirtualTabletPadiPad
IPAD_PRODUCT := $(IPAD_DERIVED)/Build/Products/$(IPAD_CONFIG)-iphonesimulator/$(MAC_PRODUCT)
IPAD_DEVICE_DERIVED ?= /tmp/VirtualTabletPadiPadDevice
IPAD_SIM ?=

.PHONY: help generate test build run run-dev inspector ipad-build ipad-device-build ipad-install ipad-smoke latency-bench package-dmg clean

help:
	@printf '%s\n' \
	  'make generate         - regenerate VirtualTabletPad.xcodeproj with XcodeGen' \
	  'make test             - run the VPadProtocol test suite' \
	  'make build            - build VirtualTabletPad and stage build/VirtualTabletPad.app' \
	  'make run              - launch the staged Mac app (default ~/Downloads uploads)' \
	  'make run-dev          - launch the Mac app with uploads in build/vpad_uploads' \
	  'make inspector        - build and run the Tablet Event Inspector tool' \
	  'make ipad-build       - build VirtualTabletPad for the iOS Simulator' \
	  'make ipad-device-build - compile-check VirtualTabletPad for a generic iOS device' \
	  'make ipad-install     - install/launch on IPAD_SIM=<simulator UDID>' \
	  'make ipad-smoke       - launch with VPAD_AUTO_SMOKE=1 (debug simulator)' \
	  'make clean            - remove staged app, uploads and /tmp build dirs'

generate:
	$(XCODEGEN) generate --spec project.yml

test: generate
	cd Packages/VPadProtocol && swift test --disable-sandbox --scratch-path /tmp/VPadProtocolBuild
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -destination 'platform=macOS' test

build: generate
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) \
	  -destination 'generic/platform=macOS' \
	  -derivedDataPath $(DERIVED) \
	  -clonedSourcePackagesDirPath $(DERIVED)/SourcePackages \
	  CODE_SIGN_IDENTITY="$(MAC_SIGN_IDENTITY)" \
	  DEVELOPMENT_TEAM="$(MAC_TEAM)" \
	  build
	# Verify the build product outside the file-provider-managed workspace.
	codesign --verify --deep --strict $(DERIVED)/Build/Products/$(CONFIG)/$(MAC_PRODUCT)
	mkdir -p build
	rm -rf build/$(MAC_PRODUCT) build/MacHost.app
	ditto --norsrc --noextattr $(DERIVED)/Build/Products/$(CONFIG)/$(MAC_PRODUCT) build/$(MAC_PRODUCT)
	@xattr -cr build/$(MAC_PRODUCT) || true
	@echo "Built build/$(MAC_PRODUCT) (signed build verified in $(DERIVED))"

run: build
	@xattr -cr build/$(MAC_PRODUCT) || true
	open -n build/$(MAC_PRODUCT)

run-dev: build
	@xattr -cr build/$(MAC_PRODUCT) || true
	mkdir -p "$(UPLOADS)"
	open -n build/$(MAC_PRODUCT) --env VPAD_UPLOADS_DIR="$(UPLOADS)"

inspector:
	mkdir -p build
	swiftc -O -framework AppKit -framework SwiftUI Tools/TabletEventInspector/main.swift -o build/TabletEventInspector
	./build/TabletEventInspector

latency-bench:
	mkdir -p build
	swiftc -O -framework Foundation -framework Network -framework CryptoKit -framework Security \
	  Packages/VPadProtocol/Sources/VPadProtocol/VPadConstants.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/VPadPacket.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/VPadFrames.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/LatencyMetrics.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/ReplayWindow.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/IdentityKey.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/Pairing.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/Handshake.swift \
	  Packages/VPadProtocol/Sources/VPadProtocol/CryptoManager.swift \
	  Tools/latency-bench/main.swift -o build/latency-bench
	./build/latency-bench --self-test

ipad-build: generate
	xcodebuild -project $(PROJECT) -scheme iPadClient -configuration $(IPAD_CONFIG) \
	  -destination 'generic/platform=iOS Simulator' \
	  -derivedDataPath $(IPAD_DERIVED) \
	  -clonedSourcePackagesDirPath $(IPAD_DERIVED)/SourcePackages \
	  build CODE_SIGNING_ALLOWED=NO
	@echo "Built $(IPAD_PRODUCT)"

ipad-device-build: generate
	xcodebuild -project $(PROJECT) -scheme iPadClient -configuration $(IPAD_CONFIG) \
	  -destination 'generic/platform=iOS' \
	  -derivedDataPath $(IPAD_DEVICE_DERIVED) \
	  -clonedSourcePackagesDirPath $(IPAD_DEVICE_DERIVED)/SourcePackages \
	  build CODE_SIGNING_ALLOWED=NO

ipad-install: ipad-build
	@test -n "$(IPAD_SIM)" || (echo "Set IPAD_SIM=<simulator UDID>" >&2; exit 1)
	xcrun simctl boot "$(IPAD_SIM)" 2>/dev/null || true
	xcrun simctl install "$(IPAD_SIM)" "$(IPAD_PRODUCT)"
	xcrun simctl launch "$(IPAD_SIM)" com.vpad.iPadClient

ipad-smoke:
	@test -n "$(IPAD_SIM)" || (echo "Set IPAD_SIM=<booted simulator UDID>" >&2; exit 1)
	SIMCTL_CHILD_VPAD_AUTO_SMOKE=1 xcrun simctl launch "$(IPAD_SIM)" com.vpad.iPadClient

package-dmg: build
	mkdir -p build/dmg-staging
	rm -rf build/dmg-staging/* build/VirtualTabletPad.dmg
	cp -R build/$(MAC_PRODUCT) build/dmg-staging/
	ln -s /Applications build/dmg-staging/Applications
	hdiutil create -volname "VirtualTabletPad" -srcfolder build/dmg-staging -ov -format UDZO build/VirtualTabletPad.dmg
	shasum -a 256 build/VirtualTabletPad.dmg > build/VirtualTabletPad.dmg.sha256
	@echo "Packaged build/VirtualTabletPad.dmg"

clean:
	rm -rf build/VirtualTabletPad.app build/MacHost.app build/vpad_uploads
	rm -rf /tmp/VirtualTabletPadBuild /tmp/VirtualTabletPadBuildDebug /tmp/VPadProtocolBuild
	rm -rf /tmp/VirtualTabletPadiPad /tmp/VirtualTabletPadiPadDevice
