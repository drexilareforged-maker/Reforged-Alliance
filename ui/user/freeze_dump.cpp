// The freeze's dump: freeze_dump.h says what and why. Nothing here is the original's: the original writes no dump of a
// program that stands.
#include "user/freeze_dump.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <system_error>

#include "core/crash.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <dbghelp.h>   // (its types only: the library is found by name at the dump, no link to it)
#include <tlhelp32.h>
#endif

namespace moho::ui {

namespace {
std::string g_file;

std::filesystem::path PathOf(const std::string& s) { return std::filesystem::path(std::u8string(s.begin(), s.end())); }
std::string NameOf(const std::filesystem::path& p) {
  const std::u8string u = p.filename().u8string();
  return std::string(u.begin(), u.end());
}

// The freeze dumps beside default logs that are gone (moho64ui_<date>_<time>.freeze.dmp and its .txt without
// moho64ui_<date>_<time>.log; for a log of that name given with --log, moho64ui_<date>_<time>.log.freeze.dmp without
// that log): the engine's clean-up of old logs takes a crash's <log>.dmp along and knows no other.
void SweepOld(const std::filesystem::path& folder) {
  std::error_code ec;
  std::vector<std::filesystem::path> gone;
  for (const auto& e : std::filesystem::directory_iterator(folder, ec)) {
    if (!e.is_regular_file(ec)) continue;
    const std::string name = NameOf(e.path());
    const size_t at = name.find(".freeze.dmp");
    if (name.rfind("moho64ui_", 0) != 0 || at == std::string::npos) continue;
    const std::string stem = name.substr(0, at);
    const bool named = stem.size() > 4 && stem.compare(stem.size() - 4, 4, ".log") == 0;  // (<log>.log.freeze.dmp)
    if (!std::filesystem::exists(folder / PathOf(named ? stem : stem + ".log"), ec)) gone.push_back(e.path());
  }
  for (const auto& p : gone) std::filesystem::remove(p, ec);
}
}  // namespace

void SetFreezeDumpFile(const std::string& file) {
  g_file = file;
  if (file.empty()) return;
  const std::filesystem::path p = PathOf(file);
  if (NameOf(p).rfind("moho64ui_", 0) == 0) SweepOld(p.parent_path());
}

const std::string& FreezeDumpFile() { return g_file; }

#ifdef _WIN32

unsigned long ThisThreadNumber() { return GetCurrentThreadId(); }

namespace {
ScriptLook* g_look = nullptr;  // (the look being taken: the keeper's thread only)
int g_lookFrames = 0;
void LookLine(const char* text) {
  if (!g_look || g_lookFrames >= ScriptLook::kFrames) return;
  char* const out = g_look->frame[g_lookFrames++];
  size_t n = std::strlen(text);
  if (n > sizeof(g_look->frame[0]) - 1) text += n - (sizeof(g_look->frame[0]) - 1), n = sizeof(g_look->frame[0]) - 1;  // (a long path keeps its end)
  std::memcpy(out, text, n + 1);
}
}  // namespace

bool LookAtScript(unsigned long thread, const void* place, ScriptLook* out) {
  std::memset(out, 0, sizeof(*out));
  if (thread == 0 || !place || thread == GetCurrentThreadId()) return false;
  HANDLE th = OpenThread(THREAD_SUSPEND_RESUME | THREAD_GET_CONTEXT, FALSE, thread);
  if (!th) return false;
  g_look = out, g_lookFrames = 0;
  if (SuspendThread(th) != static_cast<DWORD>(-1)) {
    // (from here to ResumeThread no memory is asked for and nothing is logged: the held thread may hold those locks.
    // The context is asked for because only that makes sure the thread stands: SuspendThread alone does not wait)
    alignas(16) CONTEXT context;
    context.ContextFlags = CONTEXT_CONTROL;
    if (GetThreadContext(th, &context)) {
      const CrashPlace& p = *static_cast<const CrashPlace*>(place);
      out->stage = p.stage;
      CrashReadLuaFrames(p.lua ? p.lua : p.luaMain, ScriptLook::kFrames, LookLine);
    }
    ResumeThread(th);
  }
  CloseHandle(th);
  g_look = nullptr;
  return g_lookFrames > 0;
}

namespace {

using DumpFn = BOOL(WINAPI*)(HANDLE, DWORD, HANDLE, int, void*, void*, void*);
using SymSetOptionsFn = DWORD(WINAPI*)(DWORD);
using SymInitializeFn = BOOL(WINAPI*)(HANDLE, PCSTR, BOOL);
using SymCleanupFn = BOOL(WINAPI*)(HANDLE);
using TableFn = PVOID(WINAPI*)(HANDLE, DWORD64);
using BaseFn = DWORD64(WINAPI*)(HANDLE, DWORD64);
using WalkFn = BOOL(WINAPI*)(DWORD, HANDLE, HANDLE, LPSTACKFRAME64, PVOID, PREAD_PROCESS_MEMORY_ROUTINE64,
                             PFUNCTION_TABLE_ACCESS_ROUTINE64, PGET_MODULE_BASE_ROUTINE64, PTRANSLATE_ADDRESS_ROUTINE64);

template <class F>
F Find(HMODULE m, const char* name) {
  return reinterpret_cast<F>(reinterpret_cast<void*>(GetProcAddress(m, name)));
}

struct Module {
  DWORD64 base = 0, size = 0;
  std::string name;  // "" for the program's own image: its places read "+0x..." as a crash's frames do
};

std::string Narrow(const wchar_t* w) {
  char out[600];
  const int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, out, sizeof(out), nullptr, nullptr);
  return n > 0 ? std::string(out) : std::string("?");
}

// A place as a crash's frame names it: +0x<offset> in the program's own image, <module>+0x<offset> in another, the
// bare address where no module holds it.
std::string Where(const std::vector<Module>& modules, DWORD64 pc) {
  char text[400];
  for (const Module& m : modules) {
    if (pc < m.base || pc >= m.base + m.size) continue;
    std::snprintf(text, sizeof(text), "%s+0x%llx", m.name.c_str(), static_cast<unsigned long long>(pc - m.base));
    return text;
  }
  std::snprintf(text, sizeof(text), "0x%016llx", static_cast<unsigned long long>(pc));
  return text;
}

// A thread of the standing program is held only while its registers and its stack are copied (well under a
// millisecond); its frames are walked afterwards, on the copy. Until ui-109 it was held for the whole walk, which
// reads the modules' files from the disk, and every thread was held while the memory dump was written: on a busy PC
// that took up to half a minute, and a small mode ended for taking longer left the game held for good.
std::vector<unsigned char> g_stack;                    // (the copy; the small mode has one thread)
DWORD64 g_stackAt = 0, g_stackHas = 0, g_stackEnd = 0;  // (its place in the program, its length, the stack's true end)

bool CopyThread(HANDLE proc, HANDLE th, CONTEXT* context) {
  g_stackAt = g_stackHas = g_stackEnd = 0;
  std::memset(context, 0, sizeof(*context));
  context->ContextFlags = CONTEXT_FULL;
  if (SuspendThread(th) == static_cast<DWORD>(-1)) return false;
  const bool ok = GetThreadContext(th, context) != 0;
  if (ok) {
    MEMORY_BASIC_INFORMATION region{};
    if (VirtualQueryEx(proc, reinterpret_cast<const void*>(context->Rsp), &region, sizeof(region)) == sizeof(region) && region.State == MEM_COMMIT) {
      g_stackAt = context->Rsp;
      g_stackEnd = reinterpret_cast<DWORD64>(region.BaseAddress) + region.RegionSize;
      SIZE_T got = 0;
      const SIZE_T want = g_stackEnd - g_stackAt < g_stack.size() ? static_cast<SIZE_T>(g_stackEnd - g_stackAt) : g_stack.size();
      if (ReadProcessMemory(proc, reinterpret_cast<const void*>(g_stackAt), g_stack.data(), want, &got)) g_stackHas = got;
    }
    // (the lab's case of a small mode that hangs at the worst moment: what it held must go on once it is ended)
    if (const char* hang = std::getenv("MOHO64UI_FREEZE_DUMP_HANG"); hang && hang[0] == '1') Sleep(INFINITE);
  }
  ResumeThread(th);
  return ok;
}

// The walk's reads: the thread's stack from the copy (the thread runs on meanwhile), all else, code and tables that
// do not change, from the program.
BOOL CALLBACK ReadForWalk(HANDLE proc, DWORD64 at, PVOID out, DWORD size, LPDWORD got) {
  if (got) *got = 0;
  if (at >= g_stackAt && at < g_stackEnd) {
    if (at - g_stackAt + size > g_stackHas) return FALSE;
    std::memcpy(out, g_stack.data() + (at - g_stackAt), size);
    if (got) *got = size;
    return TRUE;
  }
  SIZE_T n = 0;
  const BOOL ok = ReadProcessMemory(proc, reinterpret_cast<const void*>(at), out, size, &n);
  if (got) *got = static_cast<DWORD>(n);
  return ok;
}

// (the standing program itself, after a small mode that was ended or failed) Lets every thread of ours go on that is
// still held: nothing else here holds a thread for longer than a look (LookAtScript, this same thread). The main loop's
// and the beat's first, by their numbers: one of them may be held inside the memory manager, and until it goes on
// nothing here may ask for memory.
bool LetGoOne(DWORD id) {
  HANDLE th = id != 0 && id != GetCurrentThreadId() ? OpenThread(THREAD_SUSPEND_RESUME, FALSE, id) : nullptr;
  if (!th) return false;
  DWORD before = ResumeThread(th);
  const bool held = before != 0 && before != static_cast<DWORD>(-1);
  while (before > 1 && before != static_cast<DWORD>(-1)) before = ResumeThread(th);
  CloseHandle(th);
  return held;
}
int LetGo(unsigned long mainThread, unsigned long beatThread) {
  int held = 0;
  if (LetGoOne(mainThread)) ++held;
  if (LetGoOne(beatThread)) ++held;
  HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  if (snap == INVALID_HANDLE_VALUE) return held;
  THREADENTRY32 t{};
  t.dwSize = sizeof(t);
  for (BOOL more = Thread32First(snap, &t); more; more = Thread32Next(snap, &t))
    if (t.th32OwnerProcessID == GetCurrentProcessId() && LetGoOne(t.th32ThreadID)) ++held;
  CloseHandle(snap);
  return held;
}

}  // namespace

int DumpOfMain(unsigned long process, unsigned long mainThread, unsigned long beatThread) {
  wchar_t file[2048];
  const DWORD named = GetEnvironmentVariableW(L"MOHO64UI_DUMP_FILE", file, 2048);
  if (named == 0 || named >= 2048) return 2;
  HANDLE proc = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ | PROCESS_DUP_HANDLE, FALSE, process);
  if (!proc) return 3;
  // (only a run of this same program is dumped: the mode is no tool for looking into another program)
  wchar_t mine[2048], theirs[2048];
  DWORD theirsLength = 2048;
  if (!GetModuleFileNameW(nullptr, mine, 2048) || !QueryFullProcessImageNameW(proc, 0, theirs, &theirsLength) || lstrcmpiW(mine, theirs) != 0) {
    CloseHandle(proc);
    return 3;
  }
  HMODULE help = LoadLibraryW(L"dbghelp.dll");
  if (!help) {
    CloseHandle(proc);
    return 4;
  }

  // Every thread's frames as text (the main loop's first, 40 of its frames; 12 of each other's, of at most 64
  // threads): a reader of the log sees where the program stood.
  std::vector<Module> modules;
  // (a beat that stands first, then the main loop, then the others)
  std::vector<DWORD> threads;
  if (beatThread != 0 && beatThread != mainThread) threads.push_back(static_cast<DWORD>(beatThread));
  threads.push_back(static_cast<DWORD>(mainThread));
  if (HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32, process); snap != INVALID_HANDLE_VALUE) {
    MODULEENTRY32W m{};
    m.dwSize = sizeof(m);
    for (BOOL more = Module32FirstW(snap, &m); more; more = Module32NextW(snap, &m)) {
      Module one;
      one.base = reinterpret_cast<DWORD64>(m.modBaseAddr), one.size = m.modBaseSize;
      if (lstrcmpiW(m.szExePath, theirs) != 0) one.name = Narrow(m.szModule);
      modules.push_back(one);
    }
    CloseHandle(snap);
  }
  if (HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0); snap != INVALID_HANDLE_VALUE) {
    THREADENTRY32 t{};
    t.dwSize = sizeof(t);
    for (BOOL more = Thread32First(snap, &t); more && threads.size() < 64; more = Thread32Next(snap, &t))
      if (t.th32OwnerProcessID == process && t.th32ThreadID != mainThread && t.th32ThreadID != beatThread) threads.push_back(t.th32ThreadID);
    CloseHandle(snap);
  }
  const auto setOptions = Find<SymSetOptionsFn>(help, "SymSetOptions");
  const auto initialize = Find<SymInitializeFn>(help, "SymInitialize");
  const auto cleanup = Find<SymCleanupFn>(help, "SymCleanup");
  const auto table = Find<TableFn>(help, "SymFunctionTableAccess64");
  const auto base = Find<BaseFn>(help, "SymGetModuleBase64");
  const auto walk = Find<WalkFn>(help, "StackWalk64");
  std::string text;
  if (setOptions && initialize && table && base && walk) {
    setOptions(0x00000004 | 0x00000200 | 0x00080000);  // SYMOPT_DEFERRED_LOADS | FAIL_CRITICAL_ERRORS | NO_PROMPTS
    const bool symbols = initialize(proc, nullptr, TRUE) != 0;
    g_stack.resize(1024 * 1024);
    for (DWORD id : threads) {
      HANDLE th = OpenThread(THREAD_SUSPEND_RESUME | THREAD_GET_CONTEXT | THREAD_QUERY_INFORMATION, FALSE, id);
      if (!th) continue;
      CONTEXT context{};
      const bool copied = CopyThread(proc, th, &context);
      const bool isMain = id == mainThread, isBeat = beatThread != 0 && id == beatThread;
      char head[120];
      std::snprintf(head, sizeof(head), "thread %lu%s frame ", static_cast<unsigned long>(id),
                    isMain && isBeat ? " (the main loop, in the simulation's beat)" : isMain ? " (the main loop)" : isBeat ? " (the simulation's beat)" : "");
      if (copied) {
        STACKFRAME64 frame{};
        frame.AddrPC.Offset = context.Rip, frame.AddrPC.Mode = AddrModeFlat;
        frame.AddrFrame.Offset = context.Rbp, frame.AddrFrame.Mode = AddrModeFlat;
        frame.AddrStack.Offset = context.Rsp, frame.AddrStack.Mode = AddrModeFlat;
        const int most = isMain || isBeat ? 40 : 12;
        int n = 0;
        DWORD64 last = 0;
        while (n < most && symbols && walk(IMAGE_FILE_MACHINE_AMD64, proc, th, &frame, &context, ReadForWalk, table, base, nullptr)) {
          if (frame.AddrPC.Offset == 0 || (n > 0 && frame.AddrPC.Offset == last && frame.AddrStack.Offset == 0)) break;
          last = frame.AddrPC.Offset;
          text += head + std::to_string(n++) + " " + Where(modules, frame.AddrPC.Offset) + "\n";
        }
        // (no walk: the thread's own place at least)
        if (n == 0) text += head + std::string("0 ") + Where(modules, context.Rip) + "\n";
      }
      CloseHandle(th);
    }
    if (symbols && cleanup) cleanup(proc);
  }
  std::wstring textFile = std::wstring(file) + L".txt";
  HANDLE t = CreateFileW(textFile.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (t == INVALID_HANDLE_VALUE) {
    CloseHandle(proc);
    return 5;
  }
  DWORD written = 0;
  WriteFile(t, text.data(), static_cast<DWORD>(text.size()), &written, nullptr);
  CloseHandle(t);

  // The memory dump too (0x1000 MiniDumpWithThreadInfo, the engine's crash dump's kind: every thread's registers and
  // whole stack, the modules; no heap): only in the lab, by MOHO64UI_FREEZE_DUMP=2, because Windows holds the whole
  // standing program for as long as it writes that.
  if (const char* kind = std::getenv("MOHO64UI_FREEZE_DUMP"); kind && kind[0] == '2') {
    if (const DumpFn writeDump = Find<DumpFn>(help, "MiniDumpWriteDump")) {
      HANDLE f = CreateFileW(file, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
      if (f != INVALID_HANDLE_VALUE) {
        const bool dumped = writeDump(proc, process, f, 0x1000, nullptr, nullptr, nullptr) != 0;
        CloseHandle(f);
        if (!dumped) DeleteFileW(file);
      }
    }
  }
  CloseHandle(proc);
  return 0;
}

bool WriteFreezeDump(unsigned long mainThread, unsigned long beatThread, std::string* why, std::vector<std::string>* lines,
                     unsigned long long* bytes) {
  auto fail = [&](const std::string& text) {
    if (why) *why = text;
    return false;
  };
  if (g_file.empty()) return fail("no file is named for it");
  const std::filesystem::path file = PathOf(g_file);
  std::error_code ec;
  std::filesystem::remove(file, ec);
  std::filesystem::remove(std::filesystem::path(file.wstring() + L".txt"), ec);
  wchar_t exe[2048];
  if (!GetModuleFileNameW(nullptr, exe, 2048)) return fail("the program's own file is not known");
  // (the file's name by a variable, not by the command line: a folder's letters outside the system's code page
  // would not come through a program's arguments whole)
  SetEnvironmentVariableW(L"MOHO64UI_DUMP_FILE", file.wstring().c_str());
  std::wstring command = L"\"" + std::wstring(exe) + L"\" --dump-of " + std::to_wstring(GetCurrentProcessId()) + L" " + std::to_wstring(mainThread) +
                         (beatThread != 0 ? L" " + std::to_wstring(beatThread) : std::wstring());
  STARTUPINFOW start{};
  start.cb = sizeof(start);
  PROCESS_INFORMATION made{};
  if (!CreateProcessW(exe, command.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &start, &made))
    return fail("the dump's program could not be started (error " + std::to_string(GetLastError()) + ")");
  DWORD code = 99;
  const bool ended = WaitForSingleObject(made.hProcess, 30000) == WAIT_OBJECT_0;
  if (ended) GetExitCodeProcess(made.hProcess, &code);
  else if (TerminateProcess(made.hProcess, 98)) WaitForSingleObject(made.hProcess, 5000);  // (gone before its holds are taken back)
  CloseHandle(made.hThread);
  CloseHandle(made.hProcess);
  const int held = code != 0 ? LetGo(mainThread, beatThread) : 0;
  if (!ended) return fail("the dump's program took over 30 s and was ended" + (held > 0 ? "; it had held " + std::to_string(held) + " thread(s), they go on" : std::string()));
  if (code != 0)
    return fail(code == 2   ? "the dump's program got no file name"
                : code == 3 ? "the dump's program could not open this program"
                : code == 4 ? "dbghelp.dll, the part of Windows that reads a program's frames, was not found"
                : code == 5 ? "the frames' file could not be written"
                            : "the dump's program ended with code " + std::to_string(code));
  const std::filesystem::path frames(file.wstring() + L".txt");
  const auto size = std::filesystem::file_size(frames, ec);
  if (ec || size == 0) return fail("the dump's program wrote no file");
  if (bytes) *bytes = size;
  if (lines) {
    std::ifstream in(frames);
    for (std::string line; std::getline(in, line);)
      if (!line.empty()) lines->push_back(line);
  }
  return true;
}

#else  // not Windows: no dump (the watch's lines stay as they are)

unsigned long ThisThreadNumber() { return 0; }
bool LookAtScript(unsigned long, const void*, ScriptLook* out) { return *out = ScriptLook{}, false; }
int DumpOfMain(unsigned long, unsigned long, unsigned long) { return 1; }
bool WriteFreezeDump(unsigned long, unsigned long, std::string* why, std::vector<std::string>*, unsigned long long*) {
  if (why) *why = "a freeze's dump is written on Windows only";
  return false;
}

#endif

}  // namespace moho::ui
