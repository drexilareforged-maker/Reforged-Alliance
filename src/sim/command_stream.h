// The replay command stream (engine-ref command_stream.md): messages {u8 type, u16 length (incl. the header),
// payload}. Messages between two Advances are applied, in order, just before the next beat; a paused beat still
// consumes its Advance.
#pragma once
#include <cstddef>
#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace moho {

// [supcom-fork] Ours, beyond the original's types (0..23): a rejoin's mark {u8 client, u32 beat} (the lockstep's;
// the simulation passes over it) and a command source given back {u8 source} (sim/lockstep.h, rejoining a battle).
constexpr uint8_t kReforgedRejoinMark = 40, kReforgedRestoreSource = 41;
class Sim;
void RestoreCommandSource(Sim& sim, int source);

class Sim;

class CommandStream {
 public:
  CommandStream(const std::string& data, size_t offset) : d_(data), p_(offset) {}
  // Apply messages until the next Advance (true: a beat is due) or the end of the stream (false).
  bool ApplyUntilAdvance(Sim& sim);
  // [supcom-fork] The messages up to the next Advance as they are written (each with its 3-byte header), appended to
  // `orders`, the Advance read but not given: true when one was there (a beat is due), false at the stream's end (what
  // came after the last Advance is not given either). For a saved game continued live (ui/app/game_session.cpp
  // ContinueSaved): a live game records exactly the bytes it applied, so these go to ApplyCommands as the beat's
  // orders, unfiltered (the replay client's rules, ReplayClientPasses, are a replay's).
  bool NextBeatBytes(std::string* orders);
  bool AtEnd() const { return p_ >= d_.size(); }
  uint32_t beats() const { return beats_; }        // Advances read so far
  uint32_t messages() const { return messages_; }
  bool hadError() const { return error_; }
  const std::map<std::string, int>& unhandled() const { return unhandled_; }
  // The unit ids the IssueCommand / IssueFactoryCommand messages named (those whose command id was accepted), by the
  // id's army part (0-based; the list grows as ids come): all, those not in the world, those the issuing source may
  // not command (sim/army_stats.h "cmd": a sign of a replay that does not fit). Counted by reading only.
  struct IdCount {
    uint32_t asked = 0, missing = 0, refused = 0;
  };
  const std::vector<IdCount>& idCounts() const { return idCounts_; }

  uint32_t dropped() const { return dropped_; }   // messages the replay client did not pass on (ReplayClientPasses)

 private:
  void Apply(Sim& sim, int type, const std::string& payload);
  bool ReplayClientPasses(Sim& sim, int type, const std::string& payload);
  void CountIds(const Sim& sim, const std::vector<uint32_t>& ids);
  const std::string& d_;
  size_t p_;
  uint32_t beats_ = 0;
  uint32_t messages_ = 0;
  uint32_t dropped_ = 0;
  // A replay is played by the original's CReplayClient (0x53ba50), whose messages go through CClientBase::UpdateState
  // 0x53c550 like any client's: its command source (client+0x50, 0xff at the start: the ctor's argument, 0x53ba74),
  // the sources it may still name (client+0x30: the header's, less every one that was terminated), and the beat's
  // pass-on flag (UpdateState's local at esp+0x16)
  int clientSource_ = 0xff;
  bool forward_ = false;
  std::vector<bool> clientGone_;  // per header source: terminated
  bool error_ = false;
  std::map<std::string, int> unhandled_;  // message kinds we read but do not carry out (logged at the end)
  std::vector<IdCount> idCounts_;
};

}  // namespace moho
