#!/bin/bash
# Makes Pharaoh.app from your own copy of Pharaoh + Cleopatra: ./build.sh "/where/to/put/the/app" "/path/to/Pharaoh"
# The second path is a setup program (.exe) or a disk image (.dmg, .iso) with the game, or the folder it is installed in.
# The app holds a copy of the game. Once it is there, the first path is enough: after `git pull`, ./build.sh "/where/the/app/is" updates it.
# It only does what is missing or has changed, and goes on where it stopped. What it makes on the way stays in work/ here.
# For work on the port, DEV=1 ./build.sh takes the game from original/ here and makes work/port/pharaoh, but no app.
# The installer (installer/) runs this too. It has a folder "carried", with all that is downloaded otherwise, and sets CHECK=1 to only look at
# the paths and the game, and AGAIN to its own words for running this again.
FILES="Pharaoh.exe:0b6c873a087c11d4a5a2698983f340cc mss32.dll:970483ff333524483bcfb64f51576c01 MP3DEC.ASI:6d9e394df4115a95dbc6054ac7c40634
BINKW32.DLL:5448692d34077e9509c61c3917d09c6c SMACKW32.DLL:58bee8f7bd5f26519ac2ecb639d2aee1"      # what the port is made for, with their MD5
LIBRARIES="mss32 mp3dec binkw32 smackw32"; PY=work/venv/bin/python
G=work/build/game      # a link to the game, which is only read through it
fail() { printf '\nStopped: %s\n' "$1" >&2; [ $BASH_SUBSHELL = 0 ] || kill $$; exit 1; }      # in a part that runs beside others, stop those too
usage='./build.sh "/where/to/put/the/app" "/path/to/Pharaoh"'; where=$1 game=$2 again=${AGAIN:-Run the same command again}
if [ -z "$DEV" ]; then      # paths as they are seen from where the script was called
    [ -n "$where" ] || fail "name a folder for the app, and your copy of Pharaoh: $usage"
    [ ! -f "$where/Pharaoh.exe" ] || fail "\"$where\" is the game's own folder. First name a folder for the app, then the game: $usage"
    case $where in /*) ;; *) where=$PWD/$where;; esac
    case $game in ""|/*) ;; *) game=$PWD/$game;; esac
    [ -z "$game" ] || [ -r "$game" ] || fail "there is no \"$2\", or it can't be read."
    [ ! -d "$game" ] || game=$(cd "$game" && pwd -P)
fi
cd "$(dirname "$0")" || exit 1
if [ -d carried ]; then PY=python3; export PYTHONPATH="$PWD/carried/python" PYTHONDONTWRITEBYTECODE=1; fi
version() {      # of pcrecomp or port: the commit, and for port the number of commits
    if [ -d carried ]; then sed -n "s/^$1 //p" carried/versions; elif [ "$1" = port ]; then git rev-list --count HEAD; else git -C "third_party/$1" rev-parse HEAD; fi
}

# step <name> <what it does> <its input files> <command...>: runs the command, unless it ended well before with the same inputs
step() {
    local name=${1:?} what=$2 in=$3 want; shift 3
    want=$({ declare -f "$1"; echo "$@"; version pcrecomp; cat /dev/null $in; } | md5 -q)
    [ "$(cat "work/build/$name" 2>/dev/null)" = "$want" ] && return
    rm -f "work/build/${name:?}"; ( set -e; "$@" ) > "work/build/$name.log" 2>&1
    if [ $? != 0 ]; then tail -15 "work/build/$name.log"; fail "$what didn't work. The whole log is work/build/$name.log. $again to go on from here."; fi
    echo "$want" > "work/build/$name"; echo "  done $what"
}

python_tools() { python3 -m venv --clear work/venv; $PY -m pip install --disable-pip-version-check capstone==5.0.9 pefile==2024.8.26 ${DEV:+unicorn==2.1.4}; }
translate() {      # 0x561B4D is the C runtime's unwind helper, which nothing calls directly: only an exception frame names it
    mkdir -p work/lift/gen2; rm -f work/lift/gen2/recomp_0*.c work/lift/obj2/recomp_0*.o; echo '[5643085]' > work/lift/seeds.json
    $PY tools/disasm.py $G/Pharaoh.exe --seed-functions work/lift/seeds.json -o work/lift/functions.json
    $PY tools/run_lift.py $G/Pharaoh.exe work/lift/functions.json work/lift/gen2; $PY port/wide.py work/lift/gen2
}
library() {      # <dll> <name> <its address in the game's memory>
    rm -f work/lift/dll/"${2:?}"/recomp_0*.c work/lift/dll/"${2:?}"/obj/recomp_0*.o; $PY tools/lift_dll.py "$@"
}
one_library() { step "$2" "translating the library $2" "$G/$1 tools/lift_dll.py tools/disasm.py tools/eh_frames.py" library "$G/$1" "$2" "$3"; }
compile() {      # lift_cc.sh skips what is compiled already, and prints FAIL for a file that doesn't compile
    local d; port/lift_cc.sh work/lift/gen2 work/lift/obj2 || return; for d in $LIBRARIES; do port/lift_cc.sh work/lift/dll/$d work/lift/dll/$d/obj || return; done
}
build_program() {
    { compile && make -f port/Makefile -j$cpus; } > work/build/compile.log 2>&1 && ! grep -q '^FAIL' work/build/compile.log ||
        { grep -A3 'FAIL\|error' work/build/compile.log | head -15; fail "compiling didn't work. The whole log is work/build/compile.log. $again to go on from here."; }
    echo "  done compiling the game"
}

put() { cp -c "$1" "$2.new" 2>/dev/null || cp "$1" "$2.new"; mv -f "$2.new" "$2"; }      # never half a file, and never in place: a program in use keeps its own
app_files() {
    local to="$app/Contents/MacOS" res="$app/Contents/Resources" t=work/build/app d; mkdir -p "$to" "$res/original" "$res/work/lift/dll" $t
    if [ ! -f "$res/original/game/Pharaoh.exe" ]; then      # with -c, the copy takes no space on the same disk
        rm -rf "$app/Contents/Resources/original/game.new"; cp -cR "$game" "$res/original/game.new" 2>/dev/null || { rm -rf "$app/Contents/Resources/original/game.new"; cp -R "$game" "$res/original/game.new"; }
        chmod -R u+rwX "$res/original/game.new"; mv "$res/original/game.new" "$res/original/game"      # from a disc, everything is read-only
    fi
    for d in $LIBRARIES; do put work/lift/dll/$d.dll "$res/work/lift/dll/$d.dll"; done; put work/port/pharaoh "$to/Pharaoh"
    xcrun clang -arch arm64 -fobjc-arc -framework AppKit -o $t/icon tools/icon.m
    $t/icon $t/icon.iconset "$game/Data/C3Title.555"; iconutil -c icns -o $t/icon.icns $t/icon.iconset; put $t/icon.icns "$res/Pharaoh.icns"
    cp port/Info.plist $t/Info.plist; plutil -replace CFBundleVersion -string "$(version port)" $t/Info.plist; put $t/Info.plist "$app/Contents/Info.plist"
    xattr -dr com.apple.quarantine "$app" || true; codesign -f -s - "$app"; touch "$app"      # a downloaded game's mark would stop the app from opening
}
make_app() {
    local old=work/port/user new="$HOME/Library/Application Support/Pharaoh"
    ( set -e; app_files ) > work/build/app.log 2>&1
    [ $? = 0 ] || { tail -15 work/build/app.log; fail "making the app didn't work. The whole log is work/build/app.log."; }
    if [ -d $old/game ] && [ ! -e "$new" ]; then mkdir -p "${new%/*}" && cp -R $old "$new" && echo "  your saves and settings from port/play.sh were copied for the app"; fi
    echo "  done making the app"
}

# 1. What the build needs
[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ] || fail "this needs a Mac with Apple silicon."
xcrun clang --version > /dev/null 2>&1 || fail "Apple's command line tools are missing. Install them with: xcode-select --install"
[ -d carried ] || git rev-parse --git-dir > /dev/null 2>&1 || fail "this folder was not made with git. Get it with git clone."
app="$where/Pharaoh.app" inside="$where/Pharaoh.app/Contents/Resources/original/game"
[ -n "$DEV" ] || ! ps -axo comm= | grep -qxF "$app/Contents/MacOS/Pharaoh" || fail "the game is running. Quit it first."
[ -f work/port/pharaoh ] || [ "$(df -k . | awk 'NR == 2 { print $4 }')" -gt 3000000 ] || fail "this needs 3 GB of free disk space."

# 2. The game: the copy that is in the app already, or else what was named: a folder, a disk image or a setup program. The game in the last two goes
# to work/build/unpacked, where later runs find it again
exe_in() { find "$1" -maxdepth 5 -type f -iname Pharaoh.exe 2>/dev/null | head -1; }
setups_in() { find "$1" -maxdepth 2 -type f \( -iname '*.exe' -o -iname '*.msi' \) -size +20M 2>/dev/null | head -5; }      # the game is 800 MB: smaller ones are something else
unpack() {      # <setup program or archive> <empty folder>
    local inno=carried/innoextract; [ -x $inno ] || inno=$(command -v innoextract)
    if [ -n "$inno" ] && "$inno" --silent --list "$1" > /dev/null 2>&1; then "$inno" --silent --extract --output-dir "$2" "$1"; return; fi
    /usr/bin/tar -xf "$1" -C "$2" && return      # zip, 7-Zip, cabinet and RAR, also as a program that unpacks itself
    [ -n "$inno" ] || ! LC_ALL=C grep -qaF 'Inno Setup Setup Data' "$1" || return 3; return 1
}
take() {      # <what was named> <how deep we are>: puts the game at work/build/unpacked
    local to=work/build/unpacking/$2 f m was got=2 list
    case $(echo "$1" | tr A-Z a-z) in
    *.dmg|*.iso|*.cdr|*.img)
        hdiutil info | grep -qF "$1" && was=1      # the player has it open: leave it so
        m=$(hdiutil attach -nobrowse -readonly -plist "$1" < /dev/null | python3 -c 'import plistlib, sys; print(next(e["mount-point"] for e in plistlib.loads(sys.stdin.buffer.read())["system-entities"] if "mount-point" in e))') || return 1
        take "$m" $(($2 + 1)); got=$?; [ -n "$was" ] || hdiutil detach "$m" > /dev/null || hdiutil detach -force "$m" > /dev/null; return $got;;
    esac
    if [ -d "$1" ]; then f=$(exe_in "$1"); [ -z "$f" ] || { cp -cR "$(dirname "$f")" work/build/unpacked 2>/dev/null || cp -R "$(dirname "$f")/" work/build/unpacked; return; }; to=$1
    else mkdir -p "$to"; unpack "$1" "$to" || return; f=$(exe_in "$to"); [ -z "$f" ] || { mv "$(dirname "$f")" work/build/unpacked; return; }; fi
    list=$(setups_in "$to"); [ "$2" -lt 4 ] && [ -n "$list" ] || return 2
    while IFS= read -r f; do take "$f" $(($2 + 1)); got=$?; [ $got != 0 ] || return 0; done <<< "$list"; return $got
}
find_game() {      # turns $game, as it was named, into the folder with Pharaoh.exe
    local named=$game mark f; case $(echo "$game" | tr A-Z a-z) in */pharaoh.exe) game=$(dirname "$game"); return;; esac
    if [ -d "$game" ]; then f=$(exe_in "$game"); [ -z "$f" ] || { game=$(dirname "$f"); return; }; [ -n "$(setups_in "$game")" ] || fail "there is no Pharaoh in \"$game\"."; fi
    [ -z "$CHECK" ] || exit 0      # unpacking takes a while: that is for the build itself
    mark=$(stat -f '%N %z %m' "$named"); game=$PWD/work/build/unpacked; [ "$(cat work/build/unpacked.from 2>/dev/null)" != "$mark" ] || return
    echo "Unpacking $(basename "$named")."; rm -rf work/build/unpacked work/build/unpacking work/build/unpacked.from; take "$named" 1 2> work/build/unpack.log; f=$?; rm -rf work/build/unpacking
    [ $f != 3 ] || fail "\"$named\" needs the program innoextract to unpack it. Install that first: brew install innoextract"
    [ $f = 0 ] || fail "no Pharaoh was found in \"$named\". If it is a setup program, install the game with it on Windows, and name the folder it makes. The whole log is work/build/unpack.log."
    echo "$mark" > work/build/unpacked.from; echo "  done unpacking the game"
}
mkdir -p work/build work/lift/dll
id=$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null)
[ -n "$DEV" ] || [ ! -e "$app/Contents/Info.plist" ] || [ "$id" = io.github.ostoich.pharaoh-mac ] || fail "there is another app named Pharaoh.app in \"$where\". Move it or rename it first."
if [ -n "$DEV" ]; then game=$PWD/original/game
elif [ -f "$inside/Pharaoh.exe" ]; then game=$inside
elif [ -z "$game" ]; then fail "the game is not in \"$where\" yet. Name your copy of Pharaoh too: $usage"
else find_game; fi
[ -f "$game/Pharaoh.exe" ] || fail "there is no Pharaoh.exe in \"$game\"."
for f in $FILES; do
    [ -f "$game/${f%:*}" ] || fail "\"$game\" is not complete: ${f%:*} is missing."
    [ "$(md5 -q "$game/${f%:*}")" = "${f#*:}" ] || fail "\"$game\" has another edition of the game: its ${f%:*} is a different one. The port is made from one exact edition, Pharaoh + Cleopatra as sold by GOG.com (version 2.1.0.15)."
done
for f in Data AUDIO Maps Pharaoh_Text.eng Pharaoh_MM.eng Data/C3Title.555; do [ -e "$game/$f" ] || fail "\"$game\" is not complete: $f is missing."; done
if [ -z "$DEV" ]; then mkdir -p "$where" 2>/dev/null && [ -w "$where" ] || fail "nothing can be written to \"$where\"."; fi
[ -z "$CHECK" ] || exit 0
ln -sfn "$game" $G || fail "the link $G could not be made."

# 3. The build
echo "Building what is missing or has changed. Control-C stops it; the same command goes on later."
trap 'trap "" TERM; kill 0; exit 1' TERM; trap 'trap "" TERM; printf "\nStopped. %s to go on from here.\n" "$again"; kill 0; exit 1' INT
caffeinate -i -w $$ & running= cpus=$(sysctl -n hw.ncpu) mem=$(($(sysctl -n hw.memsize) >> 30))
export JOBS=$((mem < cpus ? mem : cpus))
if [ ! -d carried ]; then
    ! git submodule status | grep -q '^[-+]' || git submodule --quiet update --init || fail "the projects in third_party could not be fetched."
    $PY -c "import capstone, pefile${DEV:+, unicorn}" 2>/dev/null || { rm -f work/build/python; step python "installing the Python packages" "" python_tools; }
fi
step translate "translating the game to C" "$G/Pharaoh.exe tools/disasm.py tools/run_lift.py tools/eh_frames.py port/wide.py" translate & running="$running $!"
one_library mss32.dll mss32 21100000 & running="$running $!"
one_library MP3DEC.ASI mp3dec 22000000 & running="$running $!"
one_library BINKW32.DLL binkw32 30000000 & running="$running $!"
one_library SMACKW32.DLL smackw32 31000000 & running="$running $!"
for p in $running; do wait $p || exit 1; done
build_program
if [ -n "$DEV" ]; then echo "Ready. Play with port/play.sh"; else make_app; echo "Ready. To play, open \"$app\""; fi
