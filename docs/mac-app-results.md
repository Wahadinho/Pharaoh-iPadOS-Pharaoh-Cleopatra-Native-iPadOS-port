# The Mac app: results

23 December 2026. `Pharaoh.app` opens with a double click like any other app. A player makes it with `Pharaoh Installer.app`, which asks for their own copy of the game.

## Why an installer

The program holds the game's code, translated. So a finished app can't be shared, only made on each player's Mac from the copy they own. The installer holds our code and the projects it uses, and nothing of the game. It is built like the one for Caesar IV.

## The parts

- **`build.sh`** does the work: `./build.sh "/where/to/put/the/app" "/path/to/Pharaoh"`. The second path is a setup program, a disk image or a folder with the game. It checks the copy, translates, compiles and makes the app. It only does what is missing or has changed, and goes on where it stopped. `DEV=1 ./build.sh` makes `work/port/pharaoh` from `original/game` and no app.
- **`installer/`** is a window around `build.sh`. It works in `~/Library/Caches/Pharaoh Installer`, removed when the app is ready, and puts the app in `/Applications`, or in `~/Applications` if it can't write there. If Apple's command line tools are missing, it opens Apple's own window for them. `installer/make.sh` packs `work/installer/Pharaoh Installer.zip` (3.5 MB), and stops if anything of the game or of this Mac's folders is in it.
- **The app** holds a copy of the game (about 800 MB) and never writes inside itself. Saves and settings are in `~/Library/Application Support/Pharaoh`, the log in `~/Library/Logs/Pharaoh.log`. Its menu has "Show Saved Games in Finder". After a crash, a message offers the log.
- **The icon** is made from the title picture in the player's own game. The installer has a drawing of ours.

The first time `build.sh` makes an app from the project's folder, it copies the saves from `port/play.sh` (`work/port/user`) for it. After that the two are separate.

**Only one edition works:** Pharaoh + Cleopatra from GOG.com, version 2.1.0.15. Any other `Pharaoh.exe` is refused with a message that says so. We have not looked at the Steam or CD editions.

## Checked

On an M4 Max, with macOS 27, behind the other windows, with empty home folders:

| What | Result |
|---|---|
| The packed installer with GOG's setup program, from nothing | App ready in under 2 minutes; its game files are the same as in `original/game` |
| A new player in that app, at 1728x1117 | New family, first mission, the city shows; the app itself did not change |
| The app with the project's folder closed to it | Works: it needs nothing outside itself |
| A city of 142,000 people in the app | Loads, and saves under a new name |
| The installer used by hand | App ready; its game files are the same as in `original/game`, its code the same as in the installed app, and the installer removed its work folder |
| Opened as Finder does | Starts, and writes its log and settings to the right places |
| Update of an app that is there | 78 seconds; program replaced, all saves and settings unchanged |
| `build.sh` from the installer, with a disk image that holds the setup program, stopped in the middle | Nothing kept running, the image was closed, and the second start went on from there |
| `build.sh` with the game's folder, a folder above it, or `Pharaoh.exe` itself | Accepted |
| No paths, a missing path, an empty folder, another `Pharaoh.exe`, a folder with files missing, a text file, a place that can't be written to, the two paths swapped | Each refused with a message that says why |
| The translation made by `build.sh` | The same, file for file, as with the old `tools/build.sh` |
| The program started from the project's folder | Works as before |

## Not checked

- A Mac without Apple's command line tools, another Mac than this one, and macOS before 26, which the installer asks for.
- "Show Saved Games in Finder" and the message after a crash (its script compiles).

## Releases

The installer in the releases is signed with a "Developer ID Application" certificate and checked by Apple (notarized), so macOS doesn't block it. Without `SIGN`, `make.sh` signs it only for this Mac. Each new version needs all of this again:

```bash
SIGN="Developer ID Application: <name> (<team>)" installer/make.sh
xcrun notarytool submit "work/installer/Pharaoh Installer.zip" --keychain-profile <profile> --wait
xcrun stapler staple "work/installer/Pharaoh Installer.app"
ditto -c -k --keepParent "work/installer/Pharaoh Installer.app" "work/installer/Pharaoh Installer.zip"
spctl -a -vv "work/installer/Pharaoh Installer.app"      # must say: source=Notarized Developer ID
```

Commit first, then pack: the build number is the number of commits.

**1.0.1, 23 December 2026.** The signed installer made the app from GOG's setup program in 89 seconds and updated an older app in 76; both fixes below were seen in the apps it made. When a Mac had been on for 24.9 days or more, all buildings stood still, while people walked. The game compares its millisecond clock as a signed number (`0x40F270`), and we gave it the time since the Mac was started, which is negative to it from 2^31 ms on. Now the clock starts at one minute with each game and doesn't count the time the Mac sleeps (`port/patch_runtime.py`). Tested with the Mac's clocks set forward in the game's process only: at 26 days 1.0.0 stands still at 1024x768 and 2560x1600 and at speeds 50, 90 and 100; the new one moves at 6, 26 and 50 days and when day 24.9 passes during play, and the opening film and the music are right. It would come back if one game ran for 24.8 days without a break. The README and the installer also say which file to get from GOG.

Also in 1.0.1: on screens larger than 1024x768 the list of Egyptian names for a new family had its box, and the places to click, too far up and left (`0x520D00`, `0x4D81A3`; now in `port/wide.py`). Found by a player on an M1 Pro. A name was chosen and accepted at 1024x768, 1512x982, 1800x1169 and 2560x1600. The other pages from there to a mission look right at 1800x1169. Two lists of the Mission Editor (`0x40C920`, `0x40CBE0`) have fixed places too; not changed and not looked at.

**1.0.0, 23 December 2026.** The signed installer, unpacked from its zip and marked as a download, is accepted by macOS's own check (`spctl`). It then made the app from GOG's setup program in a test folder in 88 seconds. In that app a city loaded, a trade route opened at 2560x1600, and the game files were the same as the originals. Only the build number and Apple's approval were made again after this test, for the last commit. Not tried: opening it by hand after a real download, and any Mac other than this one.
