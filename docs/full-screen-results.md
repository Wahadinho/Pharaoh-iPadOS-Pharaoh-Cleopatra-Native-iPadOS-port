# Full screen and larger screens: results

Tested 23 December 2026 on a Mac with a screen of 1728x1117 points.

The game fills the whole screen, also beside the camera, without black borders. Ctrl-Cmd-F, F6 or View > Play in a Window switches between full screen and a window; the choice is kept for the next start.

## What the player sees

| Where | How it fills the screen |
|---|---|
| The city | Shows more of the map: 1728x1117 instead of 1024x768 |
| World map | Its picture is only 1200 wide, so it is enlarged to fill the screen |
| Title, menus, overseers, mission texts | The game's pictures are 4:3. They are enlarged to the full height, and a dark, soft copy of the picture fills the sides |
| Films | Enlarged to the full width, with the same soft copy above and below |

The game's third size, "1024 x 768 resolution" in Options > Display settings, is now called "Fill the whole screen" (in the English game). Everybody starts with it. Other sizes, windowed mode and the keys: `menus-results.md`.

## How it works

`port/wide.py` replaces the numbers of the 1024x768 size in the translated code with formulas for any size up to 2560x1600. `port/screen.m` has the window, the enlarging and the soft sides.

## Checked

| Check | Result |
|---|---|
| The 19 changed functions at 1024x768 against the original code on an emulated CPU, 60 cases each | all the same |
| 141k city, steps a second at 90% (1024x768: 42.9) | 42.6 to 42.8 at 1728x1117, 41.8 at 2560x1600 |
| HUGE city and 120KIII at 1728x1117 | 42.7 and 43.0 |
| Processor, 141k city, of one core | about 15% at 1728x1117, 25% at 2560x1600 |
| Memory | 195 MB at 1728x1117, 245 MB at 2560x1600 |
| Other screens: 1470x956, 1512x982, 2560x1440 | run without a fault |
| New game: name, film, mission text, first houses placed beyond the old 1024x768 area | works |
| Side panel hidden and shown, building window, help pages, overseers, world map with scrolling | right place, clicks land where they should |
| Full screen to window and back, in a city | works |
| 640x480 and 800x600 | title and menu as before |

## Found and fixed

- **The world map repeated itself** on screens wider than its picture.
- **Overseers' pages sat in the upper left corner** of the large screen.
- **Quitting did nothing while one of the game's questions was open.** Asking a second time now closes the game.
- **Trade routes could not be opened** on screens larger than 1024x768: a click on the "open trade route" button also counted as a click on the map, which closed the city's information. Fixed in `port/wide.py`; at 2560x1600 four routes were opened, and at 1024x768 the button brings up its question.

## Not checked

- The real screen with a player in front: the tests run behind other windows, and their pictures are put together from the window's layers. Starting straight into full screen, as `port/play.sh` does, the keys and buttons that switch, the remembered choice, Cmd-Tab and more than one screen are untested.
- Battles and the Mission Editor at the large size. The trade route fix also changes places that belong to the Mission Editor.
