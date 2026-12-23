"""Make the game's largest screen size, 1024x768, as large as the Mac's screen: wide.py <folder with the translated game>.

The game knows three sizes and compares with their numbers. This replaces the third one's numbers in the translated C, found by the
address each line names, with formulas of port_w x port_h (port/screen.m) that give the old numbers at 1024 x 768.
The map is made of columns of 60 pixels and rows of 15. The side panel takes the right 186 pixels, or 66 when hidden, and may cover a part of the last column.
Run again, it starts from the unchanged files, which it keeps as *.orig.
"""
import os, re, sys
D = sys.argv[1]; MARK = '/* changed by port/wide.py */\n'
W, H, DX = '(uint32_t)port_w', '(uint32_t)port_h', '(uint32_t)(port_w - 1024)'
HEAD = MARK + r'''__attribute__((weak)) int port_w = 1024, port_h = 768, port_large = 0, port_ox = 0, port_oy = 0, port_inside = 0, port_seen = 0, port_show = 0, port_film = 0, port_full = 1, port_turn = 0;      /* port/screen.m has the real ones */
__attribute__((weak)) uint32_t port_scratch = 0, port_arrow[2] = { 0, 0 };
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
/* The map moves by whole columns and pairs of rows. So that fingers can slide it by pixels, the game draws it as ever, but into a buffer of its own with a column and two rows
   more, and the part that shows is copied from there, port_ox x port_oy pixels further. That also keeps the map off the side panel (its floor tiles know no clipping). */
#define PORT_MAP (port_show != 0)
/* The game sets the view here, with columns and rows as arguments. port_show is how wide the map is on the screen, 0 for the little picture of the city in a message, 5 columns wide. */
static void port_view(uint32_t columns, uint32_t rows) {
    int c = (int)MEM32(columns), w = (int)MEM32(0xE38DB0); port_show = 0; if (!port_scratch || c < 8 || w > port_w || (int)MEM32(0xE38DAC) > port_h) return;
    port_show = w == port_w ? port_w - (c == PORT_COLS ? 186 : 66) : c * 60 - 2; MEM32(columns) += 1, MEM32(rows) += 2;
}
static void port_map(int end) {
    static uint32_t picture, pitch, width; int h = (int)MEM32(0xE38DAC);
    if (!end) {
        if (!PORT_MAP) return; port_inside = 1, picture = MEM32(0xE92E18), pitch = MEM32(0xE38D94), width = MEM32(0xE38D9C);
        MEM32(0xE92E18) = port_scratch, MEM32(0xE38D9C) = port_w + 128, MEM32(0xE38D94) = (port_w + 128) * 2; return;
    }
    if (!port_inside) return; port_inside = 0, MEM32(0xE92E18) = picture, MEM32(0xE38D94) = pitch, MEM32(0xE38D9C) = width;
    for (int y = 30; y < h; y++) memcpy((void *)(RECOMP_MEM_BASE + picture + (size_t)y * pitch), (void *)(RECOMP_MEM_BASE + port_scratch + (size_t)(y + port_oy) * (size_t)(port_w + 128) * 2 + (size_t)port_ox * 2), (size_t)port_show * 2);
}
/* Every turn a page checks its buttons here: x, y, records of 36 bytes, how many. Those with picture 8 or 12 of group 365 are the arrows at a list's ends, up and down. */
static void port_buttons(uint32_t r, int n) {
    for (; n > 0 && n < 100; n--, r += 36) if (MEM16(r + 10) == 365 && MEM8(r + 24) && (MEM32(r + 12) == 8 || MEM32(r + 12) == 12)) port_arrow[MEM32(r + 12) == 12] = r, port_seen |= 1;
}
/* from a point of the screen to the buffer (not from the bar at the top), and back */
#define PORT_IN_X(x) ((x) + (uint32_t)(PORT_MAP && !port_inside ? port_ox : 0))
#define PORT_IN_Y(y) ((y) + (uint32_t)(PORT_MAP && !port_inside && (int)(y) >= 30 ? port_oy : 0))
#define PORT_OUT_X(x) ((x) - (uint32_t)(PORT_MAP && !port_inside ? port_ox : 0))
#define PORT_OUT_Y(y) ((y) - (uint32_t)(PORT_MAP && !port_inside ? port_oy : 0))
'''
S = []                                                  # address, old text, new text
def sub(new, old, *at): S.extend((a, old, new) for a in at)
sub(W, '0x400u', 0x4CFA09, 0x4CFD9D, 0x4DDEE7, 0x4DDF3D, 0x51E96D, 0x51E995, 0x51E9B4, 0x51E9C7, 0x51EA62, 0x51EBAB, 0x51F4A7, 0x51FE10, 0x51FF39, 0x536683)
sub(H, '0x300u', 0x4CFA0E, 0x4CFDA7, 0x4F8896)
sub('port_large ? (uint32_t)port_large : MEM32(0xE38E68)', 'MEM32(0xE38E68)', 0x4148FB)         # a new player's size, before the settings file is read
S.append((0x4148FB, 'eax = ', 'MEM32(0xE38E68) = eax = '))
S.append((0x414924, 'MEM8(0xE39089)', 'if (port_large) MEM32(0xE38E68) = port_large, MEM32(0xE38EE4) = 3; MEM8(0xE39089)'))         # and after the settings file: the Mac's setting decides. E38EE4 is the largest size known to be visible; the game asks about a larger one
# a film on the whole screen: the game goes to 640x480 for it and then back
S += [(0x4136C1, 'eax = ', 'port_film = 1; eax = '), (0x413872, 'PUSH32(esp, 1)', 'port_film = 0; PUSH32(esp, 1)')]
# F6, and "Windowed screen" in Display settings, change between the Mac's full screen and a window
S.append((0x41614C, 'edx = ', 'if (port_large) { port_turn = 1; goto L_0041635D; } edx = ')); sub('(port_large ? (uint32_t)port_full : MEM32(0xE38E5C))', 'MEM32(0xE38E5C)', 0x531303)
# the map: rows and columns with the side panel hidden (4DDEC0) and shown (4DDF20), and where the panel begins
sub('PORT_ROWS', '0x32u', 0x4DDEF2, 0x4DDF48); sub('PORT_COLS + 2', '0x10u', 0x4DDEF4); sub('PORT_COLS', '0xEu', 0x4DDF4A)
sub('port_w - 186', '0x346u', 0x51E974); sub('port_w - 66', '0x3BEu', 0x51E97E)
S.append((0x4303A0, 'ecx = ', 'port_view(esp + 0x14, esp + 0x18); ecx = '))
S += [(0x430D30, 'eax = ', 'port_map(0); eax = '), (0x430E56, 'RECOMP_FLAGS_OUT();', 'port_map(1); RECOMP_FLAGS_OUT();'), (0x430E60, 'eax = ', 'port_map(0); eax = '), (0x430EEC, 'RECOMP_FLAGS_OUT();', 'port_map(1); RECOMP_FLAGS_OUT();')]
# which tile is at a point, and where a tile is (for what is drawn over the map)
sub('PORT_IN_X(MEM32(0xE38E34))', 'MEM32(0xE38E34)', 0x430794); sub('PORT_IN_Y(MEM32(0xE38E30))', 'MEM32(0xE38E30)', 0x4307D0)
sub('PORT_IN_X(MEM32(esp + 0xC))', 'MEM32(esp + 0xC)', 0x430962); sub('PORT_IN_Y(MEM32(esp + 0x1C))', 'MEM32(esp + 0x1C)', 0x430998)
sub('= PORT_OUT_X(edx);', '= edx;', 0x4F0C5C, 0x4F0C7C, 0x4F0CB6); sub('= PORT_OUT_X(esi);', '= esi;', 0x4F0CEE)
sub('= PORT_OUT_Y(eax);', '= eax;', 0x4F0C92); sub('= PORT_OUT_Y(ecx);', '= ecx;', 0x4F0CCC, 0x4F0D02)
# what a slide of the fingers can move on this page: 1 a list with arrows, 2 the commerce overseer's list, 4 the map
S += [(0x4259A7, 'eax = ', 'port_buttons(esi, (int)ebp); eax = '), (0x55BB90, 'eax = ', 'port_seen |= 2; eax = '), (0x4CF660, 'PUSH32(esp, ecx)', 'port_seen |= 4; PUSH32(esp, ecx)')]
# the map reaches the lower edge, without the black line below it
S.append((0x51E9C2, 'PUSH32(esp, 9)', 'PUSH32(esp, port_h > 768 ? 0 : 9)'))
# the border at the right edge, 24 pixels
sub('port_w - 24', '0x3E8u', 0x51FE17, 0x53712A)
# the window about a building
sub('port_h / 2 + 12', '0x18Cu', 0x4F889E); sub('port_h - 8', '0x2F8u', 0x4F88B5); sub('248 + (port_w - 1024) / 2', '0xF8u', 0x4F88D0)
# the list of Egyptian names for a new family: its box (520D00) and where its names can be clicked (4D81A3)
sub('302 + (port_w - 1024) / 2', '0x12Eu', 0x520D0B, 0x4D81AE); sub('174 + (port_h - 768) / 2', '0xAEu', 0x520D10, 0x4D81B3)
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
# is a click on the map or on the panel below it? Without these a click on "open trade route" counted as one on the map (the first pair is the game's, the others the Mission Editor's)
sub('MEM32(0xE38DB0)', 'MEM32(0xE38D9C)', 0x4D9B2F, 0x407658, 0x4078A1, 0x4DA354, 0x4DA803, 0x4DABE8, 0x4DB0B9, 0x4DB60A, 0x4DBB84)
sub('MEM32(0xE38DAC)', 'MEM32(0xE38D98)', 0x4D9B4C, 0x40767D, 0x4078D1, 0x4DA37A, 0x4DA829, 0x4DAC0E, 0x4DB0DF, 0x4DB62F, 0x4DBBAA)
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
