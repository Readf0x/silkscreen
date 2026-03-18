PREFIX ?= /usr/local
BINDIR ?= $(PREFIX)/bin
MANDIR ?= $(PREFIX)/share/man

silkscreen: $(wildcard src/*.odin)
	odin build src$(if $(filter true,$(DEBUG)), -debug) -out:silkscreen

build: silkscreen

run: build
	./silkscreen

install: build
	install -Dm755 silkscreen "$(DESTDIR)$(BINDIR)/silkscreen"
