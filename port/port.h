// Shared by the Pharaoh Mac host: what our files add on top of pcrecomp's win32hle layer.
#pragma once
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "recomp_types.h"
#include "win32hle.h"

typedef struct { const char *name; uint32_t va; } port_export_t;
typedef struct { const char *name, *path; const port_export_t *exports; } port_dll_t;
extern const port_dll_t port_dlls[];                    // the translated DLLs (work/port/gen/tables.c)
uint32_t port_proc_address(uint32_t base, uint32_t name);
extern const win32hle_shim port_user[], port_gdi[], port_stubs[];

void port_log(const char *fmt, ...);
int  port_trace(const char *topic);                     // TRACE=topic,topic... or TRACE=all
double port_seconds(void);                              // since the start
extern char port_user_folder[];                          // settings and saves
const char *port_path(const char *p);                    // one of our own files: the game changes the current folder, these stay with the project
void port_unimplemented(const char *name);
void port_backtrace(void);

// screen.m: the window, the picture and the input
void port_screen_start(void);                           // before the game runs
uint32_t hle_ticks_ms(void);
extern int port_new_player;                          // no settings saved yet
void port_screen_pump(void);                            // the message queue is empty: Mac events in, a changed picture out
int  port_screen_png(const char *path);                 // the game's picture now; 1 if written
void port_screen_quit(void);                            // ask the game to close
#ifdef __OBJC__
@class NSUserDefaults, NSEvent, NSMenu, NSWindow;
NSUserDefaults *port_prefs(void);                       // the Mac settings; tests have their own
// menus.m: the Game menu, the sizes and the shortcuts
void port_menus_start(NSMenu *bar, NSMenu *app, NSMenu *view);
int  port_menus_key(NSEvent *e, int mine);              // a key event, mine: for the game's window; 1 if it was taken
void port_menus_run(void);                              // what the player asked for, at the end of the pump
int  port_menus_script(const char *word, const char *arg);
NSWindow *port_shortcuts_window(void);                  // while it is open
#endif
void port_shortcuts_show(void);
uint32_t port_key_code(int mac_code);                   // the Windows code of a key
// screen.m, for menus.m
int  port_running(void);                                // the game has shown a picture
void port_key(int down, uint32_t vk);
void hle_tap_key(uint32_t vk);                          // GetAsyncKeyState says once that it was just pressed (patch_runtime.py)
void port_note(const char *text);                       // a line over the picture, for a moment
void port_switch_full(void);
void port_front(void);
long port_panel_level(void);
void port_sizes(int *screen_w, int *screen_h, int *w, int *h);       // the screen's own size and the one in use
void port_choose_size(int w, int h);                    // 0, 0: the screen's own
