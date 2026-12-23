# Pharaoh + Cleopatra native Mac port: feasibility test results

Tested 23 December 2026 on an Apple silicon Mac, using GOG's Pharaoh Gold 2.1.0.15.

## Verdict: go

The two things that could have stopped the Caesar IV port are not a problem here:

- **Copy protection.** None found: the program is a plain Visual C++ 6 build with ordinary sections and imports.
- **C++ exceptions.** The game has no `catch` blocks. Of its 36 exception records, none has a `try`.

The whole game translates, compiles and links as an Apple silicon program. It starts natively, with no Wine and no Rosetta, reads its own `EVENTMSG.TXT` and gets as far as `WinMain`. It doesn't show a window or draw anything yet.

## Results

| Check | Result | Caesar IV, for scale |
|---|---|---|
| Find all the code | 13,249 entry points | 70,008 |
| Translate it to C | 5,241 functions, 0 errors, 15 seconds | 60,823, about 1 minute |
| Compile for Apple silicon | All 53 files, 0 errors, 15 seconds; a 9 MB program | 281 files, 151 MB |
| Start natively | Reaches `WinMain` in about 10 ms | about 0.1 s |
| Translated functions against an emulated x86 CPU | 3,697 of 3,743 functions match in every run; 84,835 of 85,628 runs | 593 of 600 functions |
| `asin` through all its helpers, against the Mac's own | 10 of 10 values | |
| Helper libraries `mss32`, `binkw32`, `smackw32` | Translate and compile, 0 errors; not run | |

Ghidra's independent analysis found 4,502 functions. All but one were in our list already, and that one (`0x561B4D`, the C runtime's unwind helper) was added.

## The 46 functions that differ

| Cause | Checked how |
|---|---|
| CPU flags that a multiplication or a long shift leaves undefined, and status bits of the floating-point unit | By the kind of difference: nothing else differs in these runs. Whether later code reads them was not traced for each function |
| `0x562D1D` (part of `asin`) starts from its caller's flags, and the test starts the two sides with different ones | Proven: the runs that differ with one starting flag are exactly those that match with the other. The real chain gives the right results |
| Division by zero from random inputs: Windows would stop the game, Apple silicon returns 0 | The instructions |
| The placeholder return address of a function that calls itself (`0x55C990`) | The bytes that differ |
| Helpers that set the floating-point control word (`0x56854F`, `0x56760B`): the test carries it over from the run before | The instructions; not proven separately |
| `0x4519C9` is a jump table, not code | The bytes |

**Limits:** the test follows a function only until it calls another one, so code after a first call isn't covered. For functions with many differing runs, only the first three were looked at. The first 585 functions had 60 runs each, the others 16.

## What the game needs from the Mac side

| Part | What the game uses | What there is |
|---|---|---|
| Graphics | DirectDraw: 2D pictures, no 3D. Sizes in the code: 640x480, 800x600, 1024x768 | pcrecomp has a software DirectDraw and a window for it, on SDL2. Not tried with this game |
| Windows calls | 137 functions of kernel32, user32, gdi32 and a few others | Caesar IV's port and pcrecomp answer most kinds |
| Sound | Miles, 41 functions; 637 WAV and 193 MP3 files | Translate `mss32.dll`, as for Caesar IV, or replace it |
| Films | Bink, 12 functions; 7 films | Translate `binkw32.dll`, as for Caesar IV |
| Smacker video | 7 functions | The game has no Smacker files, so probably never used |

## Not proven yet

- The real `WinMain`. It is translated but has never been run.
- Drawing, sound, films, saved games, speed.
- Two instructions in the game, two each of two kinds in Bink, and a few in Miles were not translated. The ones in the game are in data misread as code; the libraries' were not looked at.
- Structured exception handling (`__try`): the C runtime uses it in a few places. The test host stops if an exception is raised.
- Screens larger than 1024x768, and trackpad controls: both need changes to how the game runs, not only a translation.

## Next phase: boot to the main menu

1. Run the real `WinMain` with pcrecomp's Windows runtime and Caesar IV's Mac side, and open a window.
2. Show the first DirectDraw picture.
3. Translate Miles and Bink with the game: music, sounds, the opening film.
4. Reach the main menu and start a mission.
