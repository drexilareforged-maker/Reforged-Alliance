// [supcom-fork] GPGNet (SupCom 64 step 6, 2026-11-30): the link to the program that runs the game's online side, as
// the original's `/gpgnet <host:port>` made it for GPGNet and FAF's client does still. Ours is the SupCom 64 launcher:
// it finds the lobby on our server, carries the game's traffic through the server's relay (a local UDP port for each
// other player, as FAF's ICE adapter does), and tells the game what to do. One TCP stream; each message is a command
// and its arguments, little-endian (FAF's GPGNet framing):
//   [u32 length][command] [u32 count] then for each argument [u8 type] and, type 0, an [i32]; type 1 or 2 (a
//   "followup" string), [u32 length][bytes]
// From the launcher: CreateLobby, HostGame, JoinGame, ConnectToPeer, DisconnectFromPeer (our menu hook takes them,
// ui/data/hook/lua/ui/menus/main.lua, and calls FAF's own lobby with them). From the game: its scripts' GpgNetSend
// (GameState, GameOption, PlayerOption, Chat, GameEnded, ...). The simulation never sees any of it.
#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace moho::net {

struct GpgNetArg {
  bool isInt = false;
  int32_t i = 0;
  std::string s;
};

struct GpgNetMessage {
  std::string command;
  std::vector<GpgNetArg> args;
};

// The link made (blocking, `timeoutMs` at most), to "host:port". False with the reason.
bool GpgNetConnect(const std::string& hostPort, int timeoutMs, std::string* why);
bool GpgNetConnected();
// [cheats] Whether this game was started with the launcher's link (--gpgnet), linked now or not (ours, 2026-12-10): a
// game of the Reforged online server, which never plays with cheats (game_session.cpp RefuseOnlineCheats). Set once
// GpgNetConnect is called and never cleared, so that a link closed before the battle starts changes nothing.
bool GpgNetLaunched();
// [cheats] (TODO 300) Whether the launcher said that the server's lobby has cheats on, for all its players to see
// (--online-cheats, main.cpp): only then does an online game keep the cheats of its setup.
void SetOnlineCheats(bool on);
bool OnlineCheats();
// Sent as soon as the stream takes it (what it cannot take now goes with the next send or poll).
void GpgNetSendMessage(const GpgNetMessage& m);
// The next message received, if any (reads what has come, without waiting).
bool GpgNetPoll(GpgNetMessage* out);

// The framing alone (tests): a message appended to `out`; and the first whole message taken from the front of
// `buffer` (false: none whole yet; *bad: the stream makes no sense).
void GpgNetEncode(const GpgNetMessage& m, std::string* out);
bool GpgNetDecode(std::string* buffer, GpgNetMessage* out, bool* bad);

}  // namespace moho::net
