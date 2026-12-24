// The Mac window: shows DirectDraw's primary surface and turns Mac events into the messages Windows would send.
// It all runs on the main thread, which is the game's: the game empties its message queue, and then we get our turn.
//
// For tests: INPUT="seconds verb arguments; ..." plays input, counted from the first picture, and ignores the real mouse and keyboard:
//   (INPUT=@file reads them from a file that may grow while the game runs: tools/drive.sh)
//   move x y | click x y | rclick x y | down x y | up x y | key code [shift] [control] | type text | shot file.png | window file.png (the Mac window as it looks) | quit
//   slide dx dy [n]: two fingers, points a step, n steps (30) at 60 a second | twist degrees | camera: logs where the maps and lists are
//   screen w h: a screen size, as from the menu (0 0: the screen's own) | menu, sizes: log the menus | pick id: a menu's action | setkey id code mods, reset id, resetall: the shortcuts | keys file.png: a picture of their window (menus.m)
//   full 1 | full 0: full screen or not | size w h: the window, in points | press x y, presskey code [mods]: a click on that point of the picture and a Mac key code (1 Shift, 2 Control, 4 Option, 8 Command), as events from AppKit, like a player's
// PEEK=6059E4,E38DCC logs those game variables (hexadecimal addresses) with every picture saved.
// POKE=E38E6C=70,... sets game variables (address in hexadecimal, value in decimal) at the script's "poke"; "poke A=V,..." and "poke8 A=V" (one byte) set others, "peek A,..." logs some. SHOTS=folder:seconds saves the picture that often. BEHIND=1 keeps the window behind the others. MUTE=1 plays no sound.
#import <AppKit/AppKit.h>
#import <IOSurface/IOSurface.h>
#import <QuartzCore/QuartzCore.h>
#include <arm_neon.h>
#include <pthread.h>
#include <unistd.h>
#include "port.h"
#include "keys.inc"
#define G32(a) (*(volatile int32_t *)(RECOMP_MEM_BASE + (a)))
#define G8(a) (*(volatile uint8_t *)(RECOMP_MEM_BASE + (a)))
@interface GameView : NSView @end
@implementation GameView
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
@end
@interface GameWindow : NSWindow @end
@implementation GameWindow
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return YES; }
- (NSRect)constrainFrameRect:(NSRect)r toScreen:(NSScreen *)s { return self.styleMask & NSWindowStyleMaskTitled ? [super constrainFrameRect:r toScreen:s] : r; }      // full screen reaches under the menu bar and beside the camera
@end
@interface GameDelegate : NSObject <NSWindowDelegate, NSApplicationDelegate> @end
static void full_screen(int on); static void full_front(void); static void new_screen(void);
static NSWindow *win; static GameView *view; static CALayer *pic, *back; static GameDelegate *delegate; static int closing, full, pw, ph;      // pw, ph: the picture's size
static int cx, cy, cw, ch;                       // the part of the picture that is shown: all of it, or the painting or film in its middle
@implementation GameDelegate
- (BOOL)windowShouldClose:(id)s { closing = 1; return NO; }
- (BOOL)windowShouldZoom:(NSWindow *)w toFrame:(NSRect)r { full_screen(1); return NO; }
- (void)switchFullScreen:(id)s { port_switch_full(); }
- (void)showSaves:(id)s {      // before the first save there is only the folder they will go to
    NSString *u = @(port_user_folder), *g = [u stringByAppendingPathComponent:@"game/Save"]; [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:[NSFileManager.defaultManager fileExistsAtPath:g] ? g : u]];
}
- (BOOL)validateMenuItem:(NSMenuItem *)i { if (i.action == @selector(switchFullScreen:)) i.title = full ? @"Play in a Window" : @"Play Full Screen"; return YES; }
- (void)applicationDidBecomeActive:(NSNotification *)n { full_front(); }
- (void)applicationDidResignActive:(NSNotification *)n { full_front(); }
- (void)applicationDidChangeScreenParameters:(NSNotification *)n { if (full) [win setFrame:(win.screen ?: NSScreen.mainScreen).frame display:YES]; new_screen(); }
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a { closing = 1; return NSTerminateCancel; }
@end
void port_screen_quit(void) { closing = 1; }
static uint32_t frames; static int tests(void) { return getenv("INPUT") || getenv("SHOTS"); }
extern int port_ox, port_oy, port_show; int port_turn, port_full, port_film;             // the game asks for a window or back; it is told which it is; a film on the whole screen, for which the game goes to 640x480 and back
// The game's largest size, 1024x768 in 1999, is any size (port/wide.py): the player's choice, or else the Mac's whole screen, so that in full screen a pixel of the game is a point.
// SCREEN=1024x768 gives a test another screen. At most 2560x1600: beyond it the picture is enlarged. The game keeps a size in its own settings too, but the Mac's setting decides.
int port_w = 1024, port_h = 768, port_large = 3; static int own_w = 1024, own_h = 768, want_w, want_h;     // port_large: which of its three sizes the game starts with; own: the screen's
NSUserDefaults *port_prefs(void) {              // a test starts with empty ones, unless PREFS names some to keep
    static NSUserDefaults *p; if (p) return p; const char *n = getenv("PREFS"); if (!n && !tests()) return p = NSUserDefaults.standardUserDefaults;
    NSString *s = n ? @(n) : @"pharaoh-tests"; p = [[NSUserDefaults alloc] initWithSuiteName:s]; if (!n) [p removePersistentDomainForName:s]; return p;
}
static void own_size(void) {
    NSSize s = (win.screen ?: NSScreen.mainScreen).frame.size; double w = s.width, h = s.height; const char *e = getenv("SCREEN"); if (e) sscanf(e, "%lfx%lf", &w, &h);
    double f = fmin(1, fmin(2560 / w, 1600 / h)); w = floor(w * f / 2) * 2, h = floor(h * f); own_w = own_h = 0; if (w >= 1024 && h >= 768) own_w = (int)w, own_h = (int)h; else own_w = 1024, own_h = 768;
}
static void start_size(void) {
    own_size(); port_w = own_w, port_h = own_h; int w = 0, h = 0; const char *c = [port_prefs() stringForKey:@"Size"].UTF8String; if (!c || sscanf(c, "%dx%d", &w, &h) != 2) return;
    if (w == 640) port_large = 1; else if (w == 800) port_large = 2; else if (w >= 1024 && h >= 768 && w <= 2560 && h <= 1600) port_w = w & ~1, port_h = h;
}
void port_sizes(int *sw, int *sh, int *w, int *h) { int s = G32(0xE38E68); *sw = own_w, *sh = own_h, *w = s == 1 ? 640 : s == 2 ? 800 : port_w, *h = s == 1 ? 480 : s == 2 ? 600 : port_h; }
void port_choose_size(int w, int h) { own_size(); want_w = w ? w : own_w, want_h = h ? h : own_h; }
static void new_screen(void) { if (![port_prefs() stringForKey:@"Size"] && G32(0xE38E68) == 3) { int w = own_w, h = own_h; own_size(); if (w != own_w || h != own_h) port_choose_size(0, 0); } }
int port_running(void) { return frames > 0 && !port_film; }
// A size takes effect at once, by the game's own keys for it, F7 to F9: they make the game's buffers and pictures anew. The game refuses them on a few pages; then it waits.
static void sizes(void) {
    static int was, ww, wh; if (!port_running()) return; int page = G8(0xE38DDA), s = want_w == 640 ? 1 : want_w == 800 ? 2 : 3; G32(0xE38EE4) = 3;      // the game asks whether a size it hasn't had before can be seen; every one can
    if (want_w && page != 0xF && page != 0x48 && page != 0xE && (s > 1 || page != 0x15)) {
        if (s == 3) port_w = want_w, port_h = want_h; want_w = 0, was = -1; port_show = port_ox = port_oy = 0; uint32_t a[] = { hle_first_hwnd(), 0x100, 0x75u + (uint32_t)s, 1 }; hle_call_guest(0x414CD0, 4, a); port_log("size %d: %d x %d", G32(0xE38E68), G32(0xE38DB0), G32(0xE38DAC));
    }
    s = G32(0xE38E68); if (was && (s != was || port_w != ww || port_h != wh)) {       // chosen here or in the game's own Display settings
        int a, b, w, h; port_sizes(&a, &b, &w, &h); if (w == a && h == b) [port_prefs() removeObjectForKey:@"Size"]; else [port_prefs() setObject:[NSString stringWithFormat:@"%dx%d", w, h] forKey:@"Size"]; char t[60]; snprintf(t, sizeof t, "%d × %d", w, h); port_note(t);
    }
    was = s, ww = port_w, wh = port_h;
}
void port_screen_start(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]; delegate = [GameDelegate new]; NSApp.delegate = delegate;
    NSMenu *bar = [NSMenu new], *m = [NSMenu new], *v = [[NSMenu alloc] initWithTitle:@"View"]; [m addItemWithTitle:@"Show Saved Games in Finder" action:@selector(showSaves:) keyEquivalent:@""]; [m addItem:NSMenuItem.separatorItem]; [m addItemWithTitle:@"Hide Pharaoh" action:@selector(hide:) keyEquivalent:@"h"]; [m addItemWithTitle:@"Quit Pharaoh" action:@selector(terminate:) keyEquivalent:@"q"]; [bar addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = m;
    [v addItemWithTitle:@"Play in a Window" action:@selector(switchFullScreen:) keyEquivalent:@"f"].keyEquivalentModifierMask = NSEventModifierFlagControl | NSEventModifierFlagCommand; [bar addItemWithTitle:@"View" action:nil keyEquivalent:@""].submenu = v;
    port_menus_start(bar, m, v); NSApp.mainMenu = bar; [NSApp finishLaunching]; start_size(); port_log("screen %d x %d, starting with size %d, largest %d x %d", own_w, own_h, port_large, port_w, port_h);
} }
// DirectDraw asks for the display's size, to offer it as a mode: the screen in points. No screen has a mode the game does not know.
int hle_screen_desktop(int *w, int *h) { NSSize s = NSScreen.mainScreen.frame.size; *w = (int)s.width, *h = (int)s.height; return 1; }

// ---- the picture
static CGRect place(void) {                    // where the shown part lies in the view: as large as fits, keeping its shape
    NSSize s = view.bounds.size; double f = fmin(s.width / cw, s.height / ch); return CGRectMake((s.width - cw * f) / 2, (s.height - ch * f) / 2, cw * f, ch * f);
}
static void lay_out(void) {
    CGRect r = place(); double k = r.size.width / cw * win.backingScaleFactor; pic.frame = r; pic.contentsRect = CGRectMake((double)cx / pw, (double)cy / ph, (double)cw / pw, (double)ch / ph);
    pic.contentsScale = 1; pic.magnificationFilter = fabs(k - round(k)) < 0.001 ? kCAFilterNearest : kCAFilterLinear;      // whole multiples stay sharp
    back.frame = view.bounds; back.hidden = r.origin.x < 1 && r.origin.y < 1;
}
// Paintings are 1024x768 or 640x480 and films 560x333, in the middle of a black screen. Then only they are shown, as large as fits.
static int black(const uint8_t *px, int pitch, int bpp, int x, int y, int w, int h) {
    size_t n = (size_t)w * (size_t)bpp / 8; for (int j = y; j < y + h; j++) { const uint8_t *p = px + (size_t)j * (size_t)pitch + (size_t)x * (size_t)bpp / 8; if (n && (p[0] || memcmp(p, p + 1, n - 1))) return 0; } return 1;
}
static int around(const uint8_t *px, int pitch, int bpp, int W, int H, const int *r) {      // black all around a rectangle?
    int x = r[0], y = r[1], w = r[2], h = r[3]; return x >= 0 && y >= 0 && black(px, pitch, bpp, 0, 0, W, y) && black(px, pitch, bpp, 0, y, x, h) && black(px, pitch, bpp, x + w, y, W - w - x, h) && black(px, pitch, bpp, 0, y + h, W, H - h - y);
}
static void choose_part(const uint8_t *px, int pitch, int bpp, int W, int H) {
    int mw = G32(0xE38DB0), mh = G32(0xE38DAC); if (W == port_w && mw == 1230 && mh < H) { cx = cy = 0, cw = mw, ch = mh; return; }       // the world map's page (port/wide.py)
    static int was_w, was_h; int x = (W - 640) / 2, y = (H - 480) / 2, all[4] = { 0, 0, W, H }, *r = all;
    int part[3][4] = { { x + 40, y + 73, 560, 333 }, { x, y, 640, 480 }, { (W - 1024) / 2, (H - 768) / 2, 1024, 768 } };        // film, small painting, large painting
    for (int i = 0; i < 3; i++) if ((W > part[i][2] || H > part[i][3]) && around(px, pitch, bpp, W, H, part[i])) { r = part[i]; break; }
    if (r != all && was_w == W && was_h == H && cw < W && black(px, pitch, bpp, r[0], r[1], r[2], r[3])) return;       // all black, between two pictures: as before
    was_w = W, was_h = H, cx = r[0], cy = r[1], cw = r[2], ch = r[3];
}
// What the shown part leaves free is filled with a very coarse, darker copy of it, which Core Animation smooths.
static void backdrop(const uint32_t *px, size_t pitch) {
    enum { N = 24, M = 15 }; static uint32_t o[N * M]; double f = fmin((double)cw / N, (double)ch / M);
    for (int j = 0; j < M; j++) for (int i = 0; i < N; i++) {
        uint32_t r = 0, g = 0, b = 0, n = 0; int x0 = cx + (int)(cw / 2.0 + (i - N / 2.0) * f), y0 = cy + (int)(ch / 2.0 + (j - M / 2.0) * f);
        for (int y = 0; y < (int)f; y += 4) for (int x = 0; x < (int)f; x += 4) { uint32_t c = *(const uint32_t *)((const uint8_t *)px + (size_t)(y0 + y) * pitch + (size_t)(x0 + x) * 4); r += c >> 16 & 255, g += c >> 8 & 255, b += c & 255, n++; }
        if (n) o[j * N + i] = 0xFF000000u | (r * 2 / 5 / n) << 16 | (g * 2 / 5 / n) << 8 | (b * 2 / 5 / n);
    }
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB); CGContextRef c = CGBitmapContextCreate(o, N, M, 8, N * 4, cs, (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGImageRef m = CGBitmapContextCreateImage(c); back.contents = (__bridge id)m; CGImageRelease(m); CGContextRelease(c); CGColorSpaceRelease(cs);
}
// Full screen is a window without a frame over the whole screen: the system's own leaves the strip beside the camera black.
// The menu bar comes when the pointer, having rested at the upper edge, is pushed further up: the game's own menus are there and the edge scrolls the map, so the edge alone must not do it.
// Holding Command for a moment shows it too, for some seconds.
static int menu_bar; static double command_at, menu_until;
static void full_front(void) {                 // another program's windows must be able to come before it
    int on = full && NSApp.active; win.level = !on ? NSNormalWindowLevel : menu_bar ? NSMainMenuWindowLevel - 1 : NSMainMenuWindowLevel + 1; NSApp.presentationOptions = !on ? NSApplicationPresentationDefault : NSApplicationPresentationHideDock | (menu_bar ? 0 : NSApplicationPresentationHideMenuBar);
    NSWindow *k = port_shortcuts_window(); if (k) k.level = win.level + 1;
}
long port_panel_level(void) { return win.level + 1; }
void port_front(void) { [win makeKeyAndOrderFront:nil]; }
static void push(NSEvent *e) {
    static double since, pushed; if (!full) { menu_bar = 0; return; } double below = NSMaxY(win.frame) - NSEvent.mouseLocation.y; int was = menu_bar;
    if (below > 2) since = pushed = 0; else if (!since) since = e.timestamp; else if (e.timestamp - since > 0.3) pushed -= e.deltaY < 0 ? e.deltaY : 0;
    if (pushed > 60) menu_bar = 1; else if (below > 70 && port_seconds() > menu_until) menu_bar = 0; if (was != menu_bar) full_front();
}
static void command_held(void) {
    double now = port_seconds(); if (!menu_bar && full && command_at && now - command_at > 0.6) menu_bar = 1, menu_until = now + 4, command_at = 0, full_front();
}
static void window_size(void) {
    NSScreen *s = win.screen ?: NSScreen.mainScreen; if (full) { win.contentResizeIncrements = NSMakeSize(1, 1); [win setFrame:s.frame display:YES]; return; }
    NSRect on = s.visibleFrame; win.contentAspectRatio = NSMakeSize(pw, ph); NSSize most = [NSWindow contentRectForFrameRect:on styleMask:win.styleMask].size; double f = fmin(1, fmin(most.width / pw, most.height / ph));      // the picture's own size in points, or as much of it as the screen takes
    [win setContentSize:NSMakeSize(round(pw * f), round(ph * f))]; NSRect r = win.frame; [win setFrameOrigin:NSMakePoint(round(NSMidX(on) - r.size.width / 2), round(NSMidY(on) - r.size.height / 2))];
}
#define FRAMED (NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
static void full_screen(int on) {
    if (!win || on == full) return; full = port_full = on; win.styleMask = on ? NSWindowStyleMaskBorderless : FRAMED; win.title = @"Pharaoh"; window_size(); full_front(); [win makeFirstResponder:view]; if (NSApp.active) [win makeKeyAndOrderFront:nil];
    port_log("full screen %d, view %.0f x %.0f points", on, view.bounds.size.width, view.bounds.size.height);
}
void port_switch_full(void) { full_screen(!full); [port_prefs() setBool:!full forKey:@"Windowed"]; }
void port_note(const char *text) {              // a line at the bottom of the picture, for a moment
    port_log("note: %s", text); if (!win) return; static CATextLayer *t; if (!t) { t = [CATextLayer new]; t.alignmentMode = kCAAlignmentCenter; t.font = (__bridge CFTypeRef)[NSFont systemFontOfSize:18 weight:NSFontWeightMedium]; t.fontSize = 18; t.foregroundColor = NSColor.whiteColor.CGColor; t.backgroundColor = [NSColor colorWithWhite:0 alpha:0.7].CGColor; t.cornerRadius = 8; [view.layer addSublayer:t]; }
    NSString *s = @(text) ?: @""; NSSize z = [s sizeWithAttributes:@{ NSFontAttributeName: [NSFont systemFontOfSize:18 weight:NSFontWeightMedium] }], v = view.bounds.size; CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"]; a.fromValue = @1; a.toValue = @0; a.beginTime = CACurrentMediaTime() + 1.2 + 0.03 * s.length; a.duration = 0.4; a.fillMode = kCAFillModeBoth;
    [CATransaction begin]; [CATransaction setDisableActions:YES]; t.contentsScale = win.backingScaleFactor; t.string = s; t.frame = CGRectMake(round((v.width - z.width) / 2 - 16), round(v.height - 90), ceil(z.width) + 32, 26); t.opacity = 0; [t addAnimation:a forKey:@"note"]; [CATransaction commit];
}
static void open_window(int w, int h) {
    int fresh = !win; pw = w, ph = h;
    if (fresh) {
        win = [[GameWindow alloc] initWithContentRect:NSMakeRect(0, 0, w, h) styleMask:FRAMED backing:NSBackingStoreBuffered defer:NO];
        win.animationBehavior = NSWindowAnimationBehaviorNone; win.delegate = delegate; win.title = @"Pharaoh"; win.releasedWhenClosed = NO; win.acceptsMouseMovedEvents = YES; win.backgroundColor = NSColor.blackColor; win.collectionBehavior = NSWindowCollectionBehaviorFullScreenNone;
        view = [[GameView alloc] initWithFrame:NSMakeRect(0, 0, w, h)]; view.wantsLayer = YES; view.layer.backgroundColor = CGColorGetConstantColor(kCGColorBlack); back = [CALayer new]; back.contentsGravity = kCAGravityResizeAspectFill; back.masksToBounds = YES; [view.layer addSublayer:back]; pic = [CALayer new]; pic.opaque = YES; [view.layer addSublayer:pic]; win.contentView = view; [win makeFirstResponder:view];
    }
    static int lw, lh; if (full || (!port_film && (w != lw || h != lh))) window_size(); if (!port_film) lw = w, lh = h;       // a window stays as the player left it, during a film too
    if (fresh) { if (getenv("BEHIND")) [win orderBack:nil]; else if (tests()) [win orderFrontRegardless]; else { [win makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; } if (!tests() || getenv("PREFS")) full_screen(![port_prefs() boolForKey:@"Windowed"]); }
    port_log("picture %d x %d, window %.0f x %.0f points, number %ld", w, h, view.bounds.size.width, view.bounds.size.height, (long)win.windowNumber);
}
static void convert(const uint8_t *s, int pitch, int bpp, const uint32_t *pal, uint8_t *d, size_t dp, int w, int h) {     // to BGRA
    for (int y = 0; y < h; y++, s += pitch, d += dp) {
        uint32_t *o = (uint32_t *)d; int x = 0;
        if (bpp == 16) {
            const uint16_t *p = (const uint16_t *)s;
            for (; x + 8 <= w; x += 8) {
                uint16x8_t v = vld1q_u16(p + x); uint8x8_t r = vshrn_n_u16(v, 8), g = vshrn_n_u16(v, 3), b = vmovn_u16(vshlq_n_u16(v, 3)); uint8x8x4_t q;
                q.val[2] = vsri_n_u8(r, r, 5), q.val[1] = vsri_n_u8(g, g, 6), q.val[0] = vsri_n_u8(b, b, 5), q.val[3] = vdup_n_u8(255); vst4_u8((uint8_t *)(o + x), q);
            }
            for (; x < w; x++) { uint32_t v = p[x], r = v >> 11, g = v >> 5 & 63, b = v & 31; o[x] = 0xFF000000u | (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | (b << 3 | b >> 2); }
        } else if (bpp == 32) for (; x < w; x++) o[x] = 0xFF000000u | ((const uint32_t *)s)[x];
        else if (bpp == 8 && pal) for (; x < w; x++) { uint32_t c = pal[s[x]]; o[x] = 0xFF000000u | (c & 255) << 16 | (c & 0xFF00) | (c >> 16 & 255); }
    }
}
static unsigned shown = ~0u; static double shown_at, first_at, gap, sliding;
static void present(void) {
    const uint8_t *px; const uint32_t *pal; int w, h, pitch, bpp; unsigned seq; if (!pthread_main_np() || !hle_dd_frame(&px, &w, &h, &pitch, &bpp, &pal, &seq) || seq == shown) return;
    double now = port_seconds(); if (now - shown_at < (now < sliding ? 1.0 / 125 : 1.0 / 61)) return;       // at most 60 a second; the pump shows what was left out
    @autoreleasepool {
        [CATransaction begin]; [CATransaction setDisableActions:YES]; static IOSurfaceRef S[3]; static int at, sw, sh; if (!win || w != pw || h != ph) open_window(w, h);
        if (sw != w || sh != h) { sw = w, sh = h; for (int i = 0; i < 3; i++) { if (S[i]) CFRelease(S[i]); S[i] = IOSurfaceCreate((__bridge CFDictionaryRef)@{ (id)kIOSurfaceWidth: @(w), (id)kIOSurfaceHeight: @(h), (id)kIOSurfaceBytesPerElement: @4, (id)kIOSurfacePixelFormat: @((uint32_t)'BGRA') }); } }
        at = (at + 1) % 3; IOSurfaceLock(S[at], 0, NULL); convert(px, pitch, bpp, pal, IOSurfaceGetBaseAddress(S[at]), IOSurfaceGetBytesPerRow(S[at]), w, h); choose_part(px, pitch, bpp, w, h);
        CGRect r = place(); if (r.origin.x >= 1 || r.origin.y >= 1) backdrop(IOSurfaceGetBaseAddress(S[at]), IOSurfaceGetBytesPerRow(S[at])); IOSurfaceUnlock(S[at], 0, NULL);
        pic.contents = (__bridge id)S[at]; lay_out(); [CATransaction commit]; [CATransaction flush];
    }
    if (now - shown_at > gap) gap = now - shown_at; shown = seq, shown_at = now, frames++; if (!first_at) first_at = now;
}
int port_screen_png(const char *path) { @autoreleasepool {
    const uint8_t *px; const uint32_t *pal; int w, h, pitch, bpp; if (!hle_dd_frame(&px, &w, &h, &pitch, &bpp, &pal, NULL)) return 0;
    uint32_t *d = malloc((size_t)w * (size_t)h * 4); convert(px, pitch, bpp, pal, (uint8_t *)d, (size_t)w * 4, w, h); CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(d, (size_t)w, (size_t)h, 8, (size_t)w * 4, cs, (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little); CGImageRef m = CGBitmapContextCreateImage(c);
    if (port_trace("pixels")) port_log("middle pixel: game %04X, ours %08X", ((const uint16_t *)(px + h / 2 * pitch))[w / 2], d[h / 2 * w + w / 2]);
    int ok = [[[[NSBitmapImageRep alloc] initWithCGImage:m] representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(port_path(path)) atomically:YES]; CGImageRelease(m); CGContextRelease(c); CGColorSpaceRelease(cs); free(d);
    port_log("picture saved: %s%s", path, ok ? "" : " FAILED");
    for (const char *c = getenv("PEEK"); c && *c; c += *c == ',') { char *e; uint32_t a = (uint32_t)strtoul(c, &e, 16); if (e == c) break; port_log("  %X = %d", a, *(int32_t *)(RECOMP_MEM_BASE + a)); c = e; }
    return ok;
} }

// ---- the pointer: the game's own cursors, at the picture's scale
static void cursor(void) {
    static uint32_t was = ~0u; static double scale_was; static int hidden; uint32_t h = hle_current_cursor(); double k = win && cw ? place().size.width / cw : 1; int hide = !hle_cursor_shown();
    if (hide != hidden) hidden = hide, hide ? [NSCursor hide] : [NSCursor unhide];
    if (h == was && k == scale_was) return; was = h, scale_was = k; const hle_cursor_image_t *c = hle_cursor_image(h); if (!c) { [NSCursor.arrowCursor set]; return; }
    NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:128 pixelsHigh:128 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:512 bitsPerPixel:32]; uint32_t *o = (uint32_t *)r.bitmapData;
    for (int y = 0; y < 128; y++) for (int x = 0; x < 128; x++) { int i = y / 4 * 4 + x / 32, b = 7 - (x / 4 & 7), a = c->and_mask[i] >> b & 1, v = c->xor_mask[i] >> b & 1; o[y * 128 + x] = a && !v ? 0 : v && !a ? 0xFFFFFFFFu : 0xFF000000u; }      // a pixel that would invert the screen is black
    r.size = NSMakeSize(32 * k, 32 * k); NSImage *m = [[NSImage alloc] initWithSize:r.size]; [m addRepresentation:r]; [[[NSCursor alloc] initWithImage:m hotSpot:NSMakePoint(c->hot_x * k, c->hot_y * k)] set];
}

// ---- input
static int where(NSEvent *e, int *x, int *y) {           // a point of the picture; 1 if it is inside
    if (!win) return 0; NSPoint p = [view convertPoint:e.locationInWindow fromView:nil]; CGRect r = place(); double X = floor((p.x - r.origin.x) * cw / r.size.width), Y = floor((p.y - r.origin.y) * ch / r.size.height);
    int in = X >= 0 && Y >= 0 && X < cw && Y < ch; *x = cx + (int)fmin(fmax(X, 0), cw - 1), *y = cy + (int)fmin(fmax(Y, 0), ch - 1); return in;       // in full screen the edges scroll the map, so a pointer beside the picture counts as on its edge
}
static void key(int down, uint32_t vk) { if (vk) hle_input_key(down, vk, SC[vk]); }
void port_key(int down, uint32_t vk) { key(down, vk); }
static void modifiers(NSEventModifierFlags now) {
    static NSEventModifierFlags was; static const struct { NSEventModifierFlags m; uint8_t vk; } M[] = { { NSEventModifierFlagShift, 0x10 }, { NSEventModifierFlagControl, 0x11 }, { NSEventModifierFlagOption, 0x12 } };
    static const uint8_t scan[] = { 42, 29, 56 }; for (int i = 0; i < 3; i++) if ((was ^ now) & M[i].m) hle_input_key((now & M[i].m) != 0, M[i].vk, scan[i]); was = now;
}
// Two fingers on a trackpad slide what the page shows: the map of the city or of the world, a list or a text. A mouse wheel does the same, a notch being 48 points. A twist turns the city.
// The city's camera is a column (60 pixels) and an even row (15); port_ox x port_oy are the pixels beyond them (port/wide.py). A slide that goes mostly one way keeps to it: fingers never move quite straight. The maps go FASTER than the fingers, lists with them.
int port_ox, port_oy, port_inside, port_seen, port_show; uint32_t port_scratch, port_arrow[2]; static int seen, list_page = -1, list_turn; static double slide_x, slide_y, slide_due;      // port_seen: what the page has asked for in this turn of the game's loop, seen: in the last one
static int step_of(double *left, double unit) { double n = floor(*left / unit + 1e-9); *left -= n * unit; return (int)n; }       // whole steps out of a rest, which stays positive
#define FASTER 1.5
static void slide(void) {                      // moves by slide_x, slide_y, in points; the content goes with the fingers
    static double fx, fy, line, ax, ay; double now = port_seconds(); if ((!slide_x && !slide_y) || !frames) return; if (now > sliding + 0.1) ax = ay = 0;
    slide_due = now - slide_due < 1 / 60.0 ? slide_due + 1 / 60.0 : now + 1 / 60.0, sliding = now + 0.1; ax = ax * 0.85 + fabs(slide_x), ay = ay * 0.85 + fabs(slide_y); if (ax > 2.5 * ay) slide_y = 0; else if (ay > 2.5 * ax) slide_x = 0;
    CGRect r = place(); double dx = -slide_x * cw / r.size.width, dy = -slide_y * ch / r.size.height; slide_x = slide_y = 0; int page = G8(0xE38DDA);
    if (page == 0x14 || page == 0x15) {        // the map of the world
        static double wx, wy; wx += dx * FASTER, wy += dy * FASTER; int a = step_of(&wx, 1), b = step_of(&wy, 1); G32(0x775910) += a, G32(0x77590C) += b; hle_call_guest(0x442800, 0, NULL);
    } else if (list_page == page && G32(0xE390EC) - list_turn < 20) {         // a line is 16 pixels; the page's own arrow buttons do it
        line += dy; int n = (int)(line / 16); line -= n * 16; uint32_t b = port_arrow[n > 0]; if (!n || !b) return;
        G32(0xD3B198) = G32(b + 28), G32(0xD3B194) = G32(b + 32); for (n = abs(n) > 30 ? 30 : abs(n); n; n--) hle_call_guest((uint32_t)G32(b + 16), 0, NULL);
    } else if (seen & 2) {                     // 15 rows from the first one shown, counted from 1; each player has one
        line += dy; int n = (int)(line / 16), last = G32(0xF53E6C) - 14; line -= n * 16; uint32_t a = 0xEA60A4 + (uint32_t)G32(0xEAAC28) * 0x49D8; if (!n || last < 1) return;
        n += G32(a); G32(a) = n < 1 ? 1 : n > last ? last : n;
    } else if (seen & 4) {
        int smooth = port_show; dx *= FASTER, dy *= FASTER; if (smooth) fx = port_ox + (fx - floor(fx)), fy = port_oy + (fy - floor(fy)); fx += dx, fy += dy;
        int c = G32(0xBCA2BC) + step_of(&fx, 60), l = G32(0xBCA2C0) + step_of(&fy, 30) * 2; G32(0xBCA2BC) = c, G32(0xBCA2C0) = l; hle_call_guest(0x4DE080, 0, NULL);        // which keeps it on the map
        int c2 = G32(0xBCA2BC), l2 = G32(0xBCA2C0); if (c2 != c) fx = c2 < c ? 59 : 0; if (l2 != l) fy = l2 < l ? 29 : 0; if (smooth) port_ox = (int)fx, port_oy = (int)fy;
    } else return;
    G8(0xE38DCA) = 1, G8(0xE38DC8) = 1;        // a new picture now
}
// While the map slides, a turn of the game's loop takes a 60th of a second, and the city would only step on every second one: the game counts a step's time from the moment it was
// made. Here it counts from the moment the step was due.
static int step_time(void) { int s = (100 - G32(0xE38E6C)) / 10; return G32(0x5E1DB4 + 4 * (uint32_t)(s < 0 ? 0 : s > 10 ? 10 : s)) + 2; }
static void keep_pace(void) {
    static int32_t was; int32_t is = G32(0xE94DB8), due = was + step_time(); if (is != was && was && port_seconds() < sliding && is > due && is - due < 40) G32(0xE94DB8) = is = due; was = is;
}
static void twist(int begins, double degrees) {         // each eighth of a circle is a quarter turn of the city, by the game's keys
    static double turned; if (begins) turned = 0; turned += degrees; if (fabs(turned) < 45) return; uint32_t vk = turned > 0 ? 0x21 : 0x22; turned = 0; if (G8(0xE38DDA) == 1) key(1, vk), key(0, vk);
}
static double real;                              // until then, tests let AppKit's events through
static void scripted(const char *s) {
    static size_t at, type_at; static int up, x, y; static double up_at; static char typed[100]; double t; int n; char w[16]; double now = port_seconds() - first_at; if (!first_at) return;
    static double slide_dx, slide_dy, slid_at; static int slide_n; if (now - slid_at > 0.1) slid_at = now; for (; slide_n && now >= slid_at + 1 / 120.0; slide_n--) slid_at += 1 / 120.0, slide_x += slide_dx / 2, slide_y += slide_dy / 2;      // as a trackpad sends it, in halves, 120 times a second
    if (up && now >= up_at) { if (up < 0) key(0, (uint32_t)-up); else hle_input_mouse((uint32_t)up, x, y); up = 0; return; }
    if (!up && typed[type_at]) { int c = toupper(typed[type_at++]); key(1, (uint32_t)c); up = -c, up_at = now + 0.05; return; }
    if (up || !s[at] || sscanf(s + at, " %lf %15[^ ;]%n", &t, w, &n) < 2 || now < t) return;
    const char *a = s + at + n, *e = strchr(a, ';'); char arg[300]; while (*a == ' ') a++; if (!e) { if (getenv("INPUT")[0] == '@') return; e = a + strlen(a) - 1; }      // a live line is not complete yet
    snprintf(arg, sizeof arg, "%.*s", (int)(e - a + (*e != ';')), a); at = (size_t)(e + 1 - s);
    for (size_t l = strlen(arg); l && arg[l - 1] == ' '; ) arg[--l] = 0;
    port_log("input at %.1f s: %s %s (%u pictures shown)", now, w, arg, frames);
    if (!strcmp(w, "shot")) port_screen_png(arg); else if (!strcmp(w, "quit")) closing = 1;
    else if (!strcmp(w, "peek")) { char o[600]; int l = 0; for (char *c = arg; *c; c += *c == ',') { char *e; uint32_t v = (uint32_t)strtoul(c, &e, 16); if (e == c) break; l += snprintf(o + l, sizeof o - (size_t)l, " %X=%d", v, *(int32_t *)(RECOMP_MEM_BASE + v)); if (l > 560) break; c = e; } port_log("peek%s", o); }
    else if (!strcmp(w, "poke8")) { uint32_t v; int b; if (sscanf(arg, "%x=%d", &v, &b) == 2) G8(v) = (uint8_t)b; }
    else if (!strcmp(w, "poke")) { for (const char *c = *arg ? arg : getenv("POKE"); c && *c; c += *c == ',') { char *e; uint32_t v = (uint32_t)strtoul(c, &e, 16); if (*e != '=') break; *(int32_t *)(RECOMP_MEM_BASE + v) = (int32_t)strtol(e + 1, &e, 10); c = e; } }
    else if (port_menus_script(w, arg)) ;
    else if (!strcmp(w, "full")) full_screen(atoi(arg));
    else if (!strcmp(w, "screen")) { int W = 0, H = 0; sscanf(arg, "%d %d", &W, &H); port_choose_size(W, H); }
    else if (!strcmp(w, "slide")) { sscanf(arg, "%lf %lf %d", &slide_dx, &slide_dy, &slide_n) == 3 ? 0 : (slide_n = 30); slide_n *= 2; }
    else if (!strcmp(w, "twist")) twist(1, atof(arg));
    else if (!strcmp(w, "camera")) port_log("camera: column %d + %d, row %d + %d, list %d, world %d %d, turned %d, seen %d, longest gap %.0f ms", G32(0xBCA2BC), port_ox, G32(0xBCA2C0), port_oy, list_page, G32(0x775910), G32(0x77590C), G32(0xE94E04), seen, gap * 1000), gap = 0;
    else if (!strcmp(w, "window")) @autoreleasepool {       // macOS lets no program photograph a window unasked, so the layers are drawn here as they lie
        NSSize z = view.bounds.size; CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB); CGContextRef c = CGBitmapContextCreate(NULL, (size_t)z.width, (size_t)z.height, 8, 0, cs, (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
        if (!back.hidden && back.contents) { CGImageRef b = (__bridge CGImageRef)back.contents; double f = fmax(z.width / CGImageGetWidth(b), z.height / CGImageGetHeight(b)), W = f * CGImageGetWidth(b), H = f * CGImageGetHeight(b); CGContextDrawImage(c, CGRectMake((z.width - W) / 2, (z.height - H) / 2, W, H), b); }
        IOSurfaceRef S = (__bridge IOSurfaceRef)pic.contents; IOSurfaceLock(S, kIOSurfaceLockReadOnly, NULL); CGContextRef t = CGBitmapContextCreate(IOSurfaceGetBaseAddress(S), IOSurfaceGetWidth(S), IOSurfaceGetHeight(S), 8, IOSurfaceGetBytesPerRow(S), cs, (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
        CGImageRef m = CGBitmapContextCreateImage(t), p = CGImageCreateWithImageInRect(m, CGRectMake(pic.contentsRect.origin.x * pw, pic.contentsRect.origin.y * ph, pic.contentsRect.size.width * pw, pic.contentsRect.size.height * ph)); CGRect r = pic.frame; r.origin.y = z.height - r.origin.y - r.size.height; CGContextDrawImage(c, r, p);
        IOSurfaceUnlock(S, kIOSurfaceLockReadOnly, NULL); CGImageRef o = CGBitmapContextCreateImage(c); [[[[NSBitmapImageRep alloc] initWithCGImage:o] representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(port_path(arg)) atomically:YES];
        port_log("window picture: page %d, %s, shown part %d x %d at %d,%d, on %.0f x %.0f", G8(0xE38DDA), arg, cw, ch, cx, cy, pic.frame.size.width, pic.frame.size.height); CGImageRelease(o); CGImageRelease(p); CGImageRelease(m); CGContextRelease(t); CGContextRelease(c); CGColorSpaceRelease(cs);
    }
    else if (!strcmp(w, "size")) { int W = 0, H = 0; if (sscanf(arg, "%d %d", &W, &H) == 2 && win) [win setContentSize:NSMakeSize(W, H)]; }
    else if (!strcmp(w, "press")) { double X = 0, Y = 0; sscanf(arg, "%lf %lf", &X, &Y); CGRect r = place(); NSPoint q = [view convertPoint:NSMakePoint(r.origin.x + (X - cx + 0.5) * r.size.width / cw, r.origin.y + (Y - cy + 0.5) * r.size.height / ch) toView:nil]; real = now + 1;
        static const NSEventType T[] = { NSEventTypeMouseMoved, NSEventTypeLeftMouseDown, NSEventTypeLeftMouseUp }; for (int i = 0; i < 3; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, i * 100000000ll), dispatch_get_main_queue(), ^{ [NSApp postEvent:[NSEvent mouseEventWithType:T[i] location:q modifierFlags:0 timestamp:0 windowNumber:win.windowNumber context:nil eventNumber:0 clickCount:1 pressure:0] atStart:NO]; }); }
    else if (!strcmp(w, "presskey")) { real = now + 1; int C = 0, M = 0; sscanf(arg, "%d %d", &C, &M); unsigned short c = (unsigned short)C; NSEventModifierFlags f = (M & 1 ? NSEventModifierFlagShift : 0) | (M & 2 ? NSEventModifierFlagControl : 0) | (M & 4 ? NSEventModifierFlagOption : 0) | (M & 8 ? NSEventModifierFlagCommand : 0); for (int i = 0; i < 2; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, i * 100000000ll), dispatch_get_main_queue(), ^{
            if (M) [NSApp postEvent:[NSEvent keyEventWithType:NSEventTypeFlagsChanged location:NSZeroPoint modifierFlags:i ? 0 : f timestamp:0 windowNumber:win.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:55] atStart:NO];
            [NSApp postEvent:[NSEvent keyEventWithType:i ? NSEventTypeKeyUp : NSEventTypeKeyDown location:NSZeroPoint modifierFlags:f timestamp:0 windowNumber:win.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:c] atStart:NO]; }); }
    else if (!strcmp(w, "key")) { x = atoi(arg); key(1, (uint32_t)x); up = -x, up_at = now + 0.1; }
    else if (!strcmp(w, "type")) { snprintf(typed, sizeof typed, "%s", arg); type_at = 0; }        // a letter at a time, below
    else { sscanf(arg, "%d %d", &x, &y); hle_input_mouse(0x200, x, y); int r = w[0] == 'r'; const char *v = w + r; if (!strcmp(v, "click") || !strcmp(v, "down")) hle_input_mouse(r ? 0x204 : 0x201, x, y); if (!strcmp(v, "click")) up = r ? 0x205 : 0x202, up_at = now + 0.1; else if (!strcmp(v, "up")) hle_input_mouse(r ? 0x205 : 0x202, x, y); }
}
// The game never waits: between two steps of its clocks it draws the same picture again and again, unseen. So sleep until the next step is due, or an event comes.
// Its clocks (all in ms): a picture every 50, a step of the city by the speed setting, a step of the scrolling map by the scroll setting.
// At 100% the city and the map may step on every turn of the game's loop: in 1999 the PC's own slowness was the limit. TURN is ours, in seconds, also for every page but the city (1): at most 62 steps a second (at 90% the game's own table makes 45).
static double turn_time(void) { static double t = -1; if (t < 0) t = getenv("FAST") ? 0 : 0.016; return t; }      // FAST=1: for tests, no waiting at 100%
#define TURN turn_time()
static void rest(double left) {
    static int32_t turn; static double began; int32_t n = G32(0xE390EC);
    int scrolling = G32(0xE38DCC); if (n != turn) { turn = n; seen = port_seen, port_seen = 0; if (seen & 1) list_page = G8(0xE38DDA), list_turn = n; double t = TURN - (port_seconds() - began); if (t > 0 && (scrolling || G32(0xE38E6C) > 90 || G8(0xE38DDA) != 1)) { hle_block_begin(); usleep((useconds_t)(t * 1e6)); hle_block_end(); } began = port_seconds(); }
    int32_t now = (int32_t)hle_ticks_ms(), wait = 0;
    if (G8(0xE38DDA) && !G8(0xE38DC8)) {        // page 0 may hold a film; the byte asks for a picture at once. A film on the whole screen stops these clocks, and then only idle turns rest, below
        wait = 50 - G32(0xE92E08) - (now - G32(0xE36C88)); int m = (100 - G32(0xE38E70)) / 10;
        int city = step_time() - (now - G32(0xE94DB8)), scroll = scrolling ? 12 * m + 2 - (now - G32(0xE94DB4)) : 1000;       // a step that is a little late is due now; one that is very late isn't running
        if ((city <= 0 && city > -100) || (scroll <= 0 && scroll > -100)) return;
        if (city > 0 && city < wait) wait = city; if (scroll > 0 && scroll < wait) wait = scroll; if (wait > 50) wait = 0;
    }
    if (sliding > port_seconds() && wait > 1 && getenv("INPUT")) wait = 1;            // fingers end the wait, a test's do not
    if (wait <= 0) { if (port_seconds() - left >= 0.0003) return; wait = 1; }
    hle_block_begin(); @autoreleasepool { [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:wait / 1000.0] inMode:NSDefaultRunLoopMode dequeue:NO]; } hle_block_end();
}
// A new player starts at the game's own normal speed, 90% and 70% for scrolling. Left alone, the game takes a PC with 23 MB of memory or less for a slow one and starts that at 100%,
// and GOG's Pharaoh.ini gives the size as RAM=-1. Whoever has a settings file keeps what is in it.
int port_new_player;                                  // port/main.m
static void size_name(void) {                  // the third size's name in Display settings, once the game has read its texts
    static int state, w, h; static const char was[] = "1024 x 768 resolution"; uint32_t t = (uint32_t)G32(0xE36C70); if (state < 0 || !frames || !t || (w == port_w && h == port_h)) return;
    char *p = (char *)RECOMP_MEM_BASE + t + 30712, n[sizeof was] = ""; if (!state) { state = memcmp(p, was, sizeof was - 1) ? -1 : 1; port_log("size name %s", state > 0 ? "found" : "NOT FOUND"); if (state < 0) return; }      // other languages keep theirs
    w = port_w, h = port_h; if (w == 1024 && h == 768) strcpy(n, was); else if (w == own_w && h == own_h) strcpy(n, "Fill the whole screen"); else snprintf(n, sizeof n, "%d x %d pixels", w, h); memcpy(p, n, sizeof was - 1);
}
static void first_settings(void) {
    size_name(); if (port_new_player && G32(0xE38E6C)) port_new_player = 0, G32(0xE38E6C) = 90, G32(0xE38E70) = 70; }
void port_screen_pump(void) {
    if (!pthread_main_np()) return; first_settings(); present(); static double last, left; double now = port_seconds();
    keep_pace(); rest(left); now = port_seconds();
    left = now; if (now - last < 0.002) return; last = now;
    @autoreleasepool {
        const char *script = getenv("INPUT"); static char live[1 << 16]; static size_t have; static FILE *f;
        if (script && script[0] == '@') { if (!f) f = fopen(port_path(script + 1), "r"); if (f) { clearerr(f); have += fread(live + have, 1, sizeof live - 1 - have, f); } script = live; }
    again:
        if (script) scripted(script);
        if (!port_scratch) { void *p = hle_alloc((2560 + 128) * (1600 + 192) * 2); if (p) port_scratch = hle_va(p); }
        for (NSEvent *e; (e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil inMode:NSDefaultRunLoopMode dequeue:YES]); ) {
            NSEventType ty = e.type; int x, y, own = e.type == NSEventTypeAppKitDefined || e.type == NSEventTypeSystemDefined; if (script && !own && port_seconds() - first_at > real) continue;
            int mine = win && (e.window == win || (!e.window && ty == NSEventTypeMouseMoved)), in = !own && mine && where(e, &x, &y);
            if (mine && ty == NSEventTypeMouseMoved) push(e);
            switch (ty) {
            case NSEventTypeMouseMoved: case NSEventTypeLeftMouseDragged: case NSEventTypeRightMouseDragged: case NSEventTypeOtherMouseDragged: if (mine && (in || ty != NSEventTypeMouseMoved || full)) hle_input_mouse(0x200, x, y); break;
            case NSEventTypeLeftMouseDown: if (in || (mine && full)) hle_input_mouse(0x201, x, y); break;
            case NSEventTypeLeftMouseUp: if (mine) hle_input_mouse(0x202, x, y); break;
            case NSEventTypeRightMouseDown: if (in || (mine && full)) hle_input_mouse(0x204, x, y); break;
            case NSEventTypeRightMouseUp: if (mine) hle_input_mouse(0x205, x, y); break;
            case NSEventTypeKeyDown: case NSEventTypeKeyUp: command_at = 0; if (port_menus_key(e, mine)) continue; if (!mine || e.modifierFlags & NSEventModifierFlagCommand) break; key(ty == NSEventTypeKeyDown, port_key_code(e.keyCode)); continue;       // not to AppKit: it would beep
            case NSEventTypeScrollWheel: if (mine) { double k = e.hasPreciseScrollingDeltas ? 1 : 48; slide_x += e.scrollingDeltaX * k, slide_y += e.scrollingDeltaY * k; } break;
            case NSEventTypeRotate: if (mine) twist(e.phase == NSEventPhaseBegan, e.rotation); break;
            case NSEventTypeFlagsChanged: modifiers(e.modifierFlags); command_at = (e.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask & ~NSEventModifierFlagCapsLock) == NSEventModifierFlagCommand ? port_seconds() : 0; break;
            default: break;
            }
            [NSApp sendEvent:e];
        }
        double t = slide_due - port_seconds(); if ((slide_x || slide_y) && t > 0 && t < 0.017) { hle_block_begin(); usleep((useconds_t)(t * 1e6)); hle_block_end(); goto again; }        // one picture every 60th of a second, with all the fingers did until then
        slide(); command_held(); port_menus_run(); if (port_turn) port_turn = 0, port_switch_full(); sizes();
        static int told; if (!told && full && frames && !tests() && port_seconds() - first_at > 2) { told = 1; if (![port_prefs() boolForKey:@"ToldMenus"]) [port_prefs() setBool:YES forKey:@"ToldMenus"], port_note("For the Mac's menus, hold ⌘ for a moment, or push the pointer up against the top of the screen"); }
        if (win) { static NSSize was; NSSize s = view.bounds.size; if (!NSEqualSizes(s, was)) { was = s; [CATransaction begin]; [CATransaction setDisableActions:YES]; lay_out(); [CATransaction commit]; } cursor(); }
        const char *shots = getenv("SHOTS"), *c = shots ? strrchr(shots, ':') : NULL; static int k; if (c && first_at && now - first_at >= k * atof(c + 1)) { char f[600]; snprintf(f, sizeof f, "%.*s/%03d.png", (int)(c - shots), shots, k++); port_screen_png(f); }
    }
    left = port_seconds();
    if (closing) { static double asked; int again = asked && port_seconds() - asked > 1; asked = port_seconds(); closing = 0; uint32_t h = hle_first_hwnd(); port_log(again ? "closing, asked again" : "closing"); if (h && !again && !port_film) hle_post_message(h, 0x10, 0, 0); else hle_exit(0); }
}
__attribute__((constructor)) static void hook(void) { hle_dd_primary_hook = present; }

static void u_MessageBoxA(void) {                        // (window, text, title, type)
    char t[2000], c[200]; snprintf(t, sizeof t, "%s", ASTR(1) ?: ""); snprintf(c, sizeof c, "%s", ASTR(2) ?: "Pharaoh"); port_log("MessageBox: %s: %s", c, t);
    uint32_t type = A32(3) & 15, r = type >= 3 ? 6 : 1;
    if (!tests() && !getenv("BEHIND")) @autoreleasepool { NSAlert *a = [NSAlert new]; a.messageText = @(c) ?: @"Pharaoh"; a.informativeText = @(t) ?: @""; [a addButtonWithTitle:type >= 3 ? @"Yes" : @"OK"]; if (type) [a addButtonWithTitle:type >= 3 ? @"No" : @"Cancel"]; if ([a runModal] != NSAlertFirstButtonReturn) r = type >= 3 ? 7 : 2; }
    RET(r, 4);
}
const win32hle_shim port_user[] = { { "MessageBoxA", u_MessageBoxA }, { 0, 0 } };
