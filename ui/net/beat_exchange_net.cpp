// The game's orders between the players (beat_exchange_net.h).
#include "net/beat_exchange_net.h"

#include <algorithm>
#include <cstdlib>
#include <cstring>

#include "core/log.h"

namespace moho::net {
namespace {

constexpr uint8_t kAdvance = 0, kVerifyChecksum = 3;  // (the replay stream's types, command_stream.md 3)
constexpr uint8_t kLastStream = 49;                   // (0..49: the stream; CNetClient's ranges, 0x53bb60)
constexpr uint8_t kAck = 50, kDispatched = 51, kAvailable = 52, kReady = 53, kEject = 54, kChat = 55, kSpeed = 56,
                  kMaxSimRate = 57;
constexpr uint8_t kDesyncParts = 60;  // (ours: beat_exchange_net.h)
constexpr uint8_t kRejoin = 61, kBeatBase = 62, kRejoinProgress = 63;  // (ours: rejoining)

Message AdvanceMessage(uint32_t n) { return MessageWriter().U32(n).Done(kAdvance); }

}  // namespace

NetBeatExchange::NetBeatExchange(std::unique_ptr<Connector> connector, uint8_t localClient, std::vector<GameClient> peers,
                                 bool speedAdjustable, int rate)
    : connector_(std::move(connector)), local_(localClient), adjustable_(speedAdjustable), rate_(rate) {
  Client me;
  me.who = GameClient{localClient, 0};
  me.local = true;
  clients_.push_back(std::move(me));
  for (const GameClient& g : peers) {
    Client p;
    p.who = g;
    p.linked = g.conn > 0;
    p.lost = g.conn <= 0;  // (a client of the session with no connection: the original's SPeer made Disconnected, 0x7c4f09)
    clients_.push_back(std::move(p));
  }
  std::sort(clients_.begin(), clients_.end(), [](const Client& a, const Client& b) { return a.who.client < b.who.client; });
}

NetBeatExchange::Client* NetBeatExchange::ByConn(int conn) {
  for (Client& c : clients_)
    if (!c.local && c.who.conn == conn) return &c;
  return nullptr;
}

NetBeatExchange::Client* NetBeatExchange::ByIndex(uint8_t client) {
  for (Client& c : clients_)
    if (c.who.client == client) return &c;
  return nullptr;
}

// A peer we still talk to: not lost, not ejected (Eject closes the link: CNetClient's slot 14, 0x53de20, drops its
// connection, and its Process 0x53dd60 then sends nothing).
bool NetBeatExchange::Reachable(const Client& c) const {
  return !c.local && !frozen_ && !c.lost && !c.ejected && c.who.conn > 0;
}

void NetBeatExchange::SendTo(const Client& c, const Message& m) {
  if (Reachable(c)) connector_->Send(c.who.conn, m);
}

// The original's broadcast (CClientManagerImpl vtable slot 17, 0x53e990): every client object's Process; a peer's
// sends the message to it, the local one's handles it here as from this client (CLocalClient::Process 0x53d190).
void NetBeatExchange::Broadcast(const Message& m) {
  if (frozen_) return;
  for (const Client& c : clients_) SendTo(c, m);
  Process(Local(), m);
}

// Each beat's messages, then its Advance, to every peer (empty beats skipped by SendLocal are Advanced over first);
// then our own ACK of it, as the original's local client takes in its own Advance (0x53bfe0).
void NetBeatExchange::SendLocal(uint32_t beat, const std::string& bytes) {
  std::lock_guard<std::mutex> g(mu_);
  if (beat <= sentBeats_ || frozen_) return;  // (each beat once, in order)
  std::vector<Message> out;
  if (beat - 1 > sentBeats_) out.push_back(AdvanceMessage(beat - 1 - sentBeats_));
  MessageSplitter split;
  split.Feed(bytes.data(), bytes.size());
  Message m;
  while (split.Next(&m)) out.push_back(m);
  out.push_back(AdvanceMessage(1));
  const bool alone = splitTo_ != 0xff && !bytes.empty();  // (SplitForTests)
  for (const Client& c : clients_)
    if (!alone || c.who.client == splitTo_)
      for (const Message& msg : out) SendTo(c, msg);
  localBeats_[beat] = bytes;
  sentBeats_ = beat;
  Local().available = beat;
  if (alone) {
    Pump();  // (what was written goes out, then nothing more)
    frozen_ = true;
    Logf(LogLevel::Info, "net: our beat %u went to client %d alone; this program is frozen (a test's switch)", beat, splitTo_);
    return;
  }
  Broadcast(MessageWriter().U8(local_).I32(static_cast<int32_t>(beat)).Done(kAck));
  Pump();  // (Poll also sends what was written: the UDP connector's Push)
}

void NetBeatExchange::SendChecksum(const BeatChecksum& mine) {
  std::lock_guard<std::mutex> g(mu_);
  const Message m = MessageWriter().Bytes(std::string(reinterpret_cast<const char*>(mine.digest), 16)).I32(static_cast<int32_t>(mine.beat)).Done(kVerifyChecksum);
  for (const Client& c : clients_) SendTo(c, m);
}

void NetBeatExchange::Pump() {
  if (frozen_) return;
  std::vector<ConnEvent> events;
  connector_->Poll(&events);
  for (ConnEvent& e : events) Handle(e);
}

void NetBeatExchange::TakeEarly(std::vector<ConnEvent> early) {
  std::lock_guard<std::mutex> g(mu_);
  for (ConnEvent& e : early) Handle(e);
}

void NetBeatExchange::Handle(ConnEvent& e) {
  Client* c = ByConn(e.conn);
  if (c && (e.kind == ConnEvent::Lost || e.kind == ConnEvent::Failed)) c->linked = false;
  if (c && (c->rejoining || c->out) && e.kind == ConnEvent::Received && e.msg.type == kBeatBase) c->open = true;  // [twoback] (its beats follow)
  // (ours, rejoining) a client that left, over its new connection: only its REJOIN counts until it is let back in
  if (c && c->rejoining && !(c->open && e.kind == ConnEvent::Received)) {
    if (e.kind == ConnEvent::Received && e.msg.type == kRejoin) {
      if (std::find(rejoinAsks_.begin(), rejoinAsks_.end(), c->who.client) == rejoinAsks_.end()) rejoinAsks_.push_back(c->who.client);
      c->rejoinAsking = true;
    } else if (e.kind == ConnEvent::Received && e.msg.type == kRejoinProgress) {  // [net1]
      MessageReader r(e.msg.payload);
      const int32_t at = r.I32(), head = r.I32();
      const uint8_t asking = r.U8();
      if (r.Ok()) c->rejoinAt = static_cast<uint32_t>(std::max(0, at)), c->rejoinHead = static_cast<uint32_t>(std::max(0, head)), c->rejoinAsking = asking != 0;
    } else if (e.kind == ConnEvent::Made) {
      Logf(LogLevel::Info, "net: the rejoining client %d's connection is made", c->who.client);
    }
    return;
  }
  if (c && rejoinPending_ && e.kind == ConnEvent::Made) {  // (the rejoining game: our ask to this peer)
    if (rejoinHold_) {  // [net1] (a Fast rejoin catches up first: asked from RejoinTick once released)
      Logf(LogLevel::Info, "net: connected to client %d: the ask to come back is held until this game has caught up", c->who.client);
    } else {
      connector_->Send(c->who.conn, MessageWriter().U8(local_).Done(kRejoin));
      Logf(LogLevel::Info, "net: connected to client %d: asked to come back", c->who.client);
    }
  }
  // (a client ejected by our vote: its link is closed, nothing more comes from it; one left out by Eject(client, beat)
  // still sends its beats before that)
  if (!c || (c->ejected && c->forcedFrom == UINT32_MAX && !c->open)) return;
  if (e.kind == ConnEvent::Lost || e.kind == ConnEvent::Failed) {
    // The original's 202 / 203 (the connection ended with an error / cleanly, 0x53c2c3): the client's Eject at once
    // (slot 10, CClientBase::Eject 0x53cb10: this program's vote, as EjectSessionClient's), then the interface's
    // NoteDisconnect (slot 0, 0x88b810: "<LOC Engine0002>%s disconnected."). Every other client loses its link too and
    // does the same, so the vote is whole without the dialog. (A client only gone quiet, its link still up, goes
    // through FAF's disconnect dialog instead.) 2026-10-30: "Just keep faf behaviour".
    if (c->lost) return;
    c->lost = true;
    EjectLocked(*c);
    disconnects_.push_back(c->who.client);
    return;
  }
  if (e.kind != ConnEvent::Received) return;
  c->heard = std::chrono::steady_clock::now();
  Process(*c, e.msg);
}

// One message of client `from` (CClientBase::Process 0x53bf30; `from` is the local client for our own broadcasts).
void NetBeatExchange::Process(Client& from, const Message& m) {
  MessageReader r(m.payload);
  if (m.type == kBeatBase) {  // (ours, the rejoining game: where this peer's Advances count from)
    const int32_t n = r.I32();
    if (!r.Ok() || from.local) return;
    from.available = from.baseAt = static_cast<uint32_t>(n);
    from.pending.clear();
    from.beats.clear();
    from.based = true;
    Logf(LogLevel::Info, "net: client %d's beats count from %d", from.who.client, n);
    if (!rejoinPending_) Broadcast(MessageWriter().U8(from.who.client).I32(n).Done(kAck));  // [twoback] (come after our own Activate, which says these)
    return;
  }
  if (!from.based && !from.local && m.type <= kLastStream) return;  // (a peer's stream before its base: not ours to count)
  if (m.type == kAdvance) {  // (UpdateState 0x53c7ec: availableBeat += n, not forwarded; Process 0x53bfda: then an ACK)
    if (from.local) return;  // (ours are counted in SendLocal)
    const uint32_t n = r.U32();
    if (!r.Ok()) return;
    for (uint32_t i = 0; i < n; ++i) {
      from.beats[from.available + 1 + i] = i == 0 ? std::move(from.pending) : std::string();
      from.pending.clear();
    }
    from.available += n;
    Broadcast(MessageWriter().U8(from.who.client).I32(static_cast<int32_t>(from.available)).Done(kAck));
    return;
  }
  if (m.type == kVerifyChecksum) {
    BeatChecksum c;
    const std::string digest = r.Bytes(16);
    c.beat = static_cast<uint32_t>(r.I32());
    if (!r.Ok() || digest.size() != 16) return;
    std::memcpy(c.digest, digest.data(), 16);
    checksums_.emplace_back(from.who.client, c);
    return;
  }
  if (m.type <= kLastStream) {
    if (!from.local) AppendFramed(m, &from.pending);
    return;
  }
  switch (m.type) {
    case kAck: {  // (0x53c0fa)
      const uint8_t about = r.U8();
      const int32_t n = r.I32();
      if (!r.Ok()) return;
      if (!ByIndex(about)) {
        Logf(LogLevel::Info, "CClientBase::Process(): ignoring ACK from client %d for invalid client %d.", from.who.client, about);
        return;
      }
      uint32_t& prev = from.acks[about];
      if (n - static_cast<int32_t>(prev) <= 0) {
        Logf(LogLevel::Info, "CClientBase::Process(): ignoring out of sequence ACK from client %d for %d (beat=%d, prevack=%d)",
             from.who.client, about, n, static_cast<int32_t>(prev));
        return;
      }
      prev = static_cast<uint32_t>(n);
      return;
    }
    case kDispatched:
    case kAvailable: {  // (0x53c170 / 0x53c1b0)
      const int32_t n = r.I32();
      if (!r.Ok()) return;
      uint32_t& prev = m.type == kDispatched ? from.dispatched : from.availableBeat;
      if (n - static_cast<int32_t>(prev) < 0) {
        Logf(LogLevel::Info, "CClientBase::Process(): ignoring out of sequence %s message from client %d (beat=%d, prev=%d)",
             m.type == kDispatched ? "DISPATCHED" : "AVAILABLE", from.who.client, n, static_cast<int32_t>(prev));
        return;
      }
      prev = static_cast<uint32_t>(n);
      return;
    }
    case kReady:  // (0x53c1f0)
      from.ready = true;
      return;
    case kEject: {  // (0x53c1f9 -> HandleIncomingEjectRequest 0x53f440)
      const uint8_t target = r.U8();
      const int32_t n = r.I32();
      if (!r.Ok()) return;
      Client* t = ByIndex(target);
      if (!t) {
        Logf(LogLevel::Info, "Ignoring eject request from %d for invalid client index %u", from.who.client, target);
        return;
      }
      // AddOrUpdateEjectRequest 0x53cbb0: one request per requester, the smaller beat kept
      auto it = std::find_if(t->requests.begin(), t->requests.end(), [&](const auto& q) { return q.first == from.who.client; });
      if (it == t->requests.end()) t->requests.emplace_back(from.who.client, static_cast<uint32_t>(n));
      else if (static_cast<int32_t>(n - it->second) < 0) it->second = static_cast<uint32_t>(n);
      Logf(LogLevel::Info, "net: client %d asks to eject client %d after its beat %d", from.who.client, target, n);
      return;  // (the interface hears nothing of it: CWldUiInterface's slot 1, 0x88b870, does nothing)
    }
    case kChat:  // (0x53c228: the message's bytes to the interface, CWldUiInterface::ReceiveChat 0x88b880)
      chats_.emplace_back(from.who.client, m.payload);
      return;
    case kSpeed: {  // (0x53c285: only where the game's speed is adjustable, client+0x28 -> +0x454)
      const int32_t serial = r.I32();
      const int32_t rate = r.I32();
      if (!r.Ok() || !adjustable_) return;
      // ApplyIncomingGameSpeedRequest 0x53e810: a newer request wins; of two with the same number the lower client's
      if (serial > static_cast<int32_t>(rateSerial_) ||
          (serial == static_cast<int32_t>(rateSerial_) && from.who.client < rateFrom_)) {
        rateSerial_ = static_cast<uint32_t>(serial);
        rateFrom_ = from.who.client;
        rate_ = rate;
        rateNotes_.emplace_back(from.who.client, rate);
      }
      return;
    }
    case kMaxSimRate: {  // (0x53c2b2)
      const int32_t value = r.I32();
      if (r.Ok()) from.maxSP = value;
      return;
    }
    case kDesyncParts:  // (ours)
      if (!from.local) desyncParts_.emplace_back(from.who.client, m.payload);
      return;
    case kRejoin:  // (ours: a client still in the game asking again; the rejoining one's go through Handle)
      return;
    default:
      Logf(LogLevel::Info, "CClientBase::Queue(): Ignoring message type %d", m.type);
  }
}

// GetMostExpiredEjectRequest 0x53cc20: its beats in here, or the smallest any client asked to eject it after.
uint32_t NetBeatExchange::LastBeatOf(const Client& c) const {
  if (c.forcedFrom != UINT32_MAX) return c.forcedFrom - 1;
  uint32_t last = c.available;
  for (const auto& q : c.requests) last = std::min(last, q.second);
  return last;
}

// IsReadyForBeat 0x53c3e0: client `c` has acknowledged every client's part of `beat` (a client left out is not
// waited for; an ejected client only up to its last beat). A client that is out or ejected is ready for anything.
// The original skips an ejected client from its last beat on (0x53c43f..0x53c44c: beat - GetMostExpiredEjectRequest
// >= 0); ours from the beat after it (beat > last), so that its last beat too is held until everyone still in has it.
// Why (read again for net6, and shown by ui/tests/net_game_*.lua's NET_GAME_SPLIT): with three clients A, B and X,
// X stops after sending its beat n to A alone. A ejects X: last = n here (its beats in here, 0x53cc2a). The original's
// A then runs beat n with X's orders without waiting for B's ACK of them; B, which has X's beats up to n - 1, votes
// later with n - 1 and runs beat n without them: the two copies differ from beat n on (both run on: the checksum
// finds it 50 beats later). Ours holds A at beat n until B's ACK of it, or B's vote, which brings A's last down to
// n - 1: both leave X out from beat n. With two clients the case cannot arise (no third to be short of a beat).
// MOHO64UI_NET_EJECT_RULE=original (a test's switch, read once) takes the original's rule, to show the desync.
bool NetBeatExchange::ReadyForBeat(const Client& c, uint32_t beat) const {
  static const bool originalRule = [] {
    const char* v = std::getenv("MOHO64UI_NET_EJECT_RULE");
    return v && std::strcmp(v, "original") == 0;
  }();
  if (c.done || c.ejected || beat < c.joinFrom) return true;
  for (const Client& of : clients_) {
    if (of.done || beat < of.joinFrom) continue;
    if (of.ejected && (originalRule ? beat >= LastBeatOf(of) : beat > LastBeatOf(of))) continue;
    auto it = c.acks.find(of.who.client);
    if (it == c.acks.end() || it->second < beat) return false;
  }
  return true;
}

// DoBeat 0x53eb5c: the available beat moves on while every client is ready for the next (EveryoneResponsiveSince
// 0x53ef30); when it moved, AVAILABLE goes to everyone.
void NetBeatExchange::UpdateAvailable() {
  const uint32_t before = availableBeat_;
  for (;;) {
    bool all = true;
    for (const Client& c : clients_) all = all && ReadyForBeat(c, availableBeat_ + 1);
    if (!all) break;
    ++availableBeat_;
  }
  if (availableBeat_ != before) Broadcast(MessageWriter().I32(static_cast<int32_t>(availableBeat_)).Done(kAvailable));
}

bool NetBeatExchange::Collect(uint32_t beat, std::vector<ClientBatch>* out) {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  UpdateAvailable();
  if (beat > availableBeat_ || beat > sentBeats_) return false;
  auto leftOut = [&](const Client& c) { return c.done || (c.ejected && beat > LastBeatOf(c)) || beat < c.joinFrom; };
  for (const Client& c : clients_)  // (implied by our own acknowledgements; kept as a guard)
    if (!c.local && !leftOut(c) && c.available < beat) return false;
  out->clear();
  for (Client& c : clients_) {
    if (c.local) {
      auto local = localBeats_.find(beat);
      out->push_back(ClientBatch{local_, local != localBeats_.end() ? local->second : std::string()});
      if (local != localBeats_.end()) localBeats_.erase(local);
      continue;
    }
    if (beat < c.joinFrom) continue;  // (ours: a client let back in, not yet back)
    if (!c.done && leftOut(c)) {
      // UpdateState 0x53c5f6: an ejected client's beats end here; the lockstep terminates its command sources
      c.done = true;
      Logf(LogLevel::Info, "net: client %d is left out from beat %u on (ejected after its beat %u)", c.who.client, beat,
           LastBeatOf(c));
    }
    if (c.done) continue;
    auto it = c.beats.find(beat);
    out->push_back(ClientBatch{c.who.client, it != c.beats.end() ? std::move(it->second) : std::string()});
    if (it != c.beats.end()) c.beats.erase(it);
  }
  dispatched_ = beat;
  Broadcast(MessageWriter().I32(static_cast<int32_t>(beat)).Done(kDispatched));  // (UpdateStates, FAF 0x129015d)
  return true;
}

void NetBeatExchange::TakePeerChecksums(std::vector<std::pair<uint8_t, BeatChecksum>>* out) {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  for (auto& c : checksums_) out->push_back(c);
  checksums_.clear();
}

void NetBeatExchange::Eject(uint8_t client, uint32_t beat) {
  std::lock_guard<std::mutex> g(mu_);
  Client* c = ByIndex(client);
  if (!c || c->local) return;
  c->forcedFrom = std::min(c->forcedFrom, beat);
  c->ejected = c->ready = true;  // (nothing more is sent to it: the engine's test makes the eject when that beat comes)
}

void NetBeatExchange::RequestEject(uint8_t client) {
  std::lock_guard<std::mutex> g(mu_);
  if (Client* t = ByIndex(client)) EjectLocked(*t);
}

// [supcom-fork] (game fix 20: see the header)
void NetBeatExchange::LeaveGame() {
  std::lock_guard<std::mutex> g(mu_);
  if (frozen_) return;
  int closed = 0;
  // (every link first, so that nothing said below reaches anyone: no vote of ours is left with the others)
  for (Client& c : clients_) {
    if (c.local || c.ejected || c.lost) continue;
    if (c.who.conn > 0) connector_->CloseAfterSend(c.who.conn), ++closed;
    c.lost = true;
  }
  for (Client& c : clients_)
    if (!c.local && !c.ejected) EjectLocked(c);
  Logf(LogLevel::Info, "net: this program leaves the game: %d link(s) closed; its own game goes on alone to its end", closed);
}

void NetBeatExchange::EjectLocked(Client& c) {
  Client* t = &c;
  const uint8_t client = c.who.client;
  if (t->local || t->ejected) return;  // (0x53cb56: once)
  t->ready = true;
  if (t->who.conn > 0 && !t->lost && !frozen_) connector_->CloseAfterSend(t->who.conn);  // (slot 14, 0x53de20)
  t->linked = false;
  t->ejected = true;
  const uint32_t n = t->available;
  Logf(LogLevel::Info, "net: this program ejects client %d after its beat %u", client, n);
  // ProcessEject 0x53f2c0: the request to everyone (here too), then the requests the ejected client made are void
  Broadcast(MessageWriter().U8(client).I32(static_cast<int32_t>(n)).Done(kEject));
  for (Client& c : clients_)
    c.requests.erase(std::remove_if(c.requests.begin(), c.requests.end(), [&](const auto& q) { return q.first == client; }),
                     c.requests.end());
}

void NetBeatExchange::SendReady() {
  std::lock_guard<std::mutex> g(mu_);
  if (readySent_) return;
  readySent_ = true;
  Broadcast(Message{kReady, std::string()});
  Pump();
}

bool NetBeatExchange::EveryoneReady() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  if (!everyoneReady_ && readySent_) {  // (DoBeat 0x53ea93: once every client's flag is up, for good)
    bool all = true;
    for (const Client& c : clients_) all = all && c.ready;
    everyoneReady_ = all;
  }
  return everyoneReady_;
}

void NetBeatExchange::SendChat(uint8_t client, const std::string& bytes) {
  std::lock_guard<std::mutex> g(mu_);
  Client* c = ByIndex(client);
  if (!c || frozen_) return;
  const Message m{kChat, bytes};
  if (c->local) Process(*c, m);
  else SendTo(*c, m);
}

std::vector<std::pair<uint8_t, std::string>> NetBeatExchange::TakeChats() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  std::vector<std::pair<uint8_t, std::string>> out;
  out.swap(chats_);
  return out;
}

void NetBeatExchange::SendDesyncParts(uint8_t client, const std::string& bytes) {
  std::lock_guard<std::mutex> g(mu_);
  const Client* c = ByIndex(client);
  if (c && !c->local) SendTo(*c, Message{kDesyncParts, bytes});
}

std::vector<std::pair<uint8_t, std::string>> NetBeatExchange::TakeDesyncParts() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  std::vector<std::pair<uint8_t, std::string>> out;
  out.swap(desyncParts_);
  return out;
}

void NetBeatExchange::RequestRate(int rate) {
  std::lock_guard<std::mutex> g(mu_);
  if (!adjustable_) return;  // (0x53e5b4)
  Broadcast(MessageWriter().I32(static_cast<int32_t>(rateSerial_ + 1)).I32(rate).Done(kSpeed));
}

int NetBeatExchange::Rate() {
  std::lock_guard<std::mutex> g(mu_);
  return rate_;
}

int NetBeatExchange::RunRate() {
  std::lock_guard<std::mutex> g(mu_);
  int rate = rate_;
  for (const Client& c : clients_)
    if (!c.ejected && c.maxSP < rate) rate = c.maxSP;
  return rate;
}

void NetBeatExchange::SendMaxSimRate(int value) {
  std::lock_guard<std::mutex> g(mu_);
  Broadcast(MessageWriter().I32(value).Done(kMaxSimRate));
}

std::vector<std::pair<uint8_t, int>> NetBeatExchange::TakeRateNotes() {
  std::lock_guard<std::mutex> g(mu_);
  std::vector<std::pair<uint8_t, int>> out;
  out.swap(rateNotes_);
  return out;
}

std::vector<uint8_t> NetBeatExchange::TakeDisconnects() {
  std::lock_guard<std::mutex> g(mu_);
  std::vector<uint8_t> out;
  out.swap(disconnects_);
  return out;
}

std::vector<uint8_t> NetBeatExchange::LostClients() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  std::vector<uint8_t> out;
  for (const Client& c : clients_)
    if (!c.local && c.lost && !c.ejected) out.push_back(c.who.client);
  return out;
}

uint32_t NetBeatExchange::ReceivedBeats(uint8_t client) {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  const Client* c = ByIndex(client);
  return c ? c->available : 0;
}

bool NetBeatExchange::OrdersIn(uint32_t beat) {
  std::lock_guard<std::mutex> g(mu_);
  for (const Client& c : clients_)
    if (!c.local && !c.done && !(c.ejected && beat > LastBeatOf(c)) && beat >= c.joinFrom && c.available < beat) return false;
  return true;
}

ClientLink NetBeatExchange::Link(uint8_t client) {
  std::lock_guard<std::mutex> g(mu_);
  ClientLink l;
  const Client* c = ByIndex(client);
  if (!c) return l;
  for (const auto& q : c->requests) l.ejectedBy.push_back(q.first);
  l.maxSP = c->maxSP;
  if (c->local) {  // (CLocalClient's ping and quiet: 0, 0x53ba00 / 0x53ba10)
    l.connected = true;
    return l;
  }
  l.connected = !c->ejected;
  l.rejoining = c->rejoining, l.rejoinAt = c->rejoinAt, l.rejoinHead = c->rejoinHead, l.rejoinAsking = c->rejoinAsking;  // [net1]
  if (!l.connected) {  // (its connection closed by the eject: ping 0, quiet -1, CNetClient 0x53dc8f / 0x53dd1f)
    l.quiet = -1;
  } else if (c->lost || frozen_) {  // (a client with no connection from the start: quiet since the game began, so that
                                    // the disconnect dialog shows it; INFERRED, the original's case is not read)
    l.quiet = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - c->heard).count();
  } else {
    l.ping = connector_->PingMs(c->who.conn);
    l.quiet = std::max(0.0, connector_->QuietMs(c->who.conn));
    l.traffic = connector_->Traffic(c->who.conn);  // [netstats]
    l.protocol = connector_->Protocol();
  }
  return l;
}

// [supcom-fork] Rejoining (ours, 2026-12-02: the header)
bool NetBeatExchange::ConnectRejoiner(uint8_t client, const Address& at) {
  std::lock_guard<std::mutex> g(mu_);
  Client* c = ByIndex(client);
  if (!c || c->local) return false;
  // (its old game is gone, though its link here has not timed out yet: this program's vote to eject it, as every other
  // player's program casts too on the same word from its launcher, so that it is out before it comes back)
  const bool in = c->noLink && !c->done && !c->ejected;  // [twoback] (let back in before this program could reach it)
  if (!in && !(c->done || c->ejected || c->lost)) EjectLocked(*c);
  c->who.conn = connector_->Connect(at);
  c->linked = c->who.conn > 0;
  c->open = false;
  if (in && c->linked) {
    c->noLink = c->lost = false;
    Introduce(*c, dispatched_);
    for (const auto& [beat, bytes] : localBeats_) {  // (our beats not run yet: it needs them, and they went to the others alone)
      if (beat <= dispatched_) continue;
      MessageSplitter split;
      split.Feed(bytes.data(), bytes.size());
      Message m;
      while (split.Next(&m)) connector_->Send(c->who.conn, m);
      connector_->Send(c->who.conn, AdvanceMessage(1));
    }
    Logf(LogLevel::Info, "net: client %d, let back in already, is connected to at %s (connection %d): our beats from %u sent", client,
         at.ToString().c_str(), c->who.conn, dispatched_ + 1);
    return true;
  }
  c->rejoining = c->out = true;
  Logf(LogLevel::Info, "net: connecting to the rejoining client %d at %s (connection %d)", client, at.ToString().c_str(), c->who.conn);
  return c->who.conn > 0;
}

std::vector<uint8_t> NetBeatExchange::TakeRejoinAsks() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  std::vector<uint8_t> out;
  out.swap(rejoinAsks_);
  return out;
}

void NetBeatExchange::Readmit(uint8_t client, uint32_t fromBeat) {
  std::lock_guard<std::mutex> g(mu_);
  Client* c = ByIndex(client);
  if (!c || c->local) return;
  const bool open = c->open && c->baseAt + 1 == fromBeat;  // [twoback] (its first beats are here already: kept; a base of its old life is not that)
  BackIn(*c);
  if (!open) {
    c->beats.clear();
    c->pending.clear();
    c->acks.clear();
    c->available = fromBeat - 1;
    c->based = true;
  }
  c->joinFrom = fromBeat;
  c->heard = std::chrono::steady_clock::now();
  for (Client& o : clients_)  // (its old eject votes, and every vote against it, are void)
    o.requests.erase(std::remove_if(o.requests.begin(), o.requests.end(), [&](const auto& q) { return q.first == client; }),
                     o.requests.end());
  if (!Reachable(*c)) {
    Logf(LogLevel::Warning, "net: client %d is let back in from beat %u, but has no connection here", client, fromBeat);
    return;
  }
  Introduce(*c, sentBeats_);
  if (open) Broadcast(MessageWriter().U8(client).I32(static_cast<int32_t>(c->available)).Done(kAck));  // (said while it could not be reached)
  Logf(LogLevel::Info, "net: client %d is let back in from beat %u (our beats so far: %u)%s", client, fromBeat, sentBeats_,
       open ? ", its first beats already here" : "");
}

// [twoback] A client that was out is in the game again: nothing of its old life counts. Without a usable connection it is lost, as a client with
// none from the start: the disconnect dialog shows it, and ConnectRejoiner may still bring the connection.
void NetBeatExchange::BackIn(Client& c) {
  c.ejected = c.done = c.rejoining = c.out = c.open = false;
  c.lost = c.noLink = !c.linked;
  c.forcedFrom = UINT32_MAX;
  c.requests.clear();
  c.ready = true;
}

// what it needs first: where our beats count from, what we have of every client's, the game speed
void NetBeatExchange::Introduce(const Client& c, uint32_t base) {
  connector_->Send(c.who.conn, MessageWriter().I32(static_cast<int32_t>(base)).Done(kBeatBase));
  for (const Client& o : clients_) {
    const uint32_t n = o.local ? sentBeats_ : o.available;
    if (o.who.client == c.who.client || (!o.local && (o.done || o.ejected))) continue;
    connector_->Send(c.who.conn, MessageWriter().U8(o.who.client).I32(static_cast<int32_t>(n)).Done(kAck));
  }
  if (adjustable_) connector_->Send(c.who.conn, MessageWriter().I32(static_cast<int32_t>(rateSerial_)).I32(rate_).Done(kSpeed));
}

void NetBeatExchange::BeginRejoin(const std::vector<uint8_t>& gone) {
  std::lock_guard<std::mutex> g(mu_);
  // (called again at the way back, with who is out by then: only that is new; a peer's BEAT BASE already in stays)
  const bool first = !rejoinPending_ && !Local().joinFrom;
  rejoinPending_ = true;
  if (first) askedAt_ = std::chrono::steady_clock::now();
  for (Client& c : clients_) {
    if (c.local) continue;
    c.ready = true;
    if (first) c.based = false;
    if (std::find(gone.begin(), gone.end(), c.who.client) != gone.end()) {
      c.done = c.ejected = true;
      // [twoback] (in the game as this one started, out by the replay's word, and perhaps on its way back at this very moment: its new BEAT BASE
      // and first beats may be here already. Thrown away, every later beat of its counted that many too early here, and the two games parted)
      if (!first && !c.out && c.based && c.linked) c.open = true;
      c.out = true;
    } else if (!first && (c.out || c.who.conn <= 0)) {
      BackIn(c);  // [twoback] (it was out as this game started, and came back meanwhile, as the replay says)
      Logf(LogLevel::Info, "net: client %d came back while this game caught up%s", c.who.client, c.lost ? ", but has no connection here" : "");
    }
  }
}

void NetBeatExchange::RejoinTick() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
  if (!rejoinPending_ || rejoinHold_ || std::chrono::steady_clock::now() - askedAt_ < std::chrono::seconds(3)) return;
  askedAt_ = std::chrono::steady_clock::now();
  for (const Client& c : clients_)
    if (Reachable(c) && !c.based) connector_->Send(c.who.conn, MessageWriter().U8(local_).Done(kRejoin));
}

void NetBeatExchange::HoldRejoinAsk(bool hold) {
  std::lock_guard<std::mutex> g(mu_);
  if (rejoinHold_ == hold) return;
  rejoinHold_ = hold;
  if (!hold) askedAt_ = std::chrono::steady_clock::time_point{};  // (asked at the next RejoinTick)
  Logf(LogLevel::Info, "net: the ask to come back is %s", hold ? "held back" : "sent now");
}

void NetBeatExchange::SendRejoinProgress(uint32_t at, uint32_t head, bool asking) {
  std::lock_guard<std::mutex> g(mu_);
  if (!rejoinPending_) return;
  const Message m = MessageWriter().I32(static_cast<int32_t>(at)).I32(static_cast<int32_t>(head)).U8(asking ? 1 : 0).Done(kRejoinProgress);
  for (const Client& c : clients_)
    if (!c.local && Reachable(c) && !c.based) connector_->Send(c.who.conn, m);
}

void NetBeatExchange::Activate(uint32_t beat) {
  std::lock_guard<std::mutex> g(mu_);
  rejoinPending_ = false;
  readySent_ = everyoneReady_ = true;
  sentBeats_ = beat - 1;
  Local().available = beat - 1;
  Local().joinFrom = beat;
  for (Client& c : clients_) c.joinFrom = std::max(c.joinFrom, beat);
  availableBeat_ = dispatched_ = beat - 1;
  // [twoback] (where our beats count from: for a peer that is itself on its way back, and has not let us in yet)
  for (const Client& c : clients_)
    if (Reachable(c)) connector_->Send(c.who.conn, MessageWriter().I32(static_cast<int32_t>(sentBeats_)).Done(kBeatBase));
  // (what we have of each peer's beats, said again now that each of them takes our messages)
  for (const Client& c : clients_)
    if (!c.local && !c.done && c.based) Broadcast(MessageWriter().U8(c.who.client).I32(static_cast<int32_t>(c.available)).Done(kAck));
  Logf(LogLevel::Info, "net: this rejoining client's beats start at %u", beat);
  Pump();
}

void NetBeatExchange::Service() {
  std::lock_guard<std::mutex> g(mu_);
  Pump();
}

void NetBeatExchange::FreezeForTests() {
  std::lock_guard<std::mutex> g(mu_);
  frozen_ = true;
}

void NetBeatExchange::SplitForTests(uint8_t client) {
  std::lock_guard<std::mutex> g(mu_);
  splitTo_ = client;
}

}  // namespace moho::net
