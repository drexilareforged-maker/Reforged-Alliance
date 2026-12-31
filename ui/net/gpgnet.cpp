// [supcom-fork] GPGNet: see gpgnet.h.
#include "net/gpgnet.h"

#include <chrono>
#include <cstring>
#include <memory>
#include <mutex>
#include <thread>

#include "core/log.h"
#include "net/socket.h"

namespace moho::net {
namespace {

constexpr size_t kMaxString = 1 << 20, kMaxArgs = 4096;

struct Link {
  std::mutex lock;
  std::unique_ptr<TcpSocket> sock;
  std::string in, out;
  bool connected = false;
  bool launched = false;  // [cheats] (GpgNetLaunched)
};

Link& L() {
  static Link link;
  return link;
}

void PutU32(std::string* s, uint32_t v) {
  for (int i = 0; i < 4; ++i) s->push_back(static_cast<char>((v >> (8 * i)) & 0xff));
}
uint32_t GetU32(const std::string& s, size_t at) {
  uint32_t v = 0;
  for (int i = 0; i < 4; ++i) v |= static_cast<uint32_t>(static_cast<unsigned char>(s[at + i])) << (8 * i);
  return v;
}

// (the link's lock held)
void Flush(Link& l) {
  while (l.connected && !l.out.empty()) {
    const long n = l.sock->Send(l.out.data(), l.out.size());
    if (n < 0) {
      Logf(LogLevel::Warning, "moho64ui: GPGNet: the link to the launcher is gone (sending)");
      l.connected = false;
      return;
    }
    if (n == 0) return;  // (the stream takes no more now: the rest goes later)
    l.out.erase(0, static_cast<size_t>(n));
  }
}

void Read(Link& l) {
  char buf[16384];
  while (l.connected) {
    const long n = l.sock->Receive(buf, sizeof buf);
    if (n < 0) {
      Logf(LogLevel::Warning, "moho64ui: GPGNet: the link to the launcher is gone");
      l.connected = false;
      return;
    }
    if (n == 0) return;
    l.in.append(buf, static_cast<size_t>(n));
  }
}

std::string Describe(const GpgNetMessage& m) {
  std::string s = m.command;
  for (const auto& a : m.args) s += " " + (a.isInt ? std::to_string(a.i) : "'" + a.s + "'");
  return s.size() > 300 ? s.substr(0, 300) + "..." : s;
}

}  // namespace

void GpgNetEncode(const GpgNetMessage& m, std::string* out) {
  PutU32(out, static_cast<uint32_t>(m.command.size()));
  out->append(m.command);
  PutU32(out, static_cast<uint32_t>(m.args.size()));
  for (const auto& a : m.args) {
    if (a.isInt) {
      out->push_back(0);
      PutU32(out, static_cast<uint32_t>(a.i));
    } else {
      out->push_back(1);
      PutU32(out, static_cast<uint32_t>(a.s.size()));
      out->append(a.s);
    }
  }
}

bool GpgNetDecode(std::string* buffer, GpgNetMessage* out, bool* bad) {
  *bad = false;
  const std::string& b = *buffer;
  size_t at = 0;
  auto need = [&](size_t n) { return at + n <= b.size(); };
  if (!need(4)) return false;
  const uint32_t clen = GetU32(b, at);
  at += 4;
  if (clen > 256) return *bad = true, false;
  if (!need(clen + 4)) return false;
  GpgNetMessage m;
  m.command = b.substr(at, clen);
  at += clen;
  const uint32_t count = GetU32(b, at);
  at += 4;
  if (count > kMaxArgs) return *bad = true, false;
  for (uint32_t k = 0; k < count; ++k) {
    if (!need(1)) return false;
    const uint8_t type = static_cast<uint8_t>(b[at]);
    at += 1;
    GpgNetArg a;
    if (type == 0) {
      if (!need(4)) return false;
      a.isInt = true;
      a.i = static_cast<int32_t>(GetU32(b, at));
      at += 4;
    } else if (type == 1 || type == 2) {
      if (!need(4)) return false;
      const uint32_t slen = GetU32(b, at);
      at += 4;
      if (slen > kMaxString) return *bad = true, false;
      if (!need(slen)) return false;
      a.s = b.substr(at, slen);
      at += slen;
    } else {
      return *bad = true, false;
    }
    m.args.push_back(std::move(a));
  }
  buffer->erase(0, at);
  *out = std::move(m);
  return true;
}

bool GpgNetConnect(const std::string& hostPort, int timeoutMs, std::string* why) {
  Link& l = L();
  std::lock_guard<std::mutex> hold(l.lock);
  l.launched = true;  // [cheats] (an online game's, whether the link is made or not: GpgNetLaunched)
  if (!NetStartup()) return *why = "the system's sockets could not be started", false;
  Address to;
  if (!Address::Parse(hostPort, 0, &to) || to.port == 0) return *why = "not an address: " + hostPort, false;
  auto sock = std::make_unique<TcpSocket>();
  if (!sock->BeginConnect(to)) return *why = "cannot connect to " + hostPort, false;
  const auto until = std::chrono::steady_clock::now() + std::chrono::milliseconds(timeoutMs);
  for (;;) {
    const int c = sock->CheckConnect();
    if (c == 1) break;
    if (c < 0) return *why = "nothing answers at " + hostPort, false;
    if (std::chrono::steady_clock::now() >= until) return *why = "no answer from " + hostPort + " in time", false;
    std::this_thread::sleep_for(std::chrono::milliseconds(5));
  }
  l.sock = std::move(sock);
  l.in.clear(), l.out.clear();
  l.connected = true;
  Logf(LogLevel::Info, "moho64ui: GPGNet: connected to the launcher at %s", hostPort.c_str());
  return true;
}

bool GpgNetConnected() {
  Link& l = L();
  std::lock_guard<std::mutex> hold(l.lock);
  return l.connected;
}

static bool onlineCheats = false;  // [cheats] (set once, as the arguments are read)
void SetOnlineCheats(bool on) { onlineCheats = on; }
bool OnlineCheats() { return onlineCheats; }

bool GpgNetLaunched() {
  Link& l = L();
  std::lock_guard<std::mutex> hold(l.lock);
  return l.launched;
}

void GpgNetSendMessage(const GpgNetMessage& m) {
  Link& l = L();
  std::lock_guard<std::mutex> hold(l.lock);
  if (!l.connected) return;
  Logf(LogLevel::Debug, "moho64ui: GPGNet: sent %s", Describe(m).c_str());
  GpgNetEncode(m, &l.out);
  Flush(l);
}

bool GpgNetPoll(GpgNetMessage* out) {
  Link& l = L();
  std::lock_guard<std::mutex> hold(l.lock);
  if (!l.connected && l.in.empty()) return false;
  Flush(l);
  Read(l);
  bool bad = false;
  if (GpgNetDecode(&l.in, out, &bad)) {
    Logf(LogLevel::Info, "moho64ui: GPGNet: received %s", Describe(*out).c_str());
    return true;
  }
  if (bad) {
    Logf(LogLevel::Warning, "moho64ui: GPGNet: the launcher's stream makes no sense: the link is closed");
    l.connected = false;
    l.in.clear();
    if (l.sock) l.sock->Close();
  }
  return false;
}

}  // namespace moho::net
