#include "interface_look.h"

#include <algorithm>
#include <array>
#include <cctype>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <initializer_list>
#include <map>
#include <sstream>
#include <vector>

#include "core/log.h"
#include "core/vfs.h"

namespace moho::ui {
namespace {

struct Colour { float r = 0, g = 0, b = 0; };
Colour Mix(Colour a, Colour b, float t) { return {a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t}; }
constexpr Colour kWhite{1, 1, 1}, kNight{0.031f, 0.055f, 0.098f};

struct Op { std::string kind; std::vector<std::string> args; };
struct Rule { std::string glob; std::vector<Op> ops; };
struct Stroke { float width = 0; std::vector<std::array<float, 2>> points; };  // width 0: the outline of a filled shape
using Sign = std::vector<Stroke>;  // in a square of 16 units

std::string gFolder, gSkin = "uef";
std::vector<Rule> gRules;
std::map<std::string, Sign> gSigns;
std::map<std::string, std::string> gFonts;
std::map<uint32_t, std::string> gWriting;  // a colour of the scripts' writing -> ours: aarrggbb, or "f", the faction's, light
bool gLog = false;
std::map<std::string, Image> gMade;
// The light of a picture: the rows with nothing in them between its two sides (most of a panel's) are not drawn there
struct Shine { Image picture; std::vector<uint8_t> middle; int side = 0; bool any = false; };
std::map<std::string, Shine> gShine;
int gEffects = 2;
// Too many pictures (a window pulled to many sizes), or another look: the old ones are kept until the next time, for what is being drawn now still uses them
template <typename Map>
void Retire(Map& map) {
  static Map old;
  old = std::move(map);
  map.clear();
}
std::map<std::string, const Rule*> gRuleOf;

bool Glob(const char* g, const char* s) {
  for (; *g; ++g, ++s) {
    if (*g == '*') {
      while (*g == '*') ++g;
      if (!*g) return true;
      for (; *s; ++s)
        if (Glob(g, s)) return true;
      return false;
    }
    if (!*s || (*g != *s && *g != '?')) return false;
  }
  return !*s;
}

Colour SkinColour(const std::string& skin) {
  if (skin == "cybran") return {1.0f, 80 / 255.0f, 68 / 255.0f};
  if (skin == "aeon") return {52 / 255.0f, 214 / 255.0f, 112 / 255.0f};
  if (skin == "seraphim") return {1.0f, 196 / 255.0f, 52 / 255.0f};
  return {74 / 255.0f, 144 / 255.0f, 1.0f};
}
// (a letter of the list: the faction's own, or a colour that means the same for every faction)
Colour Named(const std::string& name, Colour faction) {
  if (name == "c") return {0.39f, 0.78f, 1.0f};
  if (name == "r") return {1.0f, 0.38f, 0.34f};
  if (name == "y") return {1.0f, 0.79f, 0.29f};
  if (name == "g") return {0.22f, 0.88f, 0.54f};
  if (name == "m") return {0.65f, 0.91f, 0.29f};
  if (name == "e") return {1.0f, 0.71f, 0.18f};
  if (name == "w") return {0.92f, 0.95f, 1.0f};
  return faction;
}

enum class State { Up, Over, Down, Off, Chosen, ChosenOver };
// (from the file's name, as the game names its buttons: ..._btn_up, _over, _down, _dis, _selected, _up_sel, _over_sel, _dis_sel, -over_bmp, ...)
State StateOf(const std::string& path) {
  const std::string file = path.substr(path.rfind('/') + 1);
  auto has = [&](const char* s) { return file.find(s) != std::string::npos; };
  const bool chosen = has("sel") || has("checked") || has("_on");
  if (has("dis")) return State::Off;
  if (has("over") || has("hover") || has("_glow")) return chosen ? State::ChosenOver : State::Over;
  if (has("down")) return State::Down;
  return chosen ? State::Chosen : State::Up;
}

// A picture being drawn, premultiplied
struct Canvas {
  int w, h;
  std::vector<std::array<float, 4>> at;
  bool light = false;  // only its light: what is drawn with Shine, in near white
  Canvas(int width, int height) : w(width), h(height), at(static_cast<size_t>(width) * static_cast<size_t>(height), {0, 0, 0, 0}) {}
  std::array<float, 4>& px(int x, int y) { return at[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)]; }
  void Shine(int x, int y, Colour c, float a) {
    if (light) c = Mix(c, kWhite, 0.7f);
    Put(x, y, c, a);
  }
  void Lay(int x, int y, Colour c, float a) {
    if (!light) Put(x, y, c, a);
  }
  void Put(int x, int y, Colour c, float a) {
    a = std::clamp(a, 0.0f, 1.0f);
    if (a <= 0) return;
    auto& o = px(x, y);
    const float v[3] = {c.r, c.g, c.b};
    for (size_t k = 0; k < 3; ++k) o[k] = std::clamp(v[k], 0.0f, 1.0f) * a + o[k] * (1 - a);
    o[3] = a + o[3] * (1 - a);
  }
  Image Done() const {
    Image out;
    out.width = w, out.height = h;
    out.pixels.assign(at.size(), 0);
    auto byte = [](float v) { return static_cast<uint32_t>(std::clamp(v, 0.0f, 1.0f) * 255 + 0.5f); };
    for (size_t i = 0; i < at.size(); ++i)
      if (at[i][3] > 0) out.pixels[i] = byte(at[i][3]) << 24 | byte(at[i][0] / at[i][3]) << 16 | byte(at[i][1] / at[i][3]) << 8 | byte(at[i][2] / at[i][3]);
    return out;
  }
};

// A frame of dark glass with a lit edge: how far inside it a place lies. Sides that are not in the picture lie far away.
struct Frame {
  float x0, y0, x1, y1, cut;
  bool cutUpper = true, cutLower = true;
  float In(float x, float y) const {
    float in = std::min({x - x0, y - y0, x1 - x, y1 - y});
    if (cutUpper) in = std::min(in, ((x - x0) + (y - y0) - cut) * 0.70711f);
    if (cutLower) in = std::min(in, ((x1 - x) + (y1 - y) - cut) * 0.70711f);
    return in;
  }
};

struct Glass { Colour edgeTop, edgeLow, top, low; float body = 0.86f, glow = 0.45f, line = 1.5f; };

Glass PanelGlass(Colour c) {
  return {Mix(c, kWhite, 0.60f), Mix(c, {0, 0, 0}, 0.16f), Mix(kNight, c, 0.26f), Mix(kNight, c, 0.05f)};
}

// `light(y)` 1 at the upper edge, 0 where the glass is darkest; `shade(y)` the same for the edge's colour; `sheen` how much of its light lies on the glass
template <typename Light, typename Shade>
void DrawFrame(Canvas* to, const Frame& f, const Glass& g, float scale, Light light, Shade shade, float sheen = 0) {
  const float line = std::max(1.0f, g.line * scale), glow = 3.2f * scale;
  for (int y = 0; y < to->h; ++y)
    for (int x = 0; x < to->w; ++x) {
      const float px = static_cast<float>(x) + 0.5f, py = static_cast<float>(y) + 0.5f, in = f.In(px, py);
      const float body = std::clamp(in + 0.5f, 0.0f, 1.0f), inner = std::clamp(in - line + 0.5f, 0.0f, 1.0f);
      const Colour edge = Mix(g.edgeLow, g.edgeTop, std::clamp(shade(py), 0.0f, 1.0f));
      if (body < 1 && g.glow > 0) to->Shine(x, y, edge, (1 - body) * g.glow * std::exp(in / glow));
      if (body <= 0) continue;
      if (to->light) to->Shine(x, y, edge, body * (0.30f * std::exp(-in / (4 * scale)) - 0.004f + sheen));
      to->Lay(x, y, Mix(g.low, g.top, std::clamp(light(py), 0.0f, 1.0f)), body * g.body);
      to->Shine(x, y, edge, body - inner);
    }
}

// One sign's coverage at a place (x, y in its 16 units); `px` units to a pixel
float SignAt(const Sign& sign, float x, float y, float px) {
  float cover = 0;
  for (const Stroke& s : sign) {
    const size_t n = s.points.size();
    if (s.width > 0) {
      float best = 1e9f;
      for (size_t i = 0; i + 1 < n; ++i) {
        const float ax = s.points[i][0], ay = s.points[i][1], dx = s.points[i + 1][0] - ax, dy = s.points[i + 1][1] - ay, len = dx * dx + dy * dy;
        const float t = len > 0 ? std::clamp(((x - ax) * dx + (y - ay) * dy) / len, 0.0f, 1.0f) : 0.0f, ex = x - ax - dx * t, ey = y - ay - dy * t;
        best = std::min(best, ex * ex + ey * ey);
      }
      cover = std::max(cover, std::clamp((std::max(s.width, px) * 0.5f - std::sqrt(best)) / px + 0.5f, 0.0f, 1.0f));
    } else if (n > 2) {
      int in = 0;
      for (int k = 0; k < 16; ++k) {
        const float qx = x + (static_cast<float>(k % 4) - 1.5f) * 0.25f * px, qy = y + (static_cast<float>(k / 4) - 1.5f) * 0.25f * px;
        bool inside = false;
        for (size_t i = 0, j = n - 1; i < n; j = i++)
          if ((s.points[i][1] > qy) != (s.points[j][1] > qy) &&
              qx < (s.points[j][0] - s.points[i][0]) * (qy - s.points[i][1]) / (s.points[j][1] - s.points[i][1]) + s.points[i][0])
            inside = !inside;
        in += inside;
      }
      cover = std::max(cover, static_cast<float>(in) / 16);
    }
  }
  return cover;
}

void DrawSign(Canvas* to, const Sign& sign, float cx, float cy, float side, Colour c, float alpha, float glow) {
  const float px = 16 / side;
  for (int y = 0; y < to->h; ++y)
    for (int x = 0; x < to->w; ++x) {
      const float sx = (static_cast<float>(x) + 0.5f - cx) * px + 8, sy = (static_cast<float>(y) + 0.5f - cy) * px + 8;
      if (sx < -3 || sy < -3 || sx > 19 || sy > 19) continue;
      if (glow > 0) to->Shine(x, y, c, SignAt(sign, sx, sy, px * 6) * glow * alpha);
      to->Shine(x, y, c, SignAt(sign, sx, sy, px) * alpha);
    }
}

// The player's own picture in the look's colours: its greys and the metal's blue greys go to the faction's, what has a strong colour of its own keeps it
Image Recoloured(const Image& file, int border, Colour c) {
  Image out;
  out.width = file.width - 2 * border, out.height = file.height - 2 * border;
  if (out.width <= 0 || out.height <= 0) return Image{};
  out.pixels.resize(static_cast<size_t>(out.width) * static_cast<size_t>(out.height));
  for (int y = 0; y < out.height; ++y)
    for (int x = 0; x < out.width; ++x) {
      const uint32_t p = file.pixels[static_cast<size_t>(y + border) * static_cast<size_t>(file.width) + static_cast<size_t>(x + border)];
      const Colour own{static_cast<float>(p >> 16 & 255) / 255, static_cast<float>(p >> 8 & 255) / 255, static_cast<float>(p & 255) / 255};
      const float v = own.r * 0.30f + own.g * 0.59f + own.b * 0.11f, most = std::max({own.r, own.g, own.b}), least = std::min({own.r, own.g, own.b});
      const float strong = most > 0.02f ? std::clamp(((most - least) / most - 0.45f) * 4, 0.0f, 1.0f) * std::clamp(most * 4, 0.0f, 1.0f) : 0.0f;
      const Colour lit{kNight.r * (1 - v) + c.r * v * 0.95f + v * v * v * 0.5f, kNight.g * (1 - v) + c.g * v * 0.95f + v * v * v * 0.5f, kNight.b * (1 - v) + c.b * v * 0.95f + v * v * v * 0.5f};
      const Colour m = Mix(lit, own, strong);
      auto byte = [](float f) { return static_cast<uint32_t>(std::clamp(f, 0.0f, 1.0f) * 255 + 0.5f); };
      out.pixels[static_cast<size_t>(y) * static_cast<size_t>(out.width) + static_cast<size_t>(x)] = (p & 0xff000000u) | byte(m.r) << 16 | byte(m.g) << 8 | byte(m.b);
    }
  return out;
}

float Num(const Op& o, size_t i, float otherwise) { return i < o.args.size() ? static_cast<float>(std::atof(o.args[i].c_str())) : otherwise; }
std::string Word(const Op& o, size_t i, const char* otherwise) { return i < o.args.size() ? o.args[i] : otherwise; }

Glass ButtonGlass(Colour c, State s) {
  Glass g;
  g.line = 1.2f, g.glow = s == State::Over || s == State::ChosenOver ? 0.5f : 0.0f, g.body = 0.92f;
  g.top = Mix(kNight, c, 0.24f), g.low = Mix(kNight, c, 0.10f), g.edgeTop = Mix(c, kWhite, 0.25f), g.edgeLow = Mix(kNight, c, 0.65f);
  if (s == State::Over) g.top = Mix(kNight, c, 0.50f), g.low = Mix(kNight, c, 0.26f), g.edgeTop = Mix(c, kWhite, 0.65f), g.edgeLow = Mix(c, kWhite, 0.15f);
  if (s == State::Down) g.top = Mix(kNight, c, 0.35f), g.low = Mix(kNight, c, 0.60f), g.edgeTop = Mix(c, kWhite, 0.45f), g.edgeLow = Mix(c, kWhite, 0.3f);
  if (s == State::Chosen || s == State::ChosenOver) {
    const float more = s == State::ChosenOver ? 0.15f : 0.0f;
    g.top = Mix(Mix(kNight, c, 0.62f), kWhite, more), g.low = Mix(Mix(kNight, c, 0.38f), kWhite, more), g.edgeTop = Mix(c, kWhite, 0.65f), g.edgeLow = Mix(c, kWhite, 0.25f);
  }
  if (s == State::Off) g.top = Mix(kNight, c, 0.08f), g.low = Mix(kNight, c, 0.04f), g.edgeTop = Mix(kNight, c, 0.30f), g.edgeLow = Mix(kNight, c, 0.22f), g.body = 0.7f;
  return g;
}

// Which of the frame's four sides a picture has. A frame is cut up into pictures in several ways: whole ("all"); nine ("ul um ur ml m mr ll lm lr");
// three one under the other ("top mid bot"); three side by side ("left cen right").
struct Sides { bool l = true, t = true, r = true, b = true; };
Sides SidesOf(const std::string& part) {
  auto any = [&](std::initializer_list<const char*> of) { return std::any_of(of.begin(), of.end(), [&](const char* p) { return part == p; }); };
  return {any({"all", "ul", "ml", "ll", "top", "mid", "bot", "left"}), any({"all", "ul", "um", "ur", "top", "left", "cen", "right"}),
          any({"all", "ur", "mr", "lr", "top", "mid", "bot", "right"}), any({"all", "ll", "lm", "lr", "bot", "left", "cen", "right"})};
}

struct Box { int x0 = 0, y0 = 0, x1 = 0, y1 = 0, w = 0, h = 0; };
// Where the player's own picture is solid: our frame's edge runs there, whatever the faction
Box Solid(const Image& file, int border) {
  Box b;
  b.w = file.width - 2 * border, b.h = file.height - 2 * border;
  b.x0 = b.w, b.y0 = b.h;
  for (int y = 0; y < b.h; ++y)
    for (int x = 0; x < b.w; ++x)
      if (file.pixels[static_cast<size_t>(y + border) * static_cast<size_t>(file.width) + static_cast<size_t>(x + border)] >> 24 > 110)
        b.x0 = std::min(b.x0, x), b.x1 = std::max(b.x1, x + 1), b.y0 = std::min(b.y0, y), b.y1 = std::max(b.y1, y + 1);
  if (b.x1 <= b.x0) b.x0 = b.y0 = 0, b.x1 = b.w, b.y1 = b.h;
  return b;
}

Image Draw(const Rule& rule, State s, Colour c, const Box& solid, int w, int h, float shown, bool lit = false) {
  constexpr float kFar = 1e6f;
  const float W = static_cast<float>(w), H = static_cast<float>(h);
  // (a picture shown smaller than it is: everything in it smaller with it)
  const float scale = std::min({shown, std::max(W / static_cast<float>(solid.w), 0.2f), std::max(H / static_cast<float>(solid.h), 0.2f)});
  // (a place of the picture, counted from its left or upper side, from the other one when it is negative; ~ beyond the side)
  auto place = [&](const Op& o, size_t i, float whole, bool first) {
    const std::string t = Word(o, i, "~");
    if (t == "~") return first ? -kFar : kFar;
    const float v = static_cast<float>(std::atof(t.c_str()));
    return t[0] == '-' ? whole + v * scale : v * scale;
  };
  Canvas to(w, h);
  to.light = lit;
  for (const Op& o : rule.ops) {
    const bool panel = o.kind == "panel", button = o.kind == "button" || o.kind == "thumb";  // (thumb: a button that never lights up)
    if (panel || button) {  // panel|button [part] [cut] [body] [colour]: glass where the player's own picture is solid
      const std::string part = Word(o, 0, "all");
      const Sides has = SidesOf(part);
      const float cut = Num(o, 1, panel ? 11.0f : 6.0f) * scale;
      const Frame f{has.l ? static_cast<float>(solid.x0) * scale : -kFar, has.t ? static_cast<float>(solid.y0) * scale : -kFar,
                    has.r ? W - static_cast<float>(solid.w - solid.x1) * scale : kFar, has.b ? H - static_cast<float>(solid.h - solid.y1) * scale : kFar,
                    cut, has.l && has.t, has.r && has.b};
      const Colour own = Named(Word(o, 3, "f"), c);
      Glass g = panel ? PanelGlass(own) : ButtonGlass(own, o.kind == "thumb" ? State::Up : s);
      g.body = Num(o, 2, g.body);
      const float y0 = has.t ? f.y0 : 0, y1 = has.b ? f.y1 : H, tall = std::max(1.0f, y1 - y0), upper = std::min(34 * scale, tall);
      auto light = [&](float y) {
        if (button) return 1 - (y - y0) / tall;
        return has.t ? std::pow(std::clamp(1 - (y - y0) / upper, 0.0f, 1.0f), 1.5f) : 0.0f;
      };
      auto shade = [&](float y) {
        if (button || (has.t && has.b)) return 1 - (y - y0) / tall * 1.2f;
        return has.t ? 0.4f + 0.6f * std::clamp(1 - (y - y0) / upper, 0.0f, 1.0f) : has.b ? 0.4f * std::clamp((y1 - y) / upper, 0.0f, 1.0f) : 0.4f;
      };
      DrawFrame(&to, f, g, scale, light, shade, button && o.kind != "thumb" ? 0.12f : 0.0f);
    } else if (o.kind == "step") {  // step <x> <y>: the frame is open above y from x on (the build panel's shelf for its tech buttons)
      const float x0 = Num(o, 0, 0) * scale, y0 = Num(o, 1, 0) * scale, top = static_cast<float>(solid.y0) * scale, low = H - static_cast<float>(solid.h - solid.y1) * scale;
      const Glass g = PanelGlass(c);
      const float line = std::max(1.0f, g.line * scale), glow = 3.2f * scale, cut = 9 * scale;
      for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
          const float px = static_cast<float>(x) + 0.5f, py = static_cast<float>(y) + 0.5f;
          const float shelf = std::min({py - top, x0 - px, ((x0 - px) + (py - top) - cut) * 0.70711f}), body = std::max(shelf, py - y0), in = std::min(body, low - py);
          const float on = std::clamp(in + 0.5f, 0.0f, 1.0f), inner = std::clamp(in - line + 0.5f, 0.0f, 1.0f);
          const Colour edge = Mix(g.edgeLow, g.edgeTop, py < y0 + 4 * scale ? std::clamp(1 - 0.6f * (py - top) / (34 * scale), 0.4f, 1.0f) : 0.4f * std::clamp((low - py) / (34 * scale), 0.0f, 1.0f));
          if (on < 1) to.Shine(x, y, edge, (1 - on) * g.glow * std::exp(in / glow));
          if (on <= 0) continue;
          if (lit) to.Shine(x, y, edge, on * (0.30f * std::exp(-in / (4 * scale)) - 0.004f));
          to.Lay(x, y, Mix(g.low, g.top, std::pow(std::clamp(1 - (py - top) / (34 * scale), 0.0f, 1.0f), 1.5f)), on * g.body);
          to.Shine(x, y, edge, on - inner);
        }
    } else if (o.kind == "well" || o.kind == "strip") {  // well|strip <x0> <y0> <x1> <y1> [cut]: a darker field with a thin edge; a lighter band
      const Frame f{place(o, 0, W, true), place(o, 1, H, true), place(o, 2, W, false), place(o, 3, H, false), Num(o, 4, 6) * scale};
      Glass g;
      g.glow = 0, g.line = 1;
      if (o.kind == "well") g.top = Mix(kNight, c, 0.02f), g.low = Mix(kNight, c, 0.06f), g.edgeTop = g.edgeLow = Mix(kNight, c, 0.42f), g.body = 0.72f;
      else g.top = Mix(kNight, c, 0.50f), g.low = Mix(kNight, c, 0.22f), g.edgeTop = g.edgeLow = Mix(kNight, c, 0.55f), g.body = 0.55f;
      const float y0 = std::max(0.0f, f.y0), y1 = std::min(H, f.y1);
      auto down = [&](float y) { return 1 - (y - y0) / std::max(1.0f, y1 - y0); };
      DrawFrame(&to, f, g, scale, down, down);
    } else if (o.kind == "line") {  // line <x0> <y0> <x1> <y1>: a thin line, or a narrow block
      const float x0 = place(o, 0, W, true), y0 = place(o, 1, H, true), x1 = std::max(place(o, 2, W, false), x0 + 1), y1 = std::max(place(o, 3, H, false), y0 + 1);
      for (int y = std::max(0, static_cast<int>(y0)); y < std::min(h, static_cast<int>(std::ceil(y1))); ++y)
        for (int x = std::max(0, static_cast<int>(x0)); x < std::min(w, static_cast<int>(std::ceil(x1))); ++x) to.Shine(x, y, Mix(kNight, c, 0.75f), 0.55f);
    } else if (o.kind == "sign") {  // sign <name> [colour] [share of the solid part]: one of signs.txt in the middle of it
      const auto sign = gSigns.find(Word(o, 0, ""));
      if (sign == gSigns.end()) continue;
      const Colour own = Named(Word(o, 1, "f"), c);
      const float x0 = static_cast<float>(solid.x0) * scale, x1 = W - static_cast<float>(solid.w - solid.x1) * scale, y0 = static_cast<float>(solid.y0) * scale, y1 = H - static_cast<float>(solid.h - solid.y1) * scale;
      const bool bright = s != State::Up && s != State::Off;
      DrawSign(&to, sign->second, (x0 + x1) / 2, (y0 + y1) / 2, std::min(x1 - x0, y1 - y0) * Num(o, 2, 0.62f), Mix(own, kWhite, bright ? 0.72f : 0.15f), s == State::Off ? 0.32f : 1.0f, s == State::Off ? 0.0f : 0.22f);
    } else if (o.kind == "corner") {  // corner <ul|ur|ll|lr>: a lit angle in the picture's corner, for a window's handle
      const std::string at = Word(o, 0, "ul");
      const bool right = at[1] == 'r', low = at[0] == 'l';
      const Colour own = Mix(c, kWhite, s == State::Up ? 0.25f : 0.7f);
      const float x0 = static_cast<float>(solid.x0) * scale, x1 = W - static_cast<float>(solid.w - solid.x1) * scale, y0 = static_cast<float>(solid.y0) * scale, y1 = H - static_cast<float>(solid.h - solid.y1) * scale;
      for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x) {
          const float dx = right ? x1 - static_cast<float>(x) - 0.5f : static_cast<float>(x) + 0.5f - x0, dy = low ? y1 - static_cast<float>(y) - 0.5f : static_cast<float>(y) + 0.5f - y0;
          const float side = std::min(dx, dy), along = std::max(dx, dy) / (22 * scale);
          if (along > 1 || side < -4 * scale) continue;
          const float on = std::clamp(side + 0.5f, 0.0f, 1.0f) * std::clamp(2.2f * scale - side + 0.5f, 0.0f, 1.0f);
          to.Shine(x, y, own, std::max(on, 0.35f * std::exp(-std::fabs(side - 1.1f * scale) / (2.5f * scale))) * std::min(1.0f, (1 - along) * 3));
        }
    } else if (o.kind == "fill") {  // fill <colour> [alpha]: a bar's filling
      const Colour own = Named(Word(o, 0, "f"), c);
      const float y0 = static_cast<float>(solid.y0) * H / static_cast<float>(solid.h), y1 = static_cast<float>(solid.y1) * H / static_cast<float>(solid.h);
      for (int y = 0; y < h; ++y) {
        const float py = static_cast<float>(y) + 0.5f, on = std::clamp(std::min(py - y0, y1 - py) + 0.5f, 0.0f, 1.0f);
        for (int x = 0; x < w; ++x) to.Lay(x, y, Mix(Mix(kNight, own, 0.55f), Mix(own, kWhite, 0.18f * (1 - py / H)), 0.25f + 0.75f * static_cast<float>(x) / W), on * Num(o, 1, 1));
      }
    } else if (o.kind == "flat") {  // flat [share of the faction's colour] [alpha]: one dark colour where the player's picture is solid
      for (int y = 0; y < h; ++y)
        for (int x = 0; x < w; ++x)
          if (static_cast<float>(x) >= static_cast<float>(solid.x0) * scale && static_cast<float>(x) < W - static_cast<float>(solid.w - solid.x1) * scale &&
              static_cast<float>(y) >= static_cast<float>(solid.y0) * H / static_cast<float>(solid.h) && static_cast<float>(y) < static_cast<float>(solid.y1) * H / static_cast<float>(solid.h))
            to.Lay(x, y, Mix(kNight, c, Num(o, 0, 0.05f)), Num(o, 1, 0.8f));
    }
  }
  return to.Done();
}

Image Make(const Vfs* vfs, const std::string& vpath, const std::string& rest, const Rule& rule, Colour c, int border, int w, int h, float scale, bool lit = false) {
  if (rule.ops.front().kind == "clear") {
    Image none;
    none.width = none.height = 1, none.pixels = {0};
    return none;
  }
  const Image& file = LoadTexture(vfs, vpath);
  if (!file.valid()) return Image{};
  if (rule.ops.front().kind == "holo") return Recoloured(file, border, c);
  Box solid = Solid(file, border);
  if (rule.ops.front().kind == "inset") {  // inset <x0> <y0> <x1> <y1>: the edge runs there instead
    const Op& o = rule.ops.front();
    solid.x0 = static_cast<int>(Num(o, 0, 0)), solid.y0 = static_cast<int>(Num(o, 1, 0)), solid.x1 = static_cast<int>(Num(o, 2, 0)), solid.y1 = static_cast<int>(Num(o, 3, 0));
  }
  return Draw(rule, StateOf(rest), c, solid, w, h, scale, lit);
}

// What a picture's light is made of, ready to be drawn in parts
Shine ShineOf(Image picture, float scale) {
  Shine s;
  s.picture = std::move(picture);
  const int w = s.picture.width, h = s.picture.height;
  s.side = std::min(w / 2, static_cast<int>(std::lround(18 * scale)));
  s.middle.assign(static_cast<size_t>(std::max(h, 0)), 0);
  for (int y = 0; y < h; ++y)
    for (int x = 0; x < w; ++x)
      if (s.picture.pixels[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] >> 24 > 2) {
        s.any = true;
        if (x >= s.side && x < w - s.side) { s.middle[static_cast<size_t>(y)] = 1; break; }
      }
  return s;
}

// (thirty steps a second: between two of them nothing is drawn anew)
double Now() { return std::floor(std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count() * 30) / 30; }

// A button or a sign (`own`) has a light of its own, at its own time by its place; the panels share one that runs down the window, every 300 of the interface's
// pixels, so that it goes on from one piece of a frame to the next
void DrawShine(DrawTarget& target, const Shine& s, const Rect& at, uint32_t alpha, bool own) {
  if (!s.any) return;
  const float w = static_cast<float>(s.picture.width), h = static_cast<float>(s.picture.height), tall = at.y1 - at.y0;
  const double now = Now();
  auto band = [&](float middle, float half) {  // (places in the interface's pixels, from the window's top)
    constexpr int kSteps = 8;
    for (int k = 0; k < kSteps; ++k) {
      const float from = middle - half + 2 * half * static_cast<float>(k) / kSteps, to = middle - half + 2 * half * static_cast<float>(k + 1) / kSteps;
      const int y0 = std::clamp(static_cast<int>(std::lround((from - at.y0) / tall * h)), 0, s.picture.height), y1 = std::clamp(static_cast<int>(std::lround((to - at.y0) / tall * h)), 0, s.picture.height);
      if (y1 <= y0) continue;
      const uint32_t tint = 0x00ffffffu | static_cast<uint32_t>(static_cast<float>(alpha) * (1 - std::fabs((static_cast<float>(k) + 0.5f) / kSteps * 2 - 1))) << 24;
      const float top = at.y0 + tall * static_cast<float>(y0) / h, low = at.y0 + tall * static_cast<float>(y1) / h, side = static_cast<float>(s.side), wide = (at.x1 - at.x0) * side / w;
      if (s.side * 2 >= s.picture.width || std::any_of(s.middle.begin() + y0, s.middle.begin() + y1, [](uint8_t v) { return v != 0; })) {
        target.DrawImage(s.picture, Rect{0, static_cast<float>(y0), w, static_cast<float>(y1)}, Rect{at.x0, top, at.x1, low}, tint);
      } else {
        target.DrawImage(s.picture, Rect{0, static_cast<float>(y0), side, static_cast<float>(y1)}, Rect{at.x0, top, at.x0 + wide, low}, tint);
        target.DrawImage(s.picture, Rect{w - side, static_cast<float>(y0), w, static_cast<float>(y1)}, Rect{at.x1 - wide, top, at.x1, low}, tint);
      }
    }
  };
  if (own) {
    const double t = now / 2.6 - at.x0 * 0.0011 - at.y0 * 0.0016;
    const float part = static_cast<float>(t - std::floor(t)), beat = std::round((0.5f - 0.5f * std::cos(part * 6.2831853f)) * 12) / 12;
    if (beat > 0) target.DrawImage(s.picture, Rect{0, 0, w, h}, at, 0x00ffffffu | static_cast<uint32_t>(static_cast<float>(alpha) * 0.25f * beat) << 24);  // (its glow, with the same beat)
    band(at.y0 + tall * (part * 1.6f - 0.3f), std::max(6.0f, tall * 0.25f));
  } else {
    constexpr float kApart = 300, kHalf = 40;
    const double t = now / 3.9;
    const float first = static_cast<float>(t - std::floor(t)) * kApart;
    for (float y = first + kApart * std::floor((at.y0 - kHalf - first) / kApart); y < at.y1 + kHalf; y += kApart)
      if (y + kHalf > at.y0) band(y, kHalf);
  }
}

// (0 to 1: the launcher's two short dips every five seconds)
float Flicker(const Rect& at) {
  const double t = Now() / 5 + at.x0 * 0.00371 + at.y0 * 0.00617, p = t - std::floor(t);
  return p < 0.93 ? 1.0f : p < 0.94 ? 0.7f : p < 0.96 ? 1.0f : p < 0.97 ? 0.82f : 1.0f;
}

const Op* OpOf(const Rule& rule, std::initializer_list<const char*> kinds) {
  for (const Op& o : rule.ops)
    for (const char* kind : kinds)
      if (o.kind == kind) return &o;
  return nullptr;
}
// A button, or a sign by itself
bool Alone(const Rule& rule) { return OpOf(rule, {"button"}) || (OpOf(rule, {"sign"}) && !OpOf(rule, {"panel"})); }

Colour OfArgb(uint32_t v) { return {static_cast<float>(v >> 16 & 255) / 255, static_cast<float>(v >> 8 & 255) / 255, static_cast<float>(v & 255) / 255}; }
uint32_t ToArgb(Colour c, uint32_t alpha) {
  auto byte = [](float v) { return static_cast<uint32_t>(std::clamp(v, 0.0f, 1.0f) * 255 + 0.5f); };
  return alpha << 24 | byte(c.r) << 16 | byte(c.g) << 8 | byte(c.b);
}
// A dark grey (or blue grey) in the faction's night colour, as light as it was; others stay
uint32_t Night(uint32_t colour) {
  const Colour c = OfArgb(colour);
  const float most = std::max({c.r, c.g, c.b}), least = std::min({c.r, c.g, c.b});
  if (most > 0.45f || most - least > 0.14f || c.r > c.b + 0.02f) return colour;
  return ToArgb(Mix(kNight, SkinColour(gSkin), most * 0.8f), colour >> 24);
}

// The rule a picture was drawn by (InterfacePicture asked for it before)
const Rule* KnownRule(const std::string& vpath) {
  const auto known = gRuleOf.find(Vfs::Normalize(vpath));
  const Rule* rule = known == gRuleOf.end() ? nullptr : known->second;
  return !rule || rule->ops.front().kind == "keep" || rule->ops.front().kind == "clear" || rule->ops.front().kind == "holo" ? nullptr : rule;
}
bool Bright(State s) { return s != State::Up && s != State::Off; }

}  // namespace

void SetInterfaceEffects(int effects) { gEffects = effects; }

void DrawInterfaceLight(DrawTarget& target, const Vfs* vfs, const std::string& vpath, int border, int width, int height, const Rect& at, uint32_t tint) {
  if (gFolder.empty() || gEffects < 1 || width < 2 || height < 2 || width > 4096 || height > 4096) return;
  const Rule* rule = KnownRule(vpath);
  if (!rule) return;
  const std::string path = Vfs::Normalize(vpath), rest = path.substr(path.find('/', path.find("/textures/ui/") + 13) + 1);
  const State s = StateOf(rest);
  const bool alone = Alone(*rule);
  if (s == State::Off || (gEffects < 2 && !(alone && Bright(s)))) return;
  const std::string key = path + "|" + std::to_string(border) + "|" + std::to_string(width) + "|" + std::to_string(height);
  auto made = gShine.find(key);
  if (made == gShine.end()) {
    if (gShine.size() > 4000) Retire(gShine);
    made = gShine.emplace(key, ShineOf(Make(vfs, path, rest, *rule, SkinColour(gSkin), border, width, height, target.Scale(), true), target.Scale())).first;
  }
  DrawShine(target, made->second, at, tint >> 24, alone);
}

float InterfaceFlicker(const std::string& vpath, const Rect& at) {
  if (gFolder.empty() || gEffects < 1) return 1;
  const Rule* rule = KnownRule(vpath);
  if (!rule || !Alone(*rule)) return 1;
  const size_t from = vpath.find_last_of('/');
  return Bright(StateOf(from == std::string::npos ? vpath : vpath.substr(from + 1))) ? Flicker(at) : 1;
}

bool DrawInterfaceFill(DrawTarget& target, Rect at, uint32_t colour, float alpha) {
  const float wide = at.x1 - at.x0, tall = at.y1 - at.y0;
  if (gFolder.empty() || wide < 1 || tall < 1 || (colour & 0xffffff) == 0 || colour >> 24 < 0x40 || (wide < 26 && tall < 26)) return false;  // (black: a shade; small: a player's colour)
  const uint32_t tint = 0x00ffffffu | static_cast<uint32_t>(std::lround(alpha * 255)) << 24;
  char name[20];
  std::snprintf(name, sizeof name, "colour/%08x", colour);
  auto known = gRuleOf.find(name);
  if (known == gRuleOf.end()) {
    const Rule* found = nullptr;
    for (const Rule& r : gRules)
      if (r.glob == name) { found = &r; break; }
    known = gRuleOf.emplace(name, found).first;
    if (gLog) Logf(LogLevel::Info, "iface|colour|%s|0|%dx%d|%s", name, static_cast<int>(wide), static_cast<int>(tall), found ? found->ops.back().kind.c_str() : "-");
  }
  const float scale = target.Scale();
  if (const Rule* rule = known->second; rule && tall >= 13) {
    const int w = static_cast<int>(std::lround(wide * scale)), h = static_cast<int>(std::lround(tall * scale));
    const std::string key = std::string(name) + "|" + std::to_string(w) + "|" + std::to_string(h);
    auto made = gMade.find(key);
    auto draw = [&](bool lit) {
      const std::string& s = rule->ops.front().kind == "state" && !rule->ops.front().args.empty() ? rule->ops.front().args[0] : std::string();
      Box all;
      all.w = all.x1 = static_cast<int>(wide), all.h = all.y1 = static_cast<int>(tall);
      return Draw(*rule, s == "over" ? State::Over : s == "sel" ? State::Chosen : s == "dis" ? State::Off : State::Up, SkinColour(gSkin), all, w, h, scale, lit);
    };
    if (made == gMade.end()) {
      if (gMade.size() > 4000) Retire(gMade);
      made = gMade.emplace(key, draw(false)).first;
    }
    target.DrawImage(made->second, Rect{0, 0, static_cast<float>(w), static_cast<float>(h)}, at, tint);
    if (gEffects >= 2 && w > 1 && h > 1) {
      auto shine = gShine.find(key);
      if (shine == gShine.end()) {
        if (gShine.size() > 4000) Retire(gShine);
        shine = gShine.emplace(key, ShineOf(draw(true), scale)).first;
      }
      DrawShine(target, shine->second, at, tint >> 24, Alone(*rule));
    }
    return true;
  }
  const uint32_t night = Night(colour);
  if (night == colour) return false;
  target.FillRect(at, WithAlpha(night, alpha));
  return true;
}

uint32_t InterfaceWriting(uint32_t colour) {
  if (gWriting.empty()) return colour;
  const auto it = gWriting.find(colour | 0xff000000u);
  if (it == gWriting.end()) return colour;
  const uint32_t ours = it->second == "f" ? ToArgb(Mix(SkinColour(gSkin), kWhite, 0.45f), 255) : static_cast<uint32_t>(std::strtoul(it->second.c_str(), nullptr, 16));
  return (ours & 0xffffffu) | (colour & 0xff000000u);
}

uint32_t InterfaceGround(uint32_t colour) { return gFolder.empty() ? colour : Night(colour); }

const std::string& InterfaceFont(const std::string& family) {
  if (gFonts.empty()) return family;
  const auto it = gFonts.find(family);
  return it == gFonts.end() ? family : it->second;
}

bool InterfaceLook() { return !gFolder.empty(); }

void SetInterfaceLook(const Vfs* vfs, const std::string& folder, const std::string& skin) {
  if (!skin.empty()) gSkin = skin;
  Retire(gMade), Retire(gShine), gRuleOf.clear();
  if (folder == gFolder && skin.size() && !gRules.empty() && !gLog) return;  // (only the skin is another)
  gFolder = folder, gRules.clear(), gSigns.clear(), gFonts.clear(), gWriting.clear(), gLog = false;
  if (folder.empty()) return;
  auto read = [&](const char* file, auto line) {
    const auto data = vfs->ReadFile(folder + "/" + file);
    if (!data) return Logf(LogLevel::Warning, "moho64ui: the interface's look %s has no %s", folder.c_str(), file);
    std::istringstream in(*data);
    for (std::string text; std::getline(in, text);) {
      std::istringstream words(text.substr(0, text.find('#')));
      std::vector<std::string> w;
      for (std::string one; words >> one;) w.push_back(one);
      if (!w.empty()) line(w);
    }
  };
  read("look.txt", [&](std::vector<std::string>& w) {
    if (w[0] == "log") gLog = true;
    else if (w[0] == "writing" && w.size() == 3) gWriting[static_cast<uint32_t>(std::strtoul(w[1].c_str(), nullptr, 16)) | 0xff000000u] = w[2];
    else if (w[0] == "font" && w.size() == 3) {  // font <the scripts'> <ours>, _ for a space
      for (std::string& f : w) std::replace(f.begin(), f.end(), '_', ' ');
      gFonts[w[1]] = w[2];
    }
    else if (w.size() > 1) {  // <path> <what> [...] ; <what> [...] ; ...
      Rule r{w[0], {}};
      for (size_t i = 1; i < w.size(); ++i)
        if (i == 1 || w[i - 1] == ";") r.ops.push_back({w[i], {}});
        else if (w[i] != ";") r.ops.back().args.push_back(w[i]);
      gRules.push_back(std::move(r));
    }
  });
  read("signs.txt", [&](std::vector<std::string>& w) {  // <name> <width, 0 filled> x,y x,y ...
    if (w.size() < 3) return;
    Stroke s;
    s.width = static_cast<float>(std::atof(w[1].c_str()));
    for (size_t i = 2; i < w.size(); ++i)
      if (const size_t comma = w[i].find(','); comma != std::string::npos) s.points.push_back({static_cast<float>(std::atof(w[i].c_str())), static_cast<float>(std::atof(w[i].c_str() + comma + 1))});
    gSigns[w[0]].push_back(std::move(s));
  });
  Logf(LogLevel::Info, "moho64ui: the interface's look %s: %d rules, %d signs", folder.c_str(), static_cast<int>(gRules.size()), static_cast<int>(gSigns.size()));
}

const Image* InterfacePicture(const Vfs* vfs, const std::string& vpath, int border, int width, int height, float scale) {
  if (gFolder.empty() || width < 1 || height < 1 || width > 4096 || height > 4096) return nullptr;
  std::string path = Vfs::Normalize(vpath);
  constexpr const char* kUi = "/textures/ui/";
  const size_t at = path.find(kUi);
  if (at == std::string::npos) return nullptr;
  const size_t from = at + 13, slash = path.find('/', from);
  if (slash == std::string::npos) return nullptr;
  const std::string skin = path.substr(from, slash - from), rest = path.substr(slash + 1);
  auto known = gRuleOf.find(path);
  if (known == gRuleOf.end()) {
    const Rule* found = nullptr;
    for (const Rule& r : gRules)
      if (r.glob[0] == '@' ? Glob(r.glob.c_str() + 1, (skin + "/" + rest).c_str()) : Glob(r.glob.c_str(), rest.c_str())) { found = &r; break; }
    known = gRuleOf.emplace(path, found).first;
    if (gLog) Logf(LogLevel::Info, "iface|%s|%s|%d|%dx%d|%s", skin.c_str(), rest.c_str(), border, width, height, found ? found->ops.front().kind.c_str() : "-");
  }
  const Rule* rule = known->second;
  if (!rule || rule->ops.front().kind == "keep") return nullptr;
  const std::string& kind = rule->ops.front().kind;
  const std::string key = path + "|" + std::to_string(border) + "|" + (kind == "holo" || kind == "clear" ? std::string() : std::to_string(width) + "|" + std::to_string(height));
  auto made = gMade.find(key);
  if (made == gMade.end()) {
    if (gMade.size() > 4000) Retire(gMade);  // (a window pulled to many sizes)
    made = gMade.emplace(key, Make(vfs, path, rest, *rule, SkinColour(gSkin), border, width, height, scale)).first;
  }
  return made->second.valid() ? &made->second : nullptr;
}

}  // namespace moho::ui
