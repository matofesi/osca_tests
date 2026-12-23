# make          assemble everything into build/*.flx
# make test     run all programs in osca_headless, compare with ref/*.png
# make ref      accept the current pictures as the new references
# make flx      copy the built programs to flx/ (pre-built files in the repository)
# make run P=copbars    show one program in the emulator window
PROGS := $(patsubst src/%.asm,%,$(wildcard src/*.asm))
FLX   := $(PROGS:%=build/%.flx)

all: $(FLX)

build/%.flx: src/%.asm $(wildcard lib/*)
	@mkdir -p build
	@pasmo -I lib -I src $< $@ build/$*.sym > build/$*.log 2>&1 || { grep -v 'never used' build/$*.log; rm -f $@; exit 1; }
	@echo "$@  $$(stat -c %s $@) bytes"

test: all
	tools/runtests.py $(P)
ref: all
	tools/runtests.py --accept $(P)
run: all
	flatpak run --filesystem=$(CURDIR) io.github.osca_emu --send-run $(CURDIR)/build/$(P).flx
build/hiresi.flx: src/hires.asm
flx: all
	@mkdir -p flx
	cp $(FLX) flx/
clean:
	rm -rf build
.PHONY: all flx test ref run clean
