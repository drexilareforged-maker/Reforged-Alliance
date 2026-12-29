// Pathfinding (see navigation.h).
#include "sim/navigation.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <limits>
#include <string>
#include <queue>

#include "core/log.h"
#include "core/profile.h"
#include "core/trace.h"
#include "core/workers.h"
#include "sim/terrain.h"

namespace moho {

// STIMap::OCCUPY_MobileCheck 0x564ab0 for the footprint with its origin cell at (x, z): the layers the terrain
// allows there (structures not counted). PathGrid keeps it for every cell.
static uint8_t MobileCheckCaps(const TerrainMap& map, const NamedFootprint& fp, const bool* blocking, int x, int z) {
  return MobileCheckCapsOf(map, fp, blocking, x, z);  // (navigation.h: also read by the placement snapshots)
}

// MobileCheckCapsRect's buffers, kept between calls: a run of small rects (the deferred terrain changes) allocates
// nothing once they have grown.
struct GridScratch {
  template <class T>
  struct Bufs {
    std::vector<T> rows, a, b;
  };
  std::vector<uint16_t> hv, lo, hi;
  std::vector<uint8_t> bl, anyBlocked;
  std::vector<float> dx, dz, stepX, stepZ;
  Bufs<uint16_t> b16;
  Bufs<uint8_t> b8;
  Bufs<float> bf;
};

namespace {
template <class T>
void Grow(std::vector<T>& v, size_t n) {
  if (v.size() < n) v.resize(n);  // (never shrinks: the buffers keep their largest size)
}

// out[i * step] = op over in[i * step .. (i + k - 1) * step] for i in [0, n - k]: the window's min or max by doubling
// (a[i] holds op over [i, i + len); the last step's two windows overlap, which an idempotent op allows), exact
// whatever the order, as min / max of exact values are.
template <class T, class Op>
void Window1D(const T* in, int n, int k, size_t step, T* out, std::vector<T>& a, std::vector<T>& b, Op op) {
  Grow(a, static_cast<size_t>(n));
  Grow(b, static_cast<size_t>(n));
  for (int i = 0; i < n; ++i) a[i] = in[i * step];
  int len = 1;
  while (len * 2 <= k) {
    for (int i = 0; i + 2 * len <= n; ++i) b[i] = op(a[i], a[i + len]);
    a.swap(b);
    len *= 2;
  }
  for (int i = 0; i + k <= n; ++i) out[i * step] = op(a[i], a[i + k - len]);
}

// The window [x, x + kx) x [z, z + kz) of a W x H array (row stride W), for every (x, z) whose window lies inside:
// out is (W - kx + 1) x (H - kz + 1), row stride W - kx + 1. Rows first, then columns.
template <class T, class Op>
void Window2D(const T* in, int W, int H, int kx, int kz, std::vector<T>& out, GridScratch::Bufs<T>& bufs, Op op) {
  const int OW = W - kx + 1, OH = H - kz + 1;
  Grow(bufs.rows, static_cast<size_t>(OW) * H);
  for (int z = 0; z < H; ++z)
    Window1D(in + static_cast<size_t>(z) * W, W, kx, 1, &bufs.rows[static_cast<size_t>(z) * OW], bufs.a, bufs.b, op);
  Grow(out, static_cast<size_t>(OW) * OH);
  for (int x = 0; x < OW; ++x) Window1D(&bufs.rows[x], H, kz, static_cast<size_t>(OW), &out[x], bufs.a, bufs.b, op);
}

// MOHO64_DEBUG_GRIDCHECK=1: every grid built and every rect of terrain changes taken is compared, cell by cell, with
// MobileCheckCaps (the proof that MobileCheckCapsRect is exact), and CellCaps counts its lookups per key; both are
// logged when the Navigation goes. Off (the default): nothing is checked or counted.
bool GridCheck() {
  static const bool on = [] {
    const char* v = std::getenv("MOHO64_DEBUG_GRIDCHECK");
    return v && *v && *v != '0';
  }();
  return on;
}
struct GridCheckCounts {
  uint64_t grids = 0, rects = 0, cells = 0, diffs = 0;
};
GridCheckCounts g_check;  // (the debug switch only; written on the sim's own thread)

void CheckCells(const TerrainMap& map, const NamedFootprint& fp, const bool* blocking, int x0, int z0, int x1, int z1,
                const uint8_t* cells, const char* what) {
  const int w = map.width();
  uint64_t diffs = 0;
  for (int z = z0; z <= z1; ++z)
    for (int x = x0; x <= x1; ++x) {
      const uint8_t want = MobileCheckCaps(map, fp, blocking, x, z), got = cells[static_cast<size_t>(z) * w + x];
      ++g_check.cells;
      if (want == got) continue;
      if (++diffs <= 5)
        Logf(LogLevel::Info, "gridcheck: DIFF %s %s/%dx%d/%d at (%d, %d): fast %d, MobileCheckCaps %d", what,
             fp.name.c_str(), fp.sizeX, fp.sizeZ, fp.caps, x, z, got, want);
    }
  g_check.diffs += diffs;
}
}  // namespace

// MobileCheckCaps for every origin of [ox0, ox1] x [oz0, oz1] (inclusive; clamped to the map) into cells (row stride
// = the map's width), the same values bit for bit, at a cost per origin that hardly grows with the footprint (mp2's
// prototype, 2026-10-21, _scratch\engine\keep_20261021\mp2b\patches\grid_fast_core_excerpt.cpp). MobileCheckCaps'
// tests over the footprint's (sizeX + 1) x (sizeZ + 1) vertices are each a window's min or max, taken separably
// (rows, then columns):
// - the lowest and the highest height: the min / max of the raw values, scaled as HeightAt scales them afterwards
//   (raw -> raw * scale is monotonic, so the min of the scaled values is the scaled min: the same float);
// - a blocking terrain type at any covered cell: the max of 0 / 1;
// - the largest step between neighbours along x (cells x .. x + sizeX - 1, rows z .. z + sizeZ) and along z: the max
//   of the same fabs(HeightAt - HeightAt) floats MobileCheckCaps takes; it starts its max at 0, as here.
// Then the same tests on the same floats. An origin whose footprint does not fit inside the map is 0.
static void MobileCheckCapsRect(const TerrainMap& map, const NamedFootprint& fp, const bool* blocking, int ox0, int oz0,
                                int ox1, int oz1, uint8_t* cells, GridScratch& s) {
  const int w = map.width(), h = map.height();
  const int sx = std::max<int>(1, fp.sizeX), sz = std::max<int>(1, fp.sizeZ);
  ox0 = std::max(ox0, 0);
  oz0 = std::max(oz0, 0);
  ox1 = std::min(ox1, w - 1);
  oz1 = std::min(oz1, h - 1);
  if (ox1 < ox0 || oz1 < oz0) return;
  // the origins that can hold the footprint: x + sx <= w - 1, z + sz <= h - 1 (MobileCheckCaps' first test)
  const int ax1 = std::min(ox1, w - 1 - sx), az1 = std::min(oz1, h - 1 - sz);
  for (int z = oz0; z <= oz1; ++z)
    for (int x = (z <= az1 ? std::max(ox0, ax1 + 1) : ox0); x <= ox1; ++x) cells[static_cast<size_t>(z) * w + x] = 0;
  if (ax1 < ox0 || az1 < oz0) return;
  const int nx = ax1 - ox0 + 1, nz = az1 - oz0 + 1;
  const int VX = nx + sx, VZ = nz + sz;  // the vertices (and the cells, for the types) the windows cover
  const uint16_t* raw = map.heightData();
  const size_t rs = static_cast<size_t>(w) + 1;  // the heightfield's row stride
  const float scale = map.heightScale();
  const size_t nv = static_cast<size_t>(VX) * VZ;
  Grow(s.hv, nv);
  Grow(s.bl, nv);
  for (int j = 0; j < VZ; ++j) {
    const uint16_t* row = raw + static_cast<size_t>(oz0 + j) * rs + ox0;
    uint16_t* hv = &s.hv[static_cast<size_t>(j) * VX];
    uint8_t* bl = &s.bl[static_cast<size_t>(j) * VX];
    for (int i = 0; i < VX; ++i) {
      hv[i] = row[i];
      bl[i] = blocking && blocking[map.TerrainType(ox0 + i, oz0 + j)] ? 1 : 0;
    }
  }
  const auto mn16 = [](uint16_t a, uint16_t b) { return std::min(a, b); };
  const auto mx16 = [](uint16_t a, uint16_t b) { return std::max(a, b); };
  const auto mx8 = [](uint8_t a, uint8_t b) { return std::max(a, b); };
  const auto mxf = [](float a, float b) { return std::max(a, b); };
  Window2D(s.hv.data(), VX, VZ, sx + 1, sz + 1, s.lo, s.b16, mn16);
  Window2D(s.hv.data(), VX, VZ, sx + 1, sz + 1, s.hi, s.b16, mx16);
  Window2D(s.bl.data(), VX, VZ, sx + 1, sz + 1, s.anyBlocked, s.b8, mx8);
  if ((fp.caps & 3) && fp.maxSlope != 0.0f) {
    auto Hf = [&](int i, int j) { return raw[static_cast<size_t>(oz0 + j) * rs + ox0 + i] * scale; };  // HeightAt
    Grow(s.dx, static_cast<size_t>(VX - 1) * VZ);
    Grow(s.dz, static_cast<size_t>(VX) * (VZ - 1));
    for (int j = 0; j < VZ; ++j)
      for (int i = 0; i + 1 < VX; ++i) s.dx[static_cast<size_t>(j) * (VX - 1) + i] = std::fabs(Hf(i + 1, j) - Hf(i, j));
    for (int j = 0; j + 1 < VZ; ++j)
      for (int i = 0; i < VX; ++i) s.dz[static_cast<size_t>(j) * VX + i] = std::fabs(Hf(i, j + 1) - Hf(i, j));
    Window2D(s.dx.data(), VX - 1, VZ, sx, sz + 1, s.stepX, s.bf, mxf);  // cx in [x, x + sx), cz in [z, z + sz]
    Window2D(s.dz.data(), VX, VZ - 1, sx + 1, sz, s.stepZ, s.bf, mxf);  // cx in [x, x + sx], cz in [z, z + sz)
  }
  const float water = map.hasWater ? map.waterElevation : -10000.0f;
  for (int j = 0; j < nz; ++j) {
    uint8_t* out = cells + static_cast<size_t>(oz0 + j) * w + ox0;
    for (int i = 0; i < nx; ++i) {
      const size_t k = static_cast<size_t>(j) * nx + i;
      uint8_t caps = 0;
      if (!s.anyBlocked[k]) {
        const float lo = s.lo[k] * scale, hi = s.hi[k] * scale;
        caps = fp.caps;
        if (water - hi < fp.minWaterDepth) caps &= 0xf1;  // as MobileCheckCaps
        if (water - lo > fp.maxWaterDepth) caps &= 0xfc;
        if ((caps & 3) && fp.maxSlope != 0.0f) {
          const float step = std::max(0.0f, std::max(s.stepX[k], s.stepZ[k]));
          if (fp.maxSlope < step) caps &= 0xfc;
        }
      }
      out[i] = caps;
    }
  }
}

PathGrid::PathGrid(const TerrainMap& map, const NamedFootprint& fp, const bool* blocking, GridScratch* scratch,
                   WorkerPool* pool) {
  map_ = &map;
  blocking_ = blocking;
  scratch_ = scratch;
  w_ = map.width();
  h_ = map.height();
  cells_.assign(static_cast<size_t>(w_) * h_, 0);
  blocked_.assign(static_cast<size_t>(w_) * h_, 0);
  blockedWater_.assign(static_cast<size_t>(w_) * h_, 0);
  ignoreStructures = (fp.flags & 1) != 0;
  fp_ = fp;
  sizeX = std::max<int>(1, fp.sizeX);
  sizeZ = std::max<int>(1, fp.sizeZ);
  // In bands of rows: each band is MobileCheckCapsRect over its own origins (its windows read sizeZ vertex rows past
  // its end), so every cell is the same whichever thread takes its band, and however many threads there are.
  constexpr int kBand = 64;
  const size_t bands = static_cast<size_t>((h_ + kBand - 1) / kBand);
  auto band = [&](size_t b, GridScratch& s) {
    const int z0 = static_cast<int>(b) * kBand;
    MobileCheckCapsRect(map, fp, blocking, 0, z0, w_ - 1, std::min(h_ - 1, z0 + kBand - 1), cells_.data(), s);
  };
  if (pool && !InParallelTask()) {
    std::vector<GridScratch> per(static_cast<size_t>(pool->Threads()));  // (each worker slot's own buffers)
    pool->ParallelFor("path grid build", bands, 1, [&](size_t b, size_t e, int worker) {
      for (size_t i = b; i < e; ++i) band(i, per[static_cast<size_t>(worker)]);
    });
  } else {
    GridScratch local;
    for (size_t i = 0; i < bands; ++i) band(i, scratch ? *scratch : local);
  }
  if (GridCheck()) {
    ++g_check.grids;
    CheckCells(map, fp, blocking, 0, 0, w_ - 1, h_ - 1, cells_.data(), "grid");
  }
}

void PathGrid::TerrainChanged(int vx0, int vz0, int vx1, int vz1) {
  // an origin (x, z) covers the vertices [x, x + sizeX] x [z, z + sizeZ]
  Rect r{std::max(0, vx0 - sizeX), std::max(0, vz0 - sizeZ), std::min(w_ - 1, vx1), std::min(h_ - 1, vz1)};
  if (r.x0 > r.x1 || r.z0 > r.z1) return;
  // merged with a pending rect it overlaps or touches when their bounding box holds no more origins than the two
  // together (so a run of calls never takes more than the calls one by one; the box's extra origins, if any, take
  // caps that are already theirs, as caps depend on the map alone)
  auto area = [](const Rect& a) { return static_cast<long long>(a.x1 - a.x0 + 1) * (a.z1 - a.z0 + 1); };
  for (size_t i = 0; i < pending_.size();) {
    const Rect& p = pending_[i];
    const Rect u{std::min(r.x0, p.x0), std::min(r.z0, p.z0), std::max(r.x1, p.x1), std::max(r.z1, p.z1)};
    if (r.x0 <= p.x1 + 1 && p.x0 <= r.x1 + 1 && r.z0 <= p.z1 + 1 && p.z0 <= r.z1 + 1 && area(u) <= area(r) + area(p)) {
      r = u;
      pending_.erase(pending_.begin() + static_cast<std::ptrdiff_t>(i));
      i = 0;  // (the grown rect may meet one it passed)
    } else {
      ++i;
    }
  }
  pending_.push_back(r);
  pendingAny_ = true;
  if (pending_.size() > 16) ApplyTerrainChanges();  // (many separate places: take them now)
}

namespace {
// [fl3] MOHO64_PROFILE: what became of the component numbers, at the end of the run
struct CompReport {
  ~CompReport() {
    if (std::getenv("MOHO64_PROFILE"))
      std::fprintf(stderr, "path grid components: made %llu (full flood fills), dropped by a change %llu, cells numbered by a change %llu, cells that left %llu; checks %llu, failed %llu\n",
                   static_cast<unsigned long long>(PathGrid::componentBuilds), static_cast<unsigned long long>(PathGrid::componentDrops),
                   static_cast<unsigned long long>(PathGrid::componentJoins), static_cast<unsigned long long>(PathGrid::componentLoses),
                   static_cast<unsigned long long>(PathGrid::componentChecks), static_cast<unsigned long long>(PathGrid::componentFails));
  }
} g_compReport;
inline bool CompCheckOn() {  // [fl3]
  static const bool v = [] {
    const char* e = std::getenv("MOHO64_COMP_CHECK");
    return e && *e == '1';
  }();
  return v;
}
}  // namespace

void PathGrid::ApplyTerrainChanges() const {
  if (!pendingAny_) return;
  // (a grid read first inside a parallel task would take its pending changes there, on several threads at once: the
  // stages that read grids on the pool take them first, Navigation::ApplyTerrainChanges. Said once, as a bug)
  if (InParallelTask()) {
    static std::atomic<bool> said{false};
    if (!said.exchange(true))
      std::fprintf(stderr, "moho64: a path grid's terrain changes were taken inside a parallel task (not before its stage)\n");
  }
  GridScratch local;  // (only when the grid was made without Navigation's buffers)
  GridScratch& s = scratch_ ? *scratch_ : local;
  std::vector<uint8_t> had;  // [r17-perf] which cells had caps (Component's numbers hold while none turns to or from 0)
  for (const Rect& r : pending_) {
    const bool watch = compValid_;
    if (watch) {
      had.clear();
      for (int z = r.z0; z <= r.z1; ++z)
        for (int x = r.x0; x <= r.x1; ++x) had.push_back(cells_[static_cast<size_t>(z) * w_ + x] != 0);
    }
    MobileCheckCapsRect(*map_, fp_, blocking_, r.x0, r.z0, r.x1, r.z1, cells_.data(), s);
    if (watch) {
      // [fl3] the numbers kept up to date cell by cell (navigation.h): first the cells that turn to 0, each only when its
      // going cannot split its component (CompLose), then the cells that turn from 0. A cell that could split one drops
      // the numbers, as every change did before.
      bool changed = false;
      size_t k = 0;
      for (int z = r.z0; z <= r.z1 && compValid_; ++z)
        for (int x = r.x0; x <= r.x1; ++x, ++k)
          if (had[k] && cells_[static_cast<size_t>(z) * w_ + x] == 0) {
            changed = true;
            if (!CompLose(x, z)) {
              compValid_ = false;
              ++componentDrops;
              break;
            }
          }
      if (compValid_) {
        k = 0;
        for (int z = r.z0; z <= r.z1; ++z)
          for (int x = r.x0; x <= r.x1; ++x, ++k)
            if (!had[k] && cells_[static_cast<size_t>(z) * w_ + x] != 0) {
              changed = true;
              CompGain(x, z);
            }
        if (changed && CompCheckOn()) CompCheck("terrain change");
      }
    }
    if (GridCheck()) {
      ++g_check.rects;
      CheckCells(*map_, fp_, blocking_, r.x0, r.z0, r.x1, r.z1, cells_.data(), "rect");
    }
  }
  pending_.clear();
  pendingAny_ = false;
  ++passStamp_;  // [pr03] (a cell's Passable may have changed: the regions go)
}

void Navigation::TerrainChanged(int vx0, int vz0, int vx1, int vz1) {
  if (!map_) return;
  for (auto& [key, g] : grids_) g->TerrainChanged(vx0, vz0, vx1, vz1);
}

uint8_t Navigation::MobileCaps(const NamedFootprint& fp, int x, int z) const {
  return map_ ? MobileCheckCaps(*map_, fp, blocking_.data(), x, z) : 0;
}

namespace {
std::string GridKey(const NamedFootprint& fp) {
  std::string key = fp.name;
  key += '/' + std::to_string(fp.sizeX) + 'x' + std::to_string(fp.sizeZ) + '/' + std::to_string(fp.caps) + '/' +
         std::to_string(fp.flags & 1);
  return key;
}
}  // namespace

Navigation::Navigation(const TerrainMap* map) : map_(map), scratch_(std::make_unique<GridScratch>()) {
  blocking_.fill(false);
}

Navigation::~Navigation() {
  if (!GridCheck()) return;
  for (const auto& [key, n] : cellCounts_)
    Logf(LogLevel::Info, "gridcheck: lookups %s %llu (on its grid %llu, without %llu)%s", key.c_str(),
         static_cast<unsigned long long>(n.first + n.second), static_cast<unsigned long long>(n.first),
         static_cast<unsigned long long>(n.second), grids_.count(key) ? ", grid made" : "");
  Logf(LogLevel::Info, "gridcheck: %llu grids, %llu rects, %llu cells compared, %llu diffs",
       static_cast<unsigned long long>(g_check.grids), static_cast<unsigned long long>(g_check.rects),
       static_cast<unsigned long long>(g_check.cells), static_cast<unsigned long long>(g_check.diffs));
  std::fprintf(stderr, "gridcheck: %llu grids, %llu rects, %llu cells compared, %llu diffs\n",
               static_cast<unsigned long long>(g_check.grids), static_cast<unsigned long long>(g_check.rects),
               static_cast<unsigned long long>(g_check.cells), static_cast<unsigned long long>(g_check.diffs));
}

// STIMap::OccupancyCapsOfFootprintAt 0x564df0 (read 2026-10-23): OCCUPY_MobileCheck's tests on the one cell (x, z)
// whatever the footprint's size: the cell must be x < width, z < height (0x564e02..0x564e15: the heightfield's
// vertex count - 1); the type of that one cell only (0x577f20: map+0x1434[type]); the lowest / highest of its four
// vertices; the largest of its four edge steps (raw, 0x564f1c..0x564f52), scaled as the heights are. MinWaterDepth,
// MaxWaterDepth and MaxSlope as MobileCheck.
static uint8_t SingleCellCaps(const TerrainMap& map, const NamedFootprint& fp, const bool* blocking, int x, int z) {
  const int w = map.width(), h = map.height();
  if (static_cast<unsigned>(x) >= static_cast<unsigned>(w) || static_cast<unsigned>(z) >= static_cast<unsigned>(h))
    return 0;
  if (blocking && blocking[map.TerrainType(x, z)]) return 0;
  const float water = map.hasWater ? map.waterElevation : -10000.0f;
  const uint16_t* raw = map.heightData();
  const size_t rs = static_cast<size_t>(w) + 1, i = static_cast<size_t>(z) * rs + x;
  const int a = raw[i], b = raw[i + 1], c = raw[i + rs], d = raw[i + rs + 1];
  const int lo = std::min(std::min(a, b), std::min(c, d)), hi = std::max(std::max(a, b), std::max(c, d));
  const float scale = map.heightScale();
  uint8_t caps = fp.caps;
  if (water - hi * scale < fp.minWaterDepth) caps &= 0xf1;
  if (water - lo * scale > fp.maxWaterDepth) caps &= 0xfc;
  if ((caps & 3) && fp.maxSlope != 0.0f) {
    const int step = std::max(std::max(std::abs(d - c), std::abs(d - b)), std::max(std::abs(c - a), std::abs(b - a)));
    if (fp.maxSlope < step * scale) caps &= 0xfc;
  }
  return caps;
}

uint8_t Navigation::OccupyFilterCaps(const NamedFootprint& fp, int x, int z) const {
  if (!map_) return 0;
  const uint8_t caps = SingleCellCaps(*map_, fp, blocking_.data(), x, z);
  if (!caps) return 0;  // (off the map too: 0x564df0's range test)
  const size_t i = static_cast<size_t>(z) * map_->width() + x;
  const bool land = !occ_.empty() && occ_[i] != 0;
  const bool water = !occWater_.empty() && occWater_[i] != 0;
  return FitsCaps(caps, (fp.flags & 1) != 0, land, water);
}

uint8_t Navigation::CellCaps(const NamedFootprint& fp, int x, int z, bool callerCapsAll) {
  if (!map_) return 0;
  if (callerCapsAll && std::max(fp.sizeX, fp.sizeZ) == 1) return SingleCellCaps(*map_, fp, blocking_.data(), x, z);
  const std::string key = GridKey(fp);
  auto it = grids_.find(key);
  if (GridCheck()) ++(it != grids_.end() ? cellCounts_[key].first : cellCounts_[key].second);
  if (it != grids_.end()) {
    const NamedFootprint& g = it->second->footprint();
    if (g.maxSlope == fp.maxSlope && g.minWaterDepth == fp.minWaterDepth && g.maxWaterDepth == fp.maxWaterDepth)
      return it->second->Caps(x, z);
  }
  return MobileCheckCaps(*map_, fp, blocking_.data(), x, z);
}

// [fl3] a cell that has no caps now (it had): false when its going could split its component, true (its number taken
// away) when it cannot. It cannot when the cells of the four sides that are still in the set lie in one run of the ring of
// its eight neighbours that are in the set: they stay joined through the ring. (The set is the cells with a number: the
// cells this update has dealt with so far.)
bool PathGrid::CompLose(int x, int z) const {
  static const int RX[8] = {1, 1, 0, -1, -1, -1, 0, 1}, RZ[8] = {0, 1, 1, 1, 0, -1, -1, -1};  // (E NE N NW W SW S SE)
  bool in[8];
  for (int k = 0; k < 8; ++k) {
    const int nx = x + RX[k], nz = z + RZ[k];
    in[k] = nx >= 0 && nz >= 0 && nx < w_ && nz < h_ && comp_[static_cast<size_t>(nz) * w_ + nx] >= 0;
  }
  int run[8];  // the run (of consecutive cells of the ring, round the corner) each is in
  int runs = 0;
  for (int k = 0; k < 8; ++k) run[k] = -1;
  for (int k = 0; k < 8; ++k) {
    if (!in[k] || run[k] >= 0) continue;
    int a = k;
    while (in[(a + 7) & 7] && (a + 7) % 8 != k) a = (a + 7) & 7;  // (back to the run's start)
    for (int j = a; in[j] && run[j] < 0; j = (j + 1) & 7) run[j] = runs;
    ++runs;
  }
  int side = -1;
  for (int k = 0; k < 8; k += 2) {  // the four sides
    if (!in[k]) continue;
    if (side >= 0 && run[k] != side) {
      if (CompCheckOn()) {
        char r[9];
        for (int j = 0; j < 8; ++j) r[j] = in[j] ? '#' : '.';
        r[8] = 0;
        std::fprintf(stderr, "moho64: comp numbers dropped by a cell at (%d, %d), ring E NE N NW W SW S SE %s\n", x, z, r);
      }
      return false;
    }
    side = run[k];
  }
  comp_[static_cast<size_t>(z) * w_ + x] = -1;
  ++componentLoses;
  return true;
}

// [fl3] a cell that has caps now (it had none): the number of a neighbour's component, the neighbours' numbers joined,
// or a new one (navigation.h).
void PathGrid::CompGain(int x, int z) const {
  int32_t root = -1;
  const int NX[4] = {x + 1, x - 1, x, x}, NZ[4] = {z, z, z + 1, z - 1};
  for (int k = 0; k < 4; ++k) {
    if (NX[k] < 0 || NZ[k] < 0 || NX[k] >= w_ || NZ[k] >= h_) continue;
    const int32_t c = comp_[static_cast<size_t>(NZ[k]) * w_ + NX[k]];
    if (c < 0) continue;
    int32_t r = CompFind(c);
    if (root < 0) {
      root = r;
    } else if (r != root) {  // (the smaller under the larger)
      if (compSize_[static_cast<size_t>(r)] > compSize_[static_cast<size_t>(root)]) std::swap(r, root);
      compParent_[static_cast<size_t>(r)] = root;
      compSize_[static_cast<size_t>(root)] += compSize_[static_cast<size_t>(r)];
    }
  }
  if (root < 0) {
    root = static_cast<int32_t>(compParent_.size());
    compParent_.push_back(root);
    compSize_.push_back(0);
  }
  ++compSize_[static_cast<size_t>(root)];
  comp_[static_cast<size_t>(z) * w_ + x] = root;
  ++componentJoins;
}

// [fl3] MOHO64_COMP_CHECK=1: the numbers against a flood fill of the cells with caps: every cell with caps has a number,
// a cell without has none, the cells of one component of the flood fill all have the same root, and two components of it
// never have the same one (the numbers are the flood fill's components).
void PathGrid::CompCheck(const char* why) const {
  const size_t n = static_cast<size_t>(w_) * h_;
  ++componentChecks;
  std::vector<int32_t> full(n, -1);
  std::vector<int32_t> stack, rootOf;  // rootOf[full number] = the root all its cells have
  std::vector<int32_t> fullOfRoot(compParent_.size(), -1);
  int32_t next = 0;
  uint64_t bad = 0;
  for (size_t i = 0; i < n; ++i) {
    if ((cells_[i] != 0) != (comp_[i] >= 0)) ++bad;
    if (!cells_[i] || full[i] >= 0) continue;
    full[i] = next;
    rootOf.push_back(comp_[i] >= 0 ? CompFind(comp_[i]) : -2);
    if (comp_[i] >= 0) {
      int32_t& f = fullOfRoot[static_cast<size_t>(rootOf.back())];
      if (f >= 0) ++bad;  // (two components with one root)
      f = next;
    }
    stack.push_back(static_cast<int32_t>(i));
    while (!stack.empty()) {
      const int32_t c = stack.back();
      stack.pop_back();
      const int cx = c % w_, cz = c / w_;
      auto visit = [&](int nx, int nz) {
        if (nx < 0 || nz < 0 || nx >= w_ || nz >= h_) return;
        const size_t j = static_cast<size_t>(nz) * w_ + nx;
        if (!cells_[j] || full[j] >= 0) return;
        full[j] = next;
        if (comp_[j] < 0 || CompFind(comp_[j]) != rootOf[static_cast<size_t>(next)]) ++bad;
        stack.push_back(static_cast<int32_t>(j));
      };
      visit(cx + 1, cz);
      visit(cx - 1, cz);
      visit(cx, cz + 1);
      visit(cx, cz - 1);
    }
    ++next;
  }
  if (bad) {
    ++componentFails;
    std::fprintf(stderr, "moho64: COMP CHECK FAILED (%s): %llu cells\n", why, static_cast<unsigned long long>(bad));
  }
}

// [r17-perf] Round 17 fix 1: the components of the cells with caps, 4-connected (navigation.h).
int32_t PathGrid::Component(int x, int z) const {
  if (x < 0 || z < 0 || x >= w_ || z >= h_) return -1;
  if (pendingAny_) ApplyTerrainChanges();
  if (!compValid_) {
    const size_t n = static_cast<size_t>(w_) * h_;
    comp_.assign(n, -1);
    compParent_.clear();  // [fl3]
    compSize_.clear();
    std::vector<int32_t> stack;
    int32_t next = 0;
    for (size_t i = 0; i < n; ++i) {
      if (!cells_[i] || comp_[i] >= 0) continue;
      comp_[i] = next;
      int32_t cells = 1;
      stack.push_back(static_cast<int32_t>(i));
      while (!stack.empty()) {
        const int32_t c = stack.back();
        stack.pop_back();
        const int cx = c % w_, cz = c / w_;
        auto visit = [&](int nx, int nz) {
          if (nx < 0 || nz < 0 || nx >= w_ || nz >= h_) return;
          const size_t j = static_cast<size_t>(nz) * w_ + nx;
          if (cells_[j] && comp_[j] < 0) {
            comp_[j] = next;
            ++cells;
            stack.push_back(static_cast<int32_t>(j));
          }
        };
        visit(cx + 1, cz);
        visit(cx - 1, cz);
        visit(cx, cz + 1);
        visit(cx, cz - 1);
      }
      compParent_.push_back(next);  // [fl3]
      compSize_.push_back(cells);
      ++next;
    }
    compValid_ = true;
    ++componentBuilds;
  }
  const int32_t c = comp_[static_cast<size_t>(z) * w_ + x];
  return c < 0 ? -1 : CompFind(c);  // [fl3] (the root: numbers of cells joined since are one)
}

// [pr03] the 4-connected regions of the Passable cells (navigation.h).
void PathGrid::MakeRegions() const {
  const uint64_t stamp = PassStamp();
  const size_t n = static_cast<size_t>(w_) * h_;
  region_.assign(n, -1);
  regionSize_.clear();
  std::vector<int32_t> stack;
  for (size_t i = 0; i < n; ++i) {
    if (region_[i] >= 0 || !Passable(static_cast<int>(i % w_), static_cast<int>(i / w_))) continue;
    const int32_t next = static_cast<int32_t>(regionSize_.size());
    int64_t size = 1;
    region_[i] = next;
    stack.push_back(static_cast<int32_t>(i));
    while (!stack.empty()) {
      const int32_t c = stack.back();
      stack.pop_back();
      const int cx = c % w_, cz = c / w_;
      auto visit = [&](int nx, int nz) {
        if (nx < 0 || nz < 0 || nx >= w_ || nz >= h_) return;
        const size_t j = static_cast<size_t>(nz) * w_ + nx;
        if (region_[j] < 0 && Passable(nx, nz)) {
          region_[j] = next;
          ++size;
          stack.push_back(static_cast<int32_t>(j));
        }
      };
      visit(cx + 1, cz);
      visit(cx - 1, cz);
      visit(cx, cz + 1);
      visit(cx, cz - 1);
    }
    regionSize_.push_back(size);
  }
  regionStamp_ = stamp;
  ++regionBuilds;
}

void PathGrid::Block(int x0, int z0, int x1, int z1, int delta, uint8_t occ) {
  // origins o with [o, o+size) overlapping [x0, x1)
  int ox0 = std::max(0, x0 - sizeX + 1), oz0 = std::max(0, z0 - sizeZ + 1);
  int ox1 = std::min(w_ - 1, x1 - 1), oz1 = std::min(h_ - 1, z1 - 1);
  ++passStamp_;  // [pr03] (the regions go)
  for (int z = oz0; z <= oz1; ++z)
    for (int x = ox0; x <= ox1; ++x) {
      const size_t i = static_cast<size_t>(z) * w_ + x;
      if (occ & kOccLand) blocked_[i] = static_cast<uint16_t>(blocked_[i] + delta);
      if (occ & kOccWater) blockedWater_[i] = static_cast<uint16_t>(blockedWater_[i] + delta);
    }
}

void Navigation::SetCells(int x0, int z0, int x1, int z1, uint8_t occ, bool on) {
  if (occ_.empty()) occ_.assign(static_cast<size_t>(map_->width()) * map_->height(), 0);
  if (occWater_.empty()) occWater_.assign(static_cast<size_t>(map_->width()) * map_->height(), 0);
  if (occBandStamp_.empty()) occBandStamp_.assign(static_cast<size_t>(map_->height() + kOccBandRows - 1) / kOccBandRows + 1, 0);
  const uint8_t v = on ? 1 : 0;
  const int d = on ? +1 : -1;
  for (int z = std::max(0, z0); z < std::min(map_->height(), z1); ++z)
    for (int x = std::max(0, x0); x < std::min(map_->width(), x1); ++x) {
      const size_t i = static_cast<size_t>(z) * map_->width() + x;
      if ((occ & kOccLand) && occ_[i] != v) {
        occ_[i] = v;
        occBandStamp_[static_cast<size_t>(z / kOccBandRows)] = ++occStamp_;
        for (auto& [k, g] : grids_) g->Block(x, z, x + 1, z + 1, d, kOccLand);
      }
      if ((occ & kOccWater) && occWater_[i] != v) {
        occWater_[i] = v;
        occBandStamp_[static_cast<size_t>(z / kOccBandRows)] = ++occStamp_;
        for (auto& [k, g] : grids_) g->Block(x, z, x + 1, z + 1, d, kOccWater);
      }
    }
}

bool Navigation::WouldChangeCells(int x0, int z0, int x1, int z1, uint8_t fpCaps) const {
  const uint8_t occ = OccLayersOf(fpCaps);
  if (!map_ || x1 <= x0 || z1 <= z0 || !occ) return false;  // (AddStructure's own early return)
  for (int z = std::max(0, z0); z < std::min(map_->height(), z1); ++z)
    for (int x = std::max(0, x0); x < std::min(map_->width(), x1); ++x) {
      const size_t i = static_cast<size_t>(z) * map_->width() + x;
      if ((occ & kOccLand) && (occ_.empty() || occ_[i] != 1)) return true;
      if ((occ & kOccWater) && (occWater_.empty() || occWater_[i] != 1)) return true;
    }
  return false;
}

void Navigation::AddStructure(uint32_t entity, int x0, int z0, int x1, int z1, uint8_t fpCaps, bool append) {
  const uint8_t occ = OccLayersOf(fpCaps);
  if (!map_ || x1 <= x0 || z1 <= z0 || !occ) return;
  if (!append) ForgetStructure(entity);  // (occupying again: one record per entity)
  structures_.push_back({entity, x0, z0, x1, z1, occ});
  SetCells(x0, z0, x1, z1, occ, true);
}

void Navigation::RemoveStructure(uint32_t entity, const int* rect) {
  std::vector<OccupiedRect> mine;
  for (size_t i = 0; i < structures_.size();) {
    if (structures_[i].entity != entity) {
      ++i;
      continue;
    }
    mine.push_back(structures_[i]);
    structures_.erase(structures_.begin() + static_cast<long>(i));
  }
  if (mine.empty()) return;
  if (rect) {
    uint8_t occ = 0;
    for (const OccupiedRect& r : mine) occ |= r.occ;
    SetCells(rect[0], rect[1], rect[2], rect[3], occ, false);
  } else {
    for (const OccupiedRect& r : mine) SetCells(r.x0, r.z0, r.x1, r.z1, r.occ, false);
  }
}

void Navigation::ForgetStructure(uint32_t entity) {
  structures_.erase(std::remove_if(structures_.begin(), structures_.end(),
                                   [&](const OccupiedRect& r) { return r.entity == entity; }),
                    structures_.end());
}

const uint8_t* Navigation::OccRow(int z, bool water) const {
  const std::vector<uint8_t>& g = water ? occWater_ : occ_;
  return g.empty() || !map_ ? nullptr : g.data() + static_cast<size_t>(z) * map_->width();
}

bool Navigation::AnyStructureIn(int x0, int z0, int x1, int z1, uint8_t occ) const {
  if (occ_.empty() || !map_) return false;
  for (int z = std::max(0, z0); z < std::min(map_->height(), z1); ++z)
    for (int x = std::max(0, x0); x < std::min(map_->width(), x1); ++x) {
      const size_t i = static_cast<size_t>(z) * map_->width() + x;
      if (((occ & kOccLand) && occ_[i]) || ((occ & kOccWater) && occWater_[i])) return true;
    }
  return false;
}

const PathGrid* Navigation::Grid(const NamedFootprint& fp) {
  if (!map_) return nullptr;
  const std::string key = GridKey(fp);
  auto it = grids_.find(key);
  if (it != grids_.end()) return it->second.get();
  if (InParallelTask()) NoteLazyFillInTask("Navigation::Grid");
  MOHO_ZONE("path grid made");
  MOHO_ZONE_TEXT(key.data(), key.size());
  prof::SectionTimer sec(prof::kSecPathGridMade);  // (MOHO64_PROFILE_HITCH only: which grid, and its time)
  const double hitchT0 = prof::Hitch() ? prof::NowMs() : 0;
  auto g = std::make_unique<PathGrid>(*map_, fp, blocking_.data(), scratch_.get(), pool_);
  if (!occ_.empty())  // (the held cells as they are now: SetCells keeps each grid's counts after this)
    for (int z = 0; z < map_->height(); ++z)
      for (int x = 0; x < map_->width(); ++x) {
        const size_t i = static_cast<size_t>(z) * map_->width() + x;
        if (occ_[i]) g->Block(x, z, x + 1, z + 1, +1, kOccLand);
        if (occWater_[i]) g->Block(x, z, x + 1, z + 1, +1, kOccWater);
      }
  const PathGrid* r = g.get();
  grids_[key] = std::move(g);
  if (prof::Hitch()) prof::AddCall("path grid made " + key, prof::NowMs() - hitchT0);
  return r;
}

namespace {
template <class P>
bool LineOfSightP(const P& pass, int x0, int z0, int x1, int z1) {
  // every cell the segment between the two cell centres touches must be passable
  int dx = std::abs(x1 - x0), dz = std::abs(z1 - z0);
  int sx = x0 < x1 ? 1 : -1, sz = z0 < z1 ? 1 : -1;
  int x = x0, z = z0;
  int n = 1 + dx + dz;
  int err = dx - dz;
  dx *= 2;
  dz *= 2;
  for (; n > 0; --n) {
    if (!pass(x, z)) return false;
    if (err > 0) {
      x += sx;
      err -= dz;
    } else if (err < 0) {
      z += sz;
      err += dx;
    } else {  // exactly through a corner: both neighbours must be free
      if (!pass(x + sx, z) || !pass(x, z + sz)) return false;
      x += sx;
      z += sz;
      err += dx - dz;
      --n;
    }
  }
  return true;
}

}  // namespace

bool Navigation::FindPath(const NamedFootprint& fp, const Vec3& from, const Vec3& to, std::vector<Vec3>* out) {
  MOHO_ZONE("FindPath (grid)");
  out->clear();
  const PathGrid* g = Grid(fp);
  const float hx = fp.sizeX * 0.5f, hz = fp.sizeZ * 0.5f;
  auto cellOf = [&](float x, float z, int* cx, int* cz) {
    *cx = static_cast<int>(std::nearbyint(x - hx));
    *cz = static_cast<int>(std::nearbyint(z - hz));
  };
  if (!g) {
    out->push_back(to);
    return true;
  }
  // A unit standing inside a structure (a factory's product, a unit a structure was built over)
  // may move through that structure's cells to get out.
  std::vector<OccupiedRect> escape;
  {
    int ox = static_cast<int>(std::nearbyint(from.x - hx)), oz = static_cast<int>(std::nearbyint(from.z - hz));
    if (g->Blocked(ox, oz))
      for (const auto& r : structures_)
        if (r.x0 < ox + g->sizeX && ox < r.x1 && r.z0 < oz + g->sizeZ && oz < r.z1) escape.push_back(r);
  }
  auto pass = [&](int x, int z) -> bool {
    if (g->Passable(x, z)) return true;
    if (escape.empty() || !g->Caps(x, z)) return false;
    // every held cell under the footprint must belong to one of the structures the unit stands in
    for (int cz = std::max(0, z); cz < std::min(map_->height(), z + g->sizeZ); ++cz)
      for (int cx = std::max(0, x); cx < std::min(map_->width(), x + g->sizeX); ++cx) {
        const size_t i = static_cast<size_t>(cz) * map_->width() + cx;
        if (!occ_[i] && !occWater_[i]) continue;
        bool mine = false;
        for (const auto& r : escape) mine = mine || (r.x0 <= cx && cx < r.x1 && r.z0 <= cz && cz < r.z1);
        if (!mine) return false;
      }
    return true;
  };
  ++searches;
  lastWork = 1;
  int sx, sz, gx, gz;
  cellOf(from.x, from.z, &sx, &sz);
  cellOf(to.x, to.z, &gx, &gz);
  const int W = g->width(), H = g->height();
  sx = std::clamp(sx, 0, W - 1);
  sz = std::clamp(sz, 0, H - 1);
  gx = std::clamp(gx, 0, W - 1);
  gz = std::clamp(gz, 0, H - 1);
  if (sx == gx && sz == gz) {
    out->push_back(to);
    return true;
  }
  // A goal that cannot be stood on: the nearest cell that can (rings around it).
  if (!pass(gx, gz)) {
    bool found = false;
    for (int r = 1; r <= 32 && !found; ++r)
      for (int dz = -r; dz <= r && !found; ++dz)
        for (int dx = -r; dx <= r; ++dx) {
          if (std::max(std::abs(dx), std::abs(dz)) != r) continue;
          if (pass(gx + dx, gz + dz)) {
            gx += dx;
            gz += dz;
            found = true;
            break;
          }
        }
    if (!found) return false;
  }
  lastWork = static_cast<uint64_t>(std::max(std::abs(gx - sx), std::abs(gz - sz))) + 1;
  if (LineOfSightP(pass, sx, sz, gx, gz)) {
    out->push_back({gx + hx, to.y, gz + hz});
    return true;
  }
  // A* over cells (8 neighbours, no corner cutting), octile heuristic as the original's
  // CAiPathFinder::GetHeuristicCost.
  const size_t N = static_cast<size_t>(W) * H;
  std::vector<float> gcost(N, 1e30f);
  std::vector<int32_t> parent(N, -1);
  std::vector<uint8_t> closed(N, 0);
  auto idx = [W](int x, int z) { return static_cast<size_t>(z) * W + x; };
  auto heur = [&](int x, int z) {
    float ax = static_cast<float>(std::abs(x - gx)), az = static_cast<float>(std::abs(z - gz));
    return ax >= az ? ax + az * 0.41421356f : az + ax * 0.41421356f;
  };
  struct Node {
    float f, h;
    int32_t i;
    bool operator<(const Node& o) const { return f != o.f ? f > o.f : h > o.h; }
  };
  std::priority_queue<Node> open;
  size_t s = idx(sx, sz), goal = idx(gx, gz);
  gcost[s] = 0;
  open.push({heur(sx, sz), heur(sx, sz), static_cast<int32_t>(s)});
  size_t best = s;
  float bestH = heur(sx, sz);
  const int kMaxExpand = 400000;
  int expandedHere = 0;
  bool reached = false;
  static const int DX[8] = {1, -1, 0, 0, 1, 1, -1, -1};
  static const int DZ[8] = {0, 0, 1, -1, 1, -1, 1, -1};
  while (!open.empty()) {
    Node n = open.top();
    open.pop();
    size_t i = static_cast<size_t>(n.i);
    if (closed[i]) continue;
    closed[i] = 1;
    if (i == goal) {
      reached = true;
      break;
    }
    if (n.h < bestH) {
      bestH = n.h;
      best = i;
    }
    if (++expandedHere > kMaxExpand) break;
    int x = static_cast<int>(i % W), z = static_cast<int>(i / W);
    for (int k = 0; k < 8; ++k) {
      int nx = x + DX[k], nz = z + DZ[k];
      if (!pass(nx, nz)) continue;
      if (k >= 4 && (!pass(nx, z) || !pass(x, nz))) continue;
      size_t j = idx(nx, nz);
      if (closed[j]) continue;
      float c = gcost[i] + (k >= 4 ? 1.41421356f : 1.0f);
      if (c < gcost[j]) {
        gcost[j] = c;
        parent[j] = static_cast<int32_t>(i);
        float hh = heur(nx, nz);
        open.push({c + hh, hh, static_cast<int32_t>(j)});
      }
    }
  }
  expanded += expandedHere;
  lastWork += static_cast<uint64_t>(expandedHere);
  size_t end = reached ? goal : best;
  if (end == s) return false;
  std::vector<size_t> cells;
  for (size_t c = end; c != s; c = static_cast<size_t>(parent[c])) cells.push_back(c);
  cells.push_back(s);
  std::reverse(cells.begin(), cells.end());
  // line-of-sight smoothing
  size_t anchor = 0;
  while (anchor + 1 < cells.size()) {
    size_t far = anchor + 1;
    int ax = static_cast<int>(cells[anchor] % W), az = static_cast<int>(cells[anchor] / W);
    for (size_t k = cells.size() - 1; k > anchor + 1; --k) {
      int bx = static_cast<int>(cells[k] % W), bz = static_cast<int>(cells[k] / W);
      if (LineOfSightP(pass, ax, az, bx, bz)) {
        far = k;
        break;
      }
    }
    int fx = static_cast<int>(cells[far] % W), fz = static_cast<int>(cells[far] / W);
    out->push_back({fx + hx, 0, fz + hz});
    anchor = far;
  }
  if (reached) out->back() = {gx + hx, to.y, gz + hz};
  return true;
}

// [r17-perf] Round 17 fix 1 (archive/ai-plans/round-17-perf.md): CanReach (navigation.h). Its search is FindPath's A*
// node for node (the same open list order: push_heap / pop_heap are what std::priority_queue does), with the cost and
// closed marks in buffers kept between calls, stamped per search, and without the path (CanPath reads only whether
// it ends in the goal's cell, which it does exactly when the search reaches the goal).
namespace {
struct ReachNode {
  float f, h;
  int32_t i;
  bool operator<(const ReachNode& o) const { return f != o.f ? f > o.f : h > o.h; }
};
}  // namespace

struct Navigation::ReachScratch {
  std::vector<float> g;        // the cost to a cell, valid where mark is gen (open) or gen + 1 (closed)
  std::vector<uint32_t> mark;  // else the cell is not seen in this search (FindPath's 1e30)
  uint32_t gen = 0;
  std::vector<ReachNode> heap;  // the open list
  std::vector<std::vector<int32_t>> bk;  // [fl2] ReachCert's bucket queue (4,096 circular buckets by f; made at its first use)
  std::vector<uint32_t> hist;     // [fl2] ReachCert's cells that are surely expanded, by the f they count from
};

// [pr03] (players' report PR-03, 2026-12-12) ReachKnown (navigation.h CanReach). The search's cap, its 400,000
// expansions; a goal is reached unless the cap stops the search first.
namespace {
constexpr int kReachCapDefault = 400000;
// [fl2] the cap is the game's rule; MOHO64_CANPATH_CAP only lowers it, for the tests of ReachCert
inline int ReachCapValue() {
  static const int v = [] {
    const char* e = std::getenv("MOHO64_CANPATH_CAP");
    const int n = e ? std::atoi(e) : 0;
    return n > 0 ? n : kReachCapDefault;
  }();
  return v;
}
// [fl2] MOHO64_CANPATH_CERT=off: ReachCert is not asked; =ab: asked and checked against the search; else (the default) asked
inline int CertModeValue() {
  static const int v = [] {
    const char* e = std::getenv("MOHO64_CANPATH_CERT");
    return !e ? 0 : std::strcmp(e, "off") == 0 ? 1 : std::strcmp(e, "ab") == 0 ? 2 : 0;
  }();
  return v;
}
// [fl3] The start's distances (one build, 0.7 s on an 80 km map, a stall in one beat) only ever answered what the search
// would answer too; with ReachCert asking first they answered 2 of 16,000 questions in a 15-minute Shards game. They are
// made only when the certificate is off (MOHO64_CANPATH_CERT=off), or with MOHO64_CANPATH_FIELD=1. Not made, ReachKnown
// says -1 (not known) for the cases that would have needed them, as it does while they are not made yet: the answer is the
// search's, as before.
// [path107] ... and for one start that is asked about over and over: X1CA_002's scout platoons ask for about 210 points
// from one place in one beat (PR-03 again, from ui-85 on: 210 certificates, 0.5 to 2.2 s in that beat). Once ReachCert's
// searches from one start, the grid unchanged, have popped kFieldRepeat times the start's cells (cw below, repeat_), the
// distances are made after all. Measured (1,024 x 1,024 cells, busy PC): 52 ns a pop, 34 ns a cell for the distances, so
// what is lost at worst is less than what was spent already. The answer stays the search's.
constexpr uint64_t kFieldRepeat = 1;
inline bool FieldWanted() {
  static const bool v = [] {
    const char* e = std::getenv("MOHO64_CANPATH_FIELD");
    return CertModeValue() == 1 || (e && *e == '1');
  }();
  return v;
}
// [path107] MOHO64_CANPATH_REPEAT=off: never made for a start asked over and over (as ui-85 to ui-106; a test's switch)
inline bool FieldRepeatOn() {
  static const bool v = [] {
    const char* e = std::getenv("MOHO64_CANPATH_REPEAT");
    return !(e && std::strcmp(e, "off") == 0);
  }();
  return v;
}
constexpr int kFieldBlock = 16;  // the start's distances summed per block of 16 x 16 cells
// The octile distance with a diagonal factor below the search's 0.41421356f: never more than its heuristic.
inline double OctileLow(double dx, double dz) { return dx >= dz ? dx + dz * 0.4142 : dz + dx * 0.4142; }
}  // namespace

// The start's distances over the cells the search can step to, kept while the grid's stamp and the start stay;
// `debt`: the searches' expansions from that start meanwhile. They are the shortest paths with steps of 5 (straight)
// and 7 (diagonal), the search's own steps (8 neighbours, a diagonal only past two side cells that can be stood on),
// found with a bucket queue: a cell's path cost in the search's steps (1 and 1.41421356) is at least d / 5 (7 / 5 is
// less than 1.41421356) and the goal's shortest at most d / 5 * 1.0102 (1.41421356 * 5 / 7).
struct Navigation::ReachField {
  const PathGrid* g = nullptr;
  uint64_t stamp = 0;
  int64_t start = -1;
  uint64_t debt = 0;
  bool made = false;
  std::vector<uint32_t> d;  // UINT32_MAX: not one of the start's cells
  int bw = 0, bh = 0;       // blocks per row, per column
  std::vector<int32_t> count;
  std::vector<uint32_t> lo, hi;  // per block: its cells of the start's, their smallest and largest d
  std::vector<int32_t> bucket[8];
  std::vector<int32_t> between;  // (ReachKnown's count: the blocks taken cell by cell if need be)
};

int Navigation::ReachKnown(const PathGrid* g, int sx, int sz, int gx, int gz) {
  const int W = g->width(), H = g->height();
  const uint64_t stamp = g->PassStamp();
  // [path107] the certificates' work from this very start on this very grid (the regions are then worth making too:
  // the start's cells number at most W * H)
  const int64_t s = static_cast<int64_t>(sz) * W + sx;
  const uint64_t asked =
      FieldRepeatOn() && repeat_.g == g && repeat_.stamp == stamp && repeat_.start == s ? repeat_.work : 0;
  if (!g->RegionsValid()) {
    // (made once the searches since the grid's last change cost about as much as a flood fill of it)
    if (g->regionDebtStamp != stamp) g->regionDebtStamp = stamp, g->regionDebt = 0;
    if (g->regionDebt < static_cast<uint64_t>(W) * H / 32 && asked < static_cast<uint64_t>(W) * H * kFieldRepeat)
      return -1;
    const double t0 = prof::NowMs();
    g->MakeRegions();
    regionMs += prof::NowMs() - t0;
  }
  // the cells the search can step to: the start's region, or (a start that cannot be stood on) the start and the
  // regions of its four neighbours (a diagonal step needs both side cells, which are such neighbours)
  int32_t regions[4];
  int nr = 0;
  int64_t cells = 0;
  const int32_t own = g->Region(sx, sz);
  if (own >= 0) {
    regions[nr++] = own;
    cells = g->RegionSize(own);
  } else {
    cells = 1;
    const int NX[4] = {sx + 1, sx - 1, sx, sx}, NZ[4] = {sz, sz, sz + 1, sz - 1};
    for (int k = 0; k < 4; ++k) {
      const int32_t r = g->Region(NX[k], NZ[k]);
      if (r < 0 || std::find(regions, regions + nr, r) != regions + nr) continue;
      regions[nr++] = r;
      cells += g->RegionSize(r);
    }
  }
  const int32_t goal = g->Region(gx, gz);
  if (goal < 0 || std::find(regions, regions + nr, goal) == regions + nr) {
    ++reachExits[6];
    return 0;  // (the search closes all its cells, the goal not among them)
  }
  if (cells - 1 <= ReachCapValue()) {
    ++reachExits[7];
    return 1;  // (it expands at most cells - 1 others than the goal)
  }
  // many cells: the start's distances
  // [path107] asked over and over, or made for it already (another start asked about in between ends the count)
  const bool again = asked >= static_cast<uint64_t>(cells) * kFieldRepeat ||
                     (FieldRepeatOn() && field_ && field_->made && field_->g == g && field_->stamp == stamp &&
                      field_->start == s);
  if (!FieldWanted() && !again) return -1;  // [fl3]
  if (!field_) field_ = std::make_unique<ReachField>();
  ReachField& F = *field_;
  if (F.g != g || F.stamp != stamp || F.start != s) {
    F.g = g, F.stamp = stamp, F.start = s, F.debt = 0, F.made = false;
  }
  if (!F.made) {
    if (!again && F.debt < static_cast<uint64_t>(cells) / 16) return -1;
    const double t0 = prof::NowMs();
    const size_t N = static_cast<size_t>(W) * H;
    const uint32_t kNone = std::numeric_limits<uint32_t>::max();
    F.d.assign(N, kNone);
    F.bw = (W + kFieldBlock - 1) / kFieldBlock;
    F.bh = (H + kFieldBlock - 1) / kFieldBlock;
    const size_t nb = static_cast<size_t>(F.bw) * F.bh;
    F.count.assign(nb, 0);
    F.lo.assign(nb, kNone);
    F.hi.assign(nb, 0);
    for (auto& b : F.bucket) b.clear();
    // (regions valid: a cell can be stood on exactly when its region is not -1)
    auto can = [&](int x, int z) { return g->Region(x, z) >= 0; };
    static const int DX[8] = {1, -1, 0, 0, 1, 1, -1, -1};
    static const int DZ[8] = {0, 0, 1, -1, 1, -1, 1, -1};
    F.d[static_cast<size_t>(s)] = 0;
    F.bucket[0].push_back(static_cast<int32_t>(s));
    size_t pending = 1;
    for (uint32_t cur = 0; pending > 0; ++cur) {
      std::vector<int32_t>& b = F.bucket[cur & 7];
      for (size_t k = 0; k < b.size(); ++k) {  // (a step of 5 or 7 lands in another bucket: b does not grow here)
        const size_t i = static_cast<size_t>(b[k]);
        --pending;
        if (F.d[i] != cur) continue;  // (a longer entry of a cell already done)
        const int x = static_cast<int>(i % W), z = static_cast<int>(i / W);
        const size_t blk = static_cast<size_t>(z / kFieldBlock) * F.bw + x / kFieldBlock;
        ++F.count[blk];
        F.lo[blk] = std::min(F.lo[blk], cur);
        F.hi[blk] = std::max(F.hi[blk], cur);
        // (the four straight neighbours first: a diagonal step needs the two of them at its sides)
        const bool side[4] = {can(x + 1, z), can(x - 1, z), can(x, z + 1), can(x, z - 1)};
        for (int k8 = 0; k8 < 8; ++k8) {
          const int nx = x + DX[k8], nz = z + DZ[k8];
          if (k8 < 4 ? !side[k8]
                     : !(side[DX[k8] > 0 ? 0 : 1] && side[DZ[k8] > 0 ? 2 : 3] && can(nx, nz)))
            continue;
          const size_t j = static_cast<size_t>(nz) * W + nx;
          const uint32_t c = cur + (k8 >= 4 ? 7u : 5u);
          if (c < F.d[j]) {
            F.d[j] = c;
            F.bucket[c & 7].push_back(static_cast<int32_t>(j));
            ++pending;
          }
        }
      }
      b.clear();
    }
    F.made = true;
    ++fieldBuilds;
    fieldMs += prof::NowMs() - t0;
  }
  // Every cell c the search expands before the goal has (its cost) + (its heuristic) at most the shortest path's cost,
  // give or take the float sums' rounding (margin 1% + 1): so d(c) / 5 + OctileLow(c, goal) <= bound. The cells
  // that may are counted: a block whose smallest d leaves it out counts none, any other all of its cells; only when
  // that is over the cap are the blocks in between (some cells in, some out) taken cell by cell.
  const uint32_t dg = F.d[static_cast<size_t>(gz) * W + gx];
  if (dg == std::numeric_limits<uint32_t>::max()) return -1;  // (cannot be: the goal is in the start's cells)
  const double bound = dg / 5.0 * 1.0102 * 1.01 + 1.0;
  int64_t count = 0;
  std::vector<int32_t>& between = F.between;
  between.clear();
  for (int bz = 0; bz < F.bh; ++bz) {
    const int z0 = bz * kFieldBlock, z1 = std::min(H, z0 + kFieldBlock) - 1;
    const double dzNear = std::max({0, z0 - gz, gz - z1}), dzFar = std::max(std::abs(gz - z0), std::abs(gz - z1));
    for (int bx = 0; bx < F.bw; ++bx) {
      const size_t blk = static_cast<size_t>(bz) * F.bw + bx;
      if (!F.count[blk]) continue;
      const int x0 = bx * kFieldBlock, x1 = std::min(W, x0 + kFieldBlock) - 1;
      const double dxNear = std::max({0, x0 - gx, gx - x1}), dxFar = std::max(std::abs(gx - x0), std::abs(gx - x1));
      if (F.lo[blk] / 5.0 + OctileLow(dxNear, dzNear) > bound) continue;
      count += F.count[blk];
      if (F.hi[blk] / 5.0 + OctileLow(dxFar, dzFar) > bound) between.push_back(static_cast<int32_t>(blk));
    }
  }
  for (size_t k = 0; k < between.size() && count > ReachCapValue(); ++k) {
    const int bx = between[k] % F.bw, bz = between[k] / F.bw;
    const int x0 = bx * kFieldBlock, x1 = std::min(W, x0 + kFieldBlock) - 1;
    const int z0 = bz * kFieldBlock, z1 = std::min(H, z0 + kFieldBlock) - 1;
    for (int z = z0; z <= z1; ++z)
      for (int x = x0; x <= x1; ++x) {
        const uint32_t dc = F.d[static_cast<size_t>(z) * W + x];
        if (dc != std::numeric_limits<uint32_t>::max() &&
            dc / 5.0 + OctileLow(std::abs(x - gx), std::abs(z - gz)) > bound)
          --count;  // (one of the block's cells, out)
      }
  }
  if (count > ReachCapValue()) return -1;
  ++reachExits[8];
  return 1;  // (at most kReachCap cells expanded, the goal among them)
}

// [fl2] ReachCert (navigation.h). The A* of CanReach answers one thing: is the goal popped before the cap (the cap-th
// expansion of a cell that is not the goal, 400,000) stops it. Where that can be known for certain it is decided here,
// without that search, from the same graph (the cells that can be stood on, a diagonal step only past both side cells)
// searched with whole-number costs: 1000 per straight step, 1414 per diagonal step, the heuristic
// H = 1000 * max + 414 * min of the cell's distances to the goal (consistent: no step lowers it by more than its cost,
// so f = d + H never falls along a step and rises by at most 2 * 1414), in a bucket queue (4,096 circular buckets by
// f). Each cell is popped once with its exact whole-number distance d (the cheapest path in those costs).
// The real steps cost 1 and 1.41421356 (the real A*'s float sums), and 1414 / 1000 is a little below that:
//   (1) the real cost of any path is at least its whole-number cost / 1000, so the real cost of the best path to c is
//       at least d / 1000;
//   (2) the real cost of the whole-number-cheapest path to c is at most d / 1000 * 1.00016 (1.41421356 / 1.414).
// The real A* adds floats: a path of n steps has its float cost within n * 2^-24 (times its value, plus the rounding of
// f = g + h) of the real cost; n is at most the cost: the margins below use 7e-8 per step and 0.05 absolute.
//   Not reached (certain): the real A* (a consistent heuristic) expands every cell whose f = g + h is below the goal's
//   f before the goal. While the whole-number search has not popped the goal at f = cur (every cell below cur popped),
//   the goal's real cost is at least cur / 1000 (less the float margin). A popped cell whose upper bound of g plus its
//   h (the same float expression the real A* uses) is below that is expanded by the real A* for sure; more than `cap`
//   of those, and the cap stops the real A* before the goal. Each such cell is counted once when cur reaches the f
//   from which it counts (hist, by steps of 256).
//   Reached (certain): once the goal is popped (cost dg), the real goal cost is at most dg / 1000 * 1.00016 (plus the
//   margin), and a cell the real A* expands before the goal has f at most that, so whole-number f = d + H at most
//   Fmax. The whole-number search goes on to Fmax and counts the cells it pops (the goal's neighbours behind it are
//   not stepped to from it, as in the real A*). When they number at most cap + 1, goal among them, the real A* expands
//   at most cap others before the goal: reached.
//   A goal never popped with every cell done is not reached by the real A* either.
//   Else (-1): a count too close to the cap to tell, too many pops, a step the heuristic does not allow; the real A*
//   runs as before. The pass test is PathGrid::Passable on the arrays (View); call it only where ReachKnown is allowed
//   (no escape cells: no start inside a structure; not inside a parallel task).
int Navigation::ReachCert(const PathGrid* grid, ReachScratch& r, int sx, int sz, int gx, int gz, int cap,
                          int64_t* work) {
  constexpr uint32_t kStraight = 1000, kDiag = 1414;
  constexpr int kBuckets = 4096;
  constexpr double kUp = 1.00016, kEps = 7e-8, kAbs = 0.05;
  constexpr uint32_t kQuant = 256;  // hist's step
  const PathGrid::PassView pv = grid->View();
  const int W = pv.w, H = pv.h;
  const size_t N = static_cast<size_t>(W) * H;
  *work = 0;
  certWhy = 0;
  if (r.mark.size() != N) {
    r.g.assign(N, 0.0f);
    r.mark.assign(N, 0);
    r.gen = 0;
  }
  if (r.gen >= 0xFFFFFFF0u) {
    std::fill(r.mark.begin(), r.mark.end(), 0u);
    r.gen = 0;
  }
  r.gen += 2;
  const uint32_t open = r.gen, shut = r.gen + 1;
  uint32_t* const mark = r.mark.data();
  float* const gf = r.g.data();  // (the whole-number distance d is kept in the float's four bytes)
  auto getd = [&](size_t i) {
    uint32_t v;
    std::memcpy(&v, &gf[i], sizeof v);
    return v;
  };
  auto setd = [&](size_t i, uint32_t v) { std::memcpy(&gf[i], &v, sizeof v); };
  auto pass = [&](int x, int z) -> bool {
    if (static_cast<unsigned>(x) >= static_cast<unsigned>(W) || static_cast<unsigned>(z) >= static_cast<unsigned>(H))
      return false;
    const size_t i = static_cast<size_t>(z) * W + x;
    uint8_t caps = pv.cells[i];
    if (!pv.ignoreStructures && (caps & 3) && pv.blocked[i]) caps &= 0xFC;
    if ((caps & 8) && pv.blockedWater[i]) caps &= 0xF7;
    return caps != 0;
  };
  auto hint = [&](int x, int z) -> uint32_t {
    const uint32_t ax = static_cast<uint32_t>(std::abs(x - gx)), az = static_cast<uint32_t>(std::abs(z - gz));
    return ax >= az ? kStraight * ax + (kDiag - kStraight) * az : kStraight * az + (kDiag - kStraight) * ax;
  };
  auto hflt = [&](int x, int z) -> float {  // (CanReach's heuristic, the same expression)
    const float ax = static_cast<float>(std::abs(x - gx)), az = static_cast<float>(std::abs(z - gz));
    return ax >= az ? ax + az * 0.41421356f : az + ax * 0.41421356f;
  };
  if (r.bk.size() != static_cast<size_t>(kBuckets)) r.bk.assign(static_cast<size_t>(kBuckets), {});
  for (auto& b : r.bk) b.clear();
  r.hist.clear();
  const size_t goal = static_cast<size_t>(gz) * W + gx;
  const size_t start = static_cast<size_t>(sz) * W + sx;
  const uint32_t f0 = hint(sx, sz);
  setd(start, 0);
  mark[start] = open;
  r.bk[f0 & (kBuckets - 1)].push_back(static_cast<int32_t>(start));
  int64_t pending = 1, pops = 0, sure = 0;
  const int64_t popLimit = static_cast<int64_t>(cap) * 3 + 1000;
  bool goalIn = false;
  uint32_t fmax = 0;
  size_t histPos = 0;
  static const int DX[8] = {1, -1, 0, 0, 1, 1, -1, -1};
  static const int DZ[8] = {0, 0, 1, -1, 1, -1, 1, -1};
  for (uint32_t cur = f0; pending > 0; ++cur) {
    if (goalIn && cur > fmax) break;
    if (!goalIn) {
      while (histPos <= cur / kQuant) {  // (the cells that count from a step of 256 at or below cur)
        if (histPos < r.hist.size()) sure += r.hist[histPos];
        ++histPos;
      }
      if (sure > cap) {
        *work = pops;
        certWhy = 1;
        return 0;  // (more cells than the cap are expanded before the goal)
      }
    }
    std::vector<int32_t>& b = r.bk[cur & (kBuckets - 1)];
    for (size_t k = 0; k < b.size(); ++k) {  // (a step may land in this bucket again: b grows)
      const size_t i = static_cast<size_t>(b[k]);
      --pending;
      if (mark[i] == shut) continue;  // (done already)
      const int x = static_cast<int>(static_cast<uint32_t>(i) % static_cast<uint32_t>(W));
      const int z = static_cast<int>(static_cast<uint32_t>(i) / static_cast<uint32_t>(W));
      const uint32_t di = getd(i);
      if (di + hint(x, z) != cur) continue;  // (a longer entry of a cell found a shorter way later)
      mark[i] = shut;
      if (++pops > popLimit || (goalIn && pops > static_cast<int64_t>(cap) + 1)) {
        *work = pops;
        certWhy = pops > popLimit ? 4 : 5;
        return -1;
      }
      if (i == goal) {
        goalIn = true;
        const double dg = di / 1000.0;
        const double cmax = dg * kUp * (1.0 + kEps * 1.01 * dg) + kAbs;
        const double eps = kEps * 1.01 * (cmax + 0.1);
        fmax = static_cast<uint32_t>(1000.0 * (cmax + kAbs) * (1.0 + 2.0 * eps)) + 2;
        continue;  // (the real A* stops at the goal: no steps from it)
      }
      if (!goalIn) {
        // the f from which this cell is surely expanded: its g at most dc * kUp (float margin), plus h, plus margin,
        // must be below the goal's cost at least cur / 1000 (less its float margin)
        const double dc = di / 1000.0;
        const double a = dc * kUp * (1.0 + kEps * 1.01 * dc) + static_cast<double>(hflt(x, z)) + kAbs;
        const double need = a * (1.0 + kEps * 1.01 * a) + kAbs;
        const double key = std::floor(need * 1000.0) + 1.0;
        if (key <= static_cast<double>(cur)) {
          ++sure;
        } else if (key < static_cast<double>(cur) + 1.0e7) {  // (one further off is not counted: fewer sure cells)
          const size_t hi = static_cast<size_t>(key) / kQuant + 1;
          if (hi >= r.hist.size()) r.hist.resize(hi + 1, 0);
          ++r.hist[hi];
        }
      }
      // (the four straight neighbours first: a diagonal step needs the two of them at its sides)
      bool side[4];
      side[0] = pass(x + 1, z);
      side[1] = pass(x - 1, z);
      side[2] = pass(x, z + 1);
      side[3] = pass(x, z - 1);
      for (int k8 = 0; k8 < 8; ++k8) {
        const int nx = x + DX[k8], nz = z + DZ[k8];
        if (k8 < 4) {
          if (!side[k8]) continue;
        } else {
          if (!(side[DX[k8] > 0 ? 0 : 1] && side[DZ[k8] > 0 ? 2 : 3] && pass(nx, nz))) continue;
        }
        const size_t j = static_cast<size_t>(nz) * W + nx;
        const uint32_t mj = mark[j];
        if (mj == shut) continue;
        const uint32_t nd = di + (k8 >= 4 ? kDiag : kStraight);
        if (mj == open && nd >= getd(j)) continue;
        const uint32_t nf = nd + hint(nx, nz);
        if (nf < cur || nf - cur >= static_cast<uint32_t>(kBuckets)) {  // (cannot be: a consistent heuristic)
          *work = pops;
          certWhy = 6;
          return -1;
        }
        setd(j, nd);
        mark[j] = open;
        r.bk[nf & (kBuckets - 1)].push_back(static_cast<int32_t>(j));
        ++pending;
      }
    }
    b.clear();
  }
  *work = pops;
  certWhy = goalIn ? 3 : 2;
  if (!goalIn) return 0;  // (every cell the real A* can step to is done and the goal is not among them)
  return pops <= static_cast<int64_t>(cap) + 1 ? 1 : -1;
}

bool Navigation::CanReach(const NamedFootprint& fp, const Vec3& from, const Vec3& to) {
  MOHO_ZONE("CanReach (grid)");
  const PathGrid* g = Grid(fp);
  if (!g) return true;  // (FindPath's path is {to}: it ends in the goal's cell)
  const float hx = fp.sizeX * 0.5f, hz = fp.sizeZ * 0.5f;
  // (FindPath's escape from the structures the unit stands in, and its test of a cell)
  std::vector<OccupiedRect> escape;
  {
    int ox = static_cast<int>(std::nearbyint(from.x - hx)), oz = static_cast<int>(std::nearbyint(from.z - hz));
    if (g->Blocked(ox, oz))
      for (const auto& r : structures_)
        if (r.x0 < ox + g->sizeX && ox < r.x1 && r.z0 < oz + g->sizeZ && oz < r.z1) escape.push_back(r);
  }
  auto pass = [&](int x, int z) -> bool {
    if (g->Passable(x, z)) return true;
    if (escape.empty() || !g->Caps(x, z)) return false;
    for (int cz = std::max(0, z); cz < std::min(map_->height(), z + g->sizeZ); ++cz)
      for (int cx = std::max(0, x); cx < std::min(map_->width(), x + g->sizeX); ++cx) {
        const size_t i = static_cast<size_t>(cz) * map_->width() + cx;
        if (!occ_[i] && !occWater_[i]) continue;
        bool mine = false;
        for (const auto& r : escape) mine = mine || (r.x0 <= cx && cx < r.x1 && r.z0 <= cz && cz < r.z1);
        if (!mine) return false;
      }
    return true;
  };
  ++searches;
  lastWork = 1;
  int sx = static_cast<int>(std::nearbyint(from.x - hx)), sz = static_cast<int>(std::nearbyint(from.z - hz));
  int gx = static_cast<int>(std::nearbyint(to.x - hx)), gz = static_cast<int>(std::nearbyint(to.z - hz));
  const int tx = gx, tz = gz;  // the goal's own cell (CanPath's GoalCell: the same rounding)
  const int W = g->width(), H = g->height();
  sx = std::clamp(sx, 0, W - 1);
  sz = std::clamp(sz, 0, H - 1);
  gx = std::clamp(gx, 0, W - 1);
  gz = std::clamp(gz, 0, H - 1);
  if (sx == gx && sz == gz) {  // (FindPath's path is {to})
    ++reachExits[0];
    return true;
  }
  // FindPath's path ends in a cell of the map that can be stood on (or in none): never in a goal cell off the map or
  // one that cannot be stood on (FindPath moves such a goal to the nearest cell that can)
  if (gx != tx || gz != tz || !pass(gx, gz)) {
    ++reachExits[1];
    return false;
  }
  const int32_t comp = g->Component(gx, gz);
  if (g->Component(sx, sz) != comp && g->Component(sx + 1, sz) != comp && g->Component(sx - 1, sz) != comp &&
      g->Component(sx, sz + 1) != comp && g->Component(sx, sz - 1) != comp) {
    ++reachExits[2];
    return false;
  }
  lastWork = static_cast<uint64_t>(std::max(std::abs(gx - sx), std::abs(gz - sz))) + 1;
  if (LineOfSightP(pass, sx, sz, gx, gz)) {
    ++reachExits[3];
    return true;
  }
  // [pr03] the search's answer where it is certain without it (ReachKnown; not for a start inside a structure, whose
  // escape cells it does not count, nor inside a parallel task, as its regions and distances are shared)
  static const int fastMode = [] {
    const char* v = std::getenv("MOHO64_CANPATH_FAST");
    return !v ? 0 : std::strcmp(v, "off") == 0 ? 1 : std::strcmp(v, "ab") == 0 ? 2 : 0;
  }();
  const bool fast = fastMode != 1 && escape.empty() && !InParallelTask();
  int known = -1;
  if (fast) {
    known = ReachKnown(g, sx, sz, gx, gz);
    if (known >= 0 && fastMode == 0) return known == 1;
  }
  // the search's work counted towards the regions and the start's distances (ReachKnown's when to make them)
  uint64_t counted = 0;
  auto addDebt = [&](uint64_t work) {
    if (!g->RegionsValid() && g->regionDebtStamp == g->PassStamp()) g->regionDebt += work;
    if (field_ && field_->g == g && field_->stamp == g->PassStamp() &&
        field_->start == static_cast<int64_t>(sz) * W + sx)
      field_->debt += work;
    counted += work;
  };
  ReachScratch local;  // (a call inside a parallel task: buffers of its own)
  if (!reach_) reach_ = std::make_unique<ReachScratch>();
  ReachScratch& r = InParallelTask() ? local : *reach_;
  // [fl2] the answer from ReachCert where it is certain (MOHO64_CANPATH_CERT=off: never; =ab: also the search, every
  // difference logged and counted). Only where ReachKnown's conditions hold (no escape cells, not in a parallel task).
  const int certMode = CertModeValue();  // [fl3] (the same switch, read once by CertModeValue)
  int cert = -1;
  if (fast && known < 0 && certMode != 1) {
    const double c0 = prof::NowMs();
    int64_t cw = 0;
    cert = ReachCert(g, r, sx, sz, gx, gz, ReachCapValue(), &cw);
    certMs += prof::NowMs() - c0;
    // [path107] counted per start and grid (ReachKnown: when the start's distances are worth making)
    const int64_t from1 = static_cast<int64_t>(sz) * W + sx;
    if (repeat_.g != g || repeat_.stamp != g->PassStamp() || repeat_.start != from1)
      repeat_ = {g, g->PassStamp(), from1, 0};
    repeat_.work += static_cast<uint64_t>(std::max<int64_t>(cw, 0));
    ++reachExits[cert < 0 ? 11 : cert == 1 ? 9 : 10];
    if (cert >= 0 && certMode == 0) {
      // (not counted towards the regions' and distances' making: their time is only worth it for searches that cost
      // more than this)
      lastWork += static_cast<uint64_t>(cw);
      return cert == 1;
    }
  }
  const size_t N = static_cast<size_t>(W) * H;
  if (r.mark.size() != N) {
    r.g.assign(N, 0.0f);
    r.mark.assign(N, 0);
    r.gen = 0;
  }
  if (r.gen >= 0xFFFFFFF0u) {
    std::fill(r.mark.begin(), r.mark.end(), 0u);
    r.gen = 0;
  }
  r.gen += 2;
  const uint32_t open = r.gen, shut = r.gen + 1;
  auto idx = [W](int x, int z) { return static_cast<size_t>(z) * W + x; };
  auto heur = [&](int x, int z) {
    float ax = static_cast<float>(std::abs(x - gx)), az = static_cast<float>(std::abs(z - gz));
    return ax >= az ? ax + az * 0.41421356f : az + ax * 0.41421356f;
  };
  std::vector<ReachNode>& q = r.heap;
  q.clear();
  auto push = [&](const ReachNode& n) {
    q.push_back(n);
    std::push_heap(q.begin(), q.end());
  };
  const bool viewPass = escape.empty();
  const PathGrid::PassView pv = g->View();
  auto vpass = [&](int x, int z) -> bool {  // (Passable(x, z) without the escape cells, on the arrays)
    if (static_cast<unsigned>(x) >= static_cast<unsigned>(pv.w) || static_cast<unsigned>(z) >= static_cast<unsigned>(pv.h))
      return false;
    const size_t ci = static_cast<size_t>(z) * pv.w + x;
    uint8_t caps = pv.cells[ci];
    if (!pv.ignoreStructures && (caps & 3) && pv.blocked[ci]) caps &= 0xFC;
    if ((caps & 8) && pv.blockedWater[ci]) caps &= 0xF7;
    return caps != 0;
  };
  const size_t s = idx(sx, sz), goal = idx(gx, gz);
  r.g[s] = 0;
  r.mark[s] = open;
  push({heur(sx, sz), heur(sx, sz), static_cast<int32_t>(s)});
  const int kMaxExpand = ReachCapValue();  // [pr03] (the same 400,000; ReachKnown reads it)
  int expandedHere = 0;
  bool reached = false;
  static const int DX[8] = {1, -1, 0, 0, 1, 1, -1, -1};
  static const int DZ[8] = {0, 0, 1, -1, 1, -1, 1, -1};
  while (!q.empty()) {
    const ReachNode n = q.front();
    std::pop_heap(q.begin(), q.end());
    q.pop_back();
    const size_t i = static_cast<size_t>(n.i);
    if (r.mark[i] == shut) continue;
    r.mark[i] = shut;
    if (i == goal) {
      reached = true;
      break;
    }
    if (++expandedHere > kMaxExpand) break;
    // [pr03] every 8,192 expansions, while the answer is not known: the work so far counted and ReachKnown asked
    // again (it makes the regions or distances once the work since the grid's change is enough). Known: given at once
    // (=ab: the search goes on to compare). The search's own state is untouched, so going on changes nothing.
    if (fast && known < 0 && (expandedHere & 8191) == 0) {
      addDebt(static_cast<uint64_t>(expandedHere) - counted);
      known = ReachKnown(g, sx, sz, gx, gz);
      if (known >= 0 && fastMode == 0) {
        expanded += expandedHere;
        lastWork += static_cast<uint64_t>(expandedHere);
        return known == 1;
      }
    }
    const int x = static_cast<int>(i % W), z = static_cast<int>(i / W);
    // [fl2] no escape cells: the same pass test (PathGrid::Passable) on the arrays, each side cell tested once
    bool side[4] = {false, false, false, false};
    if (viewPass) {
      side[0] = vpass(x + 1, z);
      side[1] = vpass(x - 1, z);
      side[2] = vpass(x, z + 1);
      side[3] = vpass(x, z - 1);
    }
    for (int k = 0; k < 8; ++k) {
      const int nx = x + DX[k], nz = z + DZ[k];
      if (viewPass) {
        if (k < 4 ? !side[k] : !(side[DX[k] > 0 ? 0 : 1] && side[DZ[k] > 0 ? 2 : 3] && vpass(nx, nz))) continue;
      } else {
        if (!pass(nx, nz)) continue;
        if (k >= 4 && (!pass(nx, z) || !pass(x, nz))) continue;
      }
      const size_t j = idx(nx, nz);
      if (r.mark[j] == shut) continue;
      const float c = r.g[i] + (k >= 4 ? 1.41421356f : 1.0f);
      if (c < (r.mark[j] == open ? r.g[j] : 1e30f)) {
        r.g[j] = c;
        r.mark[j] = open;
        const float hh = heur(nx, nz);
        push({c + hh, hh, static_cast<int32_t>(j)});
      }
    }
  }
  expanded += expandedHere;
  lastWork += static_cast<uint64_t>(expandedHere);
  ++reachExits[reached ? 4 : 5];
  if (cert >= 0) {  // [fl2] (MOHO64_CANPATH_CERT=ab)
    ++certAbCalls;
    if ((cert == 1) != reached && ++certAbDiffer <= 50)
      Logf(LogLevel::Warning, "canpath cert ab DIFFER %s from cell (%d, %d) to (%d, %d): search %d cert %d expanded %d",
           fp.name.c_str(), sx, sz, gx, gz, reached ? 1 : 0, cert, expandedHere);
    if (certAbCalls % 100 == 0)
      Logf(LogLevel::Info, "canpath cert ab: %llu calls, %llu differ", (unsigned long long)certAbCalls,
           (unsigned long long)certAbDiffer);
  }
  if (fast) {  // [pr03]
    addDebt(static_cast<uint64_t>(expandedHere) + 1 - counted);
    if (fastMode == 2) {
      ++reachAbCalls;
      if (known >= 0) {
        ++reachAbKnown;
        if ((known == 1) != reached && ++reachAbDiffer <= 50)
          Logf(LogLevel::Warning, "canpath fast ab DIFFER %s from cell (%d, %d) to (%d, %d): search %d known %d",
               fp.name.c_str(), sx, sz, gx, gz, reached ? 1 : 0, known);
      }
    }
  }
  return reached;
}

}  // namespace moho
