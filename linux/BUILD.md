# The Linux test version (linux-test-1)

Game ui-86 with fixes for Linux. The program is cross-compiled on Windows with the same compiler as the Windows game:

    python ui/build_ui.py --no-debug --define REFORGED_RELEASE --target x86_64-linux-gnu.2.35 --sdl-lib <folder with libSDL3.so> --out <folder>

- SDL 3.4.18 and the DirectX Shader Compiler 1.9.2609 (libdxcompiler.so) were built from their own source on Ubuntu 22.04, so everything needs glibc 2.35 or later.
- `start-reforged.sh` finds the player's own Forged Alliance in Steam, writes the settings, starts the game and, if the player said yes, sends a report after the run. `init_linux.lua` tells the program where the files are.
- No game file is in this repository or in the download.

What was checked: the same game (Seton's Clutch, 4 AIs, seed 52, 6,000 ticks) gives the same 6,002 check lines on Linux and on Windows. It has not run on a real graphics card yet.
