#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <execinfo.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdarg.h>
#include <sys/stat.h>
#include <sys/ucontext.h>
#include "pe_loader.h"
#include "port.h"

void eh32_standalone_init(void);
UIViewController *ios_create_launcher_vc(char *out_docs_root, size_t max_len, void (^onPlayBlock)(void));
int ios_get_debug_log_enabled(void);
void ios_init_prefs_and_log(const char *docs_root);

static char root[1024];
static int g_stderr_redirected = 0;
char port_user_folder[1024];

void port_log(const char *f, ...) {
    char b[4000]; va_list a; va_start(a, f); vsnprintf(b, sizeof b, f, a); va_end(a);
    size_t n = strlen(b); while (n && (b[n - 1] == '\n' || b[n - 1] == '\r')) b[--n] = 0;
    fprintf(stderr, "[pharaoh %.2f] %s\n", port_seconds(), b); fflush(stderr);
    if (!g_stderr_redirected && ios_get_debug_log_enabled() && root[0]) {
        char lp[1100]; snprintf(lp, sizeof lp, "%s/pharaoh_debug.log", root);
        struct stat st;
        const char *mode = (stat(lp, &st) == 0 && st.st_size > 65536) ? "w" : "a";
        FILE *fp = fopen(lp, mode);
        if (fp) { fprintf(fp, "[%.2f] %s\n", port_seconds(), b); fflush(fp); fclose(fp); }
    }
}

const char *port_path(const char *p) {
    static char b[2][2048]; static int i; i ^= 1;
    if (p[0] == '/') return p;
    snprintf(b[i], sizeof b[i], "%s/%s", root, p);
    return b[i];
}

double port_seconds(void) {
    static uint64_t t0; uint64_t t = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    if (!t0) t0 = t;
    return (t - t0) / 1e9;
}

int port_trace(const char *t) {
    const char *e = getenv("TRACE"); if (!e) return 0; if (!strcmp(e, "all")) return 1; size_t n = strlen(t);
    for (const char *p = e; (p = strstr(p, t)); p++) if ((p == e || p[-1] == ',') && (!p[n] || p[n] == ',')) return 1;
    return 0;
}

void port_backtrace(void) {
    void *f[400]; int n = backtrace(f, 400); char **s = backtrace_symbols(f, n);
    for (int i = 1; i < n && i <= 40; i++) { char *p = strstr(s[i], "0x"); p = p ? strchr(p, ' ') : s[i]; port_log("    %s", p ? p : s[i]); }
    free(s);
}

void port_unimplemented(const char *n) {
    port_log("%s is not written yet; args %08X %08X %08X %08X", n, A32(0), A32(1), A32(2), A32(3));
    port_backtrace();
}

static void crashed(int sig, siginfo_t *si, void *u) {
    static volatile int once; if (once++) _exit(9);
    uint64_t a = (uint64_t)si->si_addr, g = a - (uint64_t)g_mem_base; ucontext_t *uc = u; uint64_t pc = uc->uc_mcontext->__ss.__pc;
    Dl_info d; const char *n = dladdr((void *)pc, &d) && d.dli_sname ? d.dli_sname : "?";
    port_log("CRASH signal %d at %p, guest %08llX, sub_%08X (import %s), at %s", sig, si->si_addr, g >> 32 ? 0 : g, g_cur_func, g_cur_import ? g_cur_import : "-", n);
    port_backtrace(); _exit(9);
}

recomp_func_t port_lookup(uint32_t va) {
    if (recomp_eh_jump_hook) recomp_eh_jump_hook(va);
    port_log("call to %08X (no function) from sub_%08X", va, g_cur_func);
    port_backtrace(); return NULL;
}

static uint32_t dll_base[16];
uint32_t port_proc_address(uint32_t base, uint32_t name) {
    char ord[16]; const char *n = name < 0x10000 ? (snprintf(ord, sizeof ord, "#%u", name), ord) : hle_ptr(name);
    for (int i = 0; port_dlls[i].name; i++) if (base && dll_base[i] == base) for (const port_export_t *x = port_dlls[i].exports; x->name; x++) if (!strcmp(x->name, n)) return x->va;
    return 0;
}

static uint32_t resolve(const char *n) {
    for (int i = 0; port_dlls[i].name; i++) for (const port_export_t *x = port_dlls[i].exports; x->name; x++) if (dll_base[i] && !strcmp(x->name, n)) return x->va;
    uint32_t v = hle_resolve(n);
    return v ? v : hle_resolve_or_stub(n);
}

static void load_dll(int i) {
    pe_image img; char g[300]; char bpath[1024];
    snprintf(bpath, sizeof bpath, "%s/%s", NSBundle.mainBundle.bundlePath.fileSystemRepresentation, port_dlls[i].path);
    if (recomp_pe_map(bpath, &img)) hle_fatal("cannot load %s", bpath);
    snprintf(g, sizeof g, "C:\\game\\%s", !strcmp(port_dlls[i].name, "mp3dec") ? "MP3DEC.ASI" : port_dlls[i].name);
    if (!strchr(g + 8, '.')) strlcat(g, ".dll", sizeof g);
    hle_module_add(g, img.base, img.resource_rva, img.resource_size, 0);
    recomp_pe_bind(&img, resolve); dll_base[i] = img.base;
    uint32_t a[3] = { img.base, 1, 1 }, ok = hle_call_guest(img.entry, 3, a);
    port_log("%s at %08X, DllMain %s", port_dlls[i].name, img.base, ok ? "ok" : "FAILED");
}

uint32_t hle_resolve_nth(const char *name, int nth);
static void u_LoadLibraryA(void) {
    const char *n = ASTR(0) ? ASTR(0) : "", *b = n; for (const char *p = n; *p; p++) if (*p == '\\' || *p == '/') b = p + 1;
    const char *e = strrchr(b, '.'); size_t z = e ? (size_t)(e - b) : strlen(b);
    for (int i = 0; port_dlls[i].name; i++) if (strlen(port_dlls[i].name) == z && !strncasecmp(port_dlls[i].name, b, z)) { if (!dll_base[i]) load_dll(i); RET(dll_base[i], 1); }
    if (e && (!strcasecmp(e, ".asi") || !strcasecmp(e, ".m3d") || !strcasecmp(e, ".flt"))) { hle_set_last_error(126); RET(0, 1); }
    recomp_lookup_import(hle_resolve_nth("LoadLibraryA", 1))();
}
static const win32hle_shim port_load[] = { { "LoadLibraryA", u_LoadLibraryA }, { 0, 0 } };
static void on_exit_(int code) { port_log("exit %d", code); }

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation SceneDelegate
- (void)startPharaohEngine {
    if (ios_get_debug_log_enabled() && root[0]) {
        char lp[1100]; snprintf(lp, sizeof lp, "%s/pharaoh_debug.log", root);
        int fd = open(lp, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) { dup2(fd, 2); dup2(fd, 1); close(fd); g_stderr_redirected = 1; }
    }
    snprintf(port_user_folder, sizeof port_user_folder, "%s/user", root);
    mkdir(port_user_folder, 0755);
    char gameDir[1100]; snprintf(gameDir, sizeof gameDir, "%s/game", root);
    chdir(gameDir);

    port_log("=== Pharaoh + Cleopatra iPadOS Starting ===");
    port_screen_start(); hle_mem_init(); win32hle_trace = port_trace("calls");

    const win32hle_shim *all[] = { port_load, port_user, port_gdi, port_stubs, win32hle_dsound, win32hle_ddraw, win32hle_kernel32, win32hle_kernel32_ext, win32hle_kernel32_crt, win32hle_module, win32hle_user32, win32hle_winmm, win32hle_ole32, win32hle_advapi32 };
    for (size_t i = 0; i < sizeof all / sizeof *all; i++) win32hle_register(all[i]);
    hle_dsound_register_com(); eh32_standalone_init();

    hle_set_drive('c', root);
    hle_set_overlay(root, port_user_folder);
    char inf[1150]; snprintf(inf, sizeof inf, "%s/game/Pharaoh.inf", port_user_folder);
    port_new_player = access(inf, F_OK) != 0;

    hle_set_command_line("\"C:\\game\\Pharaoh.exe\"");
    hle_set_pump_hook(port_screen_pump); hle_on_exit = on_exit_; hle_mark_main_thread();
    mach_enter();

    for (int i = 0; port_dlls[i].name; i++) if (strcmp(port_dlls[i].name, "mp3dec")) load_dll(i);
    pe_image img;
    if (recomp_pe_map(port_path("game/Pharaoh.exe"), &img)) hle_fatal("cannot load game/Pharaoh.exe");
    hle_module_add("C:\\game\\Pharaoh.exe", img.base, img.resource_rva, img.resource_size, 1);
    recomp_pe_bind(&img, resolve);
    hle_call_guest(img.entry, 0, NULL);
    port_log("Pharaoh entry point returned");
}

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    (void)session; (void)connectionOptions;
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindowScene *ws = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:ws];
    self.window.frame = ws.coordinateSpace.bounds;
    UIViewController *lvc = ios_create_launcher_vc(root, sizeof root, ^{
        UIViewController *blank = [UIViewController new];
        blank.view.backgroundColor = [UIColor blackColor];
        self.window.rootViewController = blank;
        [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:NO block:^(NSTimer * _Nonnull t) { (void)t; [self startPharaohEngine]; }];
    });
    ios_init_prefs_and_log(root);
    self.window.rootViewController = lvc;
    [self.window makeKeyAndVisible];
}
@end

@interface PharaohAppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation PharaohAppDelegate
- (UISceneConfiguration *)application:(UIApplication *)a configurationForConnectingSceneSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
    (void)a; (void)o;
    UISceneConfiguration *cfg = [[UISceneConfiguration alloc] initWithName:@"Default Configuration" sessionRole:s.role];
    cfg.delegateClass = [SceneDelegate class]; return cfg;
}
@end

int main(int argc, char **argv) {
    setvbuf(stderr, 0, _IOLBF, 0); port_seconds();
    struct sigaction sa = { 0 }; sa.sa_sigaction = crashed; sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    static char alt[1 << 20]; stack_t ss = { alt, sizeof alt, 0 }; sigaltstack(&ss, 0);
    int sigs[] = { SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP, SIGABRT };
    for (int i = 0; i < 6; i++) sigaction(sigs[i], &sa, 0);
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass([PharaohAppDelegate class])); }
}
