# Shortcuts, screen sizes and windowed mode: results

Tested 23 December 2026 on a Mac with a screen of 1728x1117 points (3456x2234 pixels).

## What the player gets

- **The game starts in full screen at the screen's own size**, whatever size its old settings file holds. One pixel of the game is one point, so exactly 2x2 pixels of this Mac's screen.
- **View > Screen Size** lists sizes for this screen, from 640x480 up. A smaller size makes everything larger. The change is immediate, also in a city, and is kept.
- **Windowed mode**: View > Play in a Window, Ctrl-Cmd-F, F6, or "Windowed screen" in the game's Display settings. The choice is kept.
- **The Game menu** has the game's own commands with their keys: overlays, overseers, map, building tools, 28 buildings that are placed often, and orders for companies and ships. What can't be used at the moment is grey.
- **Shortcuts** (Cmd-comma): all the keys in one window. Click a key to change it, the cross removes it, Reset puts one back and Restore Defaults all of them. A key that is already taken moves to the new action, and the window says so.
- **In full screen** the Mac's menus appear while Command is held for a moment, or when the pointer is pushed up against the top of the screen.

The defaults are the original game's keys. The port adds Cmd-S (quick save), Shift-Cmd-S (save), Cmd-O (load), Cmd-Z (undo) and no key for quick load. The quick save is a file of its own, `quicksave.sav`. F7, F8 and F9 choose 640x480, 800x600 and the screen's size, as in the original.

The original has no keys for building. The port adds B (clear land), O (road), K (roadblock), U (housing), G (gardens) and A (plaza), which were free. Statues, bridge, ferry, irrigation ditch, water lift and the 28 buildings are in the list without a key, for the player to set. A key the player has already given to something else stays there.

## How it works

A building tool runs the same function as a click in the side panel's lists (`0x405200`), and the game's own checks (`0x404120`, `0x403F10`) say what the mission allows.


`port/menus.m` has the table of actions, the menus and the Shortcuts window. Most actions send the game the key it always knew. `port/wide.py` lets the Mac's settings decide the size at start and sends the game's F6 to the Mac's window. `port/screen.m` changes the size through the game's own F7 to F9.

## Checked

| Check | Result |
|---|---|
| Start with an old settings file of 640x480 | 1728x1117 |
| Six sizes one after the other in the 142k city; 20 changes in 24 seconds | right pictures, no fault, memory steady at 194 MB |
| Sizes changed on the title page and the world map | good |
| Chosen size and windowed mode at the next start | kept |
| Changed key, key with Control, key taken from another action, one key reset, Restore Defaults | works |
| Overlays, pause, overseers, map bookmarks, company orders, quick save and load, undo | works |
| Typing a name that contains shortcut letters | goes into the name |
| City speed at 90% (the game's table: 45.5 steps a second) | 43.0 to 43.8, also after changing sizes |
| Building tools: road, housing, gardens, roadblock, plaza, clear land, by key | each built or cleared something |
| Road and housing by key and by a click in the side panel, 39 of the game's variables | the same, but for the pointer's place |
| All 41 building entries in the 142k city | 34 choose the building the game's table names; the 7 not allowed there are refused |
| First mission | only clear land, road, housing and well can be used; the others are grey, and their keys do nothing |
| A changed tool key at the next start; Fire moved to G before gardens had it | kept; G stays with Fire |

The 28 changed functions at 1024x768 against the original code on an emulated CPU, 60 cases each: all the same.

## Found and fixed

- With an old settings file the game stopped at start to ask whether the new size can be seen.
- "Windowed screen" in the game's Display settings did nothing.
- Undo stayed available after an undo.

## All keys tested again, after 1.0.1 (23 December 2026, evening)

A player found that R did not turn statues. So every key in the table with a key of its own was pressed as a real Mac key event, and the game's variable that it must change was read before and after. The table holds every key that both manuals list.

| Keys | Result |
|---|---|
| R for statues, gatehouses and temple complexes | **did nothing; fixed** |
| Ctrl-Option-C, the game's window for cheats | **opened the Crime overlay; fixed** |
| P, [ and ], nine overlays, Space, 13 overseers, arrows, Page Up and Down, Home, F1 to F4 with and without Ctrl, L, M, six building tools | work |
| Cmd-S, Shift-Cmd-S, Cmd-O, Cmd-Z, Esc, F6 to F9 | work |
| Company: T, L, N, M, C, R, F | work, with a company of archers; C with its type set to charioteers |
| Warship: H, N, A, R, W. Transport ship: H, E, K, R, W | each gives its order. No test city has ships, so an empty place in the game's table was made to look like one; no real ship was watched |
| Typing in the Save page: letters that are shortcuts, capitals, Space, Backspace, Delete, Home, End, Return | work |

- **R:** the building at the pointer does not wait for the letter. It calls `GetAsyncKeyState('R')` in four places (`0x43B96C` other buildings with two directions, `0x441FDB` statues, `0x4BFD12` gatehouses, `0x4C0F8B` temple complexes) and wants `0x8001`: held, and pressed since the last call. pcrecomp only ever answers `0x8000`, and the menus only sent the letter. Now the action also answers one such call (`hle_tap_key`), if it comes within 0.3 seconds. So it works from the menu, with a changed key and with quick presses, and R with nothing chosen does not turn the next building.
- Temple complexes don't turn in a city that already has one: that is the game's own rule (`0x4C0F7C`).
- Ctrl with an arrow is faster only on the Mission Editor's map of the world, also in the original.
- Esc always asks whether to leave, also on the Save page, as in the original.

## Not checked

- With a player's own hands: the menu bar in full screen, choosing from the menus, and pressing a new key in the Shortcuts window. The tests make the same calls without a mouse.
- Placing the other buildings: only that the right one is chosen. Bridge, ferry landing, dock, apothecary, hunting lodge, fishing wharf and cattle ranch were not allowed in the test cities, so they were only seen refused. In the first mission, gardens and roadblocks were allowed by the test.
- Building keys while a window about a building is open do nothing, like the other city keys.
- Orders with real warships and transport ships.
- Alt-X, Alt-Z and Alt-D, which the original knows but its manuals don't list.
- More than one screen, and keyboards with other layouts.
