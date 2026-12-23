# Build the Mac game from the project folder: make -f port/Makefile. build.sh makes the translated code first.
PC := third_party/pcrecomp/runtime
W := $(PC)/win32hle
O := work/port/obj
G := work/port/gen
BIN := work/port/pharaoh
DLLS ?= mss32 mp3dec binkw32 smackw32
CF := -arch arm64 -std=gnu11 -O2 -g -Wall -Wno-unused-function -Wno-pointer-sign -Wno-comment -fwrapv -fno-strict-aliasing -DRECOMP_MEM_BASE=0x100000000000ull -DEH32_STANDALONE $(shell cat port/lift.flags) -I$(G) -I$(PC)/recomp32 -I$(W) -Iport
OURS := main.o screen.o menus.o gdi.o stubs.o coreaudio.o
THEIRS := hle_path.o ole32.o advapi32.o pe_loader.o dsound.o
PATCHED := guest_mem.o host_lite.o module.o kernel32_crt.o kernel32.o kernel32_ext.o user32.o ddraw.o winmm.o
OBJ := $(addprefix $(O)/,$(OURS) $(THEIRS) $(PATCHED) eh_mac.o tables.o)
GAME = $(wildcard work/lift/obj2/recomp_0*.o) $(foreach d,$(DLLS),$(wildcard work/lift/dll/$(d)/obj/*.o))
$(BIN): $(OBJ) $(GAME)
	echo $(OBJ) $(GAME) | tr ' ' '\n' > $(O)/link.txt
	xcrun clang -arch arm64 -Wl,-no_compact_unwind -Wl,-stack_size,0x10000000 -o $@ -filelist $(O)/link.txt -framework AppKit -framework Carbon -framework QuartzCore -framework CoreText -framework CoreGraphics -framework IOSurface -framework AudioToolbox
$(O)/%.o: port/%.c port/port.h | $(G)/stamp
	xcrun clang $(CF) -c $< -o $@
$(O)/%.o: port/%.m port/port.h port/keys.inc | $(G)/stamp
	xcrun clang $(CF) -fobjc-arc -c $< -o $@
$(addprefix $(O)/,$(THEIRS)): $(O)/%.o: $(W)/%.c | $(G)/stamp
	xcrun clang $(CF) -w -c $< -o $@
$(addprefix $(O)/,$(PATCHED) tables.o eh_mac.o): $(O)/%.o: $(G)/%.c | $(G)/stamp
	xcrun clang $(CF) -w -c $< -o $@
# the runtime's unpatched files are copied, so that every source of ours lies in one folder
$(G)/guest_mem.c: $(W)/guest_mem.c | $(G)/stamp
	cp $< $@
$(G)/tables.c: port/link_tables.py $(wildcard work/lift/dll/*.entries.json) work/lift/gen2/recomp_dispatch.c | $(G)/stamp
	python3 $< $@ $(DLLS)
$(G)/host_lite.c $(G)/module.c $(G)/kernel32_crt.c $(G)/kernel32.c $(G)/kernel32_ext.c $(G)/user32.c $(G)/ddraw.c $(G)/winmm.c $(G)/eh_mac.c $(G)/recomp_types.h: $(G)/stamp ;
$(OBJ): $(G)/recomp_types.h port/lift.flags
$(G)/stamp: port/patch_runtime.py port/make_eh_mac.py
	mkdir -p $(O) $(G) && python3 port/patch_runtime.py $(G) && python3 port/make_eh_mac.py $(G)/eh_mac.c && touch $@
.SECONDARY:
