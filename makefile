PREFIX      ?= /usr/local
BINDIR      ?= $(PREFIX)/bin
MANDIR      ?= $(PREFIX)/share/man
BASHCOMPDIR ?= $(PREFIX)/share/bash-completion/completions
ZSHCOMPDIR  ?= $(PREFIX)/share/zsh/site-functions
FISHCOMPDIR ?= $(PREFIX)/share/fish/vendor_completions.d

VERSIONSTR ?= silkscreen version 0.1.0, built from commit $$(git rev-parse --short HEAD) on $$(git branch --show-current)

silkscreen: $(wildcard src/*.odin)
	odin build src$(if $(filter true,$(DEBUG)), -debug) -out:silkscreen \
		-define:VERSION="$(VERSIONSTR)"

build: silkscreen

install: build
	install -Dm755 silkscreen "$(DESTDIR)$(BINDIR)/silkscreen"
	install -Dm644 static/silkscreen.1 "$(DESTDIR)$(MANDIR)/man1/silkscreen.1"
	# install -Dm644 static/silkscreen.bash "$(DESTDIR)$(BASHCOMPDIR)/silkscreen"
	# install -Dm644 static/silkscreen.zsh "$(DESTDIR)$(ZSHCOMPDIR)/_silkscreen"
	# install -Dm644 static/silkscreen.fish "$(DESTDIR)$(FISHCOMPDIR)/silkscreen.fish"
