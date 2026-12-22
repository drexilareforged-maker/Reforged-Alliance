#include "scmap.h"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "log_print.h"  // [logsink] (the last include: its printf / fprintf macros)

namespace render {
namespace {

struct Reader {
  std::string_view d;
  size_t p = 0;
  bool ok = true;

  bool Need(size_t n) {
    if (!ok || n > d.size() || p > d.size() - n) ok = false;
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
  Vec2 V2() {
    float x = F(), y = F();
    return {x, y};
  }
  Vec3 V3() {
    float x = F(), y = F(), z = F();
    return {x, y, z};
  }
  void Skip(size_t n) {
    if (Need(n)) p += n;
  }
  std::string S() {  // zero-terminated
    size_t e = ok ? d.find('\0', p) : std::string_view::npos;
    if (e == std::string_view::npos) {
      ok = false;
      return {};
    }
    std::string s(d.substr(p, e - p));
    p = e + 1;
    return s;
  }
  std::string Blob() {  // length, bytes
    int32_t n = I();
    if (n < 0 || !Need(static_cast<size_t>(n))) {
      ok = false;
      return {};
    }
    std::string s(d.substr(p, static_cast<size_t>(n)));
    p += static_cast<size_t>(n);
    return s;
  }
};

}  // namespace

float MapData::HeightAt(int x, int z) const {
  if (heights.empty()) return 0;
  x = std::clamp(x, 0, width);
  z = std::clamp(z, 0, height);
  return static_cast<float>(heights[static_cast<size_t>(z) * static_cast<size_t>(width + 1) + static_cast<size_t>(x)]) * heightScale;
}

float MapData::Height(float x, float z) const {
  float fx = std::floor(x), fz = std::floor(z);
  int ix = static_cast<int>(fx), iz = static_cast<int>(fz);
  float tx = x - fx, tz = z - fz;
  float a = HeightAt(ix, iz) + (HeightAt(ix, iz + 1) - HeightAt(ix, iz)) * tz;
  float b = HeightAt(ix + 1, iz) + (HeightAt(ix + 1, iz + 1) - HeightAt(ix + 1, iz)) * tz;
  return a + (b - a) * tx;
}

namespace {

// [scmap0] (the one parse; `zeroMasks` reads the layout of a version 53 file whose texture mask and water map blobs have a
// size field of 0 but keep their space; `probe` says where that file shape shows and where the parse stopped)
struct LoadProbe {
  bool zeroMask = false;
  size_t end = 0;
};

bool LoadMapAs(std::string_view file, MapData* out, std::string* error, bool zeroMasks, LoadProbe* probe) {
  Reader r{file};
  auto fail = [&](const char* what) {
    if (error) *error = std::string(what) + " at byte " + std::to_string(r.p);
    return false;
  };
  *out = MapData{};
  MapData& m = *out;
  if (file.compare(0, 4, "Map\x1a") != 0) return fail("not an scmap file");
  r.Skip(4);
  r.Skip(4 * 5 + 4 + 2);  // file version, a marker, 2, width and height as floats, two zeros
  r.Blob();               // the preview picture
  m.version = r.I();
  // (53: the first game's maps, which the campaign's and many old custom maps still are. It differs
  // in five places, each marked below; checked against every such map of a large collection, each
  // read to exactly its file's end.)
  // ([launch2] 2026-12-14, PR-59: 59 too, read as 60 is without the sky box, as the simulation's reader does)
  if (m.version != 53 && m.version != 56 && m.version != 59 && m.version != 60) return fail("unsupported scmap version");
  const bool old = m.version < 56;
  m.width = r.I();
  m.height = r.I();
  m.heightScale = r.F();
  if (!r.ok || m.width <= 0 || m.height <= 0 || m.width > 8192 || m.height > 8192) return fail("bad heightfield size");
  const size_t points = static_cast<size_t>(m.width + 1) * static_cast<size_t>(m.height + 1);
  if (!r.Need(points * 2)) return fail("truncated heightfield");
  m.heights.resize(points);
  std::memcpy(m.heights.data(), file.data() + r.p, points * 2);
  r.p += points * 2;
  if (!old) r.Skip(1);
  m.shader = r.S();
  m.background = r.S();
  m.skyCubemap = r.S();
  if (old) m.environmentCubemaps.emplace_back("<default>", r.S());  // (53: one environment picture, unnamed)
  int cubemaps = old ? 0 : r.I();
  for (int i = 0; i < cubemaps && r.ok; ++i) {
    std::string name = r.S();
    m.environmentCubemaps.emplace_back(std::move(name), r.S());
  }

  MapLighting& l = m.lighting;
  l.multiplier = r.F();
  l.sunDirection = r.V3();
  l.sunAmbience = r.V3();
  l.sunColor = r.V3();
  l.shadowFill = r.V3();
  l.specular.x = r.F();
  l.specular.y = r.F();
  l.specular.z = r.F();
  l.specular.w = r.F();
  l.bloom = r.F();
  l.fogColor = r.V3();
  l.fogStart = r.F();
  l.fogEnd = r.F();

  MapWater& w = m.water;
  w.present = r.Get<uint8_t>() != 0;
  w.elevation = r.F();
  w.elevationDeep = r.F();
  w.elevationAbyss = r.F();
  w.surfaceColor = r.V3();
  w.colorLerp = r.V2();
  w.refractionScale = r.F();
  w.fresnelBias = r.F();
  w.fresnelPower = r.F();
  w.unitReflection = r.F();
  w.skyReflection = r.F();
  w.sunShininess = r.F();
  w.sunStrength = r.F();
  w.sunDirection = r.V3();
  w.sunColor = r.V3();
  w.sunReflection = r.F();
  w.sunGlow = r.F();
  w.cubemap = r.S();
  w.ramp = r.S();
  for (float& v : w.normalRepeat) v = r.F();
  for (MapWater::Wave& wave : w.waves) {
    wave.movement = r.V2();
    wave.texture = r.S();
  }
  int generators = r.I();  // shoreline wave generators: not read yet
  for (int i = 0; i < generators && r.ok; ++i) {
    r.S();
    r.S();
    r.Skip(4 * (3 + 1 + 3 + 10));
  }
  if (old) {
    // 53: no minimap colours; a tile set's name, then the layers one after another, each with its
    // colour and normal pictures and their two scales: the lower layer, the strata, and last the
    // upper layer (whose normal picture is not used)
    r.S();
    const int layers = r.I();
    if (layers < 0 || layers > 32) return fail("bad layer count");
    for (int i = 0; i < layers && r.ok; ++i) {
      MapLayer albedo, normal;
      albedo.texture = r.S();
      normal.texture = r.S();
      albedo.scale = r.F();
      normal.scale = r.F();
      if (i == layers - 1 && layers > 1) m.albedo[9] = albedo;
      else if (i < 9) {
        m.albedo[static_cast<size_t>(i)] = albedo;
        m.normal[static_cast<size_t>(i)] = normal;
      }
    }
  } else {
    r.Skip(4 * 6);                     // minimap contour interval and colours
    if (m.version > 56) r.Skip(4);
    for (MapLayer& layer : m.albedo) {
      layer.texture = r.S();
      layer.scale = r.F();
    }
    for (MapLayer& layer : m.normal) {
      layer.texture = r.S();
      layer.scale = r.F();
    }
  }
  r.Skip(8);

  int decals = r.I();
  if (decals < 0 || static_cast<size_t>(decals) > (r.d.size() - std::min(r.p, r.d.size())) / 4) return fail("bad decal count");
  m.decals.reserve(static_cast<size_t>(decals));
  for (int i = 0; i < decals && r.ok; ++i) {
    MapDecal d;
    d.id = r.I();
    d.type = r.I();
    int textures = r.I();
    for (int t = 0; t < textures && r.ok; ++t) {
      std::string name = r.Blob();
      if (t < 2) d.textures[t] = std::move(name);
    }
    d.scale = r.V3();
    d.position = r.V3();
    d.rotation = r.V3();
    d.cutoffLod = r.F();
    d.nearCutoffLod = r.F();
    d.army = r.I();
    m.decals.push_back(std::move(d));
  }
  int groups = r.I();
  for (int i = 0; i < groups && r.ok; ++i) {
    r.Skip(4);
    r.S();
    int n = r.I();
    if (n < 0) return fail("bad decal group");
    r.Skip(4 * static_cast<size_t>(n));
  }
  r.Skip(8);  // the normal map's size
  int normalMaps = r.I();
  for (int i = 0; i < normalMaps && r.ok; ++i) {
    std::string dds = r.Blob();
    if (i == 0) m.normalMap = std::move(dds);
  }
  if (old) r.Skip(4);  // (53: one number more, and one layer mask only)
  const size_t half = static_cast<size_t>(m.width / 2) * static_cast<size_t>(m.height / 2);
  if (zeroMasks) {  // [scmap0] size 0 layout: the masks stay empty (the ground draws them black), the water map too
    if (r.I() != 0) return fail("texture mask size is not 0");
    r.Skip(128 + static_cast<size_t>(m.width) * static_cast<size_t>(m.height));
    if (r.I() != 0) return fail("water map count is not 0");
    r.Skip(4 + 128 + half);
  } else {
    if (probe && old && r.ok && r.p <= file.size() && file.size() - r.p >= 4) {
      int32_t first = 0;
      std::memcpy(&first, file.data() + r.p, 4);
      probe->zeroMask = first == 0;
    }
    m.maskLow = r.Blob();
    if (!old) m.maskHigh = r.Blob();
    int waterMaps = r.I();
    for (int i = 0; i < waterMaps && r.ok; ++i) {
      std::string dds = r.Blob();
      if (i == 0) m.waterMap = std::move(dds);
    }
  }
  r.Skip(half * 3);  // foam, flatness and depth-bias masks of the water
  const size_t cells = static_cast<size_t>(m.width) * static_cast<size_t>(m.height);
  if (!r.Need(cells)) return fail("truncated terrain types");
  m.terrainTypes.assign(file.begin() + static_cast<std::ptrdiff_t>(r.p), file.begin() + static_cast<std::ptrdiff_t>(r.p + cells));
  r.p += cells;
  if (m.version >= 60) {  // the sky box: not read yet
    r.Skip(4 * (3 + 1 + 1 + 1));
    r.Skip(8);
    r.Skip(4 * (1 + 3 + 3 + 1));
    r.S();
    r.S();
    int planets = r.I();
    r.Skip(4 * 10 * static_cast<size_t>(std::max(0, planets)));
    r.Skip(3);
    r.Skip(4 * (1 + 3));
    r.S();
    int layers = r.I();
    r.Skip(4 * 5 * static_cast<size_t>(std::max(0, layers)));
    r.Skip(4);
  }
  if (!r.ok) return fail("truncated before the props");
  int props = r.I();
  if (props < 0 || static_cast<size_t>(props) > (r.d.size() - std::min(r.p, r.d.size())) / 4) return fail("bad prop count");
  m.props.reserve(static_cast<size_t>(props));
  for (int i = 0; i < props && r.ok; ++i) {
    MapProp p;
    p.blueprint = r.S();
    p.position = r.V3();
    p.axisX = r.V3();
    p.axisY = r.V3();
    p.axisZ = r.V3();
    p.scale = r.V3();
    m.props.push_back(std::move(p));
  }
  if (!r.ok) return fail("truncated props");
  if (probe) probe->end = r.p;
  if (zeroMasks && r.p != file.size()) return fail("the zero-size layout does not end at the file's end");
  return true;
}

}  // namespace

// [scmap0] (2026-12-21, a player's 81 km map, version 53: its texture mask and water map blobs have size 0 and a zero DDS
// header yet keep their space; read by their sizes the parse lands about 21 MB early and fails "bad prop count".) The parse
// above is tried first and is the only one a file that reads to its end by it ever gets; only when it fails, or leaves
// bytes over, and the texture mask's size field is 0, the zero-size layout is tried, kept only if it ends exactly at the
// file's end. Mirrors the simulation's reader (src/sim/terrain.cpp).
bool LoadMap(std::string_view file, MapData* out, std::string* error) {
  LoadProbe probe;
  const bool ok = LoadMapAs(file, out, error, false, &probe);
  if (!probe.zeroMask || (ok && probe.end == file.size())) return ok;
  std::string why;
  if (LoadMapAs(file, out, &why, true, nullptr)) {
    printf("render: the map's texture mask and water map have size 0 (version 53): read by the zero-size layout, to the file's end\n");
    if (error) error->clear();
    return true;
  }
  if (ok) LoadMapAs(file, out, error, false, &probe);  // (it read, with bytes left over: that is what it stays)
  return ok;
}

bool LoadDecor(std::string_view file, std::vector<MapProp>* out, std::string* error) {
  size_t at = 0;
  bool ok = true;
  auto take = [&](void* to, size_t n) {
    if (!ok || at + n > file.size()) {
      ok = false;
      return;
    }
    std::memcpy(to, file.data() + at, n);
    at += n;
  };
  char magic[8] = {};
  uint32_t version = 0, kinds = 0, entries = 0;
  take(magic, 8);
  take(&version, 4);
  take(&kinds, 4);
  take(&entries, 4);
  if (!ok || std::memcmp(magic, "MDECOR1", 8) != 0) return *error = "not a decor file", false;
  if (version != 1) return *error = "decor version " + std::to_string(version) + " (1 is read)", false;
  if (kinds > (file.size() - at) / 2) return *error = "truncated blueprint names", false;  // (each name has 2 bytes of length at least)
  std::vector<std::string> names(kinds);
  for (std::string& n : names) {
    uint16_t length = 0;
    take(&length, 2);
    if (!ok || at + length > file.size()) return *error = "truncated blueprint names", false;
    n.assign(file.data() + at, length);
    at += length;
  }
  if (at + static_cast<size_t>(entries) * 64 > file.size()) return *error = "truncated entries", false;
  std::vector<MapProp> read;  // (all or none: a bad entry leaves `out` as it was)
  read.reserve(entries);
  for (uint32_t i = 0; i < entries; ++i) {
    uint32_t kind = 0;
    float f[15];
    take(&kind, 4);
    take(f, sizeof f);
    if (kind >= names.size()) return *error = "an entry names blueprint " + std::to_string(kind) + " of " + std::to_string(names.size()), false;
    MapProp p;
    p.blueprint = names[kind];
    p.position = {f[0], f[1], f[2]};
    p.axisX = {f[3], f[4], f[5]};
    p.axisY = {f[6], f[7], f[8]};
    p.axisZ = {f[9], f[10], f[11]};
    p.scale = {f[12], f[13], f[14]};
    read.push_back(std::move(p));
  }
  out->insert(out->end(), std::make_move_iterator(read.begin()), std::make_move_iterator(read.end()));
  return true;
}

}  // namespace render
