// THE FREEZE'S DUMP (ours; the debugger, 2026-11-20: "I'll let you decide what is the best as in most convenient
// and gets us the best info"). The freeze watch (user/events.h) says in the log THAT the program stands and in which
// part of the main loop; this says WHERE: when the main loop has stood for twice the watch's time (10 s), the log
// keeper's thread starts this same program once more in a small mode,
//   moho64ui --dump-of <process> <main thread> [<the thread of a beat that stands>]
//                                                      (the dump's file in the variable MOHO64UI_DUMP_FILE)
// which writes, from OUTSIDE the standing program, a text file <dump>.txt with every thread's frames as places in the
// image (what `llvm-symbolizer --obj=moho64ui.exe --relative-address` takes, as a crash's frames). The keeper writes
// those frames into the log:
//   moho64ui: freeze: dump written to <file>.txt (12345 bytes)
//   moho64ui: freeze: thread 1234 (the main loop) frame 0 ntdll.dll+0x9d5c4
//   moho64ui: freeze: thread 1234 (the main loop) frame 2 +0x1a2b3c
// From outside, because a program that stands may stand with a lock held that a dump written by itself would wait
// for (the heap's, the loader's); a second program reads the first one's memory and needs none of its locks. No
// second program runs while the game runs: it is started at the freeze and ends when the text is written.
// The standing program may only be slow (a long beat, a busy PC), so the dump must not hold it: each thread is held
// while its stack is copied and no longer (freeze_dump.cpp CopyThread, 2026-12-30: a game of ours stood for good
// because the small mode was ended in the middle of a walk). The memory dump (<dump>, the engine's crash dump's kind),
// which holds the whole program while Windows writes it, is made in the lab only (MOHO64UI_FREEZE_DUMP=2).
// Once a time without frames, at most three times a run. The next start's automatic report (user/report.cpp) takes the
// dump in, masked as a crash's. Windows only: elsewhere nothing is written and the watch's lines stay as they are.
#pragma once

#include <string>
#include <vector>

namespace moho::ui {

// The small mode's whole run (main.cpp calls it before anything else is made): the exit code. 0 = the dump is written.
int DumpOfMain(unsigned long process, unsigned long mainThread, unsigned long beatThread);

// Where this run's freeze dump goes (UTF-8; "" = none is written): set once the log's name is known. Also takes away
// the freeze dumps beside default logs that are gone (the engine's clean-up of old logs knows only <log>.dmp).
void SetFreezeDumpFile(const std::string& file);
const std::string& FreezeDumpFile();

// (the log keeper's thread) The dump of this program, written by a second run of it; waits up to 30 s for it.
// `lines` gets the frames' lines as the small mode wrote them. False with `why` when no dump was written.
// `beatThread` (0: none): the thread of a simulation's beat that stands, named and first in the lines.
bool WriteFreezeDump(unsigned long mainThread, unsigned long beatThread, std::string* why, std::vector<std::string>* lines,
                     unsigned long long* bytes);

// This thread's number as the system counts it (the main loop's, for the watch).
unsigned long ThisThreadNumber();

// Where the scripts of another thread of this program are right now (a slow beat's, user/events.h): the thread is held
// for the moment of the look (microseconds), its Lua frames are read as a crash reads them (every pointer checked, no
// call into Lua, nothing allocated), and it goes on. `place` is that thread's moho::g_crashPlace. False: no script
// runs there, or not on Windows.
struct ScriptLook {
  static constexpr int kFrames = 5;
  char frame[kFrames][160];  // "<file>:<line>", innermost first; "" = none
  const char* stage;         // the beat's stage (a literal), or null
};
bool LookAtScript(unsigned long thread, const void* place, ScriptLook* out);

}  // namespace moho::ui
