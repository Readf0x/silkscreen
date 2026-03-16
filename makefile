PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
MANDIR ?= $(PREFIX)/share/man

build:
	odin build . -out:silkscreen

debug:
	odin build . -debug -out:silkscreen

install: build
	install -Dm755 silkscreen "$(DESTDIR)$(BINDIR)/silkscreen"
