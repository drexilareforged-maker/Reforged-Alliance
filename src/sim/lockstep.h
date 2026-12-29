// A network game's beats (BeatExchange v1, the sim side): every client runs the same beats with the same orders.
// The host program (moho64ui, or headless moho64 in the two-process tests) owns one Lockstep per game and calls it
// in place of applying its own orders directly:
//
//   each turn of the game loop:
//     lockstep.Queue(writer.Take());               // this client's new orders (any number of calls per beat)
//     std::string merged;
//     if (!lockstep.Ready(&merged)) wait;          // a peer's batch is missing: the beat waits (disconnect dialog)
//     Record(merged); ApplyCommands(sim, merged);  // every client's orders, in client order
//     run the beat; Record(Advance);
//     lockstep.AfterBeat(beat, fingerprintDigest); // the checksum every 50 beats, the peers' compared
//
// [net1] (2026-12-24) Ready may release several beats before the first of them has run (the interface grants them
// to the beats' thread ahead, ui/app/game_session.cpp), so AfterBeat is told which beat it is for: once for every
// released beat, in the beats' order.
//
// The original: CClientManagerImpl::UpdateStates 0x53f010 runs, for each beat, every client's UpdateState 0x53c550
// in client order and applies the merged messages before the beat (engine-ref command_stream.md 1.1); a client's
// orders written while beat b runs are carried out `inputDelay` beats later on every client, so each client sends
// beats 1..inputDelay empty at the start. Every 50 beats each client sends its checksum (VerifyChecksum) and a
// difference shows the desync dialog. We are not network-compatible with the original or FAF (docs: the ship
// model), so the checksum is our own state digest; the merge, the delay and the order rules follow the original.
//
// v1, 2026-10-30. The transport (ui/net/beat_exchange_net.h) is the ui's; this file and lockstep.cpp are the
// engine's. Not thread-safe: the game loop's thread calls everything (since net1 two guards say so in the log when
// a caller breaks that, or AfterBeat's order: wrongThread(), afterMisses()).
#pragma once
#include <atomic>
#include <cstdint>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "sim/beat_exchange.h"

namespace moho {

class Sim;

struct LockstepClient {
  uint8_t client = 0;          // index in the session, the merge order: CLobby::AssignClientIndex 0x7c4e80 numbers the human armies' owners in army order, then the observers (the host is 0 only when it holds the first human army)
  std::vector<int> sources;    // the command sources (SessionDescription header sources) this client may speak for
};

struct LockstepDesync {
  uint32_t beat = 0;
  uint8_t client = 0;          // the peer whose checksum differs from ours
};

class Lockstep {
 public:
  // exchange: the transport (not owned; outlives this). local: this client's index. clients: every client of the
  // session, the local one included. inputDelay: beats between writing an order and carrying it out.
  Lockstep(BeatExchange* exchange, uint8_t local, std::vector<LockstepClient> clients, uint32_t inputDelay);

  // Sends beats 1..inputDelay empty (once, before the first beat).
  void Start();

  // This client's orders since the last call (a CommandWriter::Take(): led by SetCommandSource), kept until the next
  // send. May be empty.
  void Queue(const std::string& orders);

  // The next beat's orders. On the first call for a beat, this client's queued orders are sent for beat
  // (next + inputDelay). True when every live client's batch for the next beat is in: *merged = their messages in
  // client order, each batch checked against its client's sources (UpdateState 0x53c550: each client's part led by
  // a SetCommandSource of its current source, which it keeps from beat to beat; a SetCommandSource naming a source
  // not its own is dropped and leaves it with none, so its following messages are dropped too until it names one of
  // its own; every dropped message is counted in rejected()); the beat may then run. A client that the exchange
  // leaves out (ejected) has its sources terminated at its place in the order, once. On true, nextBeat() moves on.
  // False: wait and call again (more Queue calls in between are fine).
  bool Ready(std::string* merged);

  // After a beat Ready() released has run (paused beats too). beat: its number (nextBeat() as it was before the
  // Ready that released it). digest: this client's state digest of that beat (16 bytes: LockstepDigest below); used
  // on beats that are a multiple of kLockstepChecksumPeriod (empty otherwise is fine).
  // [net1] Once for every released beat, in the beats' order; more beats may be released meanwhile (the old form
  // took the beat from nextBeat() - 1, which is another beat once Ready has run ahead). The order guard: the first
  // call after Start or StartAt sets the beat expected next; a call for another beat is a miss (an error line, the
  // first kGuardLines of them, and afterMisses()). A beat left out is over: the call's own beat is handled and the
  // count goes on from it. A beat handled before, and a beat Ready has not released, are not handled again or at
  // all: no checksum is sent, none compared.
  void AfterBeat(uint32_t beat, const std::string& digest);

  // [supcom-fork] Rejoining a battle under way (ours, 2026-12-02). A client that was left out asks the others to let it
  // back in (the transport's rejoin request); each of them puts a mark in its own next batch (RejoinMark), each time it
  // is asked. [backin] (2026-12-28) Only when EVERY client in the game has marked it for the same ask within
  // kMarkBeats beats, the beat b of the last mark sets its way back (until then the first mark did, and a client that
  // had no link to the one coming back was made to wait for it for good, and everybody with it): from beat
  // b + RejoinLead() it is in the game again (the transport told to wait for its batches from then:
  // BeatExchange::Readmit), and at its place in that beat's order its command sources are given back (a
  // ReforgedRestoreSource for each, before its batch). That goes into the merged stream as one mark at the beat's end,
  // {client, u32 b, u32 ask}, so the rejoining client, catching up from the game's replay, finds the beat it comes in at,
  // and knows it from the mark of an earlier return by its ask. A client that never comes (ejected again) stays out;
  // nothing is given back. One comes back at a time: while one's way back is set no other's is, and at its beat the
  // marks so far are void on every client (the one coming back has not seen them), so that the next one is let in only
  // with the mark of the one just back, that is, linked to it too.
  static std::string RejoinMark(uint8_t client, uint32_t ask);
  static constexpr uint32_t kMarkBeats = 100;
  uint32_t RejoinLead() const { return 3 * delay_ + 30; }
  // The rejoining client's own lockstep, before its first beat: these clients are out of the game already (their
  // sources ended: no termination is written for them again), each client's command source now as the game's last
  // merged beat had it (`current`: client -> source, 0xff none), and this client comes back at `fromBeat`; then
  // StartAt sends this client's first beats (fromBeat .. fromBeat + delay - 1, empty) instead of Start.
  // `coming`: clients among the gone whose way back is set already (their mark was in the replay): (client, the beat).
  void BeginRejoin(const std::vector<uint8_t>& gone, const std::vector<int>& current, uint32_t fromBeat,
                   const std::vector<std::pair<uint8_t, uint32_t>>& coming = {});
  void StartAt(uint32_t beat);

  uint32_t inputDelay() const { return delay_; }  // [net1] (the beats an order written now waits for, GameSession::OrderEchoLead)
  uint32_t nextBeat() const { return next_; }   // the beat Ready() is waiting for (1-based)
  uint32_t rejected() const { return rejected_; }
  // [net1] The guards' counters: 0 in a correct program (every network test reads them; any thread may).
  // afterMisses: AfterBeat calls out of order (above). wrongThread: the thread of the first Ready owns the lockstep;
  // a Ready, Queue or AfterBeat from another thread after that is counted here and logged (an error line, the first
  // kGuardLines of them). The call is still carried out, as before: the guard tells, it does not mend.
  uint32_t afterMisses() const { return afterMisses_.load(std::memory_order_relaxed); }
  uint32_t wrongThread() const { return wrongThread_.load(std::memory_order_relaxed); }
  static constexpr uint32_t kGuardLines = 16;  // (error lines of each guard; the counters count on)
  // Checksum differences found so far (the desync dialog's list); cleared by the caller as it shows them.
  std::vector<LockstepDesync>& desyncs() { return desyncs_; }

 private:
  BeatExchange* ex_;
  uint8_t local_;
  std::vector<LockstepClient> clients_;
  uint32_t delay_;
  uint32_t next_ = 1;
  bool sentForNext_ = false;
  std::string queued_;
  uint32_t rejected_ = 0;
  std::vector<std::pair<uint32_t, std::string>> mine_;  // our digests not yet compared (beat, digest)
  std::vector<LockstepDesync> desyncs_;
  // (v1.1, net helper) each client's command source now: UpdateState's client+0x50, kept from beat to beat (0xff:
  // none, its messages are dropped); a client whose batches stopped (ejected) has had its sources terminated
  std::vector<int> current_;
  std::vector<bool> gone_;
  std::vector<std::vector<int>> origSources_;  // (ours) each client's sources as the game began, for a rejoin
  std::vector<uint32_t> rejoinAt_;             // (ours) the beat a gone client comes back at (0: none)
  struct Mark {
    uint32_t beat = 0, ask = 0;
  };
  std::vector<std::vector<Mark>> marks_;       // [backin] [gone client][client]: that one's last mark for it (beat 0: none)
  void LetBackIn(std::string* merged);         // [backin] the beat's marks counted
  // peers' checksums of beats we have not run yet (they travel beside the orders, not after them as the original's)
  std::vector<std::pair<uint8_t, BeatChecksum>> early_;
  // [net1] the guards
  void OwnThread(const char* call);  // (counts and logs a call from another thread than the first Ready's)
  uint32_t afterNext_ = 0;           // the beat the next AfterBeat is for (0: the next call sets it)
  std::atomic<uint32_t> afterMisses_{0}, wrongThread_{0};
  std::atomic<std::thread::id> owner_{};  // the first Ready's thread (none before it)
};

// The digest AfterBeat wants: 16 bytes of our own hash of the beat's state line (the line MOHO64_FINGERPRINT writes,
// sim/fingerprint.h, without its lua part), so two clients' digests differ exactly when their fingerprints do. Costs
// what one fingerprint line costs (about 1-5 ms): call it only on the beats AfterBeat uses (multiples of
// kLockstepChecksumPeriod). Needs no MOHO64_FINGERPRINT.
constexpr uint32_t kLockstepChecksumPeriod = 50;  // sim_ChecksumPeriod's default (0xbdbc33)
// stateLine (optional): the state line it hashed, the lua part included (ui request 51: the desync detail's per-part
// hashes without making the line twice).
std::string LockstepDigest(const Sim& sim, uint32_t beat, std::string* stateLine = nullptr);

}  // namespace moho
