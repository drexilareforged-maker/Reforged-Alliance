Reforged for Linux: TEST VERSION 1 (linux-test-1)
=================================================

Reforged is an unofficial fan project for Supreme Commander: Forged Alliance. This is the first version for Linux.
We have only run it on a test setup without a real graphics card, so expect problems. Finding them is what this test
is for.

You need
  - Supreme Commander: Forged Alliance on Steam (your own copy; no game file is in this download)
  - a 64-bit PC with a graphics card and driver that can do Vulkan 1.3
  - Ubuntu 22.04 or newer, or another Linux of about that age or newer (it is made for glibc 2.35 and later). We have
    only tried Ubuntu.
  - graphics drivers as new as you can get. With the older ones of Ubuntu 22.04 (Mesa 23.2) the ground stayed black and
    the picture stood still for long moments in our test; with those of Ubuntu 24.04 (Mesa 25.2) it was fine.

Start
  1. Install Forged Alliance in Steam. If Install is greyed out: right-click the game, Properties, Compatibility, tick
     "Force the use of a specific Steam Play compatibility tool". You never have to start it there.
  2. Unpack this download, for example in your home folder:   tar xf Reforged-Linux-test-1.tar.gz
  3. In a terminal in the unpacked folder:                    ./start-reforged.sh
  The first start prepares the graphics and can take some minutes.

What to try
  - the main menu, then Skirmish against one or more AIs, for as long as you like
  - full screen, and a window (./start-reforged.sh --window); mouse, keyboard, sound
  - if all is well: Options, turn Ray Tracing on, and play again. It is off at first because it crashed in our tests.

Not in this version
  - online games through Reforged's servers, the launcher, and updates by itself. A new test version is a new download.

Reports
  At the first start it asks whether it may send us a report after each run. Please say yes if you can: it is how we
  learn what works.
  In a report: your Linux version, graphics card and driver, processor, memory, how the game ran (frame rate, errors,
  crashes), the game's log, and what you type yourself. Taken out: your user name, your PC's name, your home folder.
  The server keeps it 30 days and it is used only to fix problems.
    ./start-reforged.sh --show-report      the last report, exactly as it is sent
    ./start-reforged.sh --reports no       stop sending (or: --reports yes)
  Something wrong while you play? Press Ctrl+F1 and type it: it goes into the report.

If it goes wrong
    ./start-reforged.sh --safe-graphics    the heavy effects off
    ./start-reforged.sh --window           in a window
    ./start-reforged.sh --game "/folder"   when your game is not found
  "No graphics driver": your PC draws with its processor only, which is far too slow. Install your card's Vulkan driver
  (AMD, Intel: the package mesa-vulkan-drivers, or vulkan-radeon / vulkan-intel; NVIDIA: NVIDIA's own driver).
  Settings, logs and replays are in ~/.local/share/reforged-linux-test. Your Steam files are only read, never changed.
  To remove Reforged, delete this folder and that one.

Website: https://reforgedalliance.com     Source: https://github.com/drexilareforged-maker/Reforged-Alliance
Licences: the folder licenses. Not affiliated with or endorsed by Square Enix or Gas Powered Games.
