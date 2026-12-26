// [par2 S0] The digest of everything a beat hands to the screen (step 9, job 2, 2026-12-25). A PROOF TOOL: no fingerprint
// of the simulation sees what leaves it for the picture and for the interface, so a change of the code that makes those
// lists (work moved onto the pool, a list kept from beat to beat, a view read once and not twice) had nothing to be
// compared with. With MOHO64UI_SCREEN_DIGEST=<file> set when the program starts, every beat writes one line to <file>:
// its tick and one hash for each list, so that two runs can be compared beat by beat and a difference names its list
// (tools/digest_cmp.py). Without the switch the two calls below test one bool and return.
//
// The two calls (each one line in its file):
//   Picture(...)  in SimFrames::Beat (render/sim_frames.cpp), just before the hand-over under the frames' lock: what the
//                 picture is given of the beat, and the simulation's views it was made from.
//   Session(...)  at the end of GameSession::RunOneBeat (ui/app/game_session.cpp): what the interface is given of the beat
//                 (the record FinishedBeat with its BeatCopy), and what the interface had asked that copy for.
// Both run on the thread that ran the beat. Both only READ the lists they are handed: no function of the simulation is
// called, no Lua, nothing is written but this file's own state, and while a call lasts the thread's allocations are kept
// out of the simulation's memory block (Record). The picture's half takes the frames' lock once, for the sight circles.
//
// The settings:
//   (not set, empty or "0")                     off: nothing is hashed, no file is made
//   MOHO64UI_SCREEN_DIGEST=<file>               one line a beat in <file>
//   ... and MOHO64UI_SCREEN_DIGEST_DETAIL=<tick> or <tick>-<tick>, and after it ":<list>,<list>" for those lists only
//                                               for those beats also one line for every ELEMENT of every list in
//                                               <file>.detail (list, index, id, hash): digest_cmp.py then names the first
//                                               element that differs, and compares the states unit by unit (--by-unit)
//
// A line: "t <tick> <picture's half> | <interface's half>". A half that did not come with that beat is "-" (a picture's
// beat without a beat run: the state at the start, a fast-forward, a network game, MOHO64UI_NO_BEAT_RUN=1; a beat without
// a picture). The picture's half is written when it is made: a program that stops inside a beat leaves that beat as the
// file's last line, cut after its picture's half.
// A list: name=count:hash; "-": not made in this beat (the simulation does not keep it, no focus army, nothing new);
// "~": made, but taken by the drawing thread before it could be read here (the sight circles only).
//
// A FIELD LEFT OUT IS A FIELD NOT PROVEN. Every struct hashed here has its size checked when this is compiled for
// Windows (beat_digest.cpp, and the two templates below): a field added to one of them stops the build until it is
// hashed and the size is set anew. What is NOT in the digest is listed at the end of beat_digest.cpp.
#pragma once
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <string>
#include <utility>
#include <vector>

#include "frame.h"
#include "sim/sim_view.h"

namespace render::beat_digest {

// MOHO64UI_SCREEN_DIGEST names a file: read once, before main.
extern const bool g_on;

// 64 bits, a word at a time (MurmurHash64A's step). Floats by their bits: -0 is not 0, and a NaN is its own bits.
class Hasher {
 public:
  void U(uint64_t v) {
    v *= kM, v ^= v >> 47, v *= kM;
    h_ ^= v, h_ *= kM;
  }
  void I(int64_t v) { U(static_cast<uint64_t>(v)); }
  void B(bool v) { U(v ? 1u : 0u); }
  void F(float v) {
    uint32_t b;
    std::memcpy(&b, &v, sizeof b);
    U(b);
  }
  void D(double v) {
    uint64_t b;
    std::memcpy(&b, &v, sizeof b);
    U(b);
  }
  template <size_t N>
  void Fs(const float (&v)[N]) {  // (two floats a word)
    size_t i = 0;
    for (; i + 2 <= N; i += 2) {
      uint64_t w;
      std::memcpy(&w, &v[i], sizeof w);
      U(w);
    }
    if (i < N) F(v[i]);
  }
  template <size_t N>
  void Us(const uint32_t (&v)[N]) {
    for (size_t i = 0; i < N; ++i) U(v[i]);
  }
  template <size_t N>
  void Is(const int (&v)[N]) {
    for (size_t i = 0; i < N; ++i) I(v[i]);
  }
  // Plain memory without padding (a string's bytes, an array of numbers): its length, then eight bytes a word.
  void Bytes(const void* p, size_t n) {
    U(n);
    const unsigned char* b = static_cast<const unsigned char*>(p);
    size_t i = 0;
    for (; i + 8 <= n; i += 8) {
      uint64_t w;
      std::memcpy(&w, b + i, sizeof w);
      U(w);
    }
    if (i < n) {
      uint64_t w = 0;
      std::memcpy(&w, b + i, n - i);
      U(w);
    }
  }
  void S(const std::string& s) { Bytes(s.data(), s.size()); }
  void Ss(const std::vector<std::string>& list) {
    U(list.size());
    for (const std::string& s : list) S(s);
  }
  template <class T>
  void Numbers(const std::vector<T>& list) { Bytes(list.data(), list.size() * sizeof(T)); }  // (T: a number type)
  uint64_t Done() const {
    uint64_t h = h_;
    h ^= h >> 47, h *= kM, h ^= h >> 47;
    return h;
  }

 private:
  static constexpr uint64_t kM = 0xc6a4a7935bd1e995ull;
  uint64_t h_ = 0x8445d61a4e774912ull;
};

struct Value {
  enum State : uint8_t { None, Hashed, Unread } state = None;
  uint64_t count = 0, hash = 0;
};

// (the call under way on this thread: whether its beat's elements are wanted one by one, and where one goes)
bool DetailNow();
void Detail(const char* list, uint64_t index, uint64_t id, uint64_t hash);

// One list: its elements' hashes in order, and their count.
class List {
 public:
  explicit List(const char* name) : name_(name), detail_(DetailNow()) {}
  void Add(uint64_t id, const Hasher& element) {
    const uint64_t e = element.Done();
    all_.U(e);
    if (detail_) Detail(name_, count_, id, e);
    ++count_;
  }
  Value Done() const {
    Hasher h = all_;
    h.U(count_);
    return {Value::Hashed, count_, h.Done()};
  }

 private:
  const char* name_;
  bool detail_;
  uint64_t count_ = 0;
  Hasher all_;
};

// One value that is no list (count 1).
inline Value One(const char* name, const Hasher& h) {
  List l(name);
  l.Add(0, h);
  return l.Done();
}

// The columns of a line, in the order they are written (their names: beat_digest.cpp, kPictureNames / kSessionNames).
enum PictureList {
  // what the picture is handed (SimFrames::Beat's hand-over, and the two things it hands over earlier in the call)
  kUnits, kUnitsRecon, kBones, kShells, kBeams, kEntities, kProps, kPropsMore, kEffects, kGround, kNames,
  kHits, kImpacts, kHealth, kSight, kBuildable,
  // the simulation's views those were made from, as the simulation gave them in this beat
  kViews, kPoses, kHidden, kShellViews, kBeamViews, kEntityViews, kCasters,
  kPictureLists
};
enum SessionList {
  kSounds, kShakes, kSync, kPrints, kHeights, kCopyViews, kCopyRecon, kWants, kStates, kStateIds, kBuilds, kCategorySets,
  kRestricted, kEconomy, kArmies, kFacts,
  kSessionLists
};
struct PictureLine {
  int focus = 0;
  Value v[kPictureLists];
};
struct SessionLine {
  bool paused = false, copied = false;
  int goneLoops = -1;
  uint32_t firstGone = 0;
  double luaKB = 0;
  Value v[kSessionLists];
};

// One call's work on this thread: its clock, and the thread's allocations kept out of the simulation's memory block.
class Record {
 public:
  Record(uint32_t tick, bool picture);
  ~Record();
  Record(const Record&) = delete;
  Record& operator=(const Record&) = delete;
  uint32_t tick() const { return tick_; }
  bool picture() const { return picture_; }
  int64_t began() const { return began_; }

 private:
  uint32_t tick_;
  bool picture_, wasInBlock_, wasDetail_;
  uint32_t wasTick_;
  int64_t began_;
};
void Write(const Record& record, const PictureLine& line);
void Write(const Record& record, const SessionLine& line);

// The lists whose elements this file's code knows (beat_digest.cpp: every field of each, in the struct's own order).
void Units(const std::vector<FrameUnit>& units, Value* lines, Value* recon);
Value Bones(const std::vector<FrameBone>& bones);
Value Shells(const std::vector<FrameProjectile>& shells);
Value Beams(const std::vector<FrameBeam>& beams);
Value Entities(const std::vector<FrameEntity>& entities);
void PropEvents(const std::vector<FramePropEvent>& events, Value* props, Value* more);
Value EffectEvents(const std::vector<FrameEffectEvent>& events);
Value Ground(const std::vector<FrameGroundChange>& changes);
Value Names(const std::vector<std::string>& fresh, size_t known);
void Combat(const FrameCombat& combat, bool hitsKept, bool impactsKept, bool healthKept, Value* hits, Value* impacts, Value* health);
Value Circles(const std::vector<float>& circles, bool noFog, int focus, uint32_t tick);
Value Views(const char* name, const std::vector<moho::UnitView>& views);
Value Poses(const std::vector<moho::UnitPose>& poses);
Value Hidden(const std::vector<moho::UnitHiddenBones>& hidden);
Value ShellViews(const std::vector<moho::ProjectileView>& shells);
Value BeamViews(const std::vector<moho::BeamView>& beams);
Value EntityViews(const std::vector<moho::EntityView>& entities);
Value Casters(const std::vector<moho::VisionCasterView>& casters);
Value Shakes(const std::vector<moho::ShakeEvent>& shakes);
Value Texts(const char* name, const std::vector<std::string>& texts);
Value Armies(const std::vector<moho::ArmyView>& armies);
void HashUnitState(Hasher* h, const moho::UnitStateView& state);
void HashEconomy(Hasher* h, const moho::EconomyTotals& economy);
// (the sizes the two templates below were written for, on Windows; 0 elsewhere: not checked)
constexpr int kBytesKinds = 6;
size_t ExpectedBytes(int what);  // 0 the kept beat (SimFrames::Beat_), 1 FinishedBeat, 2 BeatCopy, 3 BeatCopy::State, 4 SoundAction, 5 BeatWants
void NoteBytes(int what, size_t bytes);

// SimFrames::Beat, just before its hand-over. `beat`: the beat it keeps (SimFrames::Beat_). `e`: its scratch (the
// simulation's views of this beat). The other lists: what it adds to the lists the drawing thread takes. The frames'
// lock and the sight's members: the circles were handed over earlier in the call and may be gone by now.
template <class SimT, class BeatT, class ScratchT>
inline void Picture(const SimT& sim, int focus, const BeatT& beat, const ScratchT& e, const std::vector<std::string>& fresh,
                    const std::vector<FrameEffectEvent>& effects, const FrameCombat& combat, const std::vector<FramePropEvent>& props,
                    const std::vector<FrameGroundChange>& ground, std::mutex& framesLock, const std::vector<float>& sightCircles,
                    const bool& sightJobNew, const uint32_t& sightTick, const bool& sightNoFog, const int& sightFocus, const int& sightCells,
                    const float& sightWidth, const float& sightHeight, const std::atomic<bool>& watchBuildable) {
  if (!g_on) return;
#if defined(_WIN64) && !defined(MOHO64_DIGEST_NO_SIZE_CHECK)
  // the kept beat: tick, units, bones, projectiles, beams, entities. A list added to it must be hashed below.
  static_assert(sizeof(BeatT) == 128, "beat_digest: SimFrames::Beat_ changed: hash the new list in Picture (a field left out is a field not proven), then set its size here");
#endif
  const Record record(beat.tick, true);
  NoteBytes(0, sizeof(BeatT));
  PictureLine p;
  p.focus = focus;
  Units(beat.units, &p.v[kUnits], &p.v[kUnitsRecon]);
  p.v[kBones] = Bones(beat.bones);
  p.v[kShells] = Shells(beat.projectiles);
  p.v[kBeams] = Beams(beat.beams);
  p.v[kEntities] = Entities(beat.entities);
  PropEvents(props, &p.v[kProps], &p.v[kPropsMore]);
  p.v[kEffects] = EffectEvents(effects);
  p.v[kGround] = Ground(ground);
  p.v[kNames] = Names(fresh, e.nameIndex.size());
  Combat(combat, sim.collectHits, sim.collectImpacts, sim.collectHealth, &p.v[kHits], &p.v[kImpacts], &p.v[kHealth]);
  {
    // The sight circles (SimFrames::Beat's "sight circles" part) went under the lock earlier in this call; the drawing
    // thread's TakeSight swaps them away whenever a frame begins. Still there: hashed. Gone: "~". The script entities
    // that cast vision (the circles' second source beside the units' views) are the scratch's, and hashed in any case.
    bool made = false, there = false;
    {
      std::lock_guard<std::mutex> lock(framesLock);
      made = focus > 0 && sightCells > 0 && sightWidth > 0 && sightHeight > 0;  // (the test before the circles are listed)
      there = made && sightJobNew && sightTick == beat.tick;
      if (there) p.v[kSight] = Circles(sightCircles, sightNoFog, sightFocus, sightTick);
    }
    if (made && !there) p.v[kSight].state = Value::Unread;
    if (made) p.v[kCasters] = Casters(e.casters);
  }
  if (watchBuildable.load() || !e.named.empty()) {
    // What the armies may build (AskBuildable: handed over at the start of the call, as it is found): all that was
    // named up to this beat, so a beat that names another kind, or the same kinds in another beat, differs from here on.
    // The set without its order (a hash table's), the kinds that build in the order found.
    Hasher h;
    uint64_t sum = 0;
    for (const std::string& name : e.named) {
      Hasher one;
      one.S(name);
      sum += one.Done();
    }
    h.U(e.named.size()), h.U(sum);
    h.Ss(e.builders);
    h.U(e.asked.size()), h.U(e.askedFinished.size()), h.U(e.nextBuilder);
    p.v[kBuildable] = One("buildable", h);
    p.v[kBuildable].count = e.named.size();
  }
  p.v[kViews] = Views("pviews", e.views);
  p.v[kPoses] = Poses(e.poses);
  p.v[kHidden] = Hidden(e.hidden);
  p.v[kShellViews] = ShellViews(e.projectiles);
  p.v[kBeamViews] = BeamViews(e.beams);
  p.v[kEntityViews] = EntityViews(e.entities);
  Write(record, p);
}

// The end of GameSession::RunOneBeat. `f`: the beat's record for the interface's thread (GameSession::FinishedBeat).
// Its times (beatMs, simSeconds, pictureSeconds, copySeconds, seconds) are a clock's and are not hashed.
// `wanted`: what the interface had asked this beat's copy for (BeatWants, as the beat took it when it began). It is not
// handed to the screen; it is in the line ("wants") because four lists follow it: "stateids", "states", "builds" and
// "catsets". Two runs of one program can ask a beat apart (the interface's thread and the beats' thread are not in
// step). WHICH units are copied then differs from that beat ON, not only in it: the round of the others goes on from
// where every earlier beat's asking left it (beat_copy.cpp, TakeBeatCopy). What is the same in every run is each
// unit's state in a beat that copied it: digest_cmp.py --by-unit compares those unit by unit, from the element files.
template <class FinishedT, class WantsT>
inline void Session(const FinishedT& f, const WantsT& wanted) {
  if (!g_on) return;
#if defined(_WIN64) && !defined(MOHO64_DIGEST_NO_SIZE_CHECK)
  // (`net`, a network game's beat number, pulse and state digest, is not hashed here: it is the lockstep's, never the
  // screen's, zero in every local game and replay, and the players' programs compare it with each other)
  static_assert(sizeof(FinishedT) == 624, "beat_digest: GameSession::FinishedBeat changed: hash the new field in Session (a field left out is a field not proven), then set its size here");
  static_assert(sizeof(f.copy) == 312, "beat_digest: BeatCopy changed: hash the new field in Session, then set its size here");
  static_assert(sizeof(f.copy.states[0]) == 232, "beat_digest: BeatCopy::State changed: hash the new field in Session, then set its size here");
  static_assert(sizeof(f.sounds[0]) == 72, "beat_digest: SoundAction changed: hash the new field in Session, then set its size here");
  static_assert(sizeof(f.copy.deposits[0]) == 20, "beat_digest: ResourceDeposit changed: hash the new field in Session, then set its size here");
  static_assert(sizeof(WantsT) == 56, "beat_digest: BeatWants changed: hash the new field in Session, then set its size here");
#endif
  const Record record(f.tick, false);
  NoteBytes(1, sizeof(FinishedT)), NoteBytes(2, sizeof(f.copy)), NoteBytes(3, sizeof(f.copy.states[0])), NoteBytes(4, sizeof(f.sounds[0])), NoteBytes(5, sizeof(WantsT));
  SessionLine s;
  s.paused = f.paused;
  s.copied = f.copied;
  s.luaKB = f.simLuaKB;
  // the sounds (decided on this thread, done by the interface's): only where a sound system is there
  if (f.soundsDecided) {
    List l("sounds");
    for (const auto& a : f.sounds) {
      Hasher h;
      h.U(static_cast<uint64_t>(a.kind));
      h.U(a.entity);
      h.S(a.bank);
      h.S(a.cue);
      h.Fs(a.position);
      l.Add(a.entity, h);
    }
    s.v[kSounds] = l.Done();
    s.goneLoops = f.goneLoops;  // (-1: not looked in this beat; firstGone: only with a count above 0)
    s.firstGone = f.goneLoops > 0 ? f.firstGone : 0;
  }
  s.v[kShakes] = Shakes(f.shakes);
  s.v[kSync] = Texts("sync", f.syncs);
  s.v[kPrints] = Texts("prints", f.prints);
  if (f.heightsNew) {  // (the height map whole, in a beat that changed it; else the record's old one, which nobody reads)
    Hasher h;
    h.I(f.heightsW), h.I(f.heightsH), h.F(f.heightsScale), h.U(f.heightsChanges);
    h.Numbers(f.heights);
    s.v[kHeights] = One("heights", h);
    s.v[kHeights].count = f.heights.size();
  }
  const auto& c = f.copy;
  if (f.copied) {  // (TakeBeatCopy; without it only the session's facts are new, the rest is an older beat's)
    s.v[kCopyViews] = Views("cviews", c.views);
    {
      List l("crecon");
      for (size_t i = 0; i < c.recon.size(); ++i) {
        Hasher h;
        h.U(c.recon[i]);
        l.Add(i < c.views.size() ? c.views[i].id : ~0ull, h);
      }
      s.v[kCopyRecon] = l.Done();
    }
    {
      // What the interface asked for: the units whose states it wants, which blueprints it knows to build something
      // (a map by name: the same order in every run), and how many category sets it has already.
      Hasher h;
      h.Numbers(wanted.states);
      h.U(wanted.builders.size());
      for (const auto& known : wanted.builders) {
        h.S(known.first);
        h.B(known.second);
      }
      h.U(wanted.categorySets);
      s.v[kWants] = One("wants", h);
      s.v[kWants].count = wanted.states.size();
    }
    {
      // The states: those the interface asked for, the units new in this beat, a round of 300 others. Only the first
      // stateCount are this beat's. Three lists, each with one cause. "stateids": WHICH units (the asking, and where the
      // round stands). "states": each one's state (the same in every run that copied the unit in this beat). "builds":
      // whether the interface knows the unit's kind to build something (its asking: BeatWants::builders) and, where it
      // does, what the unit may not build (`restricted` is this beat's only where `builds`: beat_copy.cpp).
      List states("states"), ids("stateids"), builds("builds");
      for (size_t i = 0; i < c.stateCount && i < c.states.size(); ++i) {
        const auto& st = c.states[i];
        Hasher h;
        h.U(st.id);
        HashUnitState(&h, st.state);
        states.Add(st.id, h);
        Hasher id;
        id.U(st.id);
        ids.Add(st.id, id);
        Hasher b;
        b.U(st.id);
        b.B(st.builds);
        if (st.builds) b.Ss(st.restricted);
        builds.Add(st.id, b);
      }
      s.v[kStates] = states.Done();
      s.v[kStateIds] = ids.Done();
      s.v[kBuilds] = builds.Done();
    }
    {
      List l("catsets");
      Hasher from;
      from.U(c.categoryFrom);
      l.Add(~0ull, from);
      for (size_t i = 0; i < c.categorySets.size(); ++i) {
        Hasher h;
        h.Numbers(c.categorySets[i]);
        l.Add(c.categoryFrom + i, h);
      }
      s.v[kCategorySets] = l.Done();
    }
    s.v[kRestricted] = Texts("restricted", c.armyRestricted);
  }
  {
    Hasher h;
    HashEconomy(&h, c.economy);
    s.v[kEconomy] = One("econ", h);
  }
  s.v[kArmies] = Armies(c.armies);
  {
    List l("facts");
    Hasher h;
    if (f.copied) h.B(c.taken);  // (false as it leaves this thread; the interface's own mark afterwards)
    h.U(c.tick);
    h.I(c.focusArmy), h.I(c.pauseOwner);
    h.B(c.isReplay), h.B(c.endGame), h.B(c.hasMap), h.B(c.hasWater);
    h.F(c.waterElevation);
    l.Add(0, h);
    Hasher sources;
    sources.Ss(c.commandSources);
    l.Add(1, sources);
    for (size_t i = 0; i < c.armySources.size(); ++i) {
      Hasher a;
      a.U(c.armySources[i].size());
      for (int source : c.armySources[i]) a.I(source);
      l.Add(100 + i, a);
    }
    for (size_t i = 0; i < c.deposits.size(); ++i) {
      const auto& d = c.deposits[i];
      Hasher a;
      a.I(d.x0), a.I(d.z0), a.I(d.x1), a.I(d.z1), a.I(d.type);
      l.Add(10000 + i, a);
    }
    s.v[kFacts] = l.Done();
  }
  Write(record, s);
}

}  // namespace render::beat_digest
