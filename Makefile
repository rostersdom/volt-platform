BINDIR ?= apps/bin
CFLAGS ?= -O2
QUICKJS_DIR ?=

BOOTSTRAP := bootstrap/volt-linux-x86_64
COMPILER_SOURCE := compiler/volt_main.volt
VOLT_STDLIB := $(wildcard vstd/*.volt)
COMPILER_SOURCES := $(wildcard compiler/*.volt) $(VOLT_STDLIB)
BROWSER_MODULES := $(wildcard browser/modules/*.volt)
GPU_MODULES := $(wildcard gpu/modules/*.volt)
TOOL_MODULES := $(wildcard tools/modules/*.volt)

.PHONY: browser browser-js browser-js-modern browser-media compiler verify-bootstrap cuda tools search launcher
browser: $(BINDIR)/browser

browser-js: $(BINDIR)/browser $(BINDIR)/volt-js
browser-js-modern: $(BINDIR)/browser
	@test -n "$(QUICKJS_DIR)" && test -r "$(QUICKJS_DIR)/quickjs.h" && test -r "$(QUICKJS_DIR)/quickjs-amalgam.c" || { echo "Set QUICKJS_DIR to an extracted QuickJS-NG amalgam (quickjs.h and quickjs-amalgam.c)." >&2; exit 1; }
	$(CC) $(CPPFLAGS) $(CFLAGS) -D_GNU_SOURCE -funsigned-char -c "$(QUICKJS_DIR)/quickjs-amalgam.c" -o $(BINDIR)/quickjs-ng.o
	$(CC) $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -Werror -DVOLT_QUICKJS -isystem "$(QUICKJS_DIR)" browser/workers/browser_js_worker.c $(BINDIR)/quickjs-ng.o -o $(BINDIR)/volt-js-modern $(LDFLAGS) -lseccomp -lm -pthread
browser-media: $(BINDIR)/browser $(BINDIR)/volt-media

compiler: volt
cuda: $(BINDIR)/cuda-smoke
tools: search launcher
search: $(BINDIR)/volt-search
launcher: $(BINDIR)/volt-launch

PREFIX ?= $(HOME)/.local
DATADIR ?= $(PREFIX)/share
.PHONY: install install-browser
install: install-browser
	install -Dm644 share/applications/volt-launcher.desktop "$(DESTDIR)$(DATADIR)/applications/volt-launcher.desktop"
	install -Dm644 share/mime/packages/volt.xml "$(DESTDIR)$(DATADIR)/mime/packages/volt.xml"

install-browser: export VOLT_INSTALL_BIN = $(PREFIX)/bin
install-browser: export VOLT_INSTALL_APPS = $(DATADIR)/applications
install-browser: browser
	install -Dm755 "$(BINDIR)/browser" "$$DESTDIR$$VOLT_INSTALL_BIN/volt-browser"
	@for worker in volt-js volt-js-modern volt-media; do \
		if [ -x "$(BINDIR)/$$worker" ]; then \
			install -m755 "$(BINDIR)/$$worker" "$$DESTDIR$$VOLT_INSTALL_BIN/$$worker" || exit; \
		fi; \
	done
	install -Dm644 share/applications/volt-browser.desktop "$$DESTDIR$$VOLT_INSTALL_APPS/volt-browser.desktop"
	# Escape the absolute path for both the Exec value and the sed replacement.
	@exe=$$(printf '%s\n' "$$VOLT_INSTALL_BIN/volt-browser" | sed 's/\\/\\\\\\\\/g; s/["`$$]/\\\\&/g; s/%/%%/g; s/[\\&|]/\\&/g'); \
		sed -i "s|^Exec=volt-browser |Exec=\"$$exe\" |" "$$DESTDIR$$VOLT_INSTALL_APPS/volt-browser.desktop"

volt: $(BOOTSTRAP) $(COMPILER_SOURCES) Makefile
	./$(BOOTSTRAP) $(COMPILER_SOURCE) -o $@

verify-bootstrap:
	mkdir -p compiler/.build
	PATH= ./$(BOOTSTRAP) $(COMPILER_SOURCE) -o compiler/.build/volt-first
	PATH= ./compiler/.build/volt-first $(COMPILER_SOURCE) -o compiler/.build/volt-second
	cmp compiler/.build/volt-first compiler/.build/volt-second

$(BINDIR)/browser: browser/browser.volt volt $(BROWSER_MODULES) $(VOLT_STDLIB)
	mkdir -p $(BINDIR)
	./volt $< -o $@

$(BINDIR)/volt-js: browser/workers/browser_js_worker.c
	mkdir -p $(BINDIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -Werror $< -o $@ $(LDFLAGS) -lduktape -lseccomp

$(BINDIR)/volt-media: browser/workers/browser_media_worker.c
	mkdir -p $(BINDIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) -Wall -Wextra -Werror $< -o $@ $(LDFLAGS) $$(pkg-config --cflags --libs libavformat libavcodec libavutil libswscale libswresample libseccomp)

$(BINDIR)/cuda-smoke: gpu/cuda_smoke.volt volt $(GPU_MODULES) $(VOLT_STDLIB)
	mkdir -p $(BINDIR)
	./volt $< -o $@

$(BINDIR)/volt-search: tools/volt_search.volt volt $(TOOL_MODULES) $(VOLT_STDLIB)
	mkdir -p $(BINDIR)
	./volt $< -o $@

$(BINDIR)/volt-launch: tools/volt_launcher.volt volt $(VOLT_STDLIB)
	mkdir -p $(BINDIR)
	./volt $< -o $@
