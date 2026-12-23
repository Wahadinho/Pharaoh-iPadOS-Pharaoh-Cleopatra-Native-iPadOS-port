// The Game menu, View > Screen Size and the Shortcuts window. One list of actions serves all three: every key the game had in 1999, plus what the Mac adds.
// The game sees only its own keys, whatever the player chose here: an action sends the character or key the game knows, or calls the function its button calls.
// A key counts only where its action can be used (WHERE below), so C is the crime overlay in the city and the order to charge while a company is selected, and names can be typed freely.
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#include "port.h"
#include "keys.inc"
#define G32(a) (*(volatile int32_t *)(RECOMP_MEM_BASE + (a)))
#define G16(a) (*(volatile int16_t *)(RECOMP_MEM_BASE + (a)))
#define G8(a) (*(volatile uint8_t *)(RECOMP_MEM_BASE + (a)))
#define GSTR(a) ((char *)RECOMP_MEM_BASE + (uint32_t)(a))
enum { CITY = 1, COMPANY = 2, TRANSPORT = 4, WARSHIP = 8, OVERSEER = 16, ANYWHERE = 32, LIST = 64, UNITS = COMPANY | TRANSPORT | WARSHIP };
enum { CHAR, KEY, CALL, OURS, BUILD };                             // the game gets a character, a key (Windows code), a function is called with a number, it is the Mac's own, or a building is chosen: its list in the side panel, and its place there
enum { SHIFT = 1, CONTROL = 2, OPTION = 4, COMMAND = 8 };
enum { QUICK_SAVE, QUICK_LOAD, SAVE, LOAD, UNDO, FULL, SIZE_640, SIZE_800, SIZE_SCREEN };
#define CODE(c) (-(c))                                             // a key by its Mac key code; the others by the character printed on them
typedef struct { const char *id, *title; int kind; uint32_t arg, arg2; int where, key, mods; } action;
static const action A[] = {                                        // one without a kind of its own (no id) begins a group
    { 0, "Game" },
    { "pause", "Pause", CHAR, 'p', 0, CITY | UNITS, 'P' }, { "slower", "Slower", CHAR, '[', 0, CITY, '[' }, { "faster", "Faster", CHAR, ']', 0, CITY, ']' },
    { "quicksave", "Quick Save", OURS, QUICK_SAVE, 0, CITY, 'S', COMMAND }, { "quickload", "Quick Load", OURS, QUICK_LOAD, 0, CITY, 0 }, { "save", "Save…", OURS, SAVE, 0, CITY, 'S', COMMAND | SHIFT }, { "load", "Load…", OURS, LOAD, 0, CITY, 'O', COMMAND },
    { "undo", "Undo", OURS, UNDO, 0, CITY, 'Z', COMMAND }, { "leave", "Leave the Game", KEY, 0x1B, 0, CITY | UNITS, CODE(53) },
    { 0, "Overlays" },
    { "overlay", "Last Overlay or Normal View", CHAR, ' ', 0, CITY, CODE(49) }, { "water", "Water", CHAR, 'w', 0, CITY, 'W' }, { "fire", "Fire", CHAR, 'f', 0, CITY, 'F' }, { "damage", "Damage", CHAR, 'd', 0, CITY, 'D' }, { "crime", "Crime", CHAR, 'c', 0, CITY, 'C' },
    { "problems", "Problems", CHAR, 't', 0, CITY, 'T' }, { "malaria", "Malaria", CHAR, 'y', 0, CITY, 'Y' }, { "disease", "Disease", CHAR, 'z', 0, CITY, 'Z' }, { "tax", "Income Tax", CHAR, 'x', 0, CITY, 'X' }, { "cliffs", "Hide Cliffs", CHAR, 'h', 0, CITY, 'H' },
    { 0, "Overseers" },
    { "chief", "Chief Overseer", CHAR, '-', 0, CITY | OVERSEER, '-' }, { "workers", "Workers", CHAR, '`', 0, CITY | OVERSEER, '`' }, { "military", "Military", CHAR, '1', 0, CITY | OVERSEER, '1' }, { "political", "Political", CHAR, '2', 0, CITY | OVERSEER, '2' },
    { "ratings", "Ratings", CHAR, '3', 0, CITY | OVERSEER, '3' }, { "commerce", "Commerce", CHAR, '4', 0, CITY | OVERSEER, '4' }, { "granaries", "Granaries", CHAR, '5', 0, CITY | OVERSEER, '5' }, { "health", "Public Health", CHAR, '6', 0, CITY | OVERSEER, '6' },
    { "learning", "Learning", CHAR, '7', 0, CITY | OVERSEER, '7' }, { "diversions", "Diversions", CHAR, '8', 0, CITY | OVERSEER, '8' }, { "temples", "Temples", CHAR, '9', 0, CITY | OVERSEER, '9' }, { "treasury", "Treasury", CHAR, '0', 0, CITY | OVERSEER, '0' }, { "monuments", "Monuments", CHAR, '=', 0, CITY | OVERSEER, '=' },
    { 0, "Map" },
    { "left", "Scroll Left", KEY, 0x25, 0, CITY | UNITS, CODE(123) }, { "right", "Scroll Right", KEY, 0x27, 0, CITY | UNITS, CODE(124) }, { "up", "Scroll Up", KEY, 0x26, 0, CITY | UNITS, CODE(126) }, { "down", "Scroll Down", KEY, 0x28, 0, CITY | UNITS, CODE(125) },
    { "turnleft", "Turn the City Left", KEY, 0x21, 0, CITY, CODE(116) }, { "turnright", "Turn the City Right", KEY, 0x22, 0, CITY, CODE(121) }, { "north", "Turn North Up", KEY, 0x24, 0, CITY, CODE(115) },
    { "go1", "Go to Bookmark 1", CALL, 0x416AC0, 0, CITY | COMPANY, CODE(122) }, { "go2", "Go to Bookmark 2", CALL, 0x416AC0, 1, CITY | COMPANY, CODE(120) }, { "go3", "Go to Bookmark 3", CALL, 0x416AC0, 2, CITY | COMPANY, CODE(99) }, { "go4", "Go to Bookmark 4", CALL, 0x416AC0, 3, CITY | COMPANY, CODE(118) },
    { "set1", "Set Bookmark 1", CALL, 0x416B10, 0, CITY | UNITS, CODE(122), CONTROL }, { "set2", "Set Bookmark 2", CALL, 0x416B10, 1, CITY | UNITS, CODE(120), CONTROL }, { "set3", "Set Bookmark 3", CALL, 0x416B10, 2, CITY | UNITS, CODE(99), CONTROL }, { "set4", "Set Bookmark 4", CALL, 0x416B10, 3, CITY | UNITS, CODE(118), CONTROL },
    { 0, "Building" },
    { "rotate", "Turn a Statue, Gatehouse or Temple Complex", CHAR, 'r', 0, CITY, 'R' }, { "hold", "Hold a Monument in Place", CHAR, 'm', 0, CITY, 'M' },
    { 0, "Building Tools" },
    { "clear", "Clear Land", BUILD, 0x2, 1, CITY | LIST, 'B' }, { "road", "Road", BUILD, 0x3, 1, CITY | LIST, 'O' }, { "roadblock", "Roadblock", BUILD, 0x9, 12, CITY | LIST, 'K' },
    { "housing", "Housing", BUILD, 0x1, 1, CITY | LIST, 'U' }, { "garden", "Gardens", BUILD, 0x23, 1, CITY | LIST, 'G' }, { "plaza", "Plaza", BUILD, 0x23, 2, CITY | LIST, 'A' },
    { "statue1", "Small Statue", BUILD, 0x23, 3, CITY | LIST }, { "statue2", "Medium Statue", BUILD, 0x23, 4, CITY | LIST }, { "statue3", "Large Statue", BUILD, 0x23, 5, CITY | LIST },
    { "bridge", "Bridge", BUILD, 0x22, 1, CITY | LIST }, { "ferry", "Ferry Landing", BUILD, 0x22, 2, CITY | LIST }, { "ditch", "Irrigation Ditch", BUILD, 0x4, 3, CITY | LIST },
    { "waterlift", "Water Lift", BUILD, 0x4, 2, CITY | LIST },
    { 0, "Buildings" },
    { "well", "Well", BUILD, 0x5, 1, CITY | LIST }, { "watersupply", "Water Supply", BUILD, 0x5, 2, CITY | LIST }, { "physician", "Physician", BUILD, 0x5, 5, CITY | LIST },
    { "apothecary", "Apothecary", BUILD, 0x5, 4, CITY | LIST }, { "dentist", "Dentist", BUILD, 0x5, 3, CITY | LIST }, { "mortuary", "Mortuary", BUILD, 0x5, 6, CITY | LIST },
    { "firehouse", "Firehouse", BUILD, 0x9, 1, CITY | LIST }, { "architect", "Architect's Post", BUILD, 0x9, 2, CITY | LIST }, { "police", "Police Station", BUILD, 0x9, 3, CITY | LIST },
    { "taxcollector", "Tax Collector", BUILD, 0x9, 4, CITY | LIST }, { "courthouse", "Courthouse", BUILD, 0x9, 5, CITY | LIST }, { "bazaar", "Bazaar", BUILD, 0xC, 2, CITY | LIST },
    { "granary", "Granary", BUILD, 0xC, 1, CITY | LIST }, { "storage", "Storage Yard", BUILD, 0xC, 3, CITY | LIST }, { "dock", "Dock", BUILD, 0xC, 4, CITY | LIST },
    { "workcamp", "Work Camp", BUILD, 0x4, 7, CITY | LIST }, { "hunting", "Hunting Lodge", BUILD, 0x4, 5, CITY | LIST }, { "fishing", "Fishing Wharf", BUILD, 0x4, 6, CITY | LIST },
    { "cattle", "Cattle Ranch", BUILD, 0x4, 4, CITY | LIST }, { "school", "Scribal School", BUILD, 0x7, 1, CITY | LIST }, { "library", "Library", BUILD, 0x7, 2, CITY | LIST },
    { "booth", "Booth", BUILD, 0x8, 1, CITY | LIST }, { "bandstand", "Bandstand", BUILD, 0x8, 2, CITY | LIST }, { "pavilion", "Pavilion", BUILD, 0x8, 3, CITY | LIST },
    { "senet", "Senet House", BUILD, 0x8, 4, CITY | LIST }, { "juggler", "Juggler School", BUILD, 0x8, 5, CITY | LIST }, { "conservatory", "Conservatory", BUILD, 0x8, 6, CITY | LIST },
    { "dance", "Dance School", BUILD, 0x8, 7, CITY | LIST },
    { 0, "Company Orders" },
    { "company", "Show the Next Company", CHAR, 'l', 0, CITY, 'L' }, { "tight", "Hold Ground in Tight Formation", CHAR, 't', 0, COMPANY, 'T' }, { "loose", "Hold Ground in Loose Formation", CHAR, 'l', 0, COMPANY, 'L' }, { "engage", "Engage Nearby Enemies", CHAR, 'n', 0, COMPANY, 'N' },
    { "mopup", "Mop Up", CHAR, 'm', 0, COMPANY, 'M' }, { "charge", "Charge", CHAR, 'c', 0, COMPANY, 'C' }, { "turn", "Turn the Company", CHAR, 'r', 0, COMPANY, 'R' }, { "fort", "Return to Fort", CHAR, 'f', 0, COMPANY, 'F' },
    { 0, "Warship Orders" },
    { "wposition", "Hold Position", CHAR, 'h', 0, WARSHIP, 'H' }, { "wengage", "Engage Nearby Enemies", CHAR, 'n', 0, WARSHIP, 'N' }, { "wattack", "Seek and Destroy All Enemies", CHAR, 'a', 0, WARSHIP, 'A' }, { "wrepair", "Repair", CHAR, 'r', 0, WARSHIP, 'R' }, { "wwharf", "Return to Wharf", CHAR, 'w', 0, WARSHIP, 'W' },
    { 0, "Transport Ship Orders" },
    { "tposition", "Hold Position", CHAR, 'h', 0, TRANSPORT, 'H' }, { "tevade", "Evade Enemies", CHAR, 'e', 0, TRANSPORT, 'E' }, { "tembark", "Embark or Disembark", CHAR, 'k', 0, TRANSPORT, 'K' }, { "trepair", "Repair", CHAR, 'r', 0, TRANSPORT, 'R' }, { "twharf", "Return to Wharf", CHAR, 'w', 0, TRANSPORT, 'W' },
    { 0, "Screen" },
    { "window", "Full Screen or Window", OURS, FULL, 0, ANYWHERE, CODE(97) }, { "size640", "640 × 480", OURS, SIZE_640, 0, ANYWHERE, CODE(98) }, { "size800", "800 × 600", OURS, SIZE_800, 0, ANYWHERE, CODE(100) }, { "sizebest", "Your Screen's Own Size", OURS, SIZE_SCREEN, 0, ANYWHERE, CODE(101) },
};
enum { N = sizeof A / sizeof *A };
static int chord[N], standard[N];                                  // the key code, with the modifiers above it << 8; -1: none
static int wanted[16], n_wanted;                                   // actions to run at the end of the pump, outside AppKit's own loops
static int recording = -1; static NSString *said = @"";

// ---- keys by name
static unichar printed[128];                                       // what is printed on each key in the Mac's present layout
static void read_layout(void) {
    TISInputSourceRef s = TISCopyCurrentKeyboardLayoutInputSource(); CFDataRef d = s ? TISGetInputSourceProperty(s, kTISPropertyUnicodeKeyLayoutData) : NULL; memset(printed, 0, sizeof printed);
    if (d) for (UInt16 c = 0; c < 128; c++) { UInt32 dead = 0; UniChar u[4]; UniCharCount n = 0; if (!UCKeyTranslate((const UCKeyboardLayout *)CFDataGetBytePtr(d), c, kUCKeyActionDisplay, 0, LMGetKbdType(), kUCKeyTranslateNoDeadKeysMask, &dead, 4, &n, u) && n == 1 && u[0] > 32 && u[0] != 127) printed[c] = [[NSString stringWithCharacters:u length:1].uppercaseString characterAtIndex:0]; }
    if (s) CFRelease(s);
}
static int keypad(int c) { return c >= 65 && c <= 92; }
static int code_of(int key) {                                      // where a character is, or was on an American keyboard
    if (key <= 0) return key ? -key : -1; for (int c = 0; c < 128; c++) if (printed[c] == key && !keypad(c)) return c;
    int vk = key == '[' ? 0xDB : key == ']' ? 0xDD : key == '-' ? 0xBD : key == '=' ? 0xBB : key == '`' ? 0xC0 : key; for (int c = 0; c < 128; c++) if (VK[c] == vk && !keypad(c)) return c; return -1;
}
uint32_t port_key_code(int c) { unichar p = c < 128 && !keypad(c) ? printed[c] : 0; return p >= 'A' && p <= 'Z' ? p : c < 128 ? VK[c] : 0; }      // letters as printed, the rest by place
static const struct { int code; unichar shown; const char *name; } SPECIAL[] = { { 49, ' ', "Space" }, { 53, 27, "Esc" }, { 36, 13, "Return" }, { 48, 9, "Tab" }, { 51, 8, "Delete" }, { 76, 3, "Enter" }, { 117, 0xF728, "Forward Delete" }, { 123, 0xF702, "←" }, { 124, 0xF703, "→" }, { 126, 0xF700, "↑" }, { 125, 0xF701, "↓" }, { 116, 0xF72C, "Page Up" }, { 121, 0xF72D, "Page Down" }, { 115, 0xF729, "Home" }, { 119, 0xF72B, "End" },
    { 122, 0xF704, "F1" }, { 120, 0xF705, "F2" }, { 99, 0xF706, "F3" }, { 118, 0xF707, "F4" }, { 96, 0xF708, "F5" }, { 97, 0xF709, "F6" }, { 98, 0xF70A, "F7" }, { 100, 0xF70B, "F8" }, { 101, 0xF70C, "F9" }, { 109, 0xF70D, "F10" }, { 103, 0xF70E, "F11" }, { 111, 0xF70F, "F12" } };
static unichar shown(int c) { for (size_t i = 0; i < sizeof SPECIAL / sizeof *SPECIAL; i++) if (SPECIAL[i].code == c) return SPECIAL[i].shown; return c < 128 ? printed[c] : 0; }
static NSString *name_of(int k) {
    if (k < 0) return @"None"; int c = k & 255, m = k >> 8; NSString *n = nil; for (size_t i = 0; i < sizeof SPECIAL / sizeof *SPECIAL; i++) if (SPECIAL[i].code == c) n = @(SPECIAL[i].name);
    if (!n) n = c < 128 && printed[c] ? [NSString stringWithFormat:@"%@%C", keypad(c) ? @"Keypad " : @"", printed[c]] : [NSString stringWithFormat:@"Key %d", c];
    return [NSString stringWithFormat:@"%@%@%@%@%@", m & CONTROL ? @"⌃" : @"", m & OPTION ? @"⌥" : @"", m & SHIFT ? @"⇧" : @"", m & COMMAND ? @"⌘" : @"", n];
}

// ---- the player's choices: only what differs from the standard is kept, by the action's name
static int overlap(int a, int b) { return (a & b) || ((a | b) & ANYWHERE); }
static void load_keys(void) {
    NSDictionary *d = [port_prefs() dictionaryForKey:@"Keys"];
    for (int i = 0; i < N; i++) { int c = A[i].id && A[i].key ? code_of(A[i].key) : -1; standard[i] = c < 0 ? -1 : c | A[i].mods << 8; id v = A[i].id ? d[@(A[i].id)] : nil; chord[i] = [v isKindOfClass:NSNumber.class] ? [v intValue] : standard[i]; }
    for (int i = 0; i < N; i++) if (A[i].id && chord[i] >= 0 && !d[@(A[i].id)]) for (int j = 0; j < N; j++) if (A[j].id && j != i && d[@(A[j].id)] && chord[j] == chord[i] && overlap(A[i].where, A[j].where)) { chord[i] = -1; break; }      // the player gave this key away before there was this action
}
static void save_keys(void) {
    NSMutableDictionary *d = [NSMutableDictionary new]; for (int i = 0; i < N; i++) if (A[i].id && chord[i] != standard[i]) d[@(A[i].id)] = @(chord[i]);
    if (d.count) [port_prefs() setObject:d forKey:@"Keys"]; else [port_prefs() removeObjectForKey:@"Keys"];
}
static NSString *title_of(int i) { int g = i; while (A[g].id) g--; return g ? [NSString stringWithFormat:@"%s (%s)", A[i].title, A[g].title] : @(A[i].title); }
static void give(int i, int k) {                                   // a key belongs to one action in each place, so the others there lose it
    NSMutableArray *lost = [NSMutableArray new]; if (k >= 0) for (int j = 0; j < N; j++) if (A[j].id && j != i && chord[j] == k && overlap(A[i].where, A[j].where)) chord[j] = -1, [lost addObject:title_of(j)];
    chord[i] = k; save_keys(); said = lost.count ? [NSString stringWithFormat:@"%@ was the key of %@, which has none now.", name_of(k), [lost componentsJoinedByString:@" and "]] : @"";
    port_log("shortcut: %s is %s. %s", title_of(i).UTF8String, name_of(k).UTF8String, said.UTF8String);
}
static void restore_all(void) { [port_prefs() removeObjectForKey:@"Keys"]; load_keys(); said = @"Every shortcut is back to the game's own."; port_log("shortcuts: all restored"); }

// ---- what can be done now, and doing it
static int here(void) {
    switch (G8(0xE38DDA)) { case 1: return CITY; case 0x1E: case 0x49: return COMPANY; case 0x1F: return TRANSPORT; case 0x20: return WARSHIP; case 6: return LIST; case 7: return OVERSEER;
        case 9: return G32(0xEADD50) == 4 ? COMPANY : G32(0xEADD50) == 5 ? WARSHIP : G32(0xEADD50) == 6 ? TRANSPORT : 0; } return 0;       // the panel about a company or a ship takes its orders too
}
static int quick_file(char *host, size_t n) { char g[600]; snprintf(g, sizeof g, "%s\\quicksave.sav", GSTR(hle_call_guest(0x5169C0, 0, NULL))); return hle_host_path(g, host, n); }
// The side panel's lists: 30 places each at 5CE3B8, some of which open a further list. The game's own functions say what a mission allows and choose a building.
static int allowed(uint32_t list, int place) {
    static const uint8_t PARENT[][3] = { { 0x22, 9, 13 }, { 0x23, 9, 14 } }; for (size_t i = 0; i < sizeof PARENT / sizeof *PARENT; i++) if (PARENT[i][0] == list && !allowed(PARENT[i][1], PARENT[i][2])) return 0;
    int32_t was = G32(0x7056EC); G32(0x7056EC) = (int32_t)list; uint32_t after[] = { list, (uint32_t)(place - 2) };      // 404120 counts what is allowed in the list, 403F10 finds the next one after a place (from 0; 0 also when there is none)
    int yes = hle_call_guest(0x404120, 0, NULL) > 0 && (int)hle_call_guest(0x403F10, 2, after) == place - 1; G32(0x7056EC) = was; return yes;
}
static void build(uint32_t list, int place) { int32_t was = G32(0xD3B198); G32(0x7056EC) = (int32_t)list; G32(0xD3B198) = place; hle_call_guest(0x405200, 0, NULL); G32(0xD3B198) = was; }       // a click on that place
static int can(int i) {
    if (!port_running()) return 0; if (A[i].where & ANYWHERE) return 1; if (!(A[i].where & here())) return 0; if (A[i].kind == BUILD) return G32(0x605A3C) != 1 && allowed(A[i].arg, (int)A[i].arg2); if (A[i].kind != OURS) return 1;
    char h[1200]; return A[i].arg == UNDO ? G32(0xBC968C) == 1 && G32(0xBC9694) == 1 : A[i].arg == QUICK_LOAD ? quick_file(h, sizeof h) : 1;
}
static void quick(int load) {                                      // the Save and Load pages' own button, with the name filled in
    char h[1200], old[1210], last[0x44]; int have = quick_file(h, sizeof h); if (load && !have) { port_note("There is no quick save yet"); return; }
    snprintf(old, sizeof old, "%s.old", h); if (!load && have) rename(h, old), hle_path_changed();        // the game would ask before writing over it
    memcpy(last, GSTR(0xE370BC), sizeof last); int32_t arg = G32(0xD3B198); strcpy(GSTR(0xE37100), "quicksave"); G32(0xD3B1BC) = 1, G8(0xD3B1C0) = (uint8_t)load, G32(0xD3B198) = 1; hle_call_guest(0x402720, 0, NULL);
    memcpy(GSTR(0xE370BC), last, sizeof last); G32(0xD3B198) = arg; if (load) { port_note("Quick save loaded"); return; }
    hle_path_changed(); int ok = quick_file(h, sizeof h); if (have) ok ? remove(old) : rename(old, h), hle_path_changed(); if (!ok) port_note("The game could not be saved");       // the game itself says that it was
}
static void run(int i) {
    const action *a = &A[i]; port_log("action %s%s", a->id, can(i) ? "" : ": not possible here"); if (!can(i)) return; uint32_t h = hle_first_hwnd();
    if (a->kind == CHAR) {
        hle_post_message(h, 0x102, a->arg, 1); if (!strcmp(a->id, "rotate")) hle_tap_key('R');      // the building at the pointer asks for the key itself
        int s = G32(0xE38E6C) + (a->arg == ']' ? 10 : -10); char t[40]; if (a->arg == '[' || a->arg == ']') snprintf(t, sizeof t, "Speed %d%%", s < 10 ? 10 : s > 100 ? 100 : s), port_note(t);
    } else if (a->kind == KEY) port_key(1, a->arg), port_key(0, a->arg);
    else if (a->kind == BUILD) build(a->arg, (int)a->arg2);
    else if (a->kind == CALL) { hle_call_guest(a->arg, 1, &a->arg2); if (a->arg == 0x416B10) { char t[40]; snprintf(t, sizeof t, "Bookmark %d set", a->arg2 + 1); port_note(t); } }
    else switch (a->arg) {
        case QUICK_SAVE: quick(0); break; case QUICK_LOAD: quick(1); break; case SAVE: hle_call_guest(0x402540, 0, NULL); break; case LOAD: hle_call_guest(0x402450, 0, NULL); break; case UNDO: hle_call_guest(0x406010, 0, NULL); break;
        case FULL: port_switch_full(); break; case SIZE_640: port_choose_size(640, 480); break; case SIZE_800: port_choose_size(800, 600); break; case SIZE_SCREEN: port_choose_size(0, 0); break; }
}
static void want(int i) { if (n_wanted < 16) wanted[n_wanted++] = i; }
void port_menus_run(void) { static int busy; if (busy || !n_wanted) return; busy = 1; for (int i = 0; i < n_wanted; i++) run(wanted[i]); n_wanted = 0; busy = 0; }

// ---- a key typed. 1: it was taken. Else the game gets it as it is.
static int mods_of(NSEvent *e) { NSEventModifierFlags f = e.modifierFlags; return (f & NSEventModifierFlagShift ? SHIFT : 0) | (f & NSEventModifierFlagControl ? CONTROL : 0) | (f & NSEventModifierFlagOption ? OPTION : 0) | (f & NSEventModifierFlagCommand ? COMMAND : 0); }
static int find(int k, int w) { for (int i = 0; i < N; i++) if (A[i].id && chord[i] == k && ((A[i].where & w) || (A[i].where & ANYWHERE && (w || k >> 8 & (CONTROL | COMMAND) || shown(k & 255) >= 0xF700)))) return i; return -1; }     // a letter for the screen's actions must not get in the way of a name being typed
static void refresh(void); static void recorded(NSEvent *e);
int port_menus_key(NSEvent *e, int mine) {
    static uint8_t held[128]; int down = e.type == NSEventTypeKeyDown, c = e.keyCode; if (c > 127) return 0;
    if (recording >= 0) { if (down && !e.isARepeat) recorded(e); return 1; }
    if (!down) { if (!held[c]) return 0; if (held[c] != 1) port_key(0, held[c]); held[c] = 0; return 1; }
    int m = mods_of(e), w = here(), i = find(c | m << 8, w); if (!mine && !(m & COMMAND)) return 0;
    if (i < 0 && (m & (CONTROL | OPTION)) == (CONTROL | OPTION) && !(m & COMMAND)) return 0;      // the game's own: with C it opens the window for cheats
    if (i < 0 && m && !(m & COMMAND)) i = find(c, w);              // Shift and the others change nothing for a key that has no action with them; in the Mission Editor the game itself makes Control with an arrow a faster one
    if (i < 0) { if (m & COMMAND) return 0; for (int j = 0; j < N; j++) if (A[j].id && standard[j] == c && (A[j].where & (w | ANYWHERE))) return held[c] = 1; return c == 96; }        // the key of an action that has another one now. F5 moved the game's window in Windows
    if (A[i].kind == KEY && !(m & COMMAND)) { port_key(1, held[c] = (uint8_t)A[i].arg); return 1; }
    if (!(m & COMMAND)) held[c] = 1; if (!e.isARepeat || (A[i].kind == CHAR && (A[i].arg == '[' || A[i].arg == ']'))) want(i); return 1;
}

// ---- the menus
static NSMenu *game, *sizes; static NSMutableArray<NSMenu *> *groups;
@interface GameMenus : NSObject <NSMenuDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate> @end
static GameMenus *me; static NSWindow *panel; static NSTableView *list; static NSTextField *status;
static void size_items(void) {                                     // sizes in the screen's shape fill it; the smaller, the larger everything looks
    [sizes removeAllItems]; int nw, nh, w, h; port_sizes(&nw, &nh, &w, &h); double most = fmin(2560.0 / nw, 1600.0 / nh), least = fmax(1024.0 / nw, 768.0 / nh), f[] = { 1.4, 1.2, 1, 0.85, 0.75, least }, was = 9; int ticked = 0;
    void (^add)(int, int, NSString *) = ^(int W, int H, NSString *more) { NSMenuItem *i = [sizes addItemWithTitle:[NSString stringWithFormat:@"%d × %d%@", W, H, more] action:@selector(size:) keyEquivalent:@""]; i.target = me; i.representedObject = @[@(W), @(H)]; i.enabled = port_running(); i.state = W == w && H == h ? NSControlStateValueOn : NSControlStateValueOff; };
    for (int i = 0; i < 6; i++) {
        double k = fmin(f[i], most); if (k > 1 && k < 1.1) k = 1; if (k < least || k > was - 0.04) continue; was = k; int W = k == 1 ? nw : (int)floor(nw * k / 2) * 2, H = k == 1 ? nh : (int)ceil(nh * k - 0.001); if (W < 1024 || H < 768) continue;
        add(W, H, k == 1 ? @"  — your screen" : @""); ticked |= W == w && H == h;
    }
    [sizes addItem:NSMenuItem.separatorItem]; add(1024, 768, @""), add(800, 600, @""), add(640, 480, @""); if (!ticked && w != 1024 && w != 800 && w != 640) add(w, h, @"");
    [sizes addItem:NSMenuItem.separatorItem]; [sizes addItemWithTitle:@"A smaller size makes everything larger" action:nil keyEquivalent:@""].enabled = NO;
}
static void fill(NSMenu *m) {
    for (NSMenuItem *it in m.itemArray) {
        int i = (int)it.tag; if (it.submenu || it.separatorItem || i <= 0 || i >= N) continue; it.enabled = can(i); if (!strcmp(A[i].id, "pause")) it.title = G8(0xE38E60) && port_running() ? @"Resume" : @"Pause";
        unichar u = chord[i] < 0 ? 0 : shown(chord[i] & 255); int k = chord[i] < 0 ? 0 : chord[i] >> 8; it.keyEquivalent = u ? [NSString stringWithCharacters:&u length:1].lowercaseString : @"";
        it.keyEquivalentModifierMask = (k & SHIFT ? NSEventModifierFlagShift : 0) | (k & CONTROL ? NSEventModifierFlagControl : 0) | (k & OPTION ? NSEventModifierFlagOption : 0) | (k & COMMAND ? NSEventModifierFlagCommand : 0);
    }
}
@implementation GameMenus
- (void)menuNeedsUpdate:(NSMenu *)m { if (m == sizes) size_items(); else fill(m); }
- (void)menuDidClose:(NSMenu *)m { if (m != sizes) for (NSMenuItem *i in m.itemArray) if (!i.submenu) i.keyEquivalent = @""; }      // AppKit would take any key an item shows
- (BOOL)menuHasKeyEquivalent:(NSMenu *)m forEvent:(NSEvent *)e target:(id *)t action:(SEL *)a { return NO; }                        // port_menus_key has seen it already
- (void)pick:(NSMenuItem *)i { want((int)i.tag); }
- (void)size:(NSMenuItem *)i { NSArray *s = i.representedObject; port_choose_size([s[0] intValue], [s[1] intValue]); }
- (void)showKeys:(id)s { port_shortcuts_show(); }
// the Shortcuts window: a table, a group's name or an action in each row
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return N; }
- (BOOL)tableView:(NSTableView *)t isGroupRow:(NSInteger)r { return !A[r].id; }
- (BOOL)tableView:(NSTableView *)t shouldSelectRow:(NSInteger)r { return NO; }
- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)r {
    if (!A[r].id) { NSTextField *l = [NSTextField labelWithString:@(A[r].title)]; l.font = [NSFont boldSystemFontOfSize:NSFont.systemFontSize]; return l; }
    if ([c.identifier isEqual:@"Action"]) { NSTextField *l = [NSTextField labelWithString:@(A[r].title)]; NSStackView *v = [NSStackView stackViewWithViews:@[l]]; v.alignment = NSLayoutAttributeCenterY; v.edgeInsets = NSEdgeInsetsMake(0, 2, 0, 0); return v; }
    BOOL key = [c.identifier isEqual:@"Key"], clear = [c.identifier isEqual:@"Clear"]; if (clear ? chord[r] < 0 : !key && chord[r] == standard[r]) return nil;
    NSButton *b = [NSButton buttonWithTitle:key ? recording == r ? @"Type a key…" : name_of(chord[r]) : clear ? @"✕" : @"Reset" target:self action:key ? @selector(record:) : clear ? @selector(clear:) : @selector(reset:)]; b.tag = r; b.controlSize = NSControlSizeSmall; b.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize + 1];
    if (clear) b.bordered = NO, b.toolTip = @"No key"; else if (!key) b.toolTip = [@"Back to " stringByAppendingString:name_of(standard[r])]; return b;
}
- (void)record:(NSButton *)b { recording = recording == b.tag ? -1 : (int)b.tag; said = recording < 0 ? @"" : @"Type the new key, with ⌘, ⌃, ⌥ or ⇧ if you like. Esc cancels."; refresh(); }
- (void)clear:(NSButton *)b { recording = -1; give((int)b.tag, -1); refresh(); }
- (void)reset:(NSButton *)b { recording = -1; give((int)b.tag, standard[b.tag]); refresh(); }
- (void)restore:(id)s { recording = -1; restore_all(); refresh(); }
- (void)layout:(NSNotification *)n { read_layout(); load_keys(); refresh(); }
- (void)windowDidResignKey:(NSNotification *)n { if (recording >= 0) recording = -1, said = @"", refresh(); }
- (void)windowWillClose:(NSNotification *)n { recording = -1; said = @""; port_front(); }
@end
static void refresh(void) { [list reloadData]; status.stringValue = said; }
static void recorded(NSEvent *e) {
    int c = e.keyCode, m = mods_of(e), k = c | m << 8, i = recording; recording = -1; unichar p = printed[c & 127];
    if (c == 53) said = @"Not changed.";
    else if (m & COMMAND && !(m & (SHIFT | OPTION)) && (p == 'Q' || p == 'H' || p == 'W' || p == 'M' || p == ',' || c == 48 || c == 49 || (p == 'F' && m & CONTROL))) said = [NSString stringWithFormat:@"The Mac uses %@ itself.", name_of(k)];
    else give(i, k);
    port_log("shortcuts window: %s", said.UTF8String); refresh();
}
void port_shortcuts_show(void) {
    if (!panel) {
        panel = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 620, 620) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO]; panel.title = @"Shortcuts"; panel.releasedWhenClosed = NO; panel.delegate = me; panel.contentMinSize = NSMakeSize(560, 300);
        list = [NSTableView new]; list.dataSource = me; list.delegate = me; list.style = NSTableViewStyleFullWidth; list.usesAlternatingRowBackgroundColors = YES; list.rowHeight = 24; list.floatsGroupRows = NO; list.allowsColumnReordering = NO;
        NSString *names[] = { @"Action", @"Key", @"Clear", @"Reset" }; double wide[] = { 330, 130, 24, 70 }; for (int i = 0; i < 4; i++) { NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier:names[i]]; c.title = i < 2 ? names[i] : @""; c.width = wide[i]; c.resizingMask = i ? NSTableColumnNoResizing : NSTableColumnAutoresizingMask; [list addTableColumn:c]; }
        NSScrollView *s = [NSScrollView new]; s.documentView = list; s.hasVerticalScroller = YES; s.borderType = NSBezelBorder;
        NSTextField *help = [NSTextField wrappingLabelWithString:@"Click a key to change it. A key can serve once in the city and again for a selected company or ship."]; status = [NSTextField wrappingLabelWithString:@""]; status.textColor = NSColor.secondaryLabelColor;
        NSButton *all = [NSButton buttonWithTitle:@"Restore Defaults" target:me action:@selector(restore:)]; [all setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal]; [all setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal]; [status setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal]; [status setContentCompressionResistancePriority:200 forOrientation:NSLayoutConstraintOrientationHorizontal];
        NSStackView *foot = [NSStackView stackViewWithViews:@[status, all]], *v = [NSStackView stackViewWithViews:@[help, s, foot]]; v.orientation = NSUserInterfaceLayoutOrientationVertical; v.alignment = NSLayoutAttributeLeading; v.edgeInsets = NSEdgeInsetsMake(14, 16, 14, 16); v.spacing = 10;
        panel.contentView = v; for (NSView *x in @[help, s, foot]) [x.widthAnchor constraintEqualToAnchor:v.widthAnchor constant:-32].active = YES; [foot.heightAnchor constraintGreaterThanOrEqualToConstant:32].active = YES; [panel setContentSize:NSMakeSize(620, 620)]; [panel center];
    }
    refresh(); panel.level = port_panel_level(); if (!getenv("BEHIND")) [panel makeKeyAndOrderFront:nil];
}
NSWindow *port_shortcuts_window(void) { return panel.visible ? panel : nil; }
void port_menus_start(NSMenu *bar, NSMenu *app, NSMenu *view) {
    me = [GameMenus new]; read_layout(); load_keys(); [NSNotificationCenter.defaultCenter addObserver:me selector:@selector(layout:) name:NSTextInputContextKeyboardSelectionDidChangeNotification object:nil];
    NSMenuItem *s = [app insertItemWithTitle:@"Shortcuts…" action:@selector(showKeys:) keyEquivalent:@"," atIndex:0]; s.target = me; [app insertItem:NSMenuItem.separatorItem atIndex:1];
    game = [[NSMenu alloc] initWithTitle:@"Game"]; game.delegate = me; game.autoenablesItems = NO; groups = [NSMutableArray new]; NSMenu *m = game;
    for (int i = 0; i < N; i++) {
        if (!A[i].id) { if (!strcmp(A[i].title, "Screen")) break; if (i == 0) continue; if (m == game) [game addItem:NSMenuItem.separatorItem]; m = [[NSMenu alloc] initWithTitle:@(A[i].title)]; m.delegate = me; m.autoenablesItems = NO; [game addItemWithTitle:m.title action:nil keyEquivalent:@""].submenu = m; [groups addObject:m]; continue; }
        if (!strcmp(A[i].id, "quicksave") || !strcmp(A[i].id, "undo") || !strcmp(A[i].id, "water") || !strcmp(A[i].id, "turnleft") || !strcmp(A[i].id, "go1") || !strcmp(A[i].id, "set1") || !strcmp(A[i].id, "leave") || !strcmp(A[i].id, "statue1") || !strcmp(A[i].id, "bridge") || !strcmp(A[i].id, "firehouse") || !strcmp(A[i].id, "bazaar") || !strcmp(A[i].id, "school")) [m addItem:NSMenuItem.separatorItem];
        NSMenuItem *it = [m addItemWithTitle:@(A[i].title) action:@selector(pick:) keyEquivalent:@""]; it.target = me; it.tag = i;
    }
    [game addItem:NSMenuItem.separatorItem]; [game addItemWithTitle:@"Change Shortcuts…" action:@selector(showKeys:) keyEquivalent:@""].target = me; NSMenuItem *g = [[NSMenuItem alloc] initWithTitle:@"Game" action:nil keyEquivalent:@""]; g.submenu = game; [bar insertItem:g atIndex:1];
    sizes = [[NSMenu alloc] initWithTitle:@"Screen Size"]; sizes.delegate = me; sizes.autoenablesItems = NO; [view addItemWithTitle:@"Screen Size" action:nil keyEquivalent:@""].submenu = sizes;
}

// ---- for tests (INPUT): menu | pick id | sizes | keys [file.png] | setkey id code [mods] | reset id | resetall
static void log_menu(NSMenu *m) { [me menuNeedsUpdate:m]; for (NSMenuItem *i in m.itemArray) if (!i.separatorItem) { int k = i.tag > 0 && i.tag < N ? chord[i.tag] : -1; port_log("menu %s: %s%s%s%s%s", m.title.UTF8String, i.state ? "[tick] " : "", i.title.UTF8String, i.submenu ? " >" : i.enabled ? "" : " (grey)", k < 0 ? "" : "  ", k < 0 ? "" : name_of(k).UTF8String); } [me menuDidClose:m]; }
int port_menus_script(const char *w, const char *arg) {
    char id[40] = ""; int c = 0, m = 0, i; sscanf(arg, "%39s %d %d", id, &c, &m); for (i = N - 1; i > 0; i--) if (A[i].id && !strcmp(A[i].id, id)) break;
    if (!strcmp(w, "menu")) { log_menu(game); for (NSMenu *g in groups) log_menu(g); }
    else if (!strcmp(w, "sizes")) log_menu(sizes);
    else if (!strcmp(w, "pick")) { if (i) want(i); }
    else if (!strcmp(w, "setkey")) { recording = i; recorded([NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:(m & 1 ? NSEventModifierFlagShift : 0) | (m & 2 ? NSEventModifierFlagControl : 0) | (m & 4 ? NSEventModifierFlagOption : 0) | (m & 8 ? NSEventModifierFlagCommand : 0) timestamp:0 windowNumber:0 context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:(unsigned short)c]); }
    else if (!strcmp(w, "reset")) give(i, standard[i]); else if (!strcmp(w, "resetall")) restore_all();
    else if (!strcmp(w, "keys")) {
        port_shortcuts_show(); [panel.contentView layoutSubtreeIfNeeded]; if (c) [list scrollRowToVisible:c]; NSView *v = panel.contentView.superview; NSBitmapImageRep *r = [v bitmapImageRepForCachingDisplayInRect:v.bounds]; [v cacheDisplayInRect:v.bounds toBitmapImageRep:r];
        [[r representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(port_path(id)) atomically:YES]; port_log("shortcuts window: %.0f x %.0f, %s", v.bounds.size.width, v.bounds.size.height, status.stringValue.UTF8String);
    } else return 0;
    return 1;
}
