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
| First mission's village, 1024x768, highest speed | 100% | about 11%, partly with a message open |
| The same, pointer held at the edge | 100% | about 19% |

The game never waits: between two steps it draws the same map again and again, unseen. `rest()` in `port/screen.m` sleeps until the game's next step is due, or until the mouse or keyboard is used.

## Found and fixed

- **A new family was not accepted.** The runtime could not list a folder that only the player's files have (`Save`).
- **Time stood still after loading a city** when the game started in 1024x768. The game stops its clock while the map scrolls, and it took everything beyond 640x480 for the screen's edge: Windows announces a new screen size (`WM_DISPLAYCHANGE`), the runtime didn't.
- **Letters typed at once were lost.** Only in our tests; they now type one letter at a time.

## Not checked yet

- Full screen, and a trackpad or mouse in a player's hands. The tests send clicks and keys through the same path, but nobody has played.
- Speech and the single sounds of buildings. Only music and film sound were compared.
- Big cities, later missions, battles, monuments, the Mission Editor beyond its first list, Cleopatra's missions.
- Long sessions. The longest run was about four and a half minutes.
- The game runs at its highest speed setting (100%), which GOG's settings file asks for. That may be faster than it was on old computers.

## Next

1. Load the big cities from [test-cities.md](test-cities.md); measure loading and speed.
2. Full screen and larger screens than 1024x768.
3. Trackpad controls.
4. A Mac app that asks for the player's own copy of the game.
