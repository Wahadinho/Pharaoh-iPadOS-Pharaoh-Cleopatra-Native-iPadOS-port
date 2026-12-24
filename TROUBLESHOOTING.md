# Troubleshooting Guide

Common questions and solutions for installing, playing, and building **Pharaoh & Cleopatra — iPadOS Port (`Lite`)**.

---

## 1. Game Data & GOG Installation

### "GAME DATA NOT FOUND YET" in the Launcher
- Make sure `Pharaoh.exe` and the `Data/` folder exist directly inside `On My iPad → Pharaoh → game/`.
- If you extracted a `.zip` or copied a subfolder (such as `app/`, `Pharaoh/`, or `Pharaoh Gold/`), relaunch the app once — the launcher automatically flattens nested `app/`, `Pharaoh/`, `Pharaoh Gold/`, and `Pharaoh and Cleopatra/` folders.
- Verify you are using **Pharaoh + Cleopatra (GOG Gold `v2.1.0.15`)**. Other versions (CD releases or patched executables) are not compatible with the statically recompiled binary.

### Built-in GOG Extractor Reports an Error
- Ensure the file selected is the **offline Windows backup installer** (`setup_pharaoh_gold_2.1.0.15.exe`) downloaded from GOG.com — not a GOG Galaxy stub installer.
- If the file is stored in iCloud Drive, wait for it to finish downloading locally before selecting it, or copy it to `On My iPad` first.
- Make sure your iPad has at least **1.5 GB** of free storage.

---

## 2. Controls, Apple Pencil & Keyboard

### Accidental Cancel or Camera Pan While Building
- **To pan the city while holding a build tool**: Place **two fingers** on the screen and drag smoothly together.
- **To cancel a building or road drag**: Tap the screen briefly with a **second finger** (or drag your finger off the map onto the right-hand sidebar).
- **Using Apple Pencil**: Hold the Pencil tip completely still for **1.1 seconds** to cancel hands-free, or use the **Cancel (✕)** button on the sandstone toolbar.

### How to Hide or Turn Off the Apple Pencil Toolbar
- **Fold / Expand**: Tap the **`‹` / `›`** toggle button on the toolbar.
- **Disable Apple Pencil Mode**: Press and hold the **`‹` / `›`** button for **0.6 seconds** and confirm disabling Apple Pencil Mode.

### Typing Family Names or Save-Game Names
- Tap the **`⌨`** button in the **bottom-left corner** of the screen to raise or dismiss the iPadOS on-screen keyboard.

---

## 3. Mods, Custom Maps & Saves

### Where Are Saved Games Stored?
Saves live inside the app's user overlay (kept separate from base game files so updates or mod restores never wipe them):
```text
On My iPad → Pharaoh → user → game → Save
```
An automatic background quick-save (`quicksave.sav`) is also written whenever you switch away from the app (throttled to once every 30 seconds).

### Restoring Vanilla Files After Installing a Mod
- Whenever you install a full mod via **INSTALL MOD / MAP / CAMPAIGN (.ZIP)**, overwritten vanilla files are backed up to `game/_vanilla_backup/`.
- Tap **RESTORE VANILLA GAME FILES** in the launcher to roll back cleanly.

---

## 4. Debug Logging

If you encounter a crash or input issue:
1. In the launcher's right-hand panel, toggle **DEBUG LOG** to **On**.
2. Launch the game and reproduce the issue.
3. Open the iPad **Files** app → `On My iPad → Pharaoh` and retrieve **`pharaoh_debug.log`** (the previous session is automatically rotated to `pharaoh_debug.prev.log`).

---

## 5. Building From Source (macOS)

### `build.sh` Refuses My Copy of `Pharaoh.exe`
- Confirm the MD5 checksum of `Pharaoh.exe` equals `0b6c873a087c11d4a5a2698983f340cc` (GOG Gold `v2.1.0.15`).
- Install `innoextract` via `brew install innoextract` if unpacking directly from the `.exe` installer.

### `build_ios.sh` Cannot Find `work/lift/gen2/`
- You must run `./build.sh` at least once first so `pcrecomp` generates `work/lift/gen2/`, `work/lift/dll/`, and `work/port/gen/`.
- After that, subsequent iPadOS builds only require `./build_ios.sh` (object files are cached in `build_ios/obj/`).
