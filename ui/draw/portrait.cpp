#include "portrait.h"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <map>
#include <memory>

#include "render/icons.h"

namespace moho::ui {
namespace {

bool gOn = false;
int gEffects = 2;
std::string gSet;
struct Colour { float r, g, b; };
constexpr const char* kFolder = "/icons/units/";

std::string FileOf(const std::string& vpath) {
  const size_t at = vpath.rfind('/');
  std::string name = at == std::string::npos ? vpath : vpath.substr(at + 1);
  for (char& c : name) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return name;
}

// (a unit's id says whose it is by its second letter: uel0201, xsb1302, brl0402; the launcher's four colours, and its cyan for any other)
Colour FactionColour(const std::string& file) {
  switch (file.size() > 1 ? file[1] : ' ') {
    case 'e': return {74 / 255.0f, 144 / 255.0f, 1.0f};
    case 'r': return {1.0f, 64 / 255.0f, 56 / 255.0f};
    case 'a': return {52 / 255.0f, 214 / 255.0f, 112 / 255.0f};
    case 's': return {1.0f, 196 / 255.0f, 52 / 255.0f};
    default: return {90 / 255.0f, 205 / 255.0f, 1.0f};
  }
}

// One plane stretched to another size: a cubic, widened where it is made smaller, so that nothing of the picture is skipped
std::vector<float> Resized(const std::vector<float>& from, int fw, int fh, int w, int h) {
  auto cubic = [](float x) {
    x = std::abs(x);
    return x < 1 ? (1.5f * x - 2.5f) * x * x + 1 : x < 2 ? ((-0.5f * x + 2.5f) * x - 4) * x + 2 : 0.0f;
  };
  auto along = [&](const std::vector<float>& in, int n, int lines, int to, bool rows) {
    std::vector<float> out(static_cast<size_t>(to) * static_cast<size_t>(lines));
    const float scale = static_cast<float>(n) / static_cast<float>(to), wide = std::max(scale, 1.0f);
    for (int i = 0; i < to; ++i) {
      const float middle = (static_cast<float>(i) + 0.5f) * scale - 0.5f;
      const int a = static_cast<int>(std::ceil(middle - 2 * wide)), b = static_cast<int>(std::floor(middle + 2 * wide));
      std::vector<float> weight;
      float sum = 0;
      for (int k = a; k <= b; ++k) weight.push_back(cubic((static_cast<float>(k) - middle) / wide)), sum += weight.back();
      for (int line = 0; line < lines; ++line) {
        float v = 0;
        for (int k = a; k <= b; ++k) {
          const int at = std::clamp(k, 0, n - 1);
          v += weight[static_cast<size_t>(k - a)] * in[rows ? static_cast<size_t>(line) * static_cast<size_t>(n) + static_cast<size_t>(at) : static_cast<size_t>(at) * static_cast<size_t>(lines) + static_cast<size_t>(line)];
        }
        out[rows ? static_cast<size_t>(line) * static_cast<size_t>(to) + static_cast<size_t>(i) : static_cast<size_t>(i) * static_cast<size_t>(lines) + static_cast<size_t>(line)] = v / sum;
      }
    }
    return out;
  };
  return along(along(from, fw, fh, w, true), fh, w, h, false);
}

std::vector<float> Blurred(const std::vector<float>& from, int w, int h, float sigma) {
  const int r = std::max(1, static_cast<int>(std::ceil(sigma * 3)));
  std::vector<float> weight;
  float sum = 0;
  for (int k = -r; k <= r; ++k) weight.push_back(std::exp(-static_cast<float>(k * k) / (2 * sigma * sigma))), sum += weight.back();
  std::vector<float> mid(from.size()), out(from.size());
  for (int y = 0; y < h; ++y)
    for (int x = 0; x < w; ++x) {
      float v = 0;
      for (int k = -r; k <= r; ++k)
        if (x + k >= 0 && x + k < w) v += weight[static_cast<size_t>(k + r)] * from[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x + k)];
      mid[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] = v / sum;
    }
  for (int y = 0; y < h; ++y)
    for (int x = 0; x < w; ++x) {
      float v = 0;
      for (int k = -r; k <= r; ++k)
        if (y + k >= 0 && y + k < h) v += weight[static_cast<size_t>(k + r)] * mid[static_cast<size_t>(y + k) * static_cast<size_t>(w) + static_cast<size_t>(x)];
      out[static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)] = v / sum;
    }
  return out;
}

bool Make(const Image& file, const std::string& name, PortraitKind kind, int border, int w, int h, bool lit, Image* out) {
  const int fw = file.width - 2 * border, fh = file.height - 2 * border;
  if (fw <= 0 || fh <= 0) return false;
  const size_t count = static_cast<size_t>(w) * static_cast<size_t>(h);
  const float size = static_cast<float>(std::min(w, h)), unit = size / 128;  // (the look was drawn at 128 pixels)
  const Colour faction = FactionColour(name);
  const float c[3] = {faction.r, faction.g, faction.b}, deep[3] = {0.028f, 0.047f, 0.085f};
  std::vector<float> light, alpha, halo;
  float darkest = 0.08f, brightest = 0.6f;
  if (kind == PortraitKind::Unit) {
    std::vector<float> lit(static_cast<size_t>(fw) * static_cast<size_t>(fh)), seen(lit.size());  // (brightness times alpha: no colour from where nothing is)
    for (int y = 0; y < fh; ++y)
      for (int x = 0; x < fw; ++x) {
        const uint32_t px = file.pixels[static_cast<size_t>(y + border) * static_cast<size_t>(file.width) + static_cast<size_t>(x + border)];
        const size_t at = static_cast<size_t>(y) * static_cast<size_t>(fw) + static_cast<size_t>(x);
        seen[at] = static_cast<float>(px >> 24) / 255;
        lit[at] = (static_cast<float>(px >> 16 & 255) * 0.30f + static_cast<float>(px >> 8 & 255) * 0.59f + static_cast<float>(px & 255) * 0.11f) / 255 * seen[at];
      }
    // Each picture's own range of brightness is spread over the hologram's (a pale building would be one white patch, a dark walker one dark one)
    std::vector<float> all;
    for (size_t at = 0; at < seen.size(); ++at)
      if (seen[at] > 0.6f) all.push_back(lit[at] / seen[at]);
    if (all.size() > 16) {
      std::sort(all.begin(), all.end());
      darkest = all[all.size() * 4 / 100], brightest = std::max(all[all.size() * 97 / 100], darkest + 0.25f);
    }
    light = Resized(lit, fw, fh, w, h), alpha = Resized(seen, fw, fh, w, h);
    halo = Blurred(alpha, w, h, std::max(2.2f * unit, 0.8f));
  }
  out->width = w, out->height = h;
  out->pixels.assign(count, 0);
  const float margin = std::max(3 * unit, 1.0f), cut = 16 * unit, rim = std::max(2.5f * unit, 1.0f), glow = 5 * unit;
  const float right = static_cast<float>(w) - margin, low = static_cast<float>(h) - margin;
  const int lines = std::max(2, static_cast<int>(std::lround(4 * unit)));
  for (int y = 0; y < h; ++y)
    for (int x = 0; x < w; ++x) {
      const size_t i = static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x);
      const float px = static_cast<float>(x) + 0.5f, py = static_cast<float>(y) + 0.5f;
      // how deep inside the frame: its four sides and its two cut corners, top left and bottom right
      const float in = std::min({px - margin, py - margin, right - px, low - py, ((px - margin) + (py - margin) - cut) * 0.70711f, ((right - px) + (low - py) - cut) * 0.70711f});
      const float body = std::clamp(in + 0.5f, 0.0f, 1.0f), inner = std::clamp(in - rim + 0.5f, 0.0f, 1.0f), edge = body - inner;
      float o[4] = {0, 0, 0, 0};  // premultiplied
      auto lay = [&](float r, float g, float b, float a) {
        a = std::clamp(a, 0.0f, 1.0f);
        const float v[3] = {r, g, b};
        for (int k = 0; k < 3; ++k) o[k] = std::clamp(v[k], 0.0f, 1.0f) * a + o[k] * (1 - a);
        o[3] = a + o[3] * (1 - a);
      };
      const float near = 0.5f * std::erfc(-in / (glow * 1.41421f));
      const float v01 = py / static_cast<float>(h), u01 = px / static_cast<float>(w);
      const float spot = std::clamp(1 - std::sqrt((v01 - 0.55f) * (v01 - 0.55f) + (u01 - 0.5f) * (u01 - 0.5f)) * 1.6f, 0.0f, 1.0f);
      const float scan = y % lines >= (lines + 1) / 2 ? 0.86f : 1.0f;
      if (lit) {  // (the light band's: the edge most, the picture by its own light and dark, the glass a little)
        const float a = std::clamp(alpha[i], 0.0f, 1.0f), bright = alpha[i] > 0.004f ? std::clamp(light[i] / alpha[i], 0.0f, 1.0f) : 0.0f;
        const float v = std::clamp((bright - darkest) / (brightest - darkest), 0.0f, 1.0f);
        lay(c[0] * 0.3f + 0.7f, c[1] * 0.3f + 0.7f, c[2] * 0.3f + 0.7f, std::max({edge, a * inner * (0.28f + 0.6f * v), inner * 0.20f}));
      } else if (kind != PortraitKind::Unit) {  // the glass under the unit's picture: dark, lighter under the mouse, lightest pressed
        const float more = kind == PortraitKind::GroundOver ? 1.0f : kind == PortraitKind::GroundDown ? 1.5f : 0.0f;
        if (more > 0) lay(0.75f, 0.88f, 1.0f, near * 0.8f);
        lay(deep[0] + 0.14f * more, deep[1] + 0.22f * more, deep[2] + 0.34f * more, body);
      } else {
        const float a = std::clamp(alpha[i], 0.0f, 1.0f), bright = alpha[i] > 0.004f ? std::clamp(light[i] / alpha[i], 0.0f, 1.0f) : 0.0f;
        lay(c[0], c[1], c[2], near * 0.45f * (1 - body));
        const float deeper = 1 + spot * 1.6f;
        lay((deep[0] + c[0] * 0.13f) * deeper, (deep[1] + c[1] * 0.13f) * deeper, (deep[2] + c[2] * 0.13f) * deeper, body * 0.6f);
        lay(c[0] * 0.5f + 0.5f, c[1] * 0.5f + 0.5f, c[2] * 0.5f + 0.5f, std::clamp(halo[i] * 1.5f - a, 0.0f, 1.0f) * inner * 0.75f);
        const float v = std::clamp((bright - darkest) / (brightest - darkest), 0.0f, 1.0f);
        float pic[3];
        for (int k = 0; k < 3; ++k) pic[k] = (c[k] * (0.22f + v * 0.85f) + v * v * v * 0.55f) * scan;
        lay(pic[0], pic[1], pic[2], a * inner);
        const float t = std::clamp((v01 - 0.1f) / 0.8f, 0.0f, 1.0f);
        float line[3];
        for (int k = 0; k < 3; ++k) line[k] = ((1 + (c[k] - 1) * 0.5f) * (1 - t) + (1 + (c[k] - 1) * 0.9f) * t) * scan;
        lay(line[0], line[1], line[2], edge);
      }
      if (o[3] <= 0) continue;
      auto byte = [](float v) { return static_cast<uint32_t>(std::clamp(v, 0.0f, 1.0f) * 255 + 0.5f); };
      out->pixels[i] = byte(o[3]) << 24 | byte(o[0] / o[3]) << 16 | byte(o[1] / o[3]) << 8 | byte(o[2] / o[3]);
    }
  return true;
}

}  // namespace

void SetPortraitLook(bool on, int effects, const std::string& iconSet) { gOn = on, gEffects = effects, gSet = iconSet; }
bool SymbolSetOn() { return !gSet.empty(); }
bool PortraitLook() { return gOn; }
int PortraitEffects() { return gOn ? gEffects : 0; }

PortraitKind PortraitKindOf(const std::string& vpath) {
  const size_t at = vpath.rfind('/');
  const size_t folder = std::char_traits<char>::length(kFolder);
  if (at == std::string::npos || at + 1 < folder) return PortraitKind::None;
  for (size_t i = 0; i < folder; ++i)
    if (std::tolower(static_cast<unsigned char>(vpath[at + 1 - folder + i])) != kFolder[i]) return PortraitKind::None;
  const std::string file = FileOf(vpath);
  auto ends = [&](const char* with) {
    const std::string w = with;
    return file.size() > w.size() && file.compare(file.size() - w.size(), w.size(), w) == 0;
  };
  if (ends("_icon.dds")) return PortraitKind::Unit;
  for (const char* back : {"land_", "air_", "sea_", "amph_"})
    if (file.rfind(back, 0) == 0) return ends("_up.dds") ? PortraitKind::Ground : ends("_over.dds") ? PortraitKind::GroundOver : ends("_down.dds") ? PortraitKind::GroundDown : PortraitKind::None;
  return PortraitKind::None;
}

const Image* SymbolPicture(const Vfs* vfs, const std::string& vpath, const std::string& portrait, int cell, Rect* drawn) {
  if (gSet.empty() || cell < 16 || cell > 128 || vpath.find("/strategicicons/") == std::string::npos) return nullptr;
  std::string name = FileOf(vpath);
  const size_t last = name.rfind('_');
  if (last == std::string::npos || name.rfind("icon_", 0) != 0) return nullptr;  // (pause_rest, stunned_rest: marks, no units' symbols)
  name.resize(last);
  std::string unit = portrait.empty() ? std::string() : FileOf(portrait);
  if (const size_t end = unit.rfind("_icon.dds"); end != std::string::npos) unit.resize(end);
  static std::unique_ptr<render::StrategicIcons> icons;
  static std::string folder;
  struct Made { Image picture; Rect drawn; };
  static std::map<std::string, Made> made;
  if (!icons || folder != gSet) icons = std::make_unique<render::StrategicIcons>(nullptr, vfs), icons->UseSet(folder = gSet, 0), made.clear();
  const std::string key = name + "|" + unit + "|" + std::to_string(cell);
  auto found = made.find(key);
  if (found == made.end()) {
    Made one;
    Image& picture = one.picture;
    const Colour c = FactionColour(unit);
    const float color[3] = {c.r, c.g, c.b};
    if (icons->SetPicture(name, unit, color, cell, &picture.pixels)) {
      picture.width = picture.height = cell;
      int x0 = cell, y0 = cell, x1 = 0, y1 = 0;  // (its lines, not the soft light around them)
      for (int y = 0; y < cell; ++y)
        for (int x = 0; x < cell; ++x)
          if (picture.pixels[static_cast<size_t>(y) * static_cast<size_t>(cell) + static_cast<size_t>(x)] >> 24 >= 128) x0 = std::min(x0, x), y0 = std::min(y0, y), x1 = std::max(x1, x + 1), y1 = std::max(y1, y + 1);
      if (x1 > x0) one.drawn = Rect{static_cast<float>(x0), static_cast<float>(y0), static_cast<float>(x1), static_cast<float>(y1)};
    }
    found = made.emplace(key, std::move(one)).first;
  }
  *drawn = found->second.drawn;
  return found->second.picture.valid() ? &found->second.picture : nullptr;
}

const Image* PortraitPicture(const Vfs* vfs, const std::string& vpath, int border, int width, int height, bool lit) {
  if (width < 12 || height < 12 || width > 512 || height > 512) return nullptr;
  static std::map<std::string, Image> made;  // (by file and size: a handful of sizes in a game)
  const PortraitKind kind = PortraitKindOf(vpath);
  if (kind == PortraitKind::None || (lit && kind != PortraitKind::Unit)) return nullptr;
  const std::string key = (lit ? "lit|" : "") + vpath + "|" + std::to_string(border) + "|" + std::to_string(width) + "|" + std::to_string(height);
  auto found = made.find(key);
  if (found == made.end()) {
    Image picture;
    const Image& file = LoadTexture(vfs, vpath);
    if (file.valid()) Make(file, FileOf(vpath), kind, border, width, height, lit, &picture);
    found = made.emplace(key, std::move(picture)).first;
  }
  return found->second.valid() ? &found->second : nullptr;
}

}  // namespace moho::ui
