# iPadOS Engineering Fixes & Postmortem (`v1.0.0`)

A technical breakdown of the reverse-engineering investigations, rendering optimizations, and touch/Apple Pencil fixes implemented while porting **Pharaoh + Cleopatra** (`ostoich/pharaoh-mac`) to stock, non-jailbroken **iPadOS ARM64**.

---

## 1. Zero-JIT Static Recompilation & NEON Display Pipeline

### Architecture
- **Ahead-of-Time ARM64 Lift**: `Pharaoh.exe` (GOG `v2.1.0.15`) and all 4 companion DLLs (`mss32.dll`, `MP3DEC.ASI`, `BINKW32.DLL`, `SMACKW32.DLL`) are statically lifted to C via `pcrecomp` and compiled with `clang -arch arm64 -miphoneos-version-min=16.0` — zero JIT and full compliance with iPadOS W^X memory protection.
- **ARM NEON 16-bit RGB565 → BGRA8888 Blitter (`port/screen_ios.m`)**: Converts 8 pixels per iteration using NEON vector intrinsics (`vld1q_u16`, `vshrn_n_u16`, `vsri_n_u8`, `vst4_u8`) directly into an `IOSurface`-backed `CALayer`.
- **Dynamic Retina UI Scale**: `ph_compute_scaled_size()` derives fullscreen landscape dimensions (`1024×768` to `2560×1600`, even-width aligned) for **100%**, **125%**, **150%**, and **200%** UI scales from `UIScreen.mainScreen.nativeBounds`, paired with `kCAFilterNearest` (**Crisp Pixel**) or `kCAFilterLinear` (**Smooth**) and **60 Hz / 120 Hz ProMotion** frame pacing.
- **Non-Blocking Startup**: Launching `startPharaohEngine` via `NSTimer` (rather than occupying `dispatch_get_main_queue()`) keeps UIKit system sheets, `UITextField` keyboard presentation, and lifecycle callbacks responsive while the engine runs.

---

## 2. Road Construction & Cancel-Build Postmortem (`tool = 0x5`)

### Problem
Canceling regular single-tile buildings (e.g., Well `0x5C`) or housing blocks (`0xA`) via `sub_00405BA0` + preview-grid cleanup (`0xB285CC &= 0xAF`) worked cleanly, but **canceling a Road (`tool = 0x5`) mid-drag left the already-dragged road permanently carved onto the map**.

### Root Cause (Reverse-Engineered from `recomp_0018.c` & `recomp_0020.c`)
- Unlike housing or standard buildings, Pharaoh's road placement routine (`sub_00474F50`) writes road previews **directly into the live terrain/edge map buffers** (`0xAF598C` and `0xAE8E7C`).
- At the start of a drag, `sub_00484F60` snapshots those live buffers into undo/backup buffers (`0xAF598C → 0x9DE62C` of size `0x32C40`, and `0xAE8E7C → 0x9D1B1C` of size `0xCB10`) and records the active tool in `0xBC9690`.
- Calling `sub_00405BA0` alone cleared the tool state without restoring the backup snapshot.

### Fix (`ph_request_cancel_build` & `ph_run_cancel_build`)
- Before clearing drag state (`0x6059E4`), `ph_request_cancel_build()` checks whether an active drag belongs to a direct-map tool (`0x5` Road, `0x6`, `0x8` Irrigation Ditch, `0xA8`, `0xA9`) with a matching snapshot in `0xBC9690`.
- Inside `ph_run_cancel_build()` (matching Pharaoh's own abort path `L_00472A4A`), we restore both buffers (`0x9DE62C → 0xAF598C` and `0x9D1B1C → 0xAE8E7C`), invoke `sub_00485830(0)` to rebuild road connectivity/sprites, call `sub_00405BA0`, mask `0xB285CC` with `0xAF`, and send the matching `WM_LBUTTONUP` (`0x202`).

---

## 3. False Red Hover Marker During Road Dragging (`0xF863`)

### Problem
Even while dragging a completely valid road across open sand (`cost > 0`, `tiles > 0`), Pharaoh intermittently flashed a red invalid-placement diamond (`0xFFFFF863`) directly under the finger — and left a red square parked on the last road tile after lifting the finger.

### Root Cause (Reverse-Engineered from `recomp_0007.c`)
1. **Mid-Drag Self-Collision**: For `tool == 5`, the renderer jumps from `L_0043B880` to `sub_0043C590`, which tests the tile under the cursor against `MEM32(esi * 4 + 0xAF598C) & 0xEEFED77F`. Because `sub_00474F50` has already written the road preview bit (`0x40`) into `0xAF598C`, `sub_0043C590` reads that bit, concludes a road already exists on that tile, and draws the red diamond (`0xF863`) over the valid road preview.
2. **Post-Lift Parked Cursor**: On a touchscreen, lifting the finger leaves the virtual Win32 cursor sitting on the newly constructed road tile, immediately triggering the red tile cursor.

### Fix
1. **Renderer Guard (`L_0043B880` in `work/lift/gen2/recomp_0007.c`, enforced automatically by `build_ios.sh`)**:
   ```c
   if (MEM32(0x6059E4) != 0 && (int32_t)MEM32(0xBC971C) > 0) goto L_0043B947;
   ```
   Skips the single-tile hover cursor while an active drag has valid road tiles (`tiles > 0`), while preserving red feedback whenever the player drags onto invalid terrain (`tiles == 0`, water, or buildings).
2. **Smart Cursor Parking (`touchesEnded:`)**: After completing a drag-build release (`WM_LBUTTONUP`), the virtual cursor is parked safely over the lower sidebar (`(cw - 80, ch - 80)`) — outside both the city map and edge-scroll zones.

---

## 4. Multi-Touch & Palm-Rejection Stabilization

### Problems Solved
- **Spurious Mid-Drag Cancellations**: An early instant-cancel hook on `_f2` in `touchesBegan:` combined with an unfiltered `touchesCancelled:` caused brief palm touches to cancel active drags twice within 60–150 ms (`was tool=0x5` followed by `was tool=0x0`).
- **Over-Aggressive `majorRadius` Filter**: Filtering touches with `majorRadius > 30.0` inadvertently rejected normal second-finger taps on iPad touchscreens (which often report 30–45 pt).
- **UI Overlap**: The floating `⌨` keyboard button originally sat in the top-left corner, covering Pharaoh's `File` menu dropdown.

### Fixes
- **Isolated `touchesCancelled:`**: Canceling `_f2` (e.g., iPadOS palm rejection) now clears only `_f2` and never aborts an active `_f1` drag or fires duplicate cancel requests.
- **Reliable 2-Finger Build Cancel**: Removed the `majorRadius` filter and widened the 2nd-finger cancel condition during active build touches (`_touchStartedInBuild`), while protecting Apple Pencil strokes from accidental 3-finger pause triggers.
- **55 ms Delayed Drag Start (`ph_start_drag_delayed`)**: Gives multi-touch gestures (2-finger pan/twist/cancel) a clean 55 ms window before committing `WM_LBUTTONDOWN` for drag-build tools.
- **Bottom-Left Keyboard Toggle**: Relocated the `⌨` button to `bottom = -12, leading = 12`, keeping the entire top menu bar (`File`, `Options`, `Help`, `Overseers`) unobstructed.

---

## 5. Egyptian Temple Launcher, Mod Manager & Game Mode

- **Zero-Asset Vector Egyptian Theme**: Built natively with `UIGraphicsImageRenderer` and CoreGraphics (winged sun disk emblem, repeating lapis/turquoise/carnelian/gold temple frieze, cartouche header, beveled gold `PLAY` button, and native `Papyrus` / `Optima` typography — removing legacy `Cinzel-Black.ttf` and `C3Title.555` icon dependencies).
- **Zero-PC GOG & Mod Support**: Integrates `third_party/inno/` (`inno_unpack`) for offline GOG `.exe` extraction and `third_party/zip/` for `.zip` maps, campaigns, and mods with automatic `_vanilla_backup` restoration.
- **iPadOS Game Mode & Bundle Metadata**: Configured `CFBundleIdentifier = www.vrkutak.com.pharaoh`, `LSSupportsGameMode = true`, `UIFileSharingEnabled = true`, and `icon.jpg` → `AppIcon.png` bundling.
