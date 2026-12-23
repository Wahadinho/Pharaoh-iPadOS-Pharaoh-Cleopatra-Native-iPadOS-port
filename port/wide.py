"""Make the game's largest screen size, 1024x768, as large as the Mac's screen: wide.py <folder with the translated game>.

The game knows three sizes and compares with their numbers. This replaces the third one's numbers in the translated C, found by the
address each line names, with formulas of port_w x port_h (port/screen.m) that give the old numbers at 1024 x 768.
The map is made of columns of 60 pixels and rows of 15. The side panel takes the right 186 pixels, or 66 when hidden, and may cover a part of the last column.
Run again, it starts from the unchanged files, which it keeps as *.orig.
"""
import os, re, sys
D = sys.argv[1]; MARK = '/* changed by port/wide.py */\n'
W, H, DX = '(uint32_t)port_w', '(uint32_t)port_h', '(uint32_t)(port_w - 1024)'
HEAD = MARK + r'''__attribute__((weak)) int port_w = 1024, port_h = 768, port_large = 0;      /* port/screen.m has the real ones */
#define PORT_COLS ((port_w - 184 + 59) / 60)
#define PORT_ROWS ((port_h > 768 ? port_h - 30 + 14 : port_h - 30) / 15 + 1)
#define PORT_MIN(a, b) ((uint32_t)((int)(a) < (int)(b) ? (int)(a) : (int)(b)))
#define PORT_DRAW(img, x, y) do { PUSH32(esp, y); PUSH32(esp, x); PUSH32(esp, img); ecx = 0xF55BB0u; RECOMP_CALL(sub_0053E590); } while (0)
/* a painting smaller than the screen lies in its middle, on black */
#define PORT_BLACK() do { if ((int)MEM32(0xE38DB0) > 1024 || (int)MEM32(0xE38DAC) > 768) memset((void *)(RECOMP_MEM_BASE + MEM32(0xE92E18)), 0, (size_t)MEM32(0xE38D94) * MEM32(0xE38DAC)); } while (0)
/* The world map is 1200 x 1600 and its frame 16 wide: on a wider screen its page is 1230 wide, in the screen's shape, and the window enlarges it (port/screen.m).
   The page is a rectangle in the picture's upper left corner; all else the game keeps, the picture's pitch above all. A message (5) may lie over it. */
static void port_page(void) {
    int page = MEM8(0xE38DDA), w = (int)MEM32(0xE38DB0), h = (int)MEM32(0xE38DAC), map = page == 0x14 || page == 0x15, s = 1230 * port_h / port_w;
    if (map && w == port_w && h == port_h && w > 1232) w = 1230, h = s; else if (!map && page != 5 && w == 1230 && h == s && port_w > 1232) w = port_w, h = port_h; else return;
    MEM32(0xE38DB0) = MEM32(0xE38DB8) = MEM32(0xD3B558) = w, MEM32(0xE38DAC) = MEM32(0xE38DB4) = MEM32(0xD3B550) = h, MEM32(0xE38DA8) = (w - 640) / 2, MEM32(0xE38DA4) = (h - 480) / 2;
    if (map && (int)MEM32(0x775910) < 0) MEM32(0x775910) = 0;      /* the map's first column, chosen while the page was wider than the map */
}
static void port_edge(int back) {
    static uint16_t kept[64 * 1600]; static int x, n, h; int cols = (int)MEM32(0x70E464), pitch = (int)MEM32(0xE38D94); uint8_t *px = (uint8_t *)(RECOMP_MEM_BASE + MEM32(0xE92E18));
    if (!back) { x = port_w - (cols == PORT_COLS ? 186 : 66), n = (int)MEM32(0x70E438) - x + 4, h = (int)MEM32(0xE38DAC); if (MEM32(0xE38DB0) != (uint32_t)port_w || (cols != PORT_COLS && cols != PORT_COLS + 2) || port_w == 1024 || n > 64 || h > 1600 || !MEM32(0xE92E18)) n = 0; }
    for (int y = 0; n > 0 && y < h; y++) { void *a = px + (long)y * pitch + x * 2, *b = kept + y * n; memcpy(back ? a : b, back ? b : a, (size_t)n * 2); }
}
'''
S = []                                                  # address, old text, new text
def sub(new, old, *at): S.extend((a, old, new) for a in at)
sub(W, '0x400u', 0x4CFA09, 0x4CFD9D, 0x4DDEE7, 0x4DDF3D, 0x51E96D, 0x51E995, 0x51E9B4, 0x51E9C7, 0x51EA62, 0x51EBAB, 0x51F4A7, 0x51FE10, 0x51FF39, 0x536683)
sub(H, '0x300u', 0x4CFA0E, 0x4CFDA7, 0x4F8896)
sub('port_large ? 3 : MEM32(0xE38E68)', 'MEM32(0xE38E68)', 0x4148FB)         # a new player's size; the settings file comes after it
S.append((0x4148FB, 'eax = ', 'MEM32(0xE38E68) = eax = '))
# the map: rows and columns with the side panel hidden (4DDEC0) and shown (4DDF20), and where the panel begins
sub('PORT_ROWS', '0x32u', 0x4DDEF2, 0x4DDF48); sub('PORT_COLS + 2', '0x10u', 0x4DDEF4); sub('PORT_COLS', '0xEu', 0x4DDF4A)
sub('port_w - 186', '0x346u', 0x51E974); sub('port_w - 66', '0x3BEu', 0x51E97E)
# the map may cover a part of the panel: that is kept while the map is drawn, and put back (the game's floor tiles know no clipping)
S += [(0x430D30, 'eax = ', 'port_edge(0); eax = '), (0x430E56, 'RECOMP_FLAGS_OUT();', 'port_edge(1); RECOMP_FLAGS_OUT();'), (0x430E60, 'eax = ', 'port_edge(0); eax = '), (0x430EEC, 'RECOMP_FLAGS_OUT();', 'port_edge(1); RECOMP_FLAGS_OUT();')]
# the map reaches the lower edge, without the black line below it (patch_runtime.py gives the picture some hidden rows for the last row of the map)
S.append((0x51E9C2, 'PUSH32(esp, 9)', 'PUSH32(esp, port_h > 768 ? 0 : 9)'))
# the border at the right edge, 24 pixels
sub('port_w - 24', '0x3E8u', 0x51FE17, 0x53712A)
# the window about a building
sub('port_h / 2 + 12', '0x18Cu', 0x4F889E); sub('port_h - 8', '0x2F8u', 0x4F88B5); sub('248 + (port_w - 1024) / 2', '0xF8u', 0x4F88D0)
# the bar at the top keeps to the right edge, with money, people and date
S.append((0x536698, 'PUSH32(esp, 0)', f'PUSH32(esp, {DX})'))
for a, v in ((0x51F4C4, 0x1EF), (0x51F4CC, 0x1ED), (0x51F4D6, 0x27D), (0x51F4E0, 0x375), (0x51F515, 0x1F5), (0x51F549, 0x285), (0x51F582, 0x28B), (0x51F5B7, 0x373), (0x51F5CB, 0x373)): sub(f'(0x{v:X}u + {DX})', f'0x{v:X}u', a)
CALL = 'RECOMP_CALL(sub_0053E590);'
for a in (0x5366AA, 0x5366F5): S.append((a, CALL, f'{{ int _x = (int)MEM32(esp + 4); uint32_t _i = MEM32(esp); if (MEM32(0xE38DB0) > 1024) for (int _l = _x - (_x + 799) / 800 * 800; _l < _x; _l += 800) PORT_DRAW(_i, _l, 0); ecx = 0xF55BB0u; {CALL} }}'))
# below 768 the reliefs under the side panel, and the border, are drawn again
for a, top, step in ((0x51EA8C, 768, 288), (0x51EAC7, 768, 288), (0x51EBE9, 768, 288), (0x51FF5B, 768, 288), (0x51FFBC, 768, 288), (0x537135, 744, 744)):      # the border's own top, 24 pixels, stays hidden
    S.append((a, CALL, f'{{ uint32_t _x = MEM32(esp + 4), _i = MEM32(esp); if (MEM32(0xE38DAC) > 768) for (int _y = {top} + (port_h - 1 - {top}) / {step} * {step}; _y >= {top}; _y -= {step}) PORT_DRAW(_i, _x, _y); ecx = 0xF55BB0u; {CALL} }}'))
# the world map's page
S.append((0x4D0280, '_flag_a = ', 'port_page(); _flag_a = '))
sub('MEM32(0xE38DB0)', 'MEM32(0xE38D9C)', 0x44281A, 0x52F8DC, 0x52F95F); sub('MEM32(0xE38DAC)', 'MEM32(0xE38D98)', 0x44284A, 0x52F8F3, 0x52F965)
# the paintings, 1024 x 768
S.append((0x53E68A, 'MEM32(0xD3B5E0) = ecx;', 'if (!ecx && !edx && LO16(edi) == 1024 && MEM16(0xD3B5BC) == 768 && (int)MEM32(0xE38DB0) > 1024) { PORT_BLACK(); MEM32(0xD3B57C) = ecx = (MEM32(0xE38DB0) - 1024) / 2, MEM32(0xD3B578) = edx = (MEM32(0xE38DAC) - 768) / 2; } MEM32(0xD3B5E0) = ecx;'))
for w, h, y, x, skip in (((0x53EA86,), (0x53EA9C, 0x53EAB4), 0x53EB7A, 0x53EB80, 0x53EBA0), ((0x53FDE8,), (0x53FDFE, 0x53FE16), 0x53FEDC, 0x53FEE2, 0x53FF02)):
    sub('PORT_MIN(MEM32(0xE38DB0), 1024)', 'MEM32(0xE38DB0)', *w); sub('PORT_MIN(MEM32(0xE38DAC), 768)', 'MEM32(0xE38DAC)', *h)
    S.append((y, '= edi;', '= (MEM32(0xE38DAC) - MEM32(0xD3B5D4)) / 2;')); S.append((x, '= edi;', '= (MEM32(0xE38DB0) - MEM32(0xD3B544)) / 2;')); S.append((skip, '= edi;', '= (MEM32(0xE38DB0) - MEM32(0xD3B544)) * 2; PORT_BLACK();'))

done = set()
for n in sorted(os.listdir(D)):
    if not re.fullmatch(r'recomp_\d+\.c', n): continue
    f = os.path.join(D, n); s = open(f).read()
    if s.startswith(MARK): s = open(f + '.orig').read()
    L = s.split('\n'); at = {}
    for i, l in enumerate(L):
        m = re.search(r'/\* 0x([0-9A-F]{8}): ', l)
        if m: at[int(m[1], 16)] = i
    hit = [k for k, (a, _, _) in enumerate(S) if a in at]
    if not hit: continue
    for k in hit:
        a, old, new = S[k]; assert k not in done, hex(a); i = at[a]
        code = lambda j: L[j].split('/*')[0] if not L[j].lstrip().startswith('/*') else ''
        j = next((j for j in range(i, max(i - 4, 0), -1) if old in code(j)), None)
        if j is None: j = next((j for j in range(i, i + 3) if old in code(j)), None)
        assert j is not None, (hex(a), old, L[i - 2:i + 3])
        c = code(j); assert c.count(old) == 1, (hex(a), L[j]); L[j] = c.replace(old, new) + L[j][len(c):]; done.add(k)
    # the helpers use the names in recomp_types.h, so they follow the file's own includes
    k = max(i for i, l in enumerate(L[:60]) if l.startswith('#include'))
    out = MARK + '\n'.join(L[:k + 1]) + '\n#include <string.h>\n' + HEAD[len(MARK):] + '\n'.join(L[k + 1:])
    open(f + '.orig', 'w').write(s); open(f, 'w').write(out)
assert len(done) == len(S), [hex(S[k][0]) for k in range(len(S)) if k not in done]
print(f'{len(S)} places changed for the large screen')
