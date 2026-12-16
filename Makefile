PREFIX ?= $(HOME)/.local/bin
COMPLETION_DIR ?= $(HOME)/.zsh/completions

.PHONY: build test install uninstall clean completion

build:
	swift build -c release

test:
	swift test

install: build
	mkdir -p "$(PREFIX)"
	rm -f "$(PREFIX)/rvmp"
	cp ".build/release/rvmp" "$(PREFIX)/rvmp"

completion:
	mkdir -p "$(COMPLETION_DIR)"
	cp scripts/_rvmp "$(COMPLETION_DIR)/_rvmp"
	@echo "Add this to ~/.zshrc if missing: fpath=($(COMPLETION_DIR) \$$fpath)"

uninstall:
	rm -f "$(PREFIX)/rvmp"
	rm -f "$(COMPLETION_DIR)/_rvmp"

clean:
	swift package clean
