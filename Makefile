APP_NAME := Rvmp
BUILD_DIR := build
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS := $(APP_BUNDLE)/Contents
MACOS_DIR := $(CONTENTS)/MacOS
RESOURCES_DIR := $(CONTENTS)/Resources

.PHONY: build test app run install clean

build:
	swift build -c release

test:
	swift test

app: build
	rm -rf "$(APP_BUNDLE)"
	mkdir -p "$(MACOS_DIR)" "$(RESOURCES_DIR)"
	cp ".build/release/$(APP_NAME)" "$(MACOS_DIR)/$(APP_NAME)"
	cp "Resources/Info.plist" "$(CONTENTS)/Info.plist"
	printf 'APPL????' > "$(CONTENTS)/PkgInfo"
	codesign --force --deep -s - "$(APP_BUNDLE)"

run: app
	open "$(APP_BUNDLE)"

install: app
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(APP_BUNDLE)" "/Applications/$(APP_NAME).app"

clean:
	swift package clean
	rm -rf "$(BUILD_DIR)"
