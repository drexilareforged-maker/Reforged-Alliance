// The game's orders between two players over the UDP connector, without the interface or the simulation: client 0
// and client 1 each send their beats (the replay stream's messages, then an Advance), every beat is collected whole
// and sorted by client at both ends, an empty beat arrives empty, the checksums every 50 beats reach the
// other side; then the control messages: READY, chat both ways and to oneself, the game speed agreed (a tie goes to
// the lower client), an eject on this program's word (Eject) and by vote (RequestEject: the client left out after its
// last beat in here, the dialog's ejectedBy). Build as udp_test.cpp (its header), with beat_test.cpp,
// ui/net/beat_exchange_net.cpp, src/sim/lockstep.cpp and src/core/log.cpp in place of udp_test.cpp, and -I src for
// sim/beat_exchange.h. With -DMOHO64_NET_TEST_LOOPBACK the ports are this PC's own only (Windows asks nothing).
//
// Then the return of a player who left (2026-12-28, a game of seven stood still for good), with the lockstep itself
// and its checksums over 4 programs' worth of connectors: a pair without a link (the others play on, the one coming back
// is told whom it lacks, and comes back once that one is put out), the same player back twice, two at once, two at once
// without a link between them, and a link that ends between the ask and the return. -DBEAT_TEST_OLD: built with the code
// before that day (git show cb2c62c:...), which stands still in the first of these.
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <functional>
#include <map>
#include <memory>
#include <string>
#include <thread>

#include "net/beat_exchange_net.h"
#include "sim/fingerprint.h"
#include "sim/lockstep.h"

using namespace moho;
using namespace moho::net;

namespace {

int failed = 0;
void Check(const char* what, bool ok) {
  std::printf("%s %s\n", ok ? "ok  " : "FAIL", what);
  if (!ok) ++failed;
}

std::string Orders(uint8_t client, uint32_t beat) {  // (one message of type 20: the client and the beat)
  std::string out;
  AppendFramed(MessageWriter().U8(client).U32(beat).Done(20), &out);
  if (beat % 7 == 0) AppendFramed(MessageWriter().Str("seven").Done(21), &out);
  return out;
}

// ---- a player who comes back --------------------------------------------------------------------------------------

using Clock = std::chrono::steady_clock;

struct Player {
  std::unique_ptr<NetBeatExchange> net;
  std::unique_ptr<Lockstep> step;
  uint16_t port = 0;
  bool active = false, lagging = false;
  uint32_t ran = 0;               // the beats run
  uint64_t a = 1469598103934665603ull;  // the "simulation": a hash of every order run
  std::map<uint32_t, uint64_t> at;      // after each beat
  // coming back
  uint32_t fromBeat = 0;
  std::vector<bool> ended;
  size_t scanned = 0;
  std::vector<uint8_t> missing;
  int desyncs = 0;
};

struct Game {
  static constexpr uint32_t kDelay = 5;
  int n;
  std::vector<Player> p;
  std::vector<std::string> replay;  // each beat's merged orders (player 0's: the replay the ones coming back read)
  explicit Game(int count) : n(count), p(count) {
    std::vector<std::unique_ptr<Connector>> c(n);
    for (int i = 0; i < n; ++i) c[i] = MakeConnector("UDP", 0), p[i].port = c[i]->LocalPort();
    std::vector<std::vector<GameClient>> peers(n);
    for (int i = 0; i < n; ++i)
      for (int j = 0; j < n; ++j)
        if (i != j) peers[i].push_back(GameClient{static_cast<uint8_t>(j), c[i]->Connect(Here(p[j].port))});
    int made = 0;
    std::vector<ConnEvent> ev;
    for (int k = 0; k < 4000 && made < n * (n - 1); ++k) {
      for (auto& x : c) {
        ev.clear();
        x->Poll(&ev);
        for (auto& e : ev) made += e.kind == ConnEvent::Made;
      }
      std::this_thread::sleep_for(std::chrono::milliseconds(2));
    }
    for (int i = 0; i < n; ++i) {
      p[i].net = std::make_unique<NetBeatExchange>(std::move(c[i]), static_cast<uint8_t>(i), peers[i], true, 0);
      p[i].step = std::make_unique<Lockstep>(p[i].net.get(), static_cast<uint8_t>(i), Clients(), kDelay);
      p[i].active = true;
      p[i].step->Start();
    }
  }
  static Address Here(uint16_t port) { return Address{0x7f000001u, port}; }
  std::vector<LockstepClient> Clients() const {
    std::vector<LockstepClient> v;
    for (int i = 0; i < n; ++i) v.push_back(LockstepClient{static_cast<uint8_t>(i), {i}});
    return v;
  }
  void Leave(int i) { p[i] = Player{}; }  // (its program ends)

  // Player i starts its game again; `dead`: the players it gets no link to (nor they to it).
  void ComeBack(int i, std::vector<int> dead = {}) {
    Player& me = p[i];
    me = Player{};
    auto c = MakeConnector("UDP", 0);
    me.port = c->LocalPort();
    auto isDead = [&](int j) { return std::find(dead.begin(), dead.end(), j) != dead.end(); };
    std::vector<GameClient> peers;
    for (int j = 0; j < n; ++j)
      if (j != i) peers.push_back(GameClient{static_cast<uint8_t>(j), p[j].net ? c->Connect(isDead(j) ? Here(9) : Here(p[j].port)) : 0});
    me.net = std::make_unique<NetBeatExchange>(std::move(c), static_cast<uint8_t>(i), peers, true, 0);
    me.ended.assign(n, false);
    Scan(me);
    me.net->BeginRejoin(Gone(i));
    for (int j = 0; j < n; ++j)
      if (j != i && p[j].net) p[j].net->ConnectRejoiner(static_cast<uint8_t>(i), isDead(j) ? Here(9) : Here(me.port));
  }
  std::vector<uint8_t> Gone(int i) const {
    std::vector<uint8_t> v;
    for (int j = 0; j < n; ++j)
      if (j != i && p[i].ended[j]) v.push_back(static_cast<uint8_t>(j));
    return v;
  }
  void Scan(Player& me) {  // (who is out, by the replay so far: GameSession's ScanEnded)
    for (; me.scanned < replay.size(); ++me.scanned) {
      const std::string& d = replay[me.scanned];
      int current = -1;
      for (size_t q = 0; q + 3 <= d.size();) {
        const size_t len = static_cast<uint8_t>(d[q + 1]) | static_cast<size_t>(static_cast<uint8_t>(d[q + 2])) << 8;
        if (d[q] == 1) current = static_cast<uint8_t>(d[q + 3]);
        if (d[q] == 2 && current >= 0) me.ended[current] = true;
        if (d[q] == 41) me.ended[static_cast<uint8_t>(d[q + 3])] = false;
        q += len;
      }
    }
  }
  static std::string Digest(uint64_t a) {
    std::string s(16, '\0');
    std::memcpy(s.data(), &a, 8);
    return s;
  }
  void Run(Player& me, const std::string& merged) {
    for (unsigned char ch : merged) me.a = (me.a ^ ch) * 1099511628211ull;
    me.a = (me.a ^ 0xff) * 1099511628211ull;
    me.at[++me.ran] = me.a;
  }
  // One look at everything, as each program's frame; no player runs past beat `to`.
  void Turn(uint32_t to) {
    for (int i = 0; i < n; ++i) {
      Player& me = p[i];
      if (!me.net) continue;
      if (!me.active) {
        CatchUp(i);
        continue;
      }
#ifdef BEAT_TEST_OLD
      for (uint8_t back : me.net->TakeRejoinAsks()) me.step->Queue(Lockstep::RejoinMark(back));
#else
      for (const auto& [back, ask] : me.net->TakeRejoinAsks()) me.step->Queue(Lockstep::RejoinMark(back, ask)), ++marked[i];
#endif
      if (me.ran >= to || me.lagging) {
        me.net->Service();
        continue;
      }
      std::string orders, merged;
      AppendFramed(MessageWriter().U8(static_cast<uint8_t>(i)).Done(1), &orders);  // (its source, then an order)
      AppendFramed(MessageWriter().U8(static_cast<uint8_t>(i)).U32(me.ran).Done(20), &orders);
      if (me.step->nextBeat() != sentFor[i]) me.step->Queue(orders), sentFor[i] = me.step->nextBeat();
      if (!me.step->Ready(&merged)) continue;
      Run(me, merged);
      if (i == 0) replay.push_back(merged);
      me.step->AfterBeat(me.ran, me.ran % kLockstepChecksumPeriod == 0 ? Digest(me.a) : std::string());
      me.desyncs += static_cast<int>(me.step->desyncs().size());
      me.step->desyncs().clear();
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  }
  std::map<int, uint32_t> sentFor;
  std::map<int, int> marked;  // (asks each player took and marked)
  void CatchUp(int i) {  // (GameSession::RejoinBeatOrders and ActivateRejoin, in short)
    Player& me = p[i];
    Scan(me);
#ifndef BEAT_TEST_OLD
    std::vector<uint8_t> in;
    for (int j = 0; j < n; ++j)
      if (j != i && !me.ended[j]) in.push_back(static_cast<uint8_t>(j));
    me.net->RejoinNeeds(in);
    me.missing = me.net->RejoinMissing();
#endif
    me.net->RejoinTick();
    for (int k = 0; k < 20; ++k) {
      if (me.fromBeat && me.ran + 1 == me.fromBeat) {
        std::vector<bool> ended(n, false);
        std::swap(ended, me.ended);
        me.scanned = 0;
        std::vector<std::string> all;
        std::swap(all, replay);
        replay.assign(all.begin(), all.begin() + me.ran);  // (who is out at this beat)
        Scan(me);
        std::swap(all, replay);
        std::vector<int> current(n, 0xff);
        for (int j = 0; j < n; ++j)
          if (!me.ended[j]) current[j] = j;
        const std::vector<uint8_t> gone = Gone(i);
        me.step = std::make_unique<Lockstep>(me.net.get(), static_cast<uint8_t>(i), Clients(), kDelay);
        me.net->BeginRejoin(gone);
        me.step->BeginRejoin(gone, current, me.fromBeat);
        me.net->Activate(me.fromBeat);
        me.step->StartAt(me.fromBeat);
        me.active = true;
        sentFor.erase(i);
        return;
      }
      if (me.ran >= replay.size()) return;
      const std::string d = replay[me.ran];
      Run(me, d);
      for (size_t q = 0; q + 3 <= d.size();) {
        const size_t len = static_cast<uint8_t>(d[q + 1]) | static_cast<size_t>(static_cast<uint8_t>(d[q + 2])) << 8;
        if (d[q] == 40 && static_cast<uint8_t>(d[q + 3]) == i && !me.fromBeat) {
          uint32_t b = 0, ask = 0;
          std::memcpy(&b, d.data() + q + 4, 4);
#ifndef BEAT_TEST_OLD
          std::memcpy(&ask, d.data() + q + 8, 4);
          if (ask == me.net->AskId())
#endif
            me.fromBeat = b + 3 * kDelay + 30;
          (void)ask;
        }
        q += len;
      }
    }
  }
  // Turns until `cond`, at most `seconds`.
  bool Until(uint32_t to, double seconds, const std::function<bool()>& cond) {
    const auto stop = Clock::now() + std::chrono::milliseconds(static_cast<int>(seconds * 1000));
    while (Clock::now() < stop) {
      if (cond()) return true;
      Turn(to);
    }
    return cond();
  }
  bool Reach(const std::vector<int>& who, uint32_t beat, double seconds) {
    return Until(beat, seconds, [&] {
      for (int i : who)
        if (p[i].ran < beat || !p[i].active) return false;
      return true;
    });
  }
  bool Same(const std::vector<int>& who, uint32_t beat) {  // (the same orders at every beat, and no checksum that differs)
    for (int i : who) {
      if (p[i].desyncs) return false;
      for (uint32_t b = 1; b <= beat; ++b)
        if (p[i].at[b] != p[0].at[b]) return false;
    }
    return true;
  }
};

void Returns() {
  {
    std::printf("-- one comes back without a link to one of the others\n");
    Game g(4);
    Check("four players run to beat 60", g.Reach({0, 1, 2, 3}, 60, 30));
    g.Leave(3);
    Check("three play on", g.Reach({0, 1, 2}, 100, 30));
    g.ComeBack(3, {2});
    g.Until(100, 4, [] { return false; });  // (time to ask)
    Check("the three play on and never wait for it", g.Reach({0, 1, 2}, 250, 20));
#ifndef BEAT_TEST_OLD
    Check("it is not let in, and knows whom it has no link to", !g.p[3].active && g.p[3].missing == std::vector<uint8_t>{2});
    for (int i = 0; i < 2; ++i) g.p[i].net->RequestEject(2);
    g.Leave(2);
    Check("that player put out: now it comes back", g.Until(5000, 25, [&] { return g.p[3].active; }));
    const uint32_t to = g.p[0].ran + 150;
    Check("the three left run on", g.Reach({0, 1, 3}, to, 30));
    Check("and are the same game", g.Same({0, 1, 3}, to));
#endif
  }
#ifndef BEAT_TEST_OLD
  {
    std::printf("-- the same player comes back twice\n");
    Game g(3);
    g.Reach({0, 1, 2}, 60, 30);
    for (int round = 1; round <= 2; ++round) {
      const uint32_t beat = g.p[0].ran;
      g.Leave(2);
      Check("the two play on", g.Reach({0, 1}, beat + 60, 30));
      g.ComeBack(2);
      Check(round == 1 ? "back once" : "back a second time, the first return in the replay", g.Until(beat + 5000, 25, [&] { return g.p[2].active; }));
      const uint32_t to = g.p[0].ran + 150;
      Check("the three run on", g.Reach({0, 1, 2}, to, 30));
      Check("and are the same game", g.Same({0, 1, 2}, to));
    }
  }
  for (bool linked : {true, false}) {
    std::printf("-- two come back at once, %s\n", linked ? "linked" : "without a link between them");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(2), g.Leave(3);
    Check("two play on", g.Reach({0, 1}, 100, 30));
    g.ComeBack(2);
    g.ComeBack(3, linked ? std::vector<int>{} : std::vector<int>{2});
    if (linked) {
      Check("both come back", g.Until(3000, 25, [&] { return g.p[2].active && g.p[3].active; }));
      const uint32_t to = g.p[0].ran + 150;
      Check("the four run on", g.Reach({0, 1, 2, 3}, to, 30));
      Check("and are the same game", g.Same({0, 1, 2, 3}, to));
    } else {
      Check("one comes back", g.Until(6000, 25, [&] { return g.p[2].active || g.p[3].active; }));
      const int in = g.p[2].active ? 2 : 3, out = 5 - in;
      const uint32_t to = g.p[0].ran + 150;
      Check("the three run on", g.Reach({0, 1, in}, to, 30));
      g.Until(to, 4, [] { return false; });
      Check("the other is not let in and nobody waits for it", g.Reach({0, 1, in}, to + 100, 30) && !g.p[out].active);
      Check("it knows whom it has no link to", g.p[out].missing == std::vector<uint8_t>{static_cast<uint8_t>(in)});
      Check("and the three are the same game", g.Same({0, 1, in}, to + 100));
    }
  }
  {
    std::printf("-- a link that ends between the ask and the return\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    Check("it is let in", g.Until(20000, 15, [&] { return g.p[3].fromBeat != 0; }));
    g.p[3].net->FreezeForTests();  // (its program hears and says nothing more: its beats never come)
    const uint32_t from = g.p[3].fromBeat;
    g.Until(20000, 8, [] { return false; });
    Check("the others wait at that beat", g.p[0].ran == from - 1 && g.p[1].ran == from - 1 && g.p[2].ran == from - 1);
    g.p[0].net->RequestEject(3);
    Check("one player's vote frees all three", g.Reach({0, 1, 2}, from + 150, 30));
    Check("and they are the same game", g.Same({0, 1, 2}, from + 150));
  }
  {
    std::printf("-- one pair is dead after the return (forced: let in by hand)\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3, {2});
    g.Until(100, 1.5, [] { return false; });
    // (as before 2026-12-28: every program lets 3 in at the same beat although 2 has no link to it)
    for (int i = 0; i < 3; ++i) g.p[i].net->Readmit(3, 150);
    g.p[3].net->Activate(150);
    for (uint32_t b = 150; b < 155; ++b) g.p[3].net->SendLocal(b, std::string());
    g.p[3].lagging = g.p[3].active = true;
    g.Until(200, 10, [] { return false; });
    Check("all stand at that beat", g.p[0].ran == 149 && g.p[1].ran == 149 && g.p[2].ran == 149);
    bool named = true;
    for (int i = 0; i < 3; ++i) named = named && g.p[i].net->Link(3).quiet > 5000;
    Check("every PC that waits shows the one that came back as quiet (the disconnect window opens)", named);
    Check("and nobody else", g.p[0].net->Link(1).quiet < 5000 && g.p[0].net->Link(2).quiet < 5000 && g.p[1].net->Link(2).quiet < 5000);
    Check("the one that came back sees whom it does not reach", g.p[3].net->Link(2).quiet > 5000 && g.p[3].net->Link(0).quiet < 5000);
    bool alone = true;
    Check("and its game knows it, to leave", g.p[3].net->ReturnMissing(&alone) == std::vector<uint8_t>{2} && !alone);
    g.p[3].net->LeaveGame();
    Check("it leaves: the others go on by themselves", g.Reach({0, 1, 2}, 250, 30));
    Check("and are the same game", g.Same({0, 1, 2}, 250));
  }
#endif
}

#ifndef BEAT_TEST_OLD
void Say(Game& g, const char* w) {
  std::printf("     %s: ran", w);
  for (int i = 0; i < g.n; ++i) std::printf(" %u%s", g.p[i].ran, g.p[i].active ? "" : "(out)");
  if (g.p[3].net) {
    std::printf("; the returner: let in as it thinks %d, missing", g.p[3].net->LetIn());
    for (uint8_t m : g.p[3].net->RejoinMissing()) std::printf(" %d", m);
  }
  for (int i = 0; i < 3; ++i) if (g.p[i].net) std::printf("; P%d sees it quiet %.0f ms", i, g.p[i].net->Link(3).quiet);
  std::printf("\n");
}
// Programs that end, start again or are voted out in the middle of a return (the review's tests).
void Restarts() {
  {
    std::printf("-- S1: the one coming back asks, quits at once and starts again (its new program connects before the marks count)\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    Check("S1 all three have marked the first ask", g.Until(20000, 15, [&] { return g.marked[0] && g.marked[1] && g.marked[2]; }));
    Say(g, "at the quit");
    g.ComeBack(3);
    g.Until(20000, 12, [&] { return g.p[3].active; });
    Say(g, "12 s later");
    const uint32_t at = g.p[0].ran;
    g.Until(20000, 5, [] { return false; });
    Say(g, "17 s later");
    Check("S1 the others play on", g.p[0].ran > at + 20 && g.p[1].ran > at + 20);
    Check("S1 it comes back", g.Until(200000, 30, [&] { return g.p[3].active; }));
    Say(g, "47 s later");
  }
  {
    std::printf("-- S2: marks stand in a stalled game (player 2 hangs), the returner starts again, player 2 is put out\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    g.p[2].lagging = true;  // (hangs: no beat, no mark; its network thread lives)
    Check("S2 the two others have marked the first ask", g.Until(20000, 15, [&] { return g.marked[0] && g.marked[1]; }));
    g.Until(20000, 2, [] { return false; });
    Say(g, "at the quit");
    g.ComeBack(3);
    g.Until(20000, 2, [] { return false; });
    g.p[0].net->RequestEject(2), g.p[1].net->RequestEject(2);
    g.Leave(2);
    g.Until(20000, 15, [&] { return g.p[3].active; });
    Say(g, "15 s after player 2 was put out");
    const uint32_t at = g.p[0].ran;
    g.Until(20000, 5, [] { return false; });
    Check("S2 the others play on", g.p[0].ran > at + 20 && g.p[1].ran > at + 20);
    Check("S2 it comes back", g.Until(200000, 20, [&] { return g.p[3].active; }));
    Say(g, "end");
  }
  {
    std::printf("-- S3: a player quits during another's return (between the marks and the return)\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    Check("S3 marked", g.Until(20000, 15, [&] { return g.p[3].fromBeat != 0; }));
    g.p[2].net->LeaveGame();
    g.Until(20000, 0.3, [] { return false; });
    g.Leave(2);
    Check("S3 it comes back", g.Until(20000, 20, [&] { return g.p[3].active; }));
    const uint32_t to = g.p[0].ran + 200;
    Check("S3 three run on, the same", g.Reach({0, 1, 3}, to, 30) && g.Same({0, 1, 3}, to));
    bool alone = false;
    Check("S3 the returner does not think its return failed", g.p[3].net->ReturnMissing(&alone).empty() && !alone);
  }
  {
    std::printf("-- S4: a player quits right after another's return\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    Check("S4 back", g.Until(20000, 15, [&] { return g.p[3].active; }));
    g.p[2].net->LeaveGame();
    g.Until(20000, 0.3, [] { return false; });
    g.Leave(2);
    const uint32_t to = g.p[0].ran + 200;
    Check("S4 three run on, the same", g.Reach({0, 1, 3}, to, 30) && g.Same({0, 1, 3}, to));
    bool alone = false;
    Check("S4 the returner does not think its return failed", g.p[3].net->ReturnMissing(&alone).empty() && !alone);
  }
  {
    std::printf("-- S5: the returner's link to one player ends just after its return beat was acknowledged by some\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    Check("S5 let in", g.Until(20000, 15, [&] { return g.p[3].fromBeat != 0; }));
    g.p[2].net->RequestEject(3);
    const uint32_t to = g.p[3].fromBeat + 150;
    Check("S5 three run on", g.Reach({0, 1, 2}, to, 30) && g.Same({0, 1, 2}, to));
    g.ComeBack(3);
    Check("S5 it comes back by a new start", g.Until(200000, 30, [&] { return g.p[3].active; }));
    const uint32_t t2 = g.p[0].ran + 150;
    Check("S5 four run on, the same", g.Reach({0, 1, 2, 3}, t2, 30) && g.Same({0, 1, 2, 3}, t2));
  }
  for (int when = 0; when < 2; ++when) {
    std::printf("-- S6: quits and starts again %s\n", when ? "after the return beat was passed to it" : "once the return is set");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    g.Until(20000, 15, [&] { return when ? g.p[3].active : g.p[3].fromBeat != 0; });
    g.ComeBack(3);
    const uint32_t at = g.p[0].ran;
    Check("S6 the others play on", g.Reach({0, 1, 2}, at + 150, 20));
    Check("S6 it comes back", g.Until(200000, 30, [&] { return g.p[3].active; }));
    const uint32_t to = g.p[0].ran + 150;
    Check("S6 four run on, the same", g.Reach({0, 1, 2, 3}, to, 30) && g.Same({0, 1, 2, 3}, to));
    Say(g, "end");
  }
  {
    std::printf("-- S7: one vote against a player in the game does not move the one who has just come back\n");
    Game g(4);
    g.Reach({0, 1, 2, 3}, 60, 30);
    g.Leave(3);
    g.Reach({0, 1, 2}, 100, 30);
    g.ComeBack(3);
    Check("S7 back", g.Until(20000, 15, [&] { return g.p[3].active; }));
    g.p[0].net->RequestEject(1);
    for (int i = 0; i < 500; ++i) {  // (the vote reaches the returner before its first beat is run)
      g.p[0].net->Service(), g.p[3].net->Service();
      std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    Check("S7 it heard the vote", g.p[3].net->Link(1).ejectedBy.size() == 1);
    Check("S7 and does not follow it", g.p[3].net->Link(1).connected);
  }
}
#endif

}  // namespace

// (the lockstep's digest of a real simulation is not used here: nothing of the engine is linked)
std::string Fingerprint::StateLine(const Sim&, uint32_t) { return std::string(); }
// (as src/core/build_stamp.cpp, which the build writes beside it: the log names the build)
namespace moho { const char* BuildStamp() { return "beat_test"; } }

int main() {
  NetStartup();
  auto ca = MakeConnector("UDP", 0), cb = MakeConnector("UDP", 0);
  if (!ca || !cb) return Check("ports open", false), 1;
  const Address atB{0x7f000001u, cb->LocalPort()}, atA{0x7f000001u, ca->LocalPort()};
  const int toB = ca->Connect(atB), toA = cb->Connect(atA);  // (both ends connect, as the lobby's peers do)
  int made = 0;
  std::vector<ConnEvent> ev;
  for (int i = 0; i < 2000 && made < 2; ++i) {
    ev.clear();
    ca->Poll(&ev), cb->Poll(&ev);
    for (const auto& e : ev) made += e.kind == ConnEvent::Made;
    std::this_thread::sleep_for(std::chrono::milliseconds(2));
  }
  Check("the two are connected", made == 2);
  NetBeatExchange a(std::move(ca), 0, {GameClient{1, toB}}, true, 0), b(std::move(cb), 1, {GameClient{0, toA}}, true, 0);

  constexpr uint32_t kBeats = 200;
  bool whole = true, sorted = true, waited = true;
  int checksumsAtA = 0, checksumsAtB = 0;
  for (uint32_t beat = 1; beat <= kBeats; ++beat) {
    a.SendLocal(beat, beat == 13 ? std::string() : Orders(0, beat));  // (beat 13: nothing from a, an empty batch)
    b.SendLocal(beat, Orders(1, beat));
    if (beat % 50 == 0) {
      BeatChecksum c;
      c.beat = beat;
      for (int k = 0; k < 16; ++k) c.digest[k] = static_cast<uint8_t>(beat + k);
      a.SendChecksum(c), b.SendChecksum(c);
    }
    std::vector<ClientBatch> atA, atB;
    const auto stop = std::chrono::steady_clock::now() + std::chrono::seconds(20);
    bool gotA = false, gotB = false;
    while (!(gotA && gotB) && std::chrono::steady_clock::now() < stop) {
      if (!gotA) gotA = a.Collect(beat, &atA);
      if (!gotB) gotB = b.Collect(beat, &atB);
      if (!(gotA && gotB)) std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    if (!gotA || !gotB) {
      waited = false;
      break;
    }
    for (auto* batches : {&atA, &atB}) {
      if (batches->size() != 2 || (*batches)[0].client != 0 || (*batches)[1].client != 1) sorted = false;
      if (batches->size() == 2) {
        if ((*batches)[0].bytes != (beat == 13 ? std::string() : Orders(0, beat))) whole = false;
        if ((*batches)[1].bytes != Orders(1, beat)) whole = false;
      }
    }
    std::vector<std::pair<uint8_t, BeatChecksum>> cs;
    a.TakePeerChecksums(&cs);
    for (const auto& [client, c] : cs) checksumsAtA += client == 1 && c.digest[3] == static_cast<uint8_t>(c.beat + 3);
    cs.clear();
    b.TakePeerChecksums(&cs);
    for (const auto& [client, c] : cs) checksumsAtB += client == 0 && c.digest[3] == static_cast<uint8_t>(c.beat + 3);
  }
  Check("every beat collected at both ends", waited);
  Check("each beat's batches sorted by client", sorted);
  Check("each batch whole (and the empty beat empty)", whole);
  // (the last checksum may still be on its way: wait a little for it)
  for (int i = 0; i < 500 && (checksumsAtA < 4 || checksumsAtB < 4); ++i) {
    std::vector<std::pair<uint8_t, BeatChecksum>> cs;
    a.TakePeerChecksums(&cs);
    checksumsAtA += static_cast<int>(cs.size());
    cs.clear();
    b.TakePeerChecksums(&cs);
    checksumsAtB += static_cast<int>(cs.size());
    std::this_thread::sleep_for(std::chrono::milliseconds(2));
  }
  Check("the 4 checksums reach each side", checksumsAtA == 4 && checksumsAtB == 4);

  // (until `cond`, both sides pumped, at most 5 s)
  auto until = [&](const std::function<bool()>& cond) {
    for (int i = 0; i < 2500; ++i) {
      if (cond()) return true;
      a.ReceivedBeats(1), b.ReceivedBeats(0);
      std::this_thread::sleep_for(std::chrono::milliseconds(2));
    }
    return cond();
  };
  // READY
  a.SendReady();
  until([&] { return false; });
  Check("not everyone is ready while one has not said so", !a.EveryoneReady());
  b.SendReady();
  Check("then everyone is, at both ends", until([&] { return a.EveryoneReady() && b.EveryoneReady(); }));
  // chat: to the other, and to oneself (straight back)
  std::vector<std::pair<uint8_t, std::string>> heardA, heardB;
  a.SendChat(1, "to b");
  b.SendChat(0, "to a");
  a.SendChat(0, "to myself");
  until([&] {
    for (auto& c : a.TakeChats()) heardA.push_back(c);
    for (auto& c : b.TakeChats()) heardB.push_back(c);
    return heardA.size() >= 2 && heardB.size() >= 1;
  });
  auto has = [](const std::vector<std::pair<uint8_t, std::string>>& v, uint8_t from, const char* text) {
    for (const auto& c : v)
      if (c.first == from && c.second == text) return true;
    return false;
  };
  Check("chat a -> b arrives, from a", has(heardB, 0, "to b"));
  Check("chat b -> a arrives, from b", has(heardA, 1, "to a"));
  Check("chat to oneself comes back", has(heardA, 0, "to myself") && heardA.size() == 2 && heardB.size() == 1);
  // game speed: one asks, both end on it; two ask at once: the lower client's wins on both
  a.RequestRate(3);
  Check("the speed asked for here is taken here at once", a.Rate() == 3);
  Check("and there", until([&] { return b.Rate() == 3; }));
  a.RequestRate(5);
  b.RequestRate(7);
  Check("two asking at once: both end on the lower client's", until([&] { return a.Rate() == 5 && b.Rate() == 5; }) &&
                                                                  !until([&] { return a.Rate() != 5 || b.Rate() != 5; }));
  const auto notesA = a.TakeRateNotes(), notesB = b.TakeRateNotes();
  Check("the changes are noted for the interface (who, what)", !notesA.empty() && notesA.front() == std::make_pair(uint8_t{0}, 3) &&
                                                                !notesB.empty() && notesB.back() == std::make_pair(uint8_t{0}, 5));
  // b votes a out before a's next beat reaches it: b goes on alone from the beat after a's last one in here
  const uint32_t aLast = b.ReceivedBeats(0);
  b.RequestEject(0);
  const ClientLink seen = b.Link(0);
  Check("the ejected client shows as not connected, ejected by b", !seen.connected && seen.ejectedBy.size() == 1 && seen.ejectedBy[0] == 1);
  std::vector<ClientBatch> lastAtB;
  b.SendLocal(kBeats + 1, Orders(1, kBeats + 1));
  bool bAlone = true;
  for (uint32_t beat = kBeats + 1; beat <= kBeats + 1 && aLast == kBeats; ++beat)
    bAlone = until([&] { return b.Collect(beat, &lastAtB); }) && lastAtB.size() == 1 && lastAtB[0].client == 1;
  Check("a client voted out is left out after its last beat", aLast == kBeats && bAlone);
  // a leaves b out on its own word (the engine's test)
  a.Eject(1, kBeats + 1);
  std::vector<ClientBatch> alone;
  a.SendLocal(kBeats + 1, Orders(0, kBeats + 1));
  Check("an ejected client is not waited for", a.Collect(kBeats + 1, &alone) && alone.size() == 1 && alone[0].client == 0);
  Returns();
#ifndef BEAT_TEST_OLD
  Restarts();
#endif
  std::printf("beat_test: %d failed\n", failed);
  return failed ? 1 : 0;
}
