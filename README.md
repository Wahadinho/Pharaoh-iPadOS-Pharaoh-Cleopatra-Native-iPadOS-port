# Mac port for Pharaoh and Cleopatra

Pharaoh, the 1999 city builder, and its expansion Cleopatra, as a native app for Macs with Apple silicon, made from **your own copy of the game**. This repository contains none of the game's files.

**It isn't ready for players yet.** The game runs in full screen or in a window, with sound, films, trackpad controls, a choice of screen sizes and shortcuts you can change, but only the first mission has been tested. State and results: [docs/first-mission-results.md](docs/first-mission-results.md).

## Make the app

You need a Mac with Apple silicon, Apple's command line tools (`xcode-select --install`) and Pharaoh + Cleopatra from GOG.com, version 2.1.0.15. For the setup program you also need innoextract (`brew install innoextract`); for a folder with the installed game you don't.

```bash
./build.sh "/Applications" "/path/to/setup_pharaoh_gold_2.1.0.15.exe"
```

Your saved games are in `~/Library/Application Support/Pharaoh`. To update the app later: `git pull`, then `./build.sh "/Applications"`.

## Legal

This project is not affiliated with or endorsed by the developers or publishers of Pharaoh. Pharaoh, Cleopatra and related names are trademarks of their owners. You need a legally obtained copy of the game.

The code and documents here are under the [MIT licence](LICENSE), which does not cover the game or any part of it. They use [pcrecomp](https://github.com/sp00nznet/pcrecomp) (MIT), which keeps its own licence.
