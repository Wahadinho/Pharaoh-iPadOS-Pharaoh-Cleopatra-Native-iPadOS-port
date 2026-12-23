/* The registers and the 4 GB guest window, with Pharaoh.exe's sections in place. */
#include "guest.h"
struct recomp_machine g_machine; uint32_t g_fs_base, g_gs_base, g_es_base, g_cs_base, g_ds_base, g_ss_base;
double g_stbuf[X87_RING], *g_stp = g_stbuf + X87_RING / 2; int64_t g_sti64buf[X87_RING], *g_sti64p = g_sti64buf + X87_RING / 2;
void recomp_x87_recentre(void) { double v[8]; int64_t w[8]; memcpy(v, g_stp, sizeof v), memcpy(w, g_sti64p, sizeof w); g_stp = g_stbuf + X87_RING / 2, g_sti64p = g_sti64buf + X87_RING / 2; memcpy(g_stp, v, sizeof v), memcpy(g_sti64p, w, sizeof w); }
uint32_t g_mxcsr = 0x1f80; uint16_t g_fpu_cw = 0x27f, g_seg_cs = 0x23, g_seg_ds = 0x2b, g_seg_es = 0x2b, g_seg_fs = 0x53, g_seg_gs = 0x2b, g_seg_ss = 0x2b; uint64_t g_mm[8];
__attribute__((aligned(16))) xmm_t g_xmm[8];
/* Frames matter only when an exception is raised, and this host stops there. */
void recomp_eh_push(recomp_ehframe_t *f) { (void)f; }
void recomp_eh_pop(recomp_ehframe_t *f) { (void)f; }
static const struct { uint32_t va, raw, size; } SECTION[] = {
#include "sections.inc"
};
int guest_map(const char *exe) {
    void *want = (void *)(uintptr_t)RECOMP_MEM_BASE;
    if (mmap(want, 1ull << 32, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE | MAP_FIXED, -1, 0) != want) return perror("mmap"), 0;
    FILE *f = fopen(exe, "rb"); if (!f) return perror(exe), 0;
    if (fread((void *)ADDR(0x400000), 1, 0x1000, f) != 0x1000) return 0;
    for (unsigned i = 0; i < sizeof SECTION / sizeof *SECTION; i++)
        if (fseek(f, SECTION[i].raw, SEEK_SET) || fread((void *)ADDR(SECTION[i].va), 1, SECTION[i].size, f) != SECTION[i].size) return fprintf(stderr, "%s: short section\n", exe), 0;
    fclose(f);
    g_fs_base = 0x7efdd000; MEM32(g_fs_base) = 0xffffffff; MEM32(g_fs_base + 0x18) = g_fs_base; g_esp = 0x7f000000; return 1;
}
