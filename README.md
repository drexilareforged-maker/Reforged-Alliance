# Reforged Alliance: the game's source

**Reforged Alliance** ("Reforged" for short) is a free, unofficial fan project for **Supreme Commander: Forged Alliance**: a 64-bit game with online and LAN
multiplayer, its own AI and many quality-of-life features. This repository is the game itself (the engine and the
game-side scripts); the [launcher](https://github.com/drexilareforged-maker/reforged-launcher) and the [online server](https://github.com/drexilareforged-maker/reforged-server) are
repositories of their own. Download Reforged from [reforgedalliance.com](https://reforgedalliance.com) or this repository's
Releases. You need your own copy of Forged Alliance
(Steam; GOG should work too): no game files are included, and the game's are read from your install.

This source matches game build **ui-109**, the one the Reforged launcher installs.

## Built on FA Remastered

Reforged is a fork of [FA Remastered](https://github.com/invictus-1/FA-Remaster) by **invictus-1** and contributors: the
64-bit engine, its multi-core simulation, the new renderer and looks, all of which are theirs. Reforged would not
exist without that work. FA Remastered's own README is kept as [README-FA-Remastered.md](README-FA-Remastered.md);
note that it describes the engine on its own (single player, on FAF's scripts). Reforged differs:

- **The original game's own scripts**, not FAF's: Reforged's additions are hooks beside them
  (`ui/data/stock/hook` for the interface, `data/fixes-stock` for the simulation), and its own modules in
  `ui/data/reforged`. Mods made for the original game work; mods built on FAF's scripts do not.
- **Multiplayer**: online games through the Reforged server (lobbies, ranked 1v1, live games, replays, saved online
  games resumed later, an AI taking over a player who drops, rejoining a battle under way) and LAN games
  (`ui/net`, `src/sim`).
- **The Reforged AI** (`ui/data/reforged/ai.lua`, its slow parts in C++: `src/sim/reforged_ai.cpp`), beside the game's
  classic AIs. Back in build ui-51, after it was out from ui-48 to ui-50 while it was reworked and tested across
  maps; it also takes over a player who drops from an online game again.
- **The interface scale** (Options > Interface Scale; `ui/maui/interface_scale.h`), a **Vanilla** game mode that
  leaves every Reforged addition out (`ui/data/reforged/mode.lua`), the campaign started from the launcher, the
  score board and economy panel, attack-move, reclaim labels, area reclaim, hotbuild and more.

What changed from FA Remastered is listed build by build in [CHANGES-Reforged.md](CHANGES-Reforged.md).

## Building (Windows)

    py -m pip install ziglang                                              (once: the compiler)
    py ui/build_ui.py --define REFORGED_RELEASE --out build-release --no-debug   -> build-release/moho64ui.exe

`REFORGED_RELEASE` is the build players get: without it the program also carries what serves FAF's scripts and the
test helpers. FA Remastered's README has the other programs, the tests and the run options.

The program loads its shader compiler from beside it, `build-ui/dxcompiler.dll`. Game builds since ui-56 carry one
built by the Reforged project from Microsoft's open-source
[DirectX Shader Compiler](https://github.com/microsoft/DirectXShaderCompiler), tag v1.9.2609 (commit 01b62ad4),
unmodified, with its documented CMake and Ninja build (Release, x64, `HLSL_OFFICIAL_BUILD`, SPIR-V on, the static
runtime). It makes the same shaders, byte for byte, as Microsoft's release of that version.

## How Reforged is made

Reforged is designed, directed and tested by its project lead. Much of its code was written with an AI coding
assistant (Claude, by Anthropic), working to the project lead's plans and checked by the project's own tests (the
replay checks, the AI test matrix and an end-to-end test of the launcher and the online game) before each release.
Many comments record why a change was made, with the date.

## Licences

The code is under the MIT licence (see [LICENSE](LICENSE)): FA Remastered's, and Reforged's additions under the same
terms. The libraries in `third_party` and `ui/third_party` keep their own licences, in their folders. The Fatboy
model in `data/art` is mochegonni's work, used and published with their permission and not covered by the MIT
licence (see [data/art/CREDITS.txt](data/art/CREDITS.txt)). The folder `ui/data/loud` (from game build ui-79) is
the LOUD AI by Sprouto and the LOUD team, used and changed with its developer's permission and not covered by the
MIT licence, except the files of ours that its NOTICE.md lists (see [ui/data/loud/NOTICE.md](ui/data/loud/NOTICE.md)). The folder `mods/M28AI-Reforged` (from game build ui-108) is
[M28AI](https://github.com/maudlin27/M28AI) by maudlin27, changed for Reforged, under Creative Commons BY-NC-SA 4.0:
not covered by the MIT licence, and non-commercial (its LICENSE, CREDITS.md and CHANGES.md are in the folder; the files
in its folder `reforged` are ours, MIT). maudlin27 has no part in Reforged and does not endorse it. The shader compiler in the game builds
(`build-ui/dxcompiler.dll`) is under the University of Illinois/NCSA Open Source License, with SPIRV-Tools (Apache
2.0), SPIRV-Headers, DirectX-Headers (MIT) and the HLSL headers (Apache 2.0 with LLVM Exceptions) compiled in; their
notices are in each game build's `licenses` folder. Supreme Commander and Forged Alliance are trademarks of
their owners; this project is not affiliated with or endorsed by them, nor by FAF.
