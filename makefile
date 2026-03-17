PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
MANDIR ?= $(PREFIX)/share/man

build:
	odin build .$(if $(filter true,$(DEBUG)), -debug) -out:silkscreen

run: build
	./silkscreen

install: build
	install -Dm755 silkscreen "$(DESTDIR)$(BINDIR)/silkscreen"
