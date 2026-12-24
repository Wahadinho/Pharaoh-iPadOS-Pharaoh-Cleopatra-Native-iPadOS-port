// The little GDI the game and its libraries use: a surface's device context, and plain text in it (CoreText).
#import <CoreText/CoreText.h>
#include "port.h"
typedef struct { uint8_t *px; int w, h, pitch, bpp; uint32_t text, back; int opaque; } dc_t;
enum { NDC = 64, BASE_DC = 0x0D000000, STOCK = 0x0D001000 };
static dc_t D[NDC]; static uint8_t used[NDC];
static dc_t *dc(uint32_t h) { uint32_t i = (h - BASE_DC) / 4; return h >= BASE_DC && i < NDC && used[i] ? &D[i] : NULL; }
uint32_t hle_gdi_surface_dc(uint8_t *px, int w, int h, int pitch, int bpp) {
    for (uint32_t i = 1; i < NDC; i++) if (!used[i]) { used[i] = 1; D[i] = (dc_t){ px, w, h, pitch, bpp, 0, 0xFFFFFF, 1 }; return BASE_DC + 4 * i; }
    return 0;
}
void hle_gdi_release_dc(uint32_t h) { dc_t *d = dc(h); if (d) used[(h - BASE_DC) / 4] = 0; }
uint32_t hle_gdi_window_dc(void) { return 0; }
uint32_t hle_gdi_dib_section(const uint8_t *b, uint32_t **bits) { (void)b; *bits = NULL; return 0; }
static CTFontRef font(void) { static CTFontRef f; if (!f) f = CTFontCreateWithName(CFSTR("Arial Bold"), 14, NULL); return f; }      // stands in for the System font: 16 pixels high
static CTLineRef line(const char *s, int n) {
    CFStringRef t = CFStringCreateWithBytes(NULL, (const UInt8 *)s, n, kCFStringEncodingWindowsLatin1, false); const void *k[] = { kCTFontAttributeName }, *v[] = { font() };
    CFDictionaryRef a = CFDictionaryCreate(NULL, k, v, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks); CFAttributedStringRef as = CFAttributedStringCreate(NULL, t, a); CTLineRef l = CTLineCreateWithAttributedString(as);
    CFRelease(t); CFRelease(a); CFRelease(as); return l;
}
static void put(dc_t *d, int x, int y, uint32_t c) {     // a COLORREF: 0xBBGGRR
    if (x < 0 || y < 0 || x >= d->w || y >= d->h) return; uint32_t r = c & 255, g = c >> 8 & 255, b = c >> 16 & 255; uint8_t *p = d->px + y * d->pitch;
    if (d->bpp == 16) ((uint16_t *)p)[x] = (uint16_t)(r >> 3 << 11 | g >> 2 << 5 | b >> 3); else if (d->bpp == 32) ((uint32_t *)p)[x] = r << 16 | g << 8 | b;
}
static void g_TextOutA(void) {                           // (dc, x, y, text, n)
    dc_t *d = dc(A32(0)); int X = (int)A32(1), Y = (int)A32(2), n = (int)A32(4); if (port_trace("text")) port_log("TextOut \"%.*s\" at %d, %d", n, ASTR(3), X, Y); if (!d || n <= 0) RET(d != NULL, 5);
    CTLineRef l = line(ASTR(3), n); int w = (int)CTLineGetTypographicBounds(l, NULL, NULL, NULL) + 1, h = 16; uint8_t *m = calloc((size_t)w, (size_t)h); CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef c = CGBitmapContextCreate(m, (size_t)w, (size_t)h, 8, (size_t)w, cs, (CGBitmapInfo)kCGImageAlphaNone); CGContextSetGrayFillColor(c, 1, 1);
    CFArrayRef rs = CTLineGetGlyphRuns(l); for (CFIndex i = 0; i < CFArrayGetCount(rs); i++) { CTRunRef r = CFArrayGetValueAtIndex(rs, i); CFIndex k = CTRunGetGlyphCount(r); CGGlyph *g = malloc((size_t)k * sizeof *g); CGPoint *p = malloc((size_t)k * sizeof *p); CTRunGetGlyphs(r, CFRangeMake(0, k), g); CTRunGetPositions(r, CFRangeMake(0, k), p); for (CFIndex j = 0; j < k; j++) p[j].y += 3; CTFontDrawGlyphs(font(), g, p, (size_t)k, c); free(g); free(p); }
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) if (m[y * w + x] > 127) put(d, X + x, Y + y, d->text); else if (d->opaque) put(d, X + x, Y + y, d->back);
    CGContextRelease(c); CGColorSpaceRelease(cs); CFRelease(l); free(m); RET(1, 5);
}
static void g_GetTextExtentPointA(void) { int n = (int)A32(2); CTLineRef l = line(ASTR(1), n); MEM32(A32(3)) = (uint32_t)CTLineGetTypographicBounds(l, NULL, NULL, NULL); MEM32(A32(3) + 4) = 16; CFRelease(l); RET(1, 4); }
static void g_SetBkColor(void) { dc_t *d = dc(A32(0)); uint32_t o = d ? d->back : 0; if (d) d->back = A32(1); RET(o, 2); }
static void g_GetStockObject(void) { RET(STOCK + 4 * A32(0), 1); }
static void g_GetDeviceCaps(void) {                      // (dc, index): the screen as DirectDraw has it
    int w, h, b; hle_dd_mode(&w, &h, &b); switch (A32(1)) { case 8: RET(w, 2); case 10: RET(h, 2); case 12: RET(b, 2); case 14: RET(1, 2); case 88: case 90: RET(96, 2); case 104: RET(b == 8 ? 256 : 0, 2); case 38: RET(b == 8 ? 0x100 : 0, 2); } RET(0, 2);
}
static void g_GetPaletteEntries(void) { if (A32(3)) memset(APTR(3), 0, 4 * A32(2)); RET(0, 4); }
static void g_GetDC(void) {                             // the window is the whole screen, which is DirectDraw's primary surface
    const uint8_t *px; const uint32_t *pal; int w, h, pitch, bpp; static uint8_t none[64]; if (!hle_dd_frame(&px, &w, &h, &pitch, &bpp, &pal, NULL)) px = none, w = h = 0, pitch = 0, hle_dd_mode(&(int){0}, &(int){0}, &bpp);
    RET(hle_gdi_surface_dc((uint8_t *)px, w, h, pitch, bpp), 1);
}
static void g_ReleaseDC(void) { hle_gdi_release_dc(A32(1)); RET(1, 2); }
static void g_none(void) { RET(0, 1); }
const win32hle_shim port_gdi[] = { { "TextOutA", g_TextOutA }, { "GetTextExtentPointA", g_GetTextExtentPointA }, { "SetBkColor", g_SetBkColor }, { "GetStockObject", g_GetStockObject }, { "GetDeviceCaps", g_GetDeviceCaps }, { "GetPaletteEntries", g_GetPaletteEntries }, { "GetDC", g_GetDC }, { "ReleaseDC", g_ReleaseDC }, { "DeleteObject", g_none }, { 0, 0 } };
