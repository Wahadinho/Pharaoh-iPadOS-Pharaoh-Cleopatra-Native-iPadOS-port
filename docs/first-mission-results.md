# From the start to a first mission: results

Tested 23 December 2026 on an Apple silicon Mac, using GOG's Pharaoh Gold 2.1.0.15.

The game opens in a Mac window, plays its opening film and music, and can be played: the first mission starts, houses are built, people move in, and the city can be saved and loaded. Build it with `tools/build.sh` and play it with `port/play.sh`.

## Checked

| Check | Result |
|---|---|
| Build from the original files | 78 seconds; a second build gives the same translated code |
| Window | Opens 0.1 s after the start. A capture of the real window shows the same picture as the game's memory |
| Films | The opening film and the one before the first mission: 24 pictures a second, as in the files. The opening film's sound matches its file (0.99 to 1.00, where 1 is the same sound) |
| Music | The menu's and the city's match their files (0.98 to 1.00) |
| Menus | Family list, a new family, a name already taken, mission text, tutorial pages, File and Options menus |
| First mission | Building by click and drag, people moving in, fires, the Nile's flood, messages, information on a right click, pause, scrolling with the arrow keys and at the screen's edge |
| Saved games | Autosave, save, load in the city and from the menu after a restart. Saves go to `work/port/user`; no file in `original/` changed |
| Screen sizes | 640x480, 800x600, 1024x768, kept for the next start; F6 switches the game to its windowed mode |
| Window size | At 1300x975 points clicks land where they should |
| Leaving | From the game's menu and with the window's close message: ends without an error |

## Processor use

| Where | Before | Now |
|---|---|---|
| Film, menus, a message on the screen | 100% of one core | 3 to 5% |
| First mission's empty map, 640x480, speed 30% to 100% | not measured | 4 to 5% |
| The same, pointer held at the edge | not measured | about 5% |

Before the speed was limited (below), a village at 1024x768 took about 11%, and 19% at the edge; that has not been measured again.

The game never waits: between two steps it draws the same map again and again, unseen. `rest()` in `port/screen.m` sleeps until the game's next step is due, or until the mouse or keyboard is used.

## Speed

Measured over 5 seconds each; the game's clock and real time agree within 0.03 seconds.

| Speed setting | City steps a second | By the game's table |
|---|---|---|
| 100% | 60 | no limit; ours is 62 |
| 90% | 44 | 45 |
| 80% | 26.5 | 27 |
| 70% | 17 | 17.5 |
| 50% | 9 | 9 |
| 30% | 4 | 4 |

**New players start at the game's own normal speed: 90%, with 70% for scrolling.** Left alone, the game starts a PC with 23 MB of memory or less at 100% and 100%, and GOG's `Pharaoh.ini` gives the memory as `RAM=-1`, so every new player would get that. A speed the player chooses is kept (`first_settings` in `port/screen.m`).

## Found and fixed

- **A new family was not accepted.** The runtime could not list a folder that only the player's files have (`Save`).
- **Time stood still after loading a city** when the game started in 1024x768. The game stops its clock while the map scrolls, and it took everything beyond 640x480 for the screen's edge: Windows announces a new screen size (`WM_DISPLAYCHANGE`), the runtime didn't.
- **The city ran far too fast** (found by playing). At the 100% speed setting the game takes a step on every turn of its loop, held back only by a slow PC: 444 steps a second here. Such turns now last at least 16 ms (`TURN` in `port/screen.m`), and so do those that scroll the map.
- **Letters typed at once were lost.** Only in our tests; they now type one letter at a time.

## Not checked yet

- A trackpad or mouse in a player's hands. The tests send clicks and keys through the same path, but nobody has played.
- Speech and the single sounds of buildings. Only music and film sound were compared.
- Most later missions and the Mission Editor beyond its first list. A Cleopatra mission, a battle and a monument have been tried since: [played-results.md](played-results.md).
- Long sessions. The longest run was about four and a half minutes; three big cities ran three minutes each ([test-cities.md](test-cities.md)).
- The speed next to the original game on a PC. The 16 ms at 100% are our choice, but Julius, the open-source rebuild of Caesar III, has the same table and the same 16 ms (`src/game/speed.c`). A game month is 816 steps (Akhenaten's `simulation_time.cpp`). In a recording of real play at 100% it took 13.55 seconds, which is 60 steps a second; newcomers walked 4 tiles a second. At 80% a month takes 30 seconds. Akhenaten, the rebuild of Pharaoh, starts at 80%.

## Next

Full screen and larger screens are done: [full-screen-results.md](full-screen-results.md).

The Mac app and its installer are done too: [mac-app-results.md](mac-app-results.md).
