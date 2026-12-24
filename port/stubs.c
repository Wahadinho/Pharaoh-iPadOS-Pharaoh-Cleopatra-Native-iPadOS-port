// What the game or its libraries import and the Mac has no use for: 3D cards, MIDI, a CD drive's volume.
#include "port.h"
uint32_t hle_d3d_query(const uint8_t *iid) { (void)iid; return 0; }
uint32_t hle_d3d_surface_query(uint32_t s, const uint8_t *iid) { (void)s, (void)iid; return 0; }
void hle_ws_poll(void) {}                                 // no network
#define NO(name, value, args) static void s_##name(void) { RET(value, args); }
NO(OpenIcon, 1, 1) NO(IsIconic, 0, 1) NO(ShellExecuteA, 33, 6) NO(DisableThreadLibraryCalls, 1, 1) NO(SuspendThread, 0, 1)
NO(midiOutOpen, 6, 5) NO(midiOutClose, 0, 1) NO(midiOutReset, 0, 1) NO(midiOutShortMsg, 0, 2) NO(midiOutLongMsg, 0, 3) NO(midiOutPrepareHeader, 0, 3) NO(midiOutUnprepareHeader, 0, 3)     // 6: no driver
NO(auxGetNumDevs, 0, 0) NO(auxGetDevCapsA, 2, 3) NO(auxGetVolume, 2, 2) NO(auxSetVolume, 2, 2) NO(mciSendCommandA, 263, 4)
static void s_GetProfileStringA(void) {                  // (section, key, default, buffer, size): win.ini is empty
    const char *d = ASTR(2) ? ASTR(2) : ""; uint32_t n = A32(4); if (n) snprintf(ASTR(3), n, "%s", d); RET(n ? strlen(ASTR(3)) : 0, 5);
}
static void s_GetProfileIntA(void) { RET(A32(2), 3); }     // (section, key, default)
static void s_GetWindowThreadProcessId(void) { if (A32(1)) MEM32(A32(1)) = 4; RET(hle_thread_id(), 2); }
static void s_SystemParametersInfoA(void) {              // (action, n, out, flags)
    if (A32(0) == 0x30 && A32(2)) { int w, h, b; hle_dd_mode(&w, &h, &b); MEM32(A32(2)) = MEM32(A32(2) + 4) = 0; MEM32(A32(2) + 8) = (uint32_t)w; MEM32(A32(2) + 12) = (uint32_t)h; } else if (port_trace("user")) port_log("SystemParametersInfo %X", A32(0));
    RET(1, 4);
}
static void s_GetMessagePos(void) { int x, y; hle_input_position(&x, &y); RET((uint32_t)(y << 16 | (x & 0xFFFF)), 0); }
static void s_GetMessageTime(void) { RET(hle_ticks_ms(), 0); }
#define S(n) { #n, s_##n }
const win32hle_shim port_stubs[] = { S(OpenIcon), S(IsIconic), S(ShellExecuteA), S(DisableThreadLibraryCalls), S(SuspendThread), S(midiOutOpen), S(midiOutClose), S(midiOutReset), S(midiOutShortMsg), S(midiOutLongMsg), S(midiOutPrepareHeader), S(midiOutUnprepareHeader),
    S(auxGetNumDevs), S(auxGetDevCapsA), S(auxGetVolume), S(auxSetVolume), S(mciSendCommandA), S(GetProfileStringA), S(GetProfileIntA), S(GetWindowThreadProcessId), S(SystemParametersInfoA), S(GetMessagePos), S(GetMessageTime), { 0, 0 } };
