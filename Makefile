PREFIX ?= /usr/local
BINARY = voyager-layers
BUILD_DIR = .build/release

.PHONY: build install uninstall clean

build:
	swift build -c release

install: build
	install -d $(PREFIX)/bin
	install -m 755 $(BUILD_DIR)/$(BINARY) $(PREFIX)/bin/$(BINARY)
	@echo ""
	@echo "  ✓ Installed to $(PREFIX)/bin/$(BINARY)"
	@echo "  Run: $(BINARY) --init"
	@echo ""

uninstall:
	rm -f $(PREFIX)/bin/$(BINARY)
	@echo "  ✓ Removed $(PREFIX)/bin/$(BINARY)"

clean:
	swift package clean
	rm -rf .build
