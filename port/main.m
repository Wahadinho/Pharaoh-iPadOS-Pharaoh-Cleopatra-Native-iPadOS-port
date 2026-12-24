// Pharaoh on the Mac: loads the game's data, binds its Windows imports to our functions and runs its own entry point on the main thread.
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <stdarg.h>
#include <sys/stat.h>
#include <sys/ucontext.h>
#include "pe_loader.h"
#include "port.h"
void eh32_standalone_init(void);

// ---- logging
void port_log(const char *f, ...) {
    char b[4000]; va_list a; va_start(a, f); vsnprintf(b, sizeof b, f, a); va_end(a);
    size_t n = strlen(b); while (n && (b[n - 1] == '\n' || b[n - 1] == '\r')) b[--n] = 0;
    fprintf(stderr, "[port %.2f] %s\n", port_seconds(), b);
}
static char root[1024]; const char *port_path(const char *p) { static char b[2][2048]; static int i; i ^= 1; if (p[0] == '/') return p; snprintf(b[i], sizeof b[i], "%s/%s", root, p); return b[i]; }
double port_seconds(void) { static uint64_t t0; uint64_t t = clock_gettime_nsec_np(CLOCK_UPTIME_RAW); if (!t0) t0 = t; return (t - t0) / 1e9; }
int port_trace(const char *t) {
    const char *e = getenv("TRACE"); if (!e) return 0; if (!strcmp(e, "all")) return 1; size_t n = strlen(t);
    for (const char *p = e; (p = strstr(p, t)); p++) if ((p == e || p[-1] == ',') && (!p[n] || p[n] == ',')) return 1;
    return 0;
}
void port_backtrace(void) {                    // translated functions keep their names, so the host's stack is the game's
    void *f[400]; int n = backtrace(f, 400); char **s = backtrace_symbols(f, n);
    for (int i = 1; i < n && i <= 40; i++) { char *p = strstr(s[i], "0x"); p = p ? strchr(p, ' ') : s[i]; fprintf(stderr, "    %s\n", p ? p : s[i]); }
    free(s);
}
void port_unimplemented(const char *n) {
    fprintf(stderr, "[port] %s is not written yet; arguments %08X %08X %08X %08X %08X %08X\n", n, A32(0), A32(1), A32(2), A32(3), A32(4), A32(5)); port_backtrace();
}
static int in_app;      // started as Pharaoh.app, not from the project's folder
static void tell(void) {      // an app that just vanishes tells the player nothing. Another program shows this: this one is past it
    if (!in_app || getenv("INPUT") || getenv("BEHIND")) return;
    char *say[] = { "/usr/bin/osascript", "-e", "if button returned of (display alert \"Pharaoh stopped\" message \"Something went wrong. The end of its log says what.\" as critical buttons {\"Show Log\", \"OK\"} default button 2) is \"Show Log\" then do shell script \"open ~/Library/Logs/Pharaoh.log\"", 0 };
    extern char **environ; pid_t p; posix_spawn(&p, say[0], 0, 0, say, environ);
}
static void crashed(int sig, siginfo_t *si, void *u) {
    static volatile int once; if (once++) _exit(9);
    tell();
    uint64_t a = (uint64_t)si->si_addr, g = a - RECOMP_MEM_BASE; ucontext_t *uc = u; uint64_t pc = uc->uc_mcontext->__ss.__pc; Dl_info d; const char *n = dladdr((void *)pc, &d) && d.dli_sname ? d.dli_sname : "?";
    fprintf(stderr, "[port] signal %d at %p, guest address %08llX, in sub_%08X (last import %s), %s thread, at %s\n  eax %08X ecx %08X edx %08X ebx %08X esp %08X ebp %08X esi %08X edi %08X\n", sig, si->si_addr, g >> 32 ? 0 : g, g_cur_func, g_cur_import ? g_cur_import : "-", pthread_main_np() ? "main" : "another", n, g_eax, g_ecx, g_edx, g_ebx, g_esp, g_ebp, g_esi, g_edi);
    port_backtrace(); _exit(9);
}
recomp_func_t port_lookup(uint32_t va) {       // an address that is neither a translated function nor an import
    if (recomp_eh_jump_hook) recomp_eh_jump_hook(va);        // does not return if a live body continues there
    fprintf(stderr, "[port] call to %08X, which is no function, from sub_%08X\n", va, g_cur_func); port_backtrace(); return NULL;
}

// ---- the translated DLLs. Those the game imports load first; Miles loads its MP3 plug-in itself.
static uint32_t dll_base[16];
uint32_t port_proc_address(uint32_t base, uint32_t name) {
    char ord[16]; const char *n = name < 0x10000 ? (snprintf(ord, sizeof ord, "#%u", name), ord) : hle_ptr(name);
    for (int i = 0; port_dlls[i].name; i++) if (base && dll_base[i] == base) for (const port_export_t *x = port_dlls[i].exports; x->name; x++) if (!strcmp(x->name, n)) return x->va;
    return 0;
}
static uint32_t resolve(const char *n) {
    for (int i = 0; port_dlls[i].name; i++) for (const port_export_t *x = port_dlls[i].exports; x->name; x++) if (dll_base[i] && !strcmp(x->name, n)) return x->va;
    uint32_t v = hle_resolve(n); if (!v && port_trace("imports")) port_log("not written: %s", n);
    return v ? v : hle_resolve_or_stub(n);     // a call to one of these stops the program and names it
}
static void load_dll(int i) {
    pe_image img; char g[300]; if (recomp_pe_map(port_path(port_dlls[i].path), &img)) hle_fatal("cannot load %s", port_dlls[i].path);
    snprintf(g, sizeof g, "C:\\game\\%s", !strcmp(port_dlls[i].name, "mp3dec") ? "MP3DEC.ASI" : port_dlls[i].name); if (!strchr(g + 8, '.')) strlcat(g, ".dll", sizeof g);
    hle_module_add(g, img.base, img.resource_rva, img.resource_size, 0); recomp_pe_bind(&img, resolve); dll_base[i] = img.base;
    uint32_t a[3] = { img.base, 1, 1 }, ok = hle_call_guest(img.entry, 3, a); port_log("%s at %08X, DllMain %s", port_dlls[i].name, img.base, ok ? "ok" : "FAILED");
}
uint32_t hle_resolve_nth(const char *name, int nth);
static void u_LoadLibraryA(void) {
    const char *n = ASTR(0) ? ASTR(0) : "", *b = n; for (const char *p = n; *p; p++) if (*p == '\\' || *p == '/') b = p + 1; const char *e = strrchr(b, '.'); size_t z = e ? (size_t)(e - b) : strlen(b);
    for (int i = 0; port_dlls[i].name; i++) if (strlen(port_dlls[i].name) == z && !strncasecmp(port_dlls[i].name, b, z)) { if (!dll_base[i]) load_dll(i); RET(dll_base[i], 1); }
    if (e && (!strcasecmp(e, ".asi") || !strcasecmp(e, ".m3d") || !strcasecmp(e, ".flt"))) { hle_set_last_error(126); RET(0, 1); }      // Miles' other plug-ins are absent
    recomp_lookup_import(hle_resolve_nth("LoadLibraryA", 1))();
}
static const win32hle_shim port_load[] = { { "LoadLibraryA", u_LoadLibraryA }, { 0, 0 } };

static void on_exit_(int code) { port_log("exit %d", code); }
// What the program reads is under root: the project's folder, or the app's Resources, where build.sh puts the same files. Settings and saves go to
// port_user_folder. An app must not write inside itself: there it is the Mac's own place for them.
char port_user_folder[1024];
static void find_folders(void) { @autoreleasepool {
    NSBundle *b = NSBundle.mainBundle; in_app = [b.bundlePath.pathExtension isEqual:@"app"]; const char *test = getenv("PORT_USER"); if (test) mkdir(test, 0755), realpath(test, port_user_folder);
    if (in_app) {
        NSFileManager *f = NSFileManager.defaultManager; NSString *lib = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES)[0], *user = [lib stringByAppendingPathComponent:@"Application Support/Pharaoh"], *log = [lib stringByAppendingPathComponent:@"Logs/Pharaoh.log"];
        if (!test) [f createDirectoryAtPath:user withIntermediateDirectories:YES attributes:nil error:nil], strlcpy(port_user_folder, user.fileSystemRepresentation, sizeof port_user_folder);
        [f createDirectoryAtPath:log.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil]; int d = open(getenv("PORT_LOG") ?: log.fileSystemRepresentation, O_WRONLY | O_CREAT | O_TRUNC, 0644); if (d >= 0) dup2(d, 2), dup2(d, 1), close(d);
        [NSUserDefaults.standardUserDefaults addSuiteNamed:@"pharaoh"];      // the Mac settings made while playing with port/play.sh
        chdir(b.resourcePath.fileSystemRepresentation);
    } else if (!test) mkdir("work/port/user", 0755), realpath("work/port/user", port_user_folder);
    realpath(".", root);
} }
int main(int argc, char **argv) {
    find_folders(); setvbuf(stderr, 0, _IOLBF, 0); port_seconds();
    struct sigaction sa = { 0 }; sa.sa_sigaction = crashed; sa.sa_flags = SA_SIGINFO | SA_ONSTACK; static char alt[1 << 20]; stack_t ss = { alt, sizeof alt, 0 }; sigaltstack(&ss, 0);
    int sigs[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP, SIGABRT }; for (int i = 0; i < 6; i++) sigaction(sigs[i], &sa, 0);
    port_screen_start(); hle_mem_init(); win32hle_trace = port_trace("calls");
    const win32hle_shim *all[] = { port_load, port_user, port_gdi, port_stubs, win32hle_dsound, win32hle_ddraw, win32hle_kernel32, win32hle_kernel32_ext, win32hle_kernel32_crt, win32hle_module, win32hle_user32, win32hle_winmm, win32hle_ole32, win32hle_advapi32 };
    for (size_t i = 0; i < sizeof all / sizeof *all; i++) win32hle_register(all[i]);       // the first one registered under a name wins
    hle_dsound_register_com(); eh32_standalone_init();
    // the game's own files are never written: what it saves goes to a folder of its own (PORT_USER: a test's), which lies over them
    const char *full = port_user_folder; char cwd[1024], args[500] = "\"C:\\game\\Pharaoh.exe\"";
    if (access(full, W_OK) || !realpath("original/game", cwd)) hle_fatal("no original/game, or nothing can be written to %s", full);
    hle_set_drive('c', "original"); hle_set_overlay("original", full);
    char inf[1100]; snprintf(inf, sizeof inf, "%s/game/Pharaoh.inf", full); port_new_player = access(inf, F_OK) != 0;
    for (int i = 1; i < argc; i++) strlcat(args, " ", sizeof args), strlcat(args, argv[i], sizeof args);
    hle_set_command_line(args); hle_set_pump_hook(port_screen_pump); hle_on_exit = on_exit_; hle_mark_main_thread();
    mach_enter();
    for (int i = 0; port_dlls[i].name; i++) if (strcmp(port_dlls[i].name, "mp3dec")) load_dll(i);
    pe_image img; if (recomp_pe_map("original/game/Pharaoh.exe", &img)) hle_fatal("cannot load the game");
    hle_module_add("C:\\game\\Pharaoh.exe", img.base, img.resource_rva, img.resource_size, 1); recomp_pe_bind(&img, resolve); chdir(cwd);
    hle_call_guest(img.entry, 0, NULL);        // the game's C runtime start, which calls WinMain
    port_log("the entry point returned"); return 0;
}
