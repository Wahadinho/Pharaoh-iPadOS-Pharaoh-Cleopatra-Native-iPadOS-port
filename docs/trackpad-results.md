# Trackpad controls: results

Tested 23 December 2026 on a Mac with a screen of 1728x1117 points. The tests feed movements into the port's own code. The first try on a real trackpad, at 640x480, found it slow, jumpy and drifting up and down; what changed since is below. The second try, also at 640x480, felt right.

| Movement | What it does |
|---|---|
| Two fingers slide in the city | The map moves pixel by pixel, one and a half times as far as the fingers, and glides on when they let go |
| Two fingers slide on the world map | Moves the world map |
| Two fingers slide in a list or a text | Scrolls it, a line for every 16 pixels |
| Two fingers twist | Turns the city a quarter, for each 45 degrees |
| Tap or click with two fingers | Right click, as the Mac's settings have it |
| Mouse wheel | The same as sliding up and down, 72 points a notch on the maps, 48 in lists |

The game has no zoom, so a pinch does nothing.

## After the first try by hand

- **Jumps.** At the game's smaller sizes the city moved by whole tiles, 140 points of the screen at 640x480. Now it moves by pixels at every size.
- **Drift.** A slide that goes mostly one way (2.5 to 1) now keeps to it.
- **Skipped pictures.** The fingers, the game and the screen each had their own rhythm. Now each 60th of a second makes one picture, with all the fingers did until then.
- **Speed.** The maps move 1.5 times as far as the fingers: `FASTER` in `port/screen.m`.
- **The city's own speed.** At one picture per turn the city would step at half its speed during a slide; `keep_pace()` carries the time over.

## How it works

- The game can only place its map on whole columns (60 pixels) and pairs of rows (30). It now draws the map into a buffer of its own that is a little larger, and `port_map` in `port/wide.py` copies the part to show, 0 to 59 and 0 to 29 pixels further. Clicks and the things drawn over the map are moved by the same amount.
- `slide()` and `twist()` in `port/screen.m` change the camera within the game's own limits, call the page's own arrow buttons for lists, and press the game's own keys to turn the city.
- Lists are found by their arrow buttons, wherever the game checks them (`0x425990`). The Overseer of Commerce has a list of its own kind (`0x55BB90`).

## Checked

| Check | Result |
|---|---|
| The 25 changed functions at 1024x768 against the original code on an emulated CPU, 60 cases each | all the same |
| 141k city, pictures a second while sliding | 60, at most 20 ms apart |
| Processor while sliding, 141k city, of one core | 22 to 25%, and 15 to 17% at rest |
| 141k city, steps a second at 90%, sliding | 42.5 |
| 135k city, steps a second at 90%, not sliding | 43.3 |
| Right click on the same temple before and after slides of 47,25 and 59,29 pixels | the same temple |
| A house built while the map is between tiles | stands under the pointer |
| Sliding to the map's corners, side panel shown and hidden, 640x480, 800x600, 1024x768, 1470x956, 2560x1440 | good |
| Lists: saved games, Overseer of Commerce, help text; world map | good |
| Four quarter turns each way | back at the same place |

## Not checked

- On a real trackpad: the largest size, twisting, lists and the world map.
- A real mouse wheel.
- The other lists: family registry, messages, mission text and mission choice.
