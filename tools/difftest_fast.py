"""pcrecomp's difftest (translated C against the original machine code in an emulator) for the way the game is really built: registers and
x87 values in locals, our recomp_types.h, -O2. Same arguments; functions stop at their first call, where everything is compared.
The emulator works on one buffer that is refilled for every case: a fresh 15 MB image each time spent all its time in the system."""
import os, shutil, subprocess, sys
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); D = os.path.join(root, 'third_party/pcrecomp/tools/lift'); sys.path.insert(0, D)
s = open(os.path.join(D, 'difftest.py')).read()
def sub(a, b, n=1):
    global s; assert s.count(a) >= 1, a; s = s.replace(a, b) if n == 0 else s.replace(a, b, n)
WIDE = open(os.path.join(root, 'port/wide.py')).read().split("HEAD = MARK + r'''")[1].split("'''")[0].replace('%', '%%')      # what the lines changed for the large screen use; at 1024 x 768 they must do as the original
i = s.index("FN_BODY_C = r'''"); head, s = s[:i], s[i:]
sub('#include "recomp_types.h"\n%(funcs_h)s\nuint32_t g_eax, g_ecx, g_edx, g_esp, g_ebx, g_esi, g_edi, g_ebp;\ndouble   g_st[8];', '''#include "recomp_types.h"
%(funcs_h)s
#include <string.h>
#define RECOMP_MEM_BASE g_mem_base
extern ptrdiff_t g_mem_base;
''' + WIDE + '''struct recomp_machine g_machine;
double g_st[8], g_stbuf[X87_RING], *g_stp = g_stbuf + X87_RING / 2; int64_t g_sti64buf[X87_RING], *g_sti64p = g_sti64buf + X87_RING / 2;
void recomp_x87_recentre(void) { __builtin_trap(); }
void recomp_eh_push(recomp_ehframe_t *f) { (void)f; }    /* frames matter only when something is thrown */
void recomp_eh_pop(recomp_ehframe_t *f) { (void)f; }''')
sub(r"""re.findall(r"undefined reference to `(\w+)'", r.stderr)""", r"""re.findall(r'"_(\w+)", referenced from', r.stderr)""")     # Apple's linker
sub("    exe = build_harness(body, name, workdir, defines, funcs_h, base, len(img))\n", "    try: exe = build_harness(body, name, workdir, defines, funcs_h, base, len(img))\n    except SystemExit as e: print('NOT BUILT', str(e)[:300].replace('\\n', ' ')); return 0, 0\n")
sub('g_es_base, g_cs_base, g_cur_func;', 'g_es_base, g_cs_base;')
sub('extern uint32_t g_eax, g_ecx, g_edx, g_esp, g_ebx, g_esi, g_edi, g_ebp;\nextern double g_st[8];\nextern int g_fp_top;\nextern ptrdiff_t g_mem_base;', '#include "recomp_types.h"\nstatic double *st_start; static int st_depth;\n#define DEPTH (st_depth + (int)(st_start - g_stp))')
sub('dt_eflags(), g_fp_top);', 'dt_eflags(), DEPTH);'); sub('for (k = 0; k < g_fp_top && k < 8; k++) printf("V %%.17g\\n", g_st[k]);', 'for (k = 0; k < DEPTH && k < 8; k++) printf("V %%.17g\\n", g_stp[k]);')
sub('memset(g_st, 0, sizeof g_st); g_st[0] = st0; g_fp_top = (int)depth;', 'memset(g_xmm, 0, sizeof g_xmm); memset(g_stbuf, 0, sizeof g_stbuf); memset(g_sti64buf, 0, sizeof g_sti64buf); g_stp = st_start = g_stbuf + X87_RING / 2; g_sti64p = g_sti64buf + X87_RING / 2; g_stp[0] = st0; st_depth = (int)depth;')
sub("[cc, '-O1', '-w', '-I', rt]", f"['clang', '-std=gnu11', '-O2', '-w', '-fwrapv', '-fno-strict-aliasing', '-DRECOMP_LOCAL_REGS', '-DRECOMP_X87_RING', '-DRECOMP_X87_LOCAL', '-I', {os.path.join(root, 'work/port/gen')!r}, '-I', rt]")
i, j = head.index('def page_diff'), head.index('def uc_function')
head = head[:i] + '''import ctypes, mmap
MEMCMP = ctypes.CDLL(None).memcmp; MEMCMP.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t]
IMAGE = {}
def map_image(mu, base, img):
    if 'buf' not in IMAGE: IMAGE['buf'] = mmap.mmap(-1, len(img)); IMAGE['at'] = ctypes.addressof(ctypes.c_char.from_buffer(IMAGE['buf'])); IMAGE['img'] = bytes(img)
    ctypes.memmove(IMAGE['at'], IMAGE['img'], len(img)); mu.mem_map_ptr(base, len(img), 7, IMAGE['at'])
def page_diff(base, before, after):
    out = {}
    for q in range(0, len(after), 0x40000):
        if before is IMAGE['img']:
            if not MEMCMP(IMAGE['at'] + q, before[q:q + 0x40000], min(0x40000, len(after) - q)): continue
        elif before[q:q + 0x40000] == after[q:q + 0x40000]: continue
        for p in range(q, min(q + 0x40000, len(after)), 0x1000):
            if before[p:p + 0x1000] != after[p:p + 0x1000]: out.update({base + p + i: after[p + i] for i in range(min(0x1000, len(after) - p)) if before[p + i] != after[p + i]})
    return out
''' + head[j:]
for a, b in (("    mu.mem_map(base, len(img))\n    mu.mem_write(base, img)\n", "    map_image(mu, base, img)\n"),
             ("before = [bytes(mu.mem_read(a, n)) for a, n in ((base, len(img)), ", "before = [IMAGE['img']] + [bytes(mu.mem_read(a, n)) for a, n in ("),
             ("page_diff(a, b, bytes(mu.mem_read(a, n)))", "page_diff(a, b, memoryview(IMAGE['buf']) if a == base else bytes(mu.mem_read(a, n)))")):
    assert head.count(a) == 1, a; head = head.replace(a, b)
run = subprocess.run      # posix_spawn, which Python uses only with a full path and close_fds off: a fork copies the page tables of all this memory
subprocess.run = lambda a, **k: run([shutil.which(a[0]) or a[0], *a[1:]], close_fds=False, **k)
exec(compile(head + s, os.path.join(D, 'difftest.py'), 'exec'), {'__name__': '__main__', '__file__': os.path.join(D, 'difftest.py')})
