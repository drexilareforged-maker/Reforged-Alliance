#include "sim/terrain.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>

#include "core/log.h"

namespace moho {
namespace {

struct Reader {
  const std::string& d;
  size_t p = 0;
  bool ok = true;
  bool Need(size_t n) {
    if (!ok || p + n > d.size()) ok = false;
    return ok;
  }
  template <class T>
  T Get() {
    T v{};
    if (Need(sizeof(T))) {
      std::memcpy(&v, d.data() + p, sizeof(T));
      p += sizeof(T);
    }
    return v;
  }
  float F() { return Get<float>(); }
  int32_t I() { return Get<int32_t>(); }
  void Skip(size_t n) {
    if (Need(n)) p += n;
  }
  void SkipF(int n) { Skip(4 * static_cast<size_t>(n)); }
  std::string S() {
    size_t e = ok ? d.find('\0', p) : std::string::npos;
    if (e == std::string::npos) {
      ok = false;
      return {};
    }
    std::string s = d.substr(p, e - p);
    p = e + 1;
    return s;
  }
  void SkipBlob() {
    int32_t n = I();
    if (n < 0) ok = false;
    else Skip(static_cast<size_t>(n));
  }
};

}  // namespace

// (TerrainMap::heightStamp: process-wide, so that two maps, or one address used twice, never share a stamp)
static uint64_t NextHeightStamp() {
  static std::atomic<uint64_t> next{0};
  return ++next;
}

// [scmap0] (2026-12-21, a player's 81 km map, version 53: its texture mask blob and its water map blob have a size field of 0
// and a zero DDS header, yet keep their full space, 128 + width * height bytes and 4 + 128 + width/2 * height/2 bytes after
// a water map count of 0; read by their sizes the parse lands about 21 MB early and fails "bad prop count".) The parse
// below is tried first and is the only one a file that reads to its end by it ever gets. Only when it fails, or leaves bytes
// over, and the texture mask's size field is 0, the zero-size layout is tried: kept only if it ends exactly at the file's
// end. The stratum masks of such a file are empty (the picture's reader draws them black).
bool TerrainMap::Load(const std::string& data, std::string* error) {
  LoadProbe probe;
  const bool ok = LoadAs(data, error, false, &probe);
  if (!probe.zeroMask || (ok && probe.end == data.size())) return ok;
  std::string why;
  if (LoadAs(data, &why, true, nullptr)) {
    Logf(LogLevel::Info, "moho64: the map's texture mask and water map have size 0 (version 53): read by the zero-size layout, to the file's end");
    if (error) error->clear();
    return true;
  }
  if (ok) LoadAs(data, error, false, &probe);  // (it read, with bytes left over: that is what it stays)
  return ok;
}

bool TerrainMap::LoadAs(const std::string& data, std::string* error, bool zeroMasks, LoadProbe* probe) {
  Reader r{data};
  props.clear();
  auto fail = [&](const char* what) {
    if (error) *error = std::string(what) + " at byte " + std::to_string(r.p);
    return false;
  };
  if (data.compare(0, 4, "Map\x1a") != 0) return fail("not an scmap file");
  r.Skip(4);
  r.SkipF(5);         // version major, magic, 2, width, height (floats)
  r.Skip(4 + 2);      // 0, 0
  r.SkipBlob();       // preview image (DDS)
  version_ = r.I();
  // [launch2] (2026-12-14, PR-59: a popular community map failed here, "unsupported scmap version") 53 (the first game's
  // maps and many old custom ones), 56 (Forged Alliance's), 59 and 60 (newer editors'), read by the same rules as the
  // picture's reader (render/scmap.cpp): 53 differs in five places, each marked; above 56 one number more after the
  // minimap colours; 60 adds the sky box. A version outside these says which, so the player is told the map's fault.
  if (version_ != 53 && version_ != 56 && version_ != 59 && version_ != 60)
    return fail(("unsupported scmap version " + std::to_string(version_)).c_str());
  const bool old = version_ < 56;
  width_ = r.I();
  height_ = r.I();
  heightScale_ = r.F();
  if (!r.ok || width_ <= 0 || height_ <= 0 || width_ > 8192 || height_ > 8192) return fail("bad heightfield size");
  size_t n = static_cast<size_t>(width_ + 1) * static_cast<size_t>(height_ + 1);
  if (!r.Need(n * 2)) return fail("truncated heightfield");
  heights_.resize(n);
  std::memcpy(heights_.data(), data.data() + r.p, n * 2);
  heightStamp_ = NextHeightStamp();
  r.p += n * 2;
  if (!old) r.Skip(1);  // (53: no such byte)
  r.S();  // terrain shader
  r.S();  // background
  r.S();  // sky cubemap
  if (old) r.S();  // (53: one environment cubemap, unnamed, and no count)
  int cubemaps = old ? 0 : r.I();
  for (int i = 0; i < cubemaps && r.ok; ++i) {
    r.S();
    r.S();
  }
  r.SkipF(1 + 3 + 3 + 3 + 3 + 4 + 1 + 3 + 2);  // lighting, specular, bloom, fog
  hasWater = r.Get<uint8_t>() != 0;
  waterElevation = r.F();
  waterElevationDeep = r.F();
  waterElevationAbyss = r.F();
  r.SkipF(3 + 2 + 5 + 2 + 3 + 3 + 2);  // surface colour ... sun glow
  r.S();
  r.S();          // water cubemap, ramp
  r.SkipF(4);     // normal repeats
  for (int i = 0; i < 4 && r.ok; ++i) {
    r.SkipF(2);
    r.S();
  }
  int waves = r.I();
  for (int i = 0; i < waves && r.ok; ++i) {
    r.S();
    r.S();
    r.SkipF(3 + 1 + 3 + 10);
  }
  if (old) {
    // (53: no minimap colours; a tile set's name, then its layers, each two pictures and two scales)
    r.S();
    int layers = r.I();
    if (layers < 0 || layers > 32) return fail("bad layer count");
    for (int i = 0; i < layers && r.ok; ++i) {
      r.S();
      r.S();
      r.SkipF(2);
    }
  } else {
    r.SkipF(6);                       // minimap contour interval and colours
    if (version_ > 56) r.SkipF(1);    // (59, 60: one number more)
    for (int i = 0; i < 10 + 9 && r.ok; ++i) {  // albedo + normal stratums
      r.S();
      r.SkipF(1);
    }
  }
  r.SkipF(2);
  int decals = r.I();
  for (int i = 0; i < decals && r.ok; ++i) {
    r.SkipF(2);
    int tex = r.I();
    for (int t = 0; t < tex && r.ok; ++t) r.SkipBlob();
    r.SkipF(3 + 3 + 3 + 2 + 1);
  }
  int groups = r.I();
  for (int i = 0; i < groups && r.ok; ++i) {
    r.SkipF(1);
    r.S();
    int m = r.I();
    r.SkipF(m);
  }
  r.SkipF(2);  // normal map size
  int normals = r.I();
  for (int i = 0; i < normals && r.ok; ++i) r.SkipBlob();
  if (old) r.SkipF(1);  // (53: one number more, and one texture mask only)
  size_t half = static_cast<size_t>(width_ / 2) * static_cast<size_t>(height_ / 2);
  if (zeroMasks) {  // [scmap0] the size 0 layout (only reached for a version 53 file whose mask size field is 0)
    if (r.I() != 0) return fail("texture mask size is not 0");
    r.Skip(128 + static_cast<size_t>(width_) * static_cast<size_t>(height_));  // (a zero header, then the mask's bytes)
    if (r.I() != 0) return fail("water map count is not 0");
    r.Skip(4 + 128 + half);  // (one water map: a size field of 0, a zero header, its bytes)
  } else {
    if (probe && old && r.ok && r.p + 4 <= data.size()) {
      int32_t first = 0;
      std::memcpy(&first, data.data() + r.p, 4);
      probe->zeroMask = first == 0;
    }
    r.SkipBlob();             // texture mask low
    if (!old) r.SkipBlob();   // texture mask high
    int watermaps = r.I();
    for (int i = 0; i < watermaps && r.ok; ++i) r.SkipBlob();
  }
  r.Skip(half * 3);  // foam, flatness, depth bias masks
  size_t cells = static_cast<size_t>(width_) * static_cast<size_t>(height_);
  if (!r.Need(cells)) return fail("truncated terrain types");
  types_.assign(data.begin() + static_cast<std::ptrdiff_t>(r.p), data.begin() + static_cast<std::ptrdiff_t>(r.p + cells));
  r.p += cells;
  if (version_ >= 60) {  // sky box
    r.SkipF(3 + 1 + 1 + 1);
    r.Skip(8);
    r.SkipF(1 + 3 + 3 + 1);
    r.S();
    r.S();
    int planets = r.I();
    r.SkipF(10 * std::max(0, planets));
    r.Skip(3);
    r.SkipF(1 + 3);
    r.S();
    int layers = r.I();
    r.SkipF(5 * std::max(0, layers));
    r.SkipF(1);
  }
  if (!r.ok) return fail("truncated before props");
  int nprops = r.I();
  if (nprops < 0) return fail("bad prop count");
  props.reserve(static_cast<size_t>(nprops));
  for (int i = 0; i < nprops && r.ok; ++i) {
    MapProp mp;
    mp.blueprint = r.S();
    mp.position = {r.F(), r.F(), r.F()};
    for (float& v : mp.rotation) v = r.F();
    mp.scale = {r.F(), r.F(), r.F()};
    props.push_back(std::move(mp));
  }
  if (!r.ok) return fail("truncated props");
  if (probe) probe->end = r.p;
  if (zeroMasks && r.p != data.size()) return fail("the zero-size layout does not end at the file's end");
  return true;
}

float TerrainMap::HeightAt(int x, int z) const {
  x = std::clamp(x, 0, width_);
  z = std::clamp(z, 0, height_);
  return heights_[static_cast<size_t>(z) * (width_ + 1) + x] * heightScale_;
}

void TerrainMap::SetHeightAt(int x, int z, float h) {
  if (x < 0 || z < 0 || x > width_ || z > height_) return;
  float v = std::clamp(h / heightScale_, 0.0f, 65535.0f);
  heights_[static_cast<size_t>(z) * (width_ + 1) + x] = static_cast<uint16_t>(static_cast<int>(v));
  ++changes_;
  heightStamp_ = NextHeightStamp();
}

bool TerrainMap::WouldChangeHeights(int x0, int z0, int x1, int z1, float h) const {
  const float v = std::clamp(h / heightScale_, 0.0f, 65535.0f);  // (as SetHeightAt stores it)
  const uint16_t raw = static_cast<uint16_t>(static_cast<int>(v));
  for (int z = std::max(z0, 0); z <= std::min(z1, height_); ++z)
    for (int x = std::max(x0, 0); x <= std::min(x1, width_); ++x)
      if (heights_[static_cast<size_t>(z) * (width_ + 1) + x] != raw) return true;
  return false;
}

void TerrainMap::NoteHeightChange(int x0, int z0, int x1, int z1) {
  x0 = std::max(x0, 0);
  z0 = std::max(z0, 0);
  x1 = std::min(x1, width_);
  z1 = std::min(z1, height_);
  if (x0 > x1 || z0 > z1) return;
  heightChanges_.push_back({x0, z0, x1, z1});
}

float TerrainHeightOf(const uint16_t* raw, int w, int h, float scale, float x, float z) {
  if (!raw) return 0;
  auto at = [&](int ix, int iz) {  // TerrainMap::HeightAt
    ix = std::clamp(ix, 0, w);
    iz = std::clamp(iz, 0, h);
    return raw[static_cast<size_t>(iz) * (w + 1) + ix] * scale;
  };
  return TerrainHeightBilinear(at, x, z);
}

float TerrainMap::TerrainHeight(float x, float z) const {
  if (heights_.empty()) return 0;
  return TerrainHeightOf(heights_.data(), width_, height_, heightScale_, x, z);
}

float TerrainMap::SurfaceHeight(float x, float z) const {
  float h = TerrainHeight(x, z);
  return hasWater ? std::max(h, waterElevation) : h;
}

uint8_t TerrainMap::TerrainType(int x, int z) const {
  if (types_.empty()) return 0;
  x = std::clamp(x, 0, width_ - 1);
  z = std::clamp(z, 0, height_ - 1);
  return types_[static_cast<size_t>(z) * width_ + x];
}

void TerrainMap::SetTerrainType(int x, int z, uint8_t t) {
  if (x < 0 || z < 0 || x >= width_ || z >= height_ || types_.empty()) return;
  types_[static_cast<size_t>(z) * width_ + x] = t;
}

}  // namespace moho
