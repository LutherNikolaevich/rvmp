APP_NAME := Rvmp
BUILD_DIR := build
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS := $(APP_BUNDLE)/Contents
MACOS_DIR := $(CONTENTS)/MacOS
RESOURCES_DIR := $(CONTENTS)/Resources
SIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/"Rvmp Dev"/ {rvmp=$$2} /"Apple Development:/ {if (!dev) dev=$$2} END {if (rvmp) print rvmp; else if (dev) print dev}')

.PHONY: build test icon app run install clean

build:
	swift build -c release

test:
	swift test

icon:
	swift scripts/generate-icon.swift

app: build
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(MACOS_DIR)" "$(RESOURCES_DIR)"
	cp ".build/release/$(APP_NAME)" "$(MACOS_DIR)/$(APP_NAME)"
	cp "Resources/Info.plist" "$(CONTENTS)/Info.plist"
	cp "Resources/AppIcon.icns" "$(RESOURCES_DIR)/AppIcon.icns"
	@if [ -n "$(SIGN_IDENTITY)" ]; then \
		echo "Signing $(APP_BUNDLE) with $(SIGN_IDENTITY)"; \
		codesign --force --deep -s "$(SIGN_IDENTITY)" "$(APP_BUNDLE)"; \
	else \
		echo "Warning: ad-hoc signing $(APP_BUNDLE) (Accessibility permission resets on rebuild). Create a 'Rvmp Dev' Code Signing cert or pass SIGN_IDENTITY."; \
		codesign --force --deep -s - "$(APP_BUNDLE)"; \
	fi

run: app
	open "$(APP_BUNDLE)"

install: app
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(APP_BUNDLE)" "/Applications/$(APP_NAME).app"

clean:
	swift package clean
	rm -rf "$(BUILD_DIR)"
