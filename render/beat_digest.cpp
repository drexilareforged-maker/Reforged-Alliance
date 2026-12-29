// [par2 S0] The digest of everything a beat hands to the screen: beat_digest.h says what it is for and how it is read.
//
// Here: each list's elements, EVERY field of each in the struct's own order (one statement a field, so that a reader can
// tick them off against the struct), and the file. Nothing here calls the simulation or Lua: the lists are read as they
// were handed in. Nothing here is made in the simulation's memory block: the state below is static storage, the lines
// are built in the caller's stack, and Record keeps the thread's allocations out of the block while a call lasts (the
// C runtime's own for the file are malloc's, which the block never serves).
//
// NOT in the digest (so not proven by it):
//  - the times of a beat (FinishedBeat's beatMs, simSeconds, pictureSeconds, copySeconds, seconds): a clock's;
//  - FinishedBeat::over (a beat that did not run has no record here) and the height map in a beat that did not change it;
//  - what the picture reads of the simulation once, before the first beat: the armies' colours, the blueprints' looks,
//    the session's seed (SimFrames::ReadArmies, LooksOf). The map's first props ARE in the first beat's "props";
//  - what the interface asks of the simulation between beats, outside a beat's record: the snapshots (sim_snapshot.h),
//    build sites, reclaimables, the recon grid, the moments' watch of the hits (it reads the same hit and impact lists
//    that are hashed here as "hits" and "impacts", before the picture takes them);
//  - a beat that is not run by GameSession::RunOneBeat (a network game, MOHO64UI_NO_BEAT_RUN=1) has the picture's half
//    only: there the interface reads the simulation itself;
//  - the sight circles in a beat whose circles the drawing thread took before the picture's update ended ("~"): their
//    sources are hashed all the same ("pviews": each unit's place, army, death and vision radius; "casters");
//  - what SimFrames keeps for itself from beat to beat and never hands out (the spare beat, the shells' first beats and
//    launchers by id, the waiting prop changes): they show in the lists made from them ("shells": age, launcher).
#include "beat_digest.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <new>
#include <thread>

#include "core/sim_heap.h"
#define RENDER_LOG_PRINT_NO_MACROS 1
#include "log_print.h"

namespace render::beat_digest {
namespace {

// A struct that grew is a field that is not hashed: on Windows (the build the sizes were read from) the build stops.
#if defined(_WIN64) && !defined(MOHO64_DIGEST_NO_SIZE_CHECK)
#define DIGEST_SIZE(T, n) \
  static_assert(sizeof(T) == n, "beat_digest: " #T " changed: hash the new field in render/beat_digest.cpp (a field left out is a field not proven), then set its size here")
#else
#define DIGEST_SIZE(T, n) static_assert(true, "")
#endif
DIGEST_SIZE(FrameUnit, 136);
DIGEST_SIZE(FrameBone, 36);
DIGEST_SIZE(FrameProjectile, 132);
DIGEST_SIZE(FrameEntity, 56);
DIGEST_SIZE(FrameGroundChange, 40);
DIGEST_SIZE(FramePropEvent, 168);
DIGEST_SIZE(FrameBeam, 36);
DIGEST_SIZE(FrameEffectEvent, 248);
DIGEST_SIZE(FrameHit, 160);
DIGEST_SIZE(FrameImpact, 128);
DIGEST_SIZE(FrameHealth, 20);
DIGEST_SIZE(FrameCombat, 80);
DIGEST_SIZE(moho::UnitView, 304);
DIGEST_SIZE(moho::WeaponView, 24);
DIGEST_SIZE(moho::BonePose, 32);
DIGEST_SIZE(moho::UnitPose, 32);
DIGEST_SIZE(moho::UnitHiddenBones, 32);
DIGEST_SIZE(moho::ProjectileView, 152);
DIGEST_SIZE(moho::BeamView, 64);
DIGEST_SIZE(moho::EntityView, 96);
DIGEST_SIZE(moho::VisionCasterView, 28);
DIGEST_SIZE(moho::ShakeEvent, 36);
DIGEST_SIZE(moho::ArmyView, 160);
DIGEST_SIZE(moho::EconomyTotals, 48);
DIGEST_SIZE(moho::CommandView, 64);
DIGEST_SIZE(moho::UnitStateView, 208);

const char* const kPictureNames[kPictureLists] = {
    "units", "urecon", "bones", "shells", "beams", "entities", "props", "propx", "effects", "ground", "names",
    "hits", "impacts", "health", "sight", "buildable",
    "pviews", "poses", "hidden", "sviews", "bviews", "eviews", "casters"};
const char* const kSessionNames[kSessionLists] = {
    "sounds", "shakes", "sync", "prints", "heights", "cviews", "crecon", "wants", "states", "stateids", "builds", "catsets",
    "restricted", "econ", "armies", "facts"};
const char* const kBytesNames[kBytesKinds] = {"Beat_", "FinishedBeat", "BeatCopy", "BeatCopy::State", "SoundAction", "BeatWants"};

// MOHO64UI_SCREEN_DIGEST_DETAIL=<tick> or <from>-<to>: the beats whose elements are written one by one (none: 1, 0).
// After it ":<list>,<list>": only those lists' elements (",<list>,<list>," here; empty: every list).
uint32_t g_detailFrom = 1, g_detailTo = 0;
char g_detailLists[256] = "";

bool Wanted() {
  const char* path = std::getenv("MOHO64UI_SCREEN_DIGEST");
  if (!path || !*path || (path[0] == '0' && !path[1])) return false;
  if (const char* detail = std::getenv("MOHO64UI_SCREEN_DIGEST_DETAIL"); detail && *detail) {
    char* end = nullptr;
    const unsigned long from = std::strtoul(detail, &end, 10);
    unsigned long to = from;
    const bool number = end != detail;
    if (number && *end == '-') to = std::strtoul(end + 1, &end, 10);
    if (number && to >= from) g_detailFrom = static_cast<uint32_t>(from), g_detailTo = static_cast<uint32_t>(to);
    if (number && *end == ':' && end[1]) std::snprintf(g_detailLists, sizeof g_detailLists, ",%s,", end + 1);
  }
  return true;
}

thread_local uint32_t tl_tick = 0;
thread_local bool tl_detail = false;

int64_t NowNs() {
  return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

// The file and what waits for it. Static storage, made at the first call and never destroyed (a beat's thread may still
// run while the program ends); AtExit writes what is left.
struct Digest {
  std::mutex mutex;
  FILE* file = nullptr;
  FILE* detail = nullptr;
  bool failed = false, ended = false;
  // a line begun with the picture's half and not ended: the interface's half of the same beat from the same thread ends
  // it. (The picture's half is in the file at once: should the program stop between the two calls, by a check that
  // found a difference or a crash, the beat it stopped in is the file's last line, cut after its picture's half.)
  bool open = false;
  uint32_t openTick = 0;
  std::thread::id openThread;
  unsigned long long lines = 0, pictures = 0, sessions = 0, inBlock = 0, details = 0;
  int64_t pictureNs = 0, sessionNs = 0;
  size_t bytes[kBytesKinds] = {0, 0, 0, 0, 0, 0};
  bool bytesSaid[2] = {false, false};
};
void AtExit();
Digest& D() {
  alignas(Digest) static unsigned char room[sizeof(Digest)];
  static Digest* const digest = [] {
    Digest* d = new (room) Digest;
    std::atexit(AtExit);
    return d;
  }();
  return *digest;
}

// (mutex held) The file, opened at the first line: a program that runs no beat makes none.
bool Open(Digest& d) {
  if (d.file) return true;
  if (d.failed || d.ended) return false;
  const char* path = std::getenv("MOHO64UI_SCREEN_DIGEST");
  d.file = path ? std::fopen(path, "wb") : nullptr;
  if (!d.file) {
    d.failed = true;
    LogLine(kLogWarning, "render: screen digest: cannot write %s: no digest", path ? path : "(no name)");
    return false;
  }
  std::fputs("# moho64ui screen digest 1\n", d.file);
  std::fputs("# t <tick> <the picture's half> | <the interface's half>   (a half that did not come with the beat: -)\n", d.file);
  std::fputs("# a list: name=count:hash   - not made in this beat   ~ made, but taken before it could be read\n", d.file);
  std::fputs("# picture: focus", d.file);
  for (const char* name : kPictureNames) std::fprintf(d.file, " %s", name);
  std::fputs("\n# interface: paused copied goneloops luakb", d.file);
  for (const char* name : kSessionNames) std::fprintf(d.file, " %s", name);
  std::fprintf(d.file,
               "\n# bytes FrameUnit=%zu FrameBone=%zu FrameProjectile=%zu FrameEntity=%zu FrameGroundChange=%zu FramePropEvent=%zu FrameBeam=%zu "
               "FrameEffectEvent=%zu FrameHit=%zu FrameImpact=%zu FrameHealth=%zu UnitView=%zu WeaponView=%zu BonePose=%zu ProjectileView=%zu "
               "BeamView=%zu EntityView=%zu VisionCasterView=%zu ShakeEvent=%zu ArmyView=%zu EconomyTotals=%zu CommandView=%zu UnitStateView=%zu\n",
               sizeof(FrameUnit), sizeof(FrameBone), sizeof(FrameProjectile), sizeof(FrameEntity), sizeof(FrameGroundChange), sizeof(FramePropEvent),
               sizeof(FrameBeam), sizeof(FrameEffectEvent), sizeof(FrameHit), sizeof(FrameImpact), sizeof(FrameHealth), sizeof(moho::UnitView),
               sizeof(moho::WeaponView), sizeof(moho::BonePose), sizeof(moho::ProjectileView), sizeof(moho::BeamView), sizeof(moho::EntityView),
               sizeof(moho::VisionCasterView), sizeof(moho::ShakeEvent), sizeof(moho::ArmyView), sizeof(moho::EconomyTotals), sizeof(moho::CommandView),
               sizeof(moho::UnitStateView));
  if (g_detailTo >= g_detailFrom) {
    char name[1024];
    std::snprintf(name, sizeof name, "%s.detail", path);
    d.detail = std::fopen(name, "wb");
    if (d.detail)
      std::fprintf(d.detail, "# moho64ui screen digest 1, the elements of beats %u to %u (lists: %s): d <tick> <list> <index> <id> <hash>\n", g_detailFrom,
                   g_detailTo, g_detailLists[0] ? g_detailLists : "all");
    else LogLine(kLogWarning, "render: screen digest: cannot write %s: no elements", name);
  }
  LogLine(kLogInfo, "render: screen digest: one line a beat in %s (MOHO64UI_SCREEN_DIGEST; a proof tool: the beats' thread hashes every list it hands to the screen)", path);
  return true;
}

// (mutex held) The sizes of the structs only the callers know, once for each half, when its first line is written.
void SayBytes(Digest& d, bool picture) {
  bool& said = d.bytesSaid[picture ? 0 : 1];
  if (said) return;
  said = true;
  std::fputs(picture ? "# bytes, picture:" : "# bytes, interface:", d.file);
  for (int i = picture ? 0 : 1; i < (picture ? 1 : kBytesKinds); ++i) {
    const size_t expected = ExpectedBytes(i);
    std::fprintf(d.file, " %s=%zu", kBytesNames[i], d.bytes[i]);
    if (expected && expected != d.bytes[i]) std::fprintf(d.file, "(written-for-%zu)", expected);
  }
  std::fputc('\n', d.file);
}

// (mutex held) A line whose picture's half got no interface's half is ended.
void EndOpenLine(Digest& d) {
  if (!d.open) return;
  d.open = false;
  std::fputs(" | -\n", d.file);
  ++d.lines;
}

void AtExit() {
  Digest& d = D();
  std::lock_guard<std::mutex> lock(d.mutex);
  if (d.file) {
    EndOpenLine(d);
    std::fprintf(d.file,
                 "# end: %llu lines, %llu picture halves, %llu interface halves, %llu element lines; the digest's own time on the calling thread, mean "
                 "(a clock beside other work, not a measurement): picture half %.1f us, interface half %.1f us; calls that came inside the "
                 "simulation's block scope: %llu\n",
                 d.lines, d.pictures, d.sessions, d.details, d.pictures ? static_cast<double>(d.pictureNs) / 1000.0 / static_cast<double>(d.pictures) : 0.0,
                 d.sessions ? static_cast<double>(d.sessionNs) / 1000.0 / static_cast<double>(d.sessions) : 0.0, d.inBlock);
    std::fclose(d.file);
    d.file = nullptr;
  }
  if (d.detail) std::fclose(d.detail), d.detail = nullptr;
  d.ended = true;
}

size_t Put(char* text, size_t at, size_t room, const char* name, const Value& v) {
  if (at >= room) return at;
  int n;
  if (v.state == Value::Hashed)
    n = std::snprintf(text + at, room - at, " %s=%llu:%016llx", name, static_cast<unsigned long long>(v.count), static_cast<unsigned long long>(v.hash));
  else n = std::snprintf(text + at, room - at, " %s=%s", name, v.state == Value::Unread ? "~" : "-");
  return n > 0 ? std::min(room, at + static_cast<size_t>(n)) : at;
}

void HashBone(Hasher* h, const FrameBone& b) {
  h->U(b.bone);
  h->Fs(b.position);
  h->Fs(b.orientation);
  h->B(b.hidden);
}

void HashBonePose(Hasher* h, const moho::BonePose& b) {
  h->I(b.bone);
  h->Fs(b.position);
  h->Fs(b.orientation);
}

void HashCommand(Hasher* h, const moho::CommandView& c) {
  h->U(c.id);
  h->I(c.type);
  h->B(c.hasPosition);
  h->Fs(c.position);
  h->U(c.entity);
  h->S(c.blueprint);
  h->I(c.count);
}

}  // namespace

const bool g_on = Wanted();

bool DetailNow() { return tl_detail; }

void Detail(const char* list, uint64_t index, uint64_t id, uint64_t hash) {
  if (g_detailLists[0]) {  // (only the lists that were named)
    char name[48];
    std::snprintf(name, sizeof name, ",%s,", list);
    if (!std::strstr(g_detailLists, name)) return;
  }
  Digest& d = D();
  std::lock_guard<std::mutex> lock(d.mutex);
  if (!Open(d) || !d.detail) return;
  std::fprintf(d.detail, "d %u %s %llu %llu %016llx\n", tl_tick, list, static_cast<unsigned long long>(index), static_cast<unsigned long long>(id),
               static_cast<unsigned long long>(hash));
  ++d.details;
}

Record::Record(uint32_t tick, bool picture)
    : tick_(tick), picture_(picture), wasInBlock_(moho::simheap::tl_on), wasDetail_(tl_detail), wasTick_(tl_tick), began_(NowNs()) {
  moho::simheap::tl_on = false;  // (as simheap::Scope(false), without its note of a simulation's thread)
  tl_tick = tick;
  tl_detail = g_detailFrom <= tick && tick <= g_detailTo;
  if (wasInBlock_) {
    Digest& d = D();
    std::lock_guard<std::mutex> lock(d.mutex);
    ++d.inBlock;
  }
}

Record::~Record() {
  tl_detail = wasDetail_;
  tl_tick = wasTick_;
  moho::simheap::tl_on = wasInBlock_;
}

size_t ExpectedBytes(int what) {
#if defined(_WIN64)
  static const size_t kBytes[kBytesKinds] = {128, 544, 312, 232, 72, 56};  // (as the static_asserts of beat_digest.h's two templates)
  return what >= 0 && what < kBytesKinds ? kBytes[what] : 0;
#else
  (void)what;
  return 0;
#endif
}

void NoteBytes(int what, size_t bytes) {
  if (what < 0 || what >= kBytesKinds) return;
  Digest& d = D();
  std::lock_guard<std::mutex> lock(d.mutex);
  d.bytes[what] = bytes;
}

void Write(const Record& record, const PictureLine& line) {
  char text[4096];
  size_t n = 0;
  {
    const int m = std::snprintf(text, sizeof text, "focus=%d", line.focus);
    n = m > 0 ? static_cast<size_t>(m) : 0;
  }
  for (int i = 0; i < kPictureLists; ++i) n = Put(text, n, sizeof text, kPictureNames[i], line.v[i]);
  Digest& d = D();
  std::lock_guard<std::mutex> lock(d.mutex);
  if (!Open(d)) return;
  EndOpenLine(d);  // (an earlier picture's beat that had no interface's half: the state at the start, a run ahead, another picture's)
  SayBytes(d, true);
  std::fprintf(d.file, "t %u %s", record.tick(), text);
  std::fflush(d.file);
  d.open = true;
  d.openTick = record.tick();
  d.openThread = std::this_thread::get_id();
  ++d.pictures;
  d.pictureNs += NowNs() - record.began();
}

void Write(const Record& record, const SessionLine& line) {
  char text[4096];
  size_t n = 0;
  {
    int m;
    if (line.goneLoops > 0)
      m = std::snprintf(text, sizeof text, "paused=%d copied=%d goneloops=%d:%u luakb=%.0f", line.paused ? 1 : 0, line.copied ? 1 : 0, line.goneLoops, line.firstGone, line.luaKB);
    else
      m = std::snprintf(text, sizeof text, "paused=%d copied=%d goneloops=%d luakb=%.0f", line.paused ? 1 : 0, line.copied ? 1 : 0, line.goneLoops, line.luaKB);
    n = m > 0 ? static_cast<size_t>(m) : 0;
  }
  for (int i = 0; i < kSessionLists; ++i) n = Put(text, n, sizeof text, kSessionNames[i], line.v[i]);
  Digest& d = D();
  std::lock_guard<std::mutex> lock(d.mutex);
  if (!Open(d)) return;
  if (d.open && d.openTick == record.tick() && d.openThread == std::this_thread::get_id()) {
    d.open = false;
    std::fprintf(d.file, " | %s\n", text);
  } else {
    EndOpenLine(d);
    std::fprintf(d.file, "t %u - | %s\n", record.tick(), text);
  }
  ++d.lines;
  SayBytes(d, false);
  std::fflush(d.file);  // (a line a beat: whatever ends the program, the beats run are in the file)
  if (d.detail) std::fflush(d.detail);
  ++d.sessions;
  d.sessionNs += NowNs() - record.began();
}

// ---- what the picture is handed (render/frame.h) ----

void Units(const std::vector<FrameUnit>& units, Value* lines, Value* recon) {
  List all("units"), known("urecon");
  for (const FrameUnit& u : units) {
    Hasher h;
    h.U(u.id);
    h.U(u.blueprint);
    h.Fs(u.position);
    h.Fs(u.orientation);
    h.F(u.health);
    h.F(u.maxHealth);
    h.F(u.fractionComplete);
    h.U(u.layer);
    h.B(u.dead);
    h.B(u.beingBuilt);
    h.F(u.workProgress);
    h.B(u.hasShield);
    h.F(u.shieldRatio);
    h.B(u.paused);
    h.U(u.toggleCaps);
    h.U(u.scriptBits);
    h.U(u.intelOn);
    h.F(u.stealthField);
    h.Fs(u.scrollPrev);
    h.Fs(u.scroll);
    h.Fs(u.treads);
    // (u.recon: what the focus army knows of it, a list of its own below, "urecon")
    h.U(u.mesh);
    h.U(u.firstBone);
    h.U(u.boneCount);
    h.U(u.nextFirstBone);
    h.U(u.nextBoneCount);
    all.Add(u.id, h);
    Hasher r;
    r.U(u.id);
    r.U(u.recon);
    known.Add(u.id, r);
  }
  *lines = all.Done();
  *recon = known.Done();
}

Value Bones(const std::vector<FrameBone>& bones) {
  List l("bones");
  for (const FrameBone& b : bones) {
    Hasher h;
    HashBone(&h, b);
    l.Add(b.bone, h);
  }
  return l.Done();
}

Value Shells(const std::vector<FrameProjectile>& shells) {
  List l("shells");
  for (const FrameProjectile& p : shells) {
    Hasher h;
    h.U(p.id);
    h.U(p.blueprint);
    h.U(p.army);
    h.Fs(p.position);
    h.Fs(p.orientation);
    h.Fs(p.velocity);
    h.Fs(p.previous);
    h.B(p.hasPrevious);
    if (p.way) {  // ([instep] worked out by FrameAt for the frame shown, none in a beat: hashed where there should be none)
      h.U(p.way);
      for (int k = 0; k < 3; ++k) h.F(p.wayFrom[k]), h.F(p.wayTo[k]);
    }
    h.B(p.seen);
    h.B(p.sized);
    h.B(p.stopped);
    h.Fs(p.size);
    h.Fs(p.growth);
    h.F(p.age);
    h.B(p.original);
    h.U(p.launcher);
    l.Add(p.id, h);
  }
  return l.Done();
}

Value Beams(const std::vector<FrameBeam>& beams) {
  List l("beams");
  for (const FrameBeam& b : beams) {
    Hasher h;
    h.U(b.id);
    h.U(b.army);
    h.Fs(b.start);
    h.Fs(b.end);
    h.B(b.seen);
    l.Add(b.id, h);
  }
  return l.Done();
}

Value Entities(const std::vector<FrameEntity>& entities) {
  List l("entities");
  for (const FrameEntity& f : entities) {
    Hasher h;
    h.U(f.id);
    h.U(f.mesh);
    h.U(f.army);
    h.Fs(f.position);
    h.Fs(f.orientation);
    h.Fs(f.scale);
    h.B(f.shield);
    h.B(f.seen);
    h.B(f.original);
    l.Add(f.id, h);
  }
  return l.Done();
}

// "props": the scenery's own changes (made, changed, gone: the simulation's PropEvents, each with who has seen it and the
// pose it was given). "propx": the two kinds that change no prop (more armies have seen a wreck; a pose given later).
// Each event carries its place in the whole list, so the order of the two kinds among each other is in the hashes too.
void PropEvents(const std::vector<FramePropEvent>& events, Value* props, Value* more) {
  List own("props"), other("propx");
  for (size_t i = 0; i < events.size(); ++i) {
    const FramePropEvent& f = events[i];
    Hasher h;
    h.U(i);
    h.U(static_cast<uint64_t>(f.kind));
    h.U(f.tick);
    h.U(f.id);
    h.I(f.mapIndex);
    h.S(f.blueprint);
    h.S(f.mesh);
    h.Fs(f.position);
    h.Fs(f.orientation);
    h.Fs(f.scale);
    h.U(f.seenBy);
    h.B(f.superseded);
    h.B(f.posed);
    h.B(f.poseOwnPlace);
    h.Fs(f.posePosition);
    h.Fs(f.poseOrientation);
    h.U(f.pose.size());
    for (const FrameBone& b : f.pose) HashBone(&h, b);
    (f.kind == FramePropEvent::Seen || f.kind == FramePropEvent::Pose ? other : own).Add(f.id, h);
  }
  *props = own.Done();
  *more = other.Done();
}

Value EffectEvents(const std::vector<FrameEffectEvent>& events) {
  List l("effects");
  for (const FrameEffectEvent& f : events) {
    Hasher h;
    h.U(static_cast<uint64_t>(f.kind));
    h.U(f.tick);
    h.U(f.id);
    h.S(f.name);
    h.S(f.blueprint);
    h.I(f.army);
    h.U(f.entity);
    h.U(f.entity2);
    h.I(f.bone);
    h.I(f.bone2);
    h.Fs(f.position);
    h.B(f.hasPosition2);
    h.Fs(f.position2);
    h.B(f.hasOrientation);
    h.Fs(f.orientation);
    h.B(f.seen);
    h.Numbers(f.numbers);
    h.S(f.text);
    h.S(f.text2);
    h.B(f.original);
    h.S(f.faction);
    h.B(f.replayed);
    l.Add(f.id, h);
  }
  return l.Done();
}

Value Ground(const std::vector<FrameGroundChange>& changes) {
  List l("ground");
  for (size_t i = 0; i < changes.size(); ++i) {
    const FrameGroundChange& g = changes[i];
    Hasher h;
    h.I(g.x0);
    h.I(g.z0);
    h.I(g.x1);
    h.I(g.z1);
    h.Numbers(g.heights);
    l.Add(i, h);
  }
  return l.Done();
}

// The names new in this beat, in the order they got their numbers, and how many names have a number now (the units',
// shells' and entities' lines name a blueprint or mesh by that number).
Value Names(const std::vector<std::string>& fresh, size_t known) {
  List l("names");
  Hasher count;
  count.U(known);
  l.Add(~0ull, count);
  for (size_t i = 0; i < fresh.size(); ++i) {
    Hasher h;
    h.S(fresh[i]);
    l.Add(i, h);
  }
  Value v = l.Done();
  v.count = fresh.size();
  return v;
}

// Hits, impacts, health changes: each only while the simulation keeps it (Sim::collectHits, collectImpacts,
// collectHealth: the three flags handed over with them); else "-".
void Combat(const FrameCombat& combat, bool hitsKept, bool impactsKept, bool healthKept, Value* hits, Value* impacts, Value* health) {
  if (hitsKept) {
    List l("hits");
    for (const FrameHit& f : combat.hits) {
      Hasher h;
      h.U(f.tick);
      h.U(f.target);
      h.I(f.targetKind);
      h.B(f.shield);
      h.U(f.shieldId);
      h.U(f.instigator);
      h.I(f.army);
      h.S(f.weapon);
      h.S(f.projectile);
      h.B(f.beam);
      h.S(f.damageType);
      h.F(f.amount);
      h.Fs(f.position);
      h.F(f.radius);
      h.Fs(f.direction);
      h.B(f.killing);
      h.F(f.overkill);
      h.B(f.seen);
      l.Add(f.target, h);
    }
    *hits = l.Done();
  }
  if (impactsKept) {
    List l("impacts");
    for (const FrameImpact& f : combat.impacts) {
      Hasher h;
      h.U(static_cast<uint64_t>(f.kind));
      h.U(f.tick);
      h.S(f.type);
      h.U(f.source);
      h.I(f.army);
      h.S(f.projectile);
      h.S(f.weapon);
      h.U(f.entity);
      h.Fs(f.position);
      h.Fs(f.direction);
      h.F(f.speed);
      h.B(f.seen);
      l.Add(f.source, h);
    }
    *impacts = l.Done();
  }
  if (healthKept) {
    List l("health");
    for (const FrameHealth& f : combat.health) {
      Hasher h;
      h.U(f.tick);
      h.U(f.entity);
      h.I(f.kind);
      h.F(f.fraction);
      h.F(f.before);
      l.Add(f.entity, h);
    }
    *health = l.Done();
  }
  // (FrameCombat's own hitsKept, impactsKept, healthKept are set by the drawing thread's TakeCombat from the three flags above)
}

// The vision circles of the focus army's side (x, z, radius each), whether the game has no fog for it, the army, the beat.
Value Circles(const std::vector<float>& circles, bool noFog, int focus, uint32_t tick) {
  Hasher h;
  h.B(noFog);
  h.I(focus);
  h.U(tick);
  h.Numbers(circles);
  Value v = One("sight", h);
  v.count = circles.size() / 3;
  return v;
}

// ---- the simulation's views (src/sim/sim_view.h) ----

// The units' views: the picture's (SimFrames::Scratch::views, "pviews") and the interface's (BeatCopy::views, "cviews")
// by the same function, so the two columns of one line are equal exactly when the two lists are.
Value Views(const char* name, const std::vector<moho::UnitView>& views) {
  List l(name);
  for (const moho::UnitView& v : views) {
    Hasher h;
    h.U(v.id);
    h.S(v.blueprint);
    h.I(v.army);
    h.Fs(v.position);
    h.Fs(v.orientation);
    h.F(v.health);
    h.F(v.maxHealth);
    h.F(v.fractionComplete);
    h.F(v.workProgress);
    h.B(v.dead);
    h.B(v.beingBuilt);
    h.B(v.selectable);
    h.B(v.paused);
    h.B(v.refreshUI);
    h.I(v.queueLength);
    h.I(v.headCommand);
    h.U(v.commandCaps);
    h.U(v.toggleCaps);
    h.U(v.scriptBits);
    h.I(v.layer);
    h.B(v.attached);
    h.I(v.attachedCount);
    h.U(v.parent);
    h.Numbers(v.attachedUnits);
    h.U(v.creator);
    h.S(v.mesh);
    h.S(v.customName);
    h.B(v.hasShield);
    h.F(v.shieldRatio);
    h.U(v.stealthOn);
    h.Fs(v.scrollPrev);
    h.Fs(v.scroll);
    h.Us(v.intel);
    h.I(v.categoryIndex);
    h.U(v.weapons.size());
    for (const moho::WeaponView& w : v.weapons) {
      h.I(w.layerCaps);
      h.F(w.minRadius);
      h.F(w.maxRadius);
      h.I(w.disallow);
      h.I(w.onlyAllow);
      h.B(w.enabled);
    }
    h.B(v.autoSurfaceMode);
    l.Add(v.id, h);
  }
  return l.Done();
}

Value Poses(const std::vector<moho::UnitPose>& poses) {
  List l("poses");
  for (const moho::UnitPose& p : poses) {
    Hasher h;
    h.U(p.id);
    h.U(p.bones.size());
    for (const moho::BonePose& b : p.bones) HashBonePose(&h, b);
    l.Add(p.id, h);
  }
  return l.Done();
}

Value Hidden(const std::vector<moho::UnitHiddenBones>& hidden) {
  List l("hidden");
  for (const moho::UnitHiddenBones& u : hidden) {
    Hasher h;
    h.U(u.id);
    h.Numbers(u.bones);
    l.Add(u.id, h);
  }
  return l.Done();
}

Value ShellViews(const std::vector<moho::ProjectileView>& shells) {
  List l("sviews");
  for (const moho::ProjectileView& v : shells) {
    Hasher h;
    h.U(v.id);
    h.S(v.blueprint);
    h.I(v.army);
    h.U(v.launcher);
    h.I(v.muzzleBone);
    h.Fs(v.position);
    h.Fs(v.orientation);
    h.Fs(v.velocity);
    h.Fs(v.previous);
    h.B(v.stepped);
    h.Fs(v.scale);
    h.F(v.drawScale);
    h.Fs(v.scaleVelocity);
    h.Fs(v.size);
    h.U(v.vizFocus);
    h.U(v.vizAllies);
    h.U(v.vizEnemies);
    h.U(v.vizNeutrals);
    h.B(v.stopped);
    l.Add(v.id, h);
  }
  return l.Done();
}

Value BeamViews(const std::vector<moho::BeamView>& beams) {
  List l("bviews");
  for (const moho::BeamView& v : beams) {
    Hasher h;
    h.U(v.id);
    h.S(v.blueprint);
    h.I(v.army);
    h.U(v.unit);
    h.Fs(v.start);
    h.Fs(v.end);
    l.Add(v.id, h);
  }
  return l.Done();
}

Value EntityViews(const std::vector<moho::EntityView>& entities) {
  List l("eviews");
  for (const moho::EntityView& v : entities) {
    Hasher h;
    h.U(v.id);
    h.B(v.shield);
    h.S(v.mesh);
    h.I(v.army);
    h.Fs(v.position);
    h.Fs(v.orientation);
    h.Fs(v.scale);
    h.F(v.drawScale);
    h.U(v.parent);
    h.I(v.parentBone);
    h.U(v.vizFocus);
    h.U(v.vizAllies);
    h.U(v.vizEnemies);
    h.U(v.vizNeutrals);
    l.Add(v.id, h);
  }
  return l.Done();
}

Value Casters(const std::vector<moho::VisionCasterView>& casters) {
  List l("casters");
  for (const moho::VisionCasterView& c : casters) {
    Hasher h;
    h.U(c.id);
    h.I(c.army);
    h.Fs(c.position);
    h.F(c.radius);
    h.B(c.enabled);
    l.Add(c.id, h);
  }
  return l.Done();
}

// ---- what the interface is handed (GameSession::FinishedBeat, ui/user/beat_copy.h) ----

Value Shakes(const std::vector<moho::ShakeEvent>& shakes) {
  List l("shakes");
  for (const moho::ShakeEvent& e : shakes) {
    Hasher h;
    h.U(e.entity);
    h.I(e.army);
    h.Fs(e.position);
    h.F(e.radius);
    h.F(e.maxShakeEpicenter);
    h.F(e.minShakeAtRadius);
    h.F(e.interval);
    l.Add(e.entity, h);
  }
  return l.Done();
}

Value Texts(const char* name, const std::vector<std::string>& texts) {
  List l(name);
  for (size_t i = 0; i < texts.size(); ++i) {
    Hasher h;
    h.S(texts[i]);
    l.Add(i, h);
  }
  return l.Done();
}

Value Armies(const std::vector<moho::ArmyView>& armies) {
  List l("armies");
  for (const moho::ArmyView& a : armies) {
    Hasher h;
    h.I(a.index);
    h.S(a.name);
    h.S(a.nickname);
    h.I(a.faction);
    h.B(a.human);
    h.Numbers(a.sources);
    h.B(a.civilian);
    h.B(a.outOfGame);
    h.B(a.showScore);
    h.I(a.armyColor);
    h.I(a.playerColor);
    h.Is(a.rgb);
    h.Numbers(a.alliance);
    h.Fs(a.start);
    h.I(a.noRushTicks);
    h.F(a.noRushRadius);
    h.Fs(a.noRushOffset);
    l.Add(static_cast<uint64_t>(a.index), h);
  }
  return l.Done();
}

void HashUnitState(Hasher* h, const moho::UnitStateView& s) {
  h->U(s.id);
  h->U(s.queue.size());
  for (const moho::CommandView& c : s.queue) HashCommand(h, c);
  h->B(s.hasFactoryQueue);
  h->U(s.factoryQueue.size());
  for (const moho::CommandView& c : s.factoryQueue) HashCommand(h, c);
  h->U(s.focus);
  h->U(s.guarded);
  h->U(s.creator);
  h->I(s.fireState);
  h->U(s.scriptBits);
  h->B(s.paused);
  h->B(s.repeatQueue);
  h->B(s.autoMode);
  h->B(s.autoSurfaceMode);
  h->B(s.overchargePaused);
  h->B(s.stunned);
  h->U(s.commandCaps);
  h->U(s.toggleCaps);
  h->F(s.shieldRatio);
  h->F(s.fuelRatio);
  h->F(s.regenRate);  // [regenshown]
  h->I(s.tacticalSiloCount);
  h->I(s.nukeSiloCount);
  h->I(s.tacticalSiloBuildCount);
  h->I(s.nukeSiloBuildCount);
  h->I(s.tacticalSiloMaxStorage);
  h->I(s.nukeSiloMaxStorage);
  h->I(s.kills);
  h->U(s.stats.size());
  for (const std::pair<std::string, float>& stat : s.stats) {
    h->S(stat.first);
    h->F(stat.second);
  }
  h->B(s.capturable);
  h->B(s.reclaimable);
  h->Fs(s.productionPerSecond);
  h->Fs(s.consumptionPerSecond);
  h->Fs(s.produced);
  h->Fs(s.consumed);
  h->F(s.buildRate);
}

void HashEconomy(Hasher* h, const moho::EconomyTotals& e) {
  h->Fs(e.income);
  h->Fs(e.lastUseRequested);
  h->Fs(e.lastUseActual);
  h->Fs(e.stored);
  h->Fs(e.maxStorage);
  h->Fs(e.reclaimed);
}

}  // namespace render::beat_digest
