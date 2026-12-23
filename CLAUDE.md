# Pharaoh native Mac port

Goal: run Pharaoh Gold (Pharaoh + Cleopatra, GOG release) natively on the Mac by static recompilation: translate the x86 code in `Pharaoh.exe` to C with pcrecomp, then compile it against our own Mac host code.

State: the game runs in a Mac window with sound and films; the first mission can be played, saved and loaded, and cities of 120,000 to 142,000 people run at full speed. `Pharaoh.app` is made from a player's own copy by `Pharaoh Installer.app` or `build.sh` (`docs/mac-app-results.md`); version 1.0.0 is signed and released, in a repository that is still private. The game fills the whole screen (`docs/full-screen-results.md`), has trackpad controls (`docs/trackpad-results.md`), and has Mac menus for screen sizes, windowed mode and changeable shortcuts (`docs/menus-results.md`). A Cleopatra mission, a battle and an obelisk were tried, no whole campaign: `docs/played-results.md`. Results, what is unchecked and what comes next: `docs/first-mission-results.md`. Earlier phase: `docs/feasibility-results.md`. Cities to test with: `docs/test-cities.md`. Update this line as phases finish, and put results in `docs/`.

## Layout

| Folder | What | Rules |
|---|---|---|
| `tools/` | Our own code: analysis and lifting scripts | Edit here |
| `port/` | Our own code: the Mac side | Edit here |
| `installer/` | Our own code: Pharaoh Installer.app for players, a window around `build.sh`, and `make.sh`, which packs it | Edit here |
| `docs/` | Plans and results | Edit here |
| `third_party/pcrecomp` | x86 to C translator and runtimes (submodule) | Keep unmodified; put changes in our own files |
| `original/game/` | The GOG game files | Read-only, private |
| `work/` | Generated: logs, translated code, Python venv | Private; never edit generated code by hand |

## Build and test

- `tools/build.sh` does everything, from the game's files to `work/port/pharaoh`, in about 80 seconds, and starts the game up to `WinMain` in a small test host. It runs `DEV=1 ./build.sh`, which only does what has changed.
- `./build.sh "<folder for the app>" "<the game>"` makes `Pharaoh.app`; test it with `HOME` and `CFFIXED_USER_HOME` set to an empty folder. `installer/make.sh` packs the installer from the files git knows (`git add` new ones first). It must hold nothing of the game; the script checks that.
- After a change in `port/` only: `make -f port/Makefile -j10`. Play with `port/play.sh`; saves go to `work/port/user`.
- `tools/drive.sh` plays the game from the command line, silent, behind other windows and with its own saves, and leaves a picture in `work/port/drive.png`. The verbs and the other test variables (`SHOTS`, `PEEK`, `POKE`, `RECORD`) are described at the top of `port/screen.m` and in `port/coreaudio.c`. Menus need a `move` onto an entry before the `click`. `tools/soundcmp.py` compares recorded sound with the game's files.
- The Game menu, the Shortcuts window and all keys come from one table, `A[]` in `port/menus.m`. Tests start with empty preferences; `PREFS=<name>` keeps them under that name (remove them afterwards with `defaults delete <name>`).
- `FAST=1` takes away the limit at the 100% speed setting, so a test gets through a game year in about half a minute.
- `TRACE=calls` lists the Windows calls, `HLE_FILETRACE=1` the files.
- `port/wide.py` turns the game's 1024x768 into the size of the Mac's screen, by changing numbers in the translated code after lifting. After a change there: `python3 port/wide.py work/lift/gen2 && port/lift_cc.sh work/lift/gen2 work/lift/obj2`, then `make`. `SCREEN=1024x768` gives a test the old size, or any other.
- `port/patch_runtime.py` makes our changed copies of pcrecomp's runtime files in `work/port/gen`: change the runtime there.
- `V=1 tools/host/run.sh` lists every Windows call that start makes.
- To set up `original/game`, unpack GOG's setup program (2.1.0.15) with innoextract and move its `app` folder there.
- `tools/difftest_fast.py --pe original/game/Pharaoh.exe --gen work/lift/gen2 --cases 60 <0xADDRESS>...` compares translated functions with an emulated x86 CPU. Run it in 12 or so shards at once, with `python -u`: 600 functions take 40 seconds.
- `tools/lift_dll.py original/game/mss32.dll mss32 21100000` translates a helper library; also `MP3DEC.ASI mp3dec 22000000`, `BINKW32.DLL binkw32 30000000` and `SMACKW32.DLL smackw32 31000000`. Compile with `port/lift_cc.sh work/lift/dll/<name> work/lift/dll/<name>/obj`.
- `tools/fn.sh <ADDRESS>` shows a translated function, `tools/asm.sh <ADDRESS>` its original instructions (8 uppercase hex digits).

## Working with the binary

- Entry point `0x562FEA`, `WinMain` `0x413ED0`. Offsets in the file and addresses match up to the end of `.data`.
- `original/game/Pharaoh.exe` is a 32-bit x86 PE, image base `0x00400000`, code `0x00401000`-`0x0056F000`. SHA-256 starts `b21b7d719491bb45`. Addresses in our notes and scripts apply only to this build.
- Use `work/venv/bin/python` for the tools; it has `capstone`, `pefile` and `unicorn`.
- pcrecomp's pipeline is described in `third_party/pcrecomp/docs/PIPELINE.md`. `runtime/win32hle/README.md` there covers its Win32 implementation for non-Windows hosts.
- The sibling project `../Caesar IV` is a playable port built the same way. Look there for working examples before inventing something; its addresses and game-specific fixes don't apply here.

## Git

- `original/` and `work/` are ignored and must stay so: they hold the game and code translated from it. Don't paste translated functions into other files either. Facts about the binary, such as function addresses, are fine.
- After cloning: `git submodule update --init`.

## CodeGraph

This project is indexed (`.codegraph/`, ignored by git). `work/` is left out in `codegraph.json`, because it will hold large amounts of machine-translated code. On a fresh clone, run `codegraph init`.

- For "how does X work" or "where is X" questions, spawn an Explore agent and tell it to use `codegraph_explore` first, with `projectPath` set to this folder's absolute path. Don't call `codegraph_explore` or `codegraph_context` in the main session.
- In the main session, use only the targeted lookups: `codegraph query`, `node`, `callers`, `callees` and `impact`, as MCP tools if available, otherwise in the shell. Run `impact` before changing a shared symbol.
- If results look out of date, run `codegraph sync`.
