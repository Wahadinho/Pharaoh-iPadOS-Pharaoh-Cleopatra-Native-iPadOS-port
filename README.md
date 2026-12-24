<div align="center">

<img src="icon.jpg" alt="Pharaoh & Cleopatra iPadOS Icon" width="128" height="128" />

# Pharaoh & Cleopatra — iPadOS Port (`Lite`)

**A native iPadOS ARM64 static recompilation port of Pharaoh + Cleopatra (`v1.0.0`) featuring an Egyptian Lapis & Gold launcher, built-in GOG installer, Mod/Map/Campaign manager, custom multi-touch & Apple Pencil controls, and 60/120 Hz Metal presentation.**

[![Platform](https://img.shields.io/badge/Platform-iPadOS%2016.0%2B%20ARM64-blue.svg)](#device-requirements)
[![Release](https://img.shields.io/badge/Release-v1.0.0%20Lite-D4AF37.svg)](#quick-start-players)
[![Graphics](https://img.shields.io/badge/Display-Retina%20Scaling%20%2B%20120Hz%20ProMotion-1F8A8C?logo=apple&logoColor=white)](PORT_FIXES.md)
[![Recompiler](https://img.shields.io/badge/Recompiler-pcrecomp%20(Static%20C)-00599C?logo=c&logoColor=white)](BUILD.md)
[![JIT](https://img.shields.io/badge/JIT-Zero%20JIT%20(Stock%20iPadOS)-brightgreen.svg)](PORT_FIXES.md)
[![Game Mode](https://img.shields.io/badge/iPadOS-Game%20Mode%20Enabled-purple.svg)](PORT_FIXES.md)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-Support%20Wahadinho-FF5E5B?logo=ko-fi&logoColor=white)](https://www.ko-fi.com/wahadinho)

<p align="center">
  <a href="#about-the-project">About</a> •
  <a href="#key-features">Key Features</a> •
  <a href="#touch--apple-pencil-controls">Controls</a> •
  <a href="#device-requirements">Requirements</a> •
  <a href="#quick-start-players">Quick Start</a> •
  <a href="#building-from-source-macos">Build From Source</a> •
  <a href="#credits--thank-you">Credits</a>
</p>

</div>

---

## About the Project

This repository is the native **iPadOS ARM64** port of **[ostoich/pharaoh-mac](https://github.com/ostoich/pharaoh-mac)** — a static recompilation of Impressions Games' 1999 city-builder **Pharaoh** and its expansion **Cleopatra: Queen of the Nile** (GOG Gold `v2.1.0.15`).

This is **not an emulator** and requires **zero JIT**. The original x86 `Pharaoh.exe` binary and its 4 companion audio/video libraries (`mss32.dll`, `MP3DEC.ASI`, `BINKW32.DLL`, `SMACKW32.DLL`) are statically lifted ahead-of-time into C via **`pcrecomp`** and compiled to native `arm64-apple-ios` machine code, paired with a Win32 HLE layer, CoreAudio mixer, ARM NEON 16-bit surface blitter, and an iPad-first UIKit shell.

```mermaid
flowchart LR
    subgraph Input ["Player's Own Copy (GOG v2.1.0.15)"]
        GOG["setup_pharaoh_gold_2.1.0.15.exe"]
        Mods[".zip Mods / Custom Maps / Campaigns"]
        Files["Documents/game/ (Read-Only Base + User Overlay)"]
    end

    subgraph Launcher ["Egyptian Temple Launcher (UIKit)"]
        Inno["Built-in C InnoSetup Extractor"]
        ModMgr["ZIP Mod Installer & Vanilla Backup"]
        Opts["UI Scale (100–200%), Crisp/Smooth & 60/120Hz"]
    end

    subgraph Runtime ["iPadOS Native Runtime (Zero JIT)"]
        Recomp["Statically Recompiled ARM64 C + 4 DLLs"]
        HLE["Win32 HLE + CoreAudio + Save Overlay"]
        NEON["ARM NEON RGB565->BGRA + IOSurface/CALayer"]
    end

    subgraph UX ["iPadOS Experience"]
        Touch["Multi-Touch Build/Drag + Apple Pencil Toolbar"]
        KB["Floating Keyboard Button + Quick-Save"]
        GM["iPadOS Game Mode (60 / 120 Hz)"]
    end

    GOG --> Inno --> Files
    Mods --> ModMgr --> Files
    Opts --> NEON
    Files --> Recomp
    Recomp <--> HLE
    HLE <--> NEON
    HLE <--> Touch
    HLE <--> KB
    NEON --> GM
```

> [!IMPORTANT]
> **Legal Disclaimer & Asset Boundary**:
> **This repository and its `Pharaoh_Lite_iPad_v1.0.0.ipa` release contain zero copyrighted game assets.** You must provide your own legally purchased copy of **Pharaoh + Cleopatra (GOG v2.1.0.15)** — either by picking the offline GOG `.exe` installer directly inside the built-in launcher, selecting an already-extracted folder, or copying the files through the iPad **Files** app.

---

## Key Features

### Native iPadOS Engine & Display
- 🔒 **Zero-JIT W^X Execution**: Runs natively on stock, non-jailbroken iPadOS without JIT enablers — all game code and companion DLLs are compiled ahead-of-time to ARM64.
- 📐 **Dynamic Retina UI Scale (`100%` / `125%` / `150%` / `200%`)**: Adapts the game's wide-screen city viewport (`1024×768` up to `2560×1600`) to any iPad screen aspect ratio with automatic fullscreen presentation.
- ✨ **Crisp Pixel & Smooth Scaling + ProMotion**: Switch between nearest-neighbor crisp pixel art and smooth Metal/CoreAnimation bilinear filtering, with **60 Hz** Battery Saver or **120 Hz ProMotion** unlocked.
- 🎮 **iPadOS Game Mode & Auto Quick-Save**: Configured with `LSSupportsGameMode = true` and `LSApplicationCategoryType = public.app-category.strategy-games`, plus automatic background **Quick-Save** (`quicksave.sav`) when switching apps.

### Egyptian Temple Launcher, GOG Installer & Mod Manager
- 🏛️ **Pharaoh & Cleopatra Lapis & Gold UI**: Custom CoreGraphics winged sun disk crest, cartouche title (`Papyrus` & `Optima` typography), temple frieze borders, CoreImage-tinted slideshow (`Launcher/1.jpg`–`4.jpg`), and a pull-down **Controls** drawer.
- 📦 **Zero-PC GOG Installer**: Select `setup_pharaoh_gold_2.1.0.15.exe` (or an extracted Pharaoh folder) from iPad storage or iCloud Drive via `UIDocumentPickerViewController` — the built-in pure-C InnoSetup extractor unpacks everything directly into `Documents/game/` with live progress.
- 🧩 **Mod / Custom Map / Campaign Installer (`.zip`)**: Automatically routes `.map` files into `Maps/`, `.cmp`/`.pak` packs into `Campaigns/`, or full overhaul mods into `game/` while creating a one-tap **`_vanilla_backup`** restore point.

### Touch & Apple Pencil Controls
- 🏗️ **Tuned City-Building Gestures**: Drag-build roads, housing blocks, ditches, and walls with 1 finger, cancel cleanly mid-drag with a 2nd-finger tap (including full live-map snapshot restoration for roads and zero false red-tile hover glitches), or drag back onto the sidebar to cancel.
- ✏️ **Dedicated Apple Pencil Mode**: Auto-detects Apple Pencil on first touch, revealing a collapsible carved-sandstone toolbar (Cancel, Undo, Rotate Building, Rotate Map L/R, Pause), plus **1.1s Hold-Still Cancel** and Apple Pencil 2 / Pro **Double-Tap & Squeeze** support.
- ⌨️ **Unobstructed Floating Keyboard**: Positioned cleanly in the bottom-left corner (never covering the top-left `File` menu) for entering family names and save-game titles.

---

## Touch & Apple Pencil Controls

### Multi-Touch Controls (Fingers)

| Context | Gesture | Action |
| :--- | :--- | :--- |
| **General / Map** | **1 Finger Tap** | Left Click — Select / Place single building / Interact |
| **General / Map** | **1 Finger Drag** | Pan city map, scroll advisor/world lists, or drag-build roads & housing |
| **Build Mode** | **2nd Finger Tap** | Cleanly cancel current build placement (restores road/wall preview without spending Deben) |
| **Build Mode** | **Drag to Sidebar** | Cancel current build placement |
| **Build Mode** | **Hold 1st Finger + 2nd Finger Swipe ↔** | Rotate statues, gates, and rotatable structures (`R`) |
| **Build Mode** | **2 Fingers Drag** | Pan city camera while keeping the active build tool |
| **City Map** | **2 Fingers Twist** | Rotate city map 90° (`PageUp` / `PageDown`) |
| **General** | **2nd Finger Tap** (outside build mode) | Right Click — Inspect building / Walker info |
| **General** | **3 Fingers Tap** | Quick Pause / Resume (`P`) |
| **System** | **Switch App / Home** | Automatic background Quick-Save (`quicksave.sav`) |

### Apple Pencil Mode

| Input | Action |
| :--- | :--- |
| **Auto-Detect** | Prompts to enable **Apple Pencil Mode** automatically on first Pencil touch |
| **Hold Still (`1.1s`)** | Hands-free build cancel while placing buildings or dragging roads |
| **Double-Tap / Squeeze** | Cancel build or rotate building footprint (Apple Pencil 2 & Apple Pencil Pro) |
| **Sandstone Toolbar** | **Cancel**, **Undo**, **Rotate Building (`R`)**, **Rotate Map L/R**, and **Pause** |
| **Collapse / Disable** | Tap **`‹` / `›`** to fold the toolbar • Hold **`0.6s`** to disable Apple Pencil Mode |
| **Keyboard Button (`⌨`)** | Bottom-left toggle to raise the iPadOS keyboard on dialogs and save screens |

---

## Device Requirements

| Component | Requirement |
| :--- | :--- |
| **Operating System** | iPadOS 16.0 or newer |
| **Device** | iPad with Apple Silicon (A14 / A16 / M-series recommended; tested on iPad A16 at 60 FPS) |
| **Game Copy** | **Pharaoh + Cleopatra (GOG Gold `v2.1.0.15`)** — `Pharaoh.exe` MD5 `0b6c873a087c11d4a5a2698983f340cc` |
| **Free Storage** | ~1.5 GB free space for extracted game data, custom maps, and saves |

---

## Documentation & Repository Contents

| File / Folder | Description |
| :--- | :--- |
| [`BUILD.md`](BUILD.md) | Step-by-step macOS build guide (static recompilation via `pcrecomp` + `build_ios.sh` → `Pharaoh_Lite_iPad_v1.0.0.ipa`) |
| [`PORT_FIXES.md`](PORT_FIXES.md) | Complete iPadOS engineering postmortem (road cancel snapshot restore, false red-tile fix, palm-rejection/touch stabilization, NEON blitter, launcher) |
| [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) | Solutions for GOG v2.1.0.15 setup, sideloading, mod installation, debug logs, and macOS build issues |
| [`CHANGELOG.md`](CHANGELOG.md) | Version history and release notes |
| `build.sh` | Upstream macOS lift & static recompilation pipeline (`Pharaoh.exe` + 4 DLLs → `work/lift/`) |
| `build_ios.sh` | Automated iPadOS ARM64 cross-compile, auto-patch, and `.ipa` packaging script |
| `build_ios/compile_ios.py` | Parallel multi-core `iphoneos` ARM64 compiler driver |
| `port/` | iPadOS UIKit host (`main_ios.m`, `screen_ios.m`, `gdi.m`, `coreaudio.c`, `stubs.c`, `Info_ios.plist`) |
| `tools/` | `pcrecomp` disassembler, lifter, and DLL lifting scripts |
| `third_party/` | `pcrecomp` submodule, standalone C InnoSetup extractor (`inno`, `lzma`, `tinf`), and `.zip` mod extractor (`zip`, `miniz`) |
| `Launcher/` | Background artwork slideshow (`1.jpg`–`4.jpg`) |

---

## Quick Start (Players)

1. Download `Pharaoh_Lite_iPad_v1.0.0.ipa` from **Releases** (or build it from source via [`BUILD.md`](BUILD.md)).
2. Sign and sideload the `.ipa` onto your iPad using **SideStore**, **AltStore**, **FlareStore**, **Sideloadly**, or **Xcode**.
3. Launch **Pharaoh** on your iPad.
4. Provide your **Pharaoh + Cleopatra (GOG `v2.1.0.15`)** files using any of three methods:
   - **Option A (Built-in GOG Installer)**: Tap **SELECT GOG .EXE OR PHARAOH FOLDER**, choose `setup_pharaoh_gold_2.1.0.15.exe`, and tap **EXTRACT GOG INSTALLER**.
   - **Option B (Import Folder)**: Tap **SELECT GOG .EXE OR PHARAOH FOLDER** and choose an already-installed Pharaoh folder.
   - **Option C (Manual Files App Copy)**: Copy your game folder contents (`Pharaoh.exe`, `Data/`, `AUDIO/`, `Maps/`, etc.) into `On My iPad → Pharaoh → game`.
5. Choose your **UI Display Scale** (`100%`–`200%`), **Render Filtering** (`Crisp Pixel` / `Smooth`), and **Refresh Rate** (`60 Hz` / `120 Hz`) on the right panel, then tap **◈ PLAY ◈**.

---

## Building From Source (macOS)

Clone this repository with submodules, extract or point `build.sh` to your GOG `v2.1.0.15` copy to generate `work/lift/` and `work/port/gen/`, then run `./build_ios.sh` to produce `Pharaoh_Lite_iPad_v1.0.0.ipa`.

See [`BUILD.md`](BUILD.md) for the exact step-by-step commands.

---

## Credits & Thank You

> [!TIP]
> **This iPadOS port builds directly on the extraordinary work of [ostoich/pharaoh-mac](https://github.com/ostoich/pharaoh-mac)!**

Huge thanks to:
- **[ostoich/pharaoh-mac](https://github.com/ostoich/pharaoh-mac)** — for the native Apple Silicon static recompilation of Pharaoh + Cleopatra, widescreen/camera patches, Win32 HLE layer, and CoreAudio backend.
- **[sp00nznet/pcrecomp](https://github.com/sp00nznet/pcrecomp)** — for the x86-to-C static recompiler and Win32 HLE runtime.
- **[fthomys/ReSettlered4](https://github.com/fthomys/ReSettlered4)** — for the standalone pure-C InnoSetup extractor (`inno.c`) adapted for zero-PC GOG installation on iPad.

---

## Support the iPadOS Port

If you enjoy ruling the Nile natively on iPad and want to support ongoing updates and future iOS/iPadOS ports:

[![Support Wahadinho on Ko-fi](https://img.shields.io/badge/Support%20Wahadinho%20on-Ko--fi-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white)](https://www.ko-fi.com/wahadinho)
