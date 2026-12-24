# Changelog

## v1.0.0 (2026-12-24) — Initial iPadOS Lite Release

### Engine & Display
- Ported `ostoich/pharaoh-mac` to **iPadOS 16.0+ ARM64** with zero JIT (`pcrecomp` static recompilation of `Pharaoh.exe` GOG `v2.1.0.15` + 4 companion DLLs: `mss32`, `mp3dec`, `binkw32`, `smackw32`).
- Added ARM NEON RGB565 → BGRA8888 surface blitting with `IOSurface` / `CALayer` fullscreen presentation.
- Added dynamic **100% / 125% / 150% / 200%** Retina UI scaling, **Crisp Pixel / Smooth** filtering toggle, and **60 Hz / 120 Hz ProMotion** selection persisted via `NSUserDefaults`.
- Enabled **iPadOS Game Mode** (`LSSupportsGameMode = true`, `LSApplicationCategoryType = public.app-category.strategy-games`, `CFBundleIdentifier = www.vrkutak.com.pharaoh`).
- Added automatic background Quick-Save (`quicksave.sav`) on app switch and optional file debug logging (`pharaoh_debug.log`).

### Egyptian Temple Launcher, GOG Installer & Mod Manager
- Designed a custom **Pharaoh & Cleopatra** UIKit launcher in an Egyptian Lapis Lazuli, Turquoise & Gold aesthetic with a CoreGraphics winged sun disk crest, cartouche title (`Papyrus` & `Optima`), repeating temple frieze borders, slideshow backgrounds (`Launcher/1.jpg`–`4.jpg`), and a pull-down **Controls** drawer.
- Integrated standalone pure-C InnoSetup extractor (`third_party/inno/`) for zero-PC GOG `v2.1.0.15` installation on iPad.
- Added built-in `.zip` **Mod / Custom Map / Campaign** installer with automatic `_vanilla_backup` and one-tap vanilla restore.

### Touch Controls, Road Fixes & Apple Pencil Mode
- Fixed mid-drag road cancellation (`tool = 0x5`) by restoring Pharaoh's live-map snapshots (`0x9DE62C → 0xAF598C`, `0x9D1B1C → 0xAE8E7C`), calling `sub_00485830(0)` and `sub_00405BA0`, and masking the preview grid (`0xB285CC &= 0xAF`).
- Eliminated the false red hover diamond (`0xF863` in `sub_0043C590`) during valid road dragging via an automatic `L_0043B880` renderer guard in `build_ios.sh`, plus smart post-build cursor parking outside the city map.
- Stabilized multi-touch drag-building against palm-rejection cancellations (`touchesCancelled:` `_f2` isolation and 55 ms `ph_start_drag_delayed`).
- Added auto-detected **Apple Pencil Mode** with a collapsible carved-sandstone toolbar, **1.1s hold-still cancel**, and Apple Pencil 2 / Pro **double-tap & squeeze** support.
- Moved the floating `⌨` keyboard button to the bottom-left corner so it never overlaps the top-left `File` menu.
