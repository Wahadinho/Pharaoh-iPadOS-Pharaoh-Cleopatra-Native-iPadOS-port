#!/bin/bash
set -e
cd "$(dirname "$0")"

SDK=$(xcrun --sdk iphoneos --show-sdk-path)
APP="build_ios/Payload/Pharaoh.app"
IPA="Pharaoh_Lite_iPad_v1.0.0.ipa"

# Osiguraj zakrpu za crveni marker tokom vuce puta u recomp_0007.c
python3 - << 'PY'
import glob, os, re
from pathlib import Path
r7 = Path("work/lift/gen2/recomp_0007.c")
if r7.exists():
    rs = r7.read_text()
    guard = "if (MEM32(0x6059E4) != 0 && (int32_t)MEM32(0xBC971C) > 0) goto L_0043B947;"
    if guard not in rs:
        rs, n = re.subn(r"(L_0043B880:\s*\n)([ \t]*)(goto L_0043C590;)", rf"\1\2{guard}\n\2\3", rs, count=1)
        if n == 1:
            r7.write_text(rs)
            for obj in glob.glob("build_ios/obj/*recomp_0007*.o"):
                os.remove(obj)
PY

echo "1/2 Kompajliranje Pharaoh + Cleopatra iPadOS objekata..."
python3 build_ios/compile_ios.py

echo "2/2 Linkovanje i pakovanje $IPA..."
rm -rf "build_ios/Payload" "$IPA"
mkdir -p "$APP/work/lift/dll"
find build_ios/obj -name "*.o" > build_ios/obj/link_ios.txt

xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0 -isysroot "$SDK" \
    -Wl,-no_compact_unwind \
    -o "$APP/Pharaoh" \
    -filelist build_ios/obj/link_ios.txt \
    -lz -lm \
    -framework UIKit -framework Foundation -framework QuartzCore \
    -framework CoreText -framework CoreGraphics -framework CoreImage \
    -framework IOSurface -framework AudioToolbox -framework UniformTypeIdentifiers

for d in mss32 mp3dec binkw32 smackw32; do
    cp -f "work/lift/dll/$d.dll" "$APP/work/lift/dll/$d.dll"
done

cp -f port/Info_ios.plist "$APP/Info.plist"
cp -f Launcher/*.jpeg Launcher/*.jpg "$APP/" 2>/dev/null || true

if [ -f "icon.jpg" ]; then
    sips -s format png -z 256 256 icon.jpg --out "$APP/AppIcon.png" >/dev/null
fi

find build_ios/Payload -name ".DS_Store" -delete
(cd build_ios && zip -rq "../$IPA" Payload)
ls -lh "$IPA"
echo "GOTOVO! $IPA je spreman za instalaciju na iPad!"
