# Trackpad controls: results

Tested 23 December 2026 on a Mac with a screen of 1728x1117 points. The tests feed movements into the port's own code; no real trackpad or mouse wheel was used yet.

| Movement | What it does |
|---|---|
| Two fingers slide in the city | The map goes with the fingers, pixel by pixel, and glides on when they let go |
| Two fingers slide on the world map | Moves the world map |
| Two fingers slide in a list or a text | Scrolls it, a line for every 16 pixels |
| Two fingers twist | Turns the city a quarter, for each 45 degrees |
| Tap or click with two fingers | Right click, as the Mac's settings have it |
| Mouse wheel | The same as sliding up and down, 48 points a notch |

The game has no zoom, so a pinch does nothing. At the game's sizes 640x480, 800x600 and 1024x768 the city moves by whole tiles.

## How it works

- The game can only place its map on whole columns (60 pixels) and pairs of rows (30). It now draws the map into a buffer of its own that is a little larger, and `port_map` in `port/wide.py` copies the part to show, 0 to 59 and 0 to 29 pixels further. Clicks and the things drawn over the map are moved by the same amount.
- `slide()` and `twist()` in `port/screen.m` change the camera within the game's own limits, call the page's own arrow buttons for lists, and press the game's own keys to turn the city.
- Lists are found by their arrow buttons, wherever the game checks them (`0x425990`). The Overseer of Commerce has a list of its own kind (`0x55BB90`).

## Checked

| Check | Result |
|---|---|
| The 24 changed functions at 1024x768 against the original code on an emulated CPU, 60 cases each | all the same |
| 141k city, pictures a second while sliding | 54 |
| Processor while sliding, 141k city, of one core | about 55%, and 15 to 17% at rest |
| 135k city, steps a second at 90%, not sliding | 43.3 |
| Right click on the same temple before and after slides of 47,25 and 59,29 pixels | the same temple |
| A house built while the map is between tiles | stands under the pointer |
| Sliding to the map's corners, side panel shown and hidden, 1024x768, 1470x956, 2560x1440 | good |
| Lists: saved games, Overseer of Commerce, help text; world map | good |
| Four quarter turns each way | back at the same place |

## Not checked

- A real trackpad: whether the speed feels right, and gliding.
- A real mouse wheel.
- The other lists: family registry, messages, mission text and mission choice.
