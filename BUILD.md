# Building Pharaoh & Cleopatra Lite for iPadOS (`v1.0.0`)

This guide walks through building **`Pharaoh_Lite_iPad_v1.0.0.ipa`** from scratch on an Apple Silicon Mac — from verifying your GOG `v2.1.0.15` copy and statically recompiling `Pharaoh.exe` plus its 4 companion DLLs, to cross-compiling and packaging the final asset-free Lite `.ipa`.

---

## 1. Prerequisites (macOS Apple Silicon)

| Tool | Requirement | Purpose |
| :--- | :--- | :--- |
| **macOS & Xcode** | macOS 14+ with Xcode (`iphoneos` SDK 16.0+) | Cross-compiling ARM64 C/Objective-C and linking `.ipa` |
| **Git** | `git` | Cloning repository and `third_party/pcrecomp` submodule |
| **Python 3** | Python `3.10+` | Running `pcrecomp` lift (`work/venv`) and `build_ios/compile_ios.py` |
| **innoextract** | Homebrew (`brew install innoextract`) | Extracting GOG `setup_pharaoh_gold_2.1.0.15.exe` on macOS |
| **Game Copy** | **Pharaoh + Cleopatra (GOG `v2.1.0.15`)** | Exact binaries required for static recompilation |

Verify your iOS SDK and `innoextract`:

```bash
xcrun --sdk iphoneos --show-sdk-path
which innoextract || brew install innoextract
```

---

## 2. Clone Repository & Submodules

Clone the repository and initialize `third_party/pcrecomp`:

```bash
git clone https://github.com/Wahadinho/Pharaoh-iPadOS-Pharaoh-Cleopatra-Native-iPadOS-port.git
cd Pharaoh-iPadOS-Pharaoh-Cleopatra-Native-iPadOS-port
```

---

## 3. Verify Your GOG `v2.1.0.15` Copy

Extract `setup_pharaoh_gold_2.1.0.15.exe` (or point directly to your installed folder) and confirm all 5 binaries match the expected MD5 checksums:

| File | Expected MD5 |
| :--- | :--- |
| `Pharaoh.exe` | `0b6c873a087c11d4a5a2698983f340cc` |
| `mss32.dll` | `970483ff333524483bcfb64f51576c01` |
| `MP3DEC.ASI` | `6d9e394df4115a95dbc6054ac7c40634` |
| `BINKW32.DLL` | `5448692d34077e9509c61c3917d09c6c` |
| `SMACKW32.DLL` | `58bee8f7bd5f26519ac2ecb639d2aee1` |

> [!NOTE]
> Other editions (original retail CDs or modified executables) have different function offsets and are refused by `build.sh`.

---

## 4. Statically Recompile `Pharaoh.exe` & 4 DLLs to C

Run the upstream lift & code-generation pipeline once using your GOG installer or game folder (this populates `work/lift/gen2/`, `work/lift/dll/`, and `work/port/gen/`):

```bash
./build.sh "$PWD/work/mac_stage" "/path/to/setup_pharaoh_gold_2.1.0.15.exe"
```

What this step generates:
1. Creates `work/venv` with `capstone==5.0.9` and `pefile==2024.8.26`.
2. Disassembles and statically lifts `Pharaoh.exe` into C files under `work/lift/gen2/` and applies `port/wide.py` widescreen patches.
3. Lifts the 4 companion libraries (`mss32`, `mp3dec`, `binkw32`, `smackw32`) into `work/lift/dll/`.
4. Generates the Win32 HLE tables, guest memory map, and exception-handling stubs under `work/port/gen/`.

---

## 5. Cross-Compile & Package `Pharaoh_Lite_iPad_v1.0.0.ipa`

Once `work/lift/` and `work/port/gen/` are populated, run the automated iPadOS build script:

```bash
chmod +x build_ios.sh
./build_ios.sh
```

What `build_ios.sh` does:
1. **Road Hover Fix Auto-Patch**: Verifies that `work/lift/gen2/recomp_0007.c` contains the `L_0043B880` guard (`MEM32(0x6059E4) != 0 && (int32_t)MEM32(0xBC971C) > 0 -> goto L_0043B947`) that suppresses the false red hover diamond during valid road dragging, automatically applying it and invalidating any cached `recomp_0007*.o` if needed.
2. **Parallel ARM64 Cross-Compilation (`build_ios/compile_ios.py`)**: Compiles all lifted C files, Win32 HLE modules, iPadOS UIKit/CoreAudio host (`main_ios.m`, `screen_ios.m`, `gdi.m`, `coreaudio.c`, `stubs.c`), pure-C InnoSetup extractor (`third_party/inno`, `lzma`, `tinf`), and `.zip` mod extractor (`third_party/zip`) across all CPU cores with `xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0` (cached in `build_ios/obj/` for fast incremental rebuilds).
3. **Linking & Packaging**:
   - Links `Payload/Pharaoh.app/Pharaoh` with `UIKit`, `Foundation`, `QuartzCore`, `CoreText`, `CoreGraphics`, `CoreImage`, `IOSurface`, `AudioToolbox`, and `UniformTypeIdentifiers`.
   - Bundles the 4 lifted companion DLL stubs (`work/lift/dll/*.dll`), `port/Info_ios.plist` (`CFBundleIdentifier = www.vrkutak.com.pharaoh`, `LSSupportsGameMode = true`, `UIFileSharingEnabled = true`), `Launcher/1.jpg`–`4.jpg`, and converts `icon.jpg` to `AppIcon.png` via `sips`.
   - Zips `Payload/` into `Pharaoh_Lite_iPad_v1.0.0.ipa` (asset-free Lite IPA).

**Verification:**
```bash
ls -lh Pharaoh_Lite_iPad_v1.0.0.ipa
```

---

## 6. Sideloading & Installing Game Data on iPad

1. Sign and install `Pharaoh_Lite_iPad_v1.0.0.ipa` using **SideStore**, **AltStore**, **FlareStore**, **Sideloadly**, or **Xcode**.
2. Launch **Pharaoh** on your iPad.
3. Import your GOG `v2.1.0.15` files via the launcher (**SELECT GOG .EXE OR PHARAOH FOLDER** → **EXTRACT GOG INSTALLER**) or copy them via the iPad **Files** app into `On My iPad → Pharaoh → game`.
4. Adjust **UI Display Scale**, **Render Filtering**, and **Refresh Rate** on the right panel, then tap **◈ PLAY ◈**.
