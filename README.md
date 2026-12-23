# Mac port for Pharaoh and Cleopatra

Pharaoh, the 1999 city builder, and its expansion Cleopatra, as a native app for Macs with Apple silicon. An installer makes the app on your Mac from **your own copy of the game**. This repository and the installer contain none of the game's files.

![Three pyramids with statues and gardens around them, a palace, farms and a harbour on the river](docs/city.jpg)

*A city in the port. It was made with scripts, which placed the pyramids already finished.*

**[Watch the video](https://youtu.be/VXEk9x4L8zE)** (46 seconds)

## What you need

- A Mac with Apple silicon, macOS 26 or later, 3 GB of free space and an internet connection. So far it has only been tried on one Mac, with macOS 27.
- Pharaoh + Cleopatra **from GOG.com, version 2.1.0.15**: the offline installer for Windows (`.exe`), or the folder it is installed in. To get it, open the game in your library on GOG.com, open "Download offline backup game installers" and choose Windows. In GOG GALAXY it is under Extras. Other editions, such as Steam or the CDs, are refused.
- Apple's command line tools. If you don't have them, the installer opens Apple's window for them.

## Install

1. Download `Pharaoh.Installer.zip` from [the releases](https://github.com/ostoich/pharaoh-mac/releases/latest) and open it.
2. Open the installer.
3. If Apple's window about command line tools appears, choose Install there. Then choose your copy of the game.

It takes a few minutes and puts Pharaoh in your Applications folder. Your own copy is only read.

## Play

The game fills the whole screen. **Save before you quit with Command-Q: it doesn't ask.**

- **Trackpad:** slide two fingers to move the map, twist to turn it, click with two fingers for a right click.
- **Menus in full screen:** hold Command for a moment, or push the pointer against the top of the screen.
- **Screen size and window:** the View menu.
- **Keys:** press Command-comma to see and change them.

## What has been played

| | |
|---|---|
| Played | The first mission; the start of the first Cleopatra mission; a battle; an obelisk, from the quarry to the finished monument; cities of up to 142,000 people made by fans |
| Not played | A whole campaign, most missions, pyramids and the other large monuments, battles at sea, the Mission Editor |

The app runs the original game's own code, translated for the Mac, so the rest should work too. If it doesn't, please [report it](https://github.com/ostoich/pharaoh-mac/issues). The details are in [the results](docs/played-results.md).

## Saved games

Pharaoh > Show Saved Games in Finder opens the folder they are in. Each family has its own folder there:

```
~/Library/Application Support/Pharaoh/game/Save
```

To go on with a city from Windows, make a family in the game, then copy the `.sav` file into the family's folder.

## Update

Quit the game, download the new installer and open it. Your saves and settings stay.

## Build it yourself

The same without the installer. Name the folder the app should go in, then your copy of the game. To update after `git pull`, the first one is enough. For the `.exe` you also need innoextract (`brew install innoextract`).

```sh
git clone https://github.com/ostoich/pharaoh-mac.git
cd pharaoh-mac
./build.sh "/Applications" "/path/to/setup_pharaoh_gold_2.1.0.15.exe"
```

## If something goes wrong

If the installer stops, it says why, and goes on from there when you try again. If the game stops, look at the end of `~/Library/Logs/Pharaoh.log`, and send that when you report a problem. Never send the app or the game's files.

## Thanks

- **[Caesar IV for the Mac](https://github.com/ostoich/caesar4-mac)**, my earlier port. This one is based on the work done there: the same way of translating the game, the same kind of installer, and parts of the code.
- **[pcrecomp](https://github.com/sp00nznet/pcrecomp)** by sp00nznet and its contributors. It translates the game's code and does much of what Windows did for it.
- **[Capstone](https://www.capstone-engine.org)** and **[pefile](https://github.com/erocarrera/pefile)**, which read the game's program.
- **[Unicorn](https://www.unicorn-engine.org)** and **[Ghidra](https://ghidra-sre.org)**, for testing the translated code and understanding the original.
- **[Exhume](https://github.com/abedegno/exhume)**, for its way of testing.
- **[Julius](https://github.com/bvschaik/julius)** and **[Akhenaten](https://github.com/dalerank/Akhenaten)**, open-source versions of Caesar III and Pharaoh. They helped me check the game's speed.
- **[innoextract](https://constexpr.org/innoextract/)**, which opens GOG's setup program, with **[Boost](https://www.boost.org)** and **[XZ Utils](https://tukaani.org/xz/)** inside it.
- **[Pharaoh Heaven](https://pharaoh.heavengames.com)** and the players who share their cities there. Their big cities were the hardest tests.

## Legal

This project is not affiliated with or endorsed by the developers or publishers of Pharaoh. Pharaoh, Cleopatra and related names are trademarks of their owners. You need a legally obtained copy of the game.

The code and documents here are under the [MIT licence](LICENSE), which does not cover the game or any part of it, nor the picture above. They use [pcrecomp](https://github.com/sp00nznet/pcrecomp) (MIT), which keeps its own licence.
