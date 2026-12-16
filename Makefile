PREFIX ?= $(HOME)/.local/bin

.PHONY: build test install uninstall clean

build:
	swift build -c release

test:
	swift test

install: build
	mkdir -p "$(PREFIX)"
	cp ".build/release/rvmp" "$(PREFIX)/rvmp"

uninstall:
	rm -f "$(PREFIX)/rvmp"

clean:
	swift package clean
