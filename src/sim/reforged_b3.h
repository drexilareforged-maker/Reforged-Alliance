// The Reforged AI's fight simulator, ReforgedFast.Battle3's core (ours, written for this project; 2026-12-03, moved
// here 2026-12-04 for round 12 so that the engine (sim/reforged_ai.cpp) and the test tool tools/fight/b3run.cpp run
// the one loop). Every unit at its own place; each walks at its speed to the nearest enemy, firing as it goes, and
// stops once the nearest enemy is within its kind's measured share of its reach (unarmed escorts at `unarmedStop`);
// each weapon takes the nearest enemy in its reach (counted to the target's edge, `pad` x its half size) and fires on
// its own cycle; a firing's shots land after their flight (distance / speed, 1.6 x for arcs); whole hits come from the
// measured share of the shooter's kind against the target's kind, moving or standing, spread evenly over the shots (no
// dice); shots at the dying are wasted; shields take damage first; health and shields regenerate; units keep out of
// each other. Doubles in a fixed order, no clock, no dice: the same answer on every machine.
// (round 12: a weapon may have a splash: its shot lands on the target's place and hurts every unit of the target's
// side whose edge lies within the splash, the target too, even when the target died meanwhile. A weapon without one
// is as before, shot for shot. And a kind may kite: with an enemy nearer than `kite` x its reach (to the enemy's
// edge) it walks straight away from the nearest at its speed, still firing, and counts as moving; kite 0 is as before.)
#pragma once

#include <algorithm>
#include <cmath>
#include <vector>

namespace moho {
namespace b3 {

struct Weapon {
  double maxR = 0, minR = 0, dmg = 0, salvoDelay = 0, cool = 1, speed = 0, splash = 0;
  int salvo = 1, hits = 1;
  bool indirect = false;
};
struct Kind {
  double mass = 0, maxhp = 1, regen = 0, shmax = 0, shregen = 0, speed = 0, accel = 10, r = 0.5, stop = 0.68, kite = 0;
  std::vector<Weapon> ws;
  double reach = 0;
};
struct Gun {
  int target = -1;
  double ready = 0, acc = 0.5;
};
struct Unit {
  int side = 0, kind = 0;
  double x = 0, y = 0, hp = 1, shield = 0, v = 0;
  bool dead = false, engaged = false;
  std::vector<Gun> guns;
};
struct Shot {
  double arrive;
  int target, shooter;
  double dmg;
  double splash;
};
struct Opts {
  double seconds = 180, dt = 0.1, aim = 0.5, pad = 1, sep = 1, unarmedStop = 25;
};
struct Result {
  double lost[2] = {0, 0};
  int dead[2] = {0, 0};
  double seconds = 0;
};

inline double Dist(const Unit& a, const Unit& b) {
  const double dx = b.x - a.x, dy = b.y - a.y;
  return std::sqrt(dx * dx + dy * dy);
}

inline void Hurt(Unit& f, double dmg) {
  double take = dmg;
  if (f.shield > 0) {
    const double a = std::min(f.shield, take);
    f.shield -= a;
    take -= a;
  }
  f.hp -= take;
  if (f.hp <= 0) f.dead = true;
}

// kinds: each with its weapons and reach (Kind::reach the longest maxR); units: their guns sized to their kind's
// weapons; shares: K x K x 2 (shooter s, target t: ((s * K) + t) * 2, +1 moving)
// [r17-tick] (2026-12-11) RunPlain: the loop as it was, every search a walk over every unit; Run (below) gives the same
// through cells. Kept for the check (MOHO64_R17_BATTLE3) and for what Run cannot put in cells.
inline Result RunPlain(const std::vector<Kind>& kinds, std::vector<Unit>& us, const std::vector<double>& shares, const Opts& o) {
  const int K = static_cast<int>(kinds.size());
  const int N = static_cast<int>(us.size());
  const double seconds = o.seconds, dt = o.dt, aim = o.aim, pad = o.pad, sep = o.sep, unarmedStop = o.unarmedStop;
  std::vector<Shot> shots, keep;
  std::vector<int> alive[2];
  double t = 0;
  while (t < seconds) {
    alive[0].clear();
    alive[1].clear();
    for (int i = 0; i < N; ++i)
      if (!us[i].dead) alive[us[i].side].push_back(i);
    if (alive[0].empty() || alive[1].empty()) break;
    // weapons: targets and fire, then whether each stops
    for (int s = 0; s < 2; ++s) {
      const std::vector<int>& foes = alive[1 - s];
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        const Kind& k = kinds[u.kind];
        bool engaged = false;
        for (size_t wi = 0; wi < k.ws.size(); ++wi) {
          const Weapon& w = k.ws[wi];
          Gun& g = u.guns[wi];
          if (g.target >= 0) {
            const Unit& tg = us[g.target];
            const double d = Dist(u, tg) - pad * kinds[tg.kind].r;
            if (tg.dead || d > w.maxR || d < w.minR) g.target = -1;
          }
          if (g.target < 0) {
            int best = -1;
            double bd = 1e9;
            for (int fi : foes) {
              const Unit& f = us[fi];
              const double d = Dist(u, f) - pad * kinds[f.kind].r;
              if (w.minR <= d && d <= w.maxR && d < bd) {
                best = fi;
                bd = d;
              }
            }
            if (best >= 0) {
              g.target = best;
              g.ready = std::max(g.ready, t + aim);
            }
          }
          if (g.target < 0) continue;
          if (w.maxR >= k.reach) engaged = true;
          if (t >= g.ready) {
            const Unit& tg = us[g.target];
            double flight = w.speed > 0 ? Dist(u, tg) / w.speed : 0.0;
            if (w.indirect && w.speed > 0) flight *= 1.6;
            const int moving = (tg.v > 0.5 && !tg.engaged) ? 1 : 0;
            const double sh = shares[(static_cast<size_t>(u.kind) * K + tg.kind) * 2 + moving];
            for (int q = 0; q < w.salvo; ++q) {
              g.acc += sh * w.hits;
              while (g.acc >= 1.0) {
                g.acc -= 1.0;
                shots.push_back(Shot{t + q * w.salvoDelay + flight, g.target, ui, w.dmg, w.splash});
              }
            }
            g.ready = t + w.cool;
          }
        }
        if (k.reach <= 0) {
          double nd = 1e9;
          for (int fi : foes) nd = std::min(nd, Dist(u, us[fi]));
          engaged = nd <= unarmedStop;
        } else if (engaged) {
          double nd = 1e9;
          for (int fi : foes) nd = std::min(nd, Dist(u, us[fi]) - pad * kinds[us[fi].kind].r);
          engaged = nd <= k.stop * k.reach;
        }
        u.engaged = engaged;
      }
    }
    // shots arrive
    keep.clear();
    for (const Shot& sh : shots) {
      if (sh.arrive > t) {
        keep.push_back(sh);
        continue;
      }
      Unit& f = us[sh.target];
      if (sh.splash > 0) {
        // (round 12) on the target's place: every living unit of its side whose edge is within the splash
        const double cx = f.x, cy = f.y;
        const int side = f.side;
        for (int i = 0; i < N; ++i) {
          Unit& g = us[i];
          if (g.dead || g.side != side) continue;
          const double dx = g.x - cx, dy = g.y - cy;
          if (std::sqrt(dx * dx + dy * dy) - kinds[g.kind].r <= sh.splash) Hurt(g, sh.dmg);
        }
        continue;
      }
      if (f.dead) continue;
      Hurt(f, sh.dmg);
    }
    shots.swap(keep);
    // movement: on to the nearest living enemy
    for (int s = 0; s < 2; ++s) {
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        if (u.dead) continue;
        const Kind& k = kinds[u.kind];
        if (k.kite > 0 && k.reach > 0 && k.speed > 0) {
          // (round 12) the kiter: away from the nearest living enemy while it is within kite x reach
          int near = -1;
          double nd = 0;
          for (int fi : alive[1 - s]) {
            if (us[fi].dead) continue;
            const double d = Dist(u, us[fi]) - pad * kinds[us[fi].kind].r;
            if (near < 0 || d < nd) {
              near = fi;
              nd = d;
            }
          }
          if (near >= 0 && nd < k.kite * k.reach) {
            u.v = std::min(k.speed, u.v + k.accel * dt);
            const double dx = u.x - us[near].x, dy = u.y - us[near].y;
            const double d = std::sqrt(dx * dx + dy * dy);
            if (d > 0.01) {
              const double step = u.v * dt;
              u.x += dx / d * step;
              u.y += dy / d * step;
            }
            u.engaged = false;
            continue;
          }
        }
        if (u.engaged || k.speed <= 0) {
          u.v = 0;
          continue;
        }
        int near = -1;
        double nd = 0;
        for (int fi : alive[1 - s]) {
          if (us[fi].dead) continue;
          const double dx = us[fi].x - u.x, dy = us[fi].y - u.y;
          const double d2 = dx * dx + dy * dy;
          if (near < 0 || d2 < nd) {
            near = fi;
            nd = d2;
          }
        }
        if (near < 0) continue;
        u.v = std::min(k.speed, u.v + k.accel * dt);
        const double dx = us[near].x - u.x, dy = us[near].y - u.y;
        const double d = std::sqrt(dx * dx + dy * dy);
        if (d > 0.01) {
          const double step = std::min(d, u.v * dt);
          u.x += dx / d * step;
          u.y += dy / d * step;
        }
      }
    }
    // units keep out of each other
    std::vector<int> every;
    for (int s = 0; s < 2; ++s)
      for (int ui : alive[s])
        if (!us[ui].dead) every.push_back(ui);
    for (size_t i = 0; i < every.size(); ++i) {
      Unit& a = us[every[i]];
      for (size_t j = i + 1; j < every.size(); ++j) {
        Unit& b = us[every[j]];
        double dx = b.x - a.x, dy = b.y - a.y;
        const double want = sep * (kinds[a.kind].r + kinds[b.kind].r) + 0.3;
        if (std::fabs(dx) < want && std::fabs(dy) < want) {
          double d = std::sqrt(dx * dx + dy * dy);
          if (d < want) {
            if (d < 1e-6) {
              dx = 0;
              dy = 1;
              d = 1;
            }
            const double push = (want - d) / 2;
            double ma = a.engaged ? 0.0 : 1.0, mb = b.engaged ? 0.0 : 1.0;
            if (ma + mb == 0) ma = mb = 1.0;
            const double kk = 2 * push / (ma + mb);
            a.x -= dx / d * kk * ma;
            a.y -= dy / d * kk * ma;
            b.x += dx / d * kk * mb;
            b.y += dy / d * kk * mb;
          }
        }
      }
    }
    // regeneration
    for (int s = 0; s < 2; ++s) {
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        if (u.dead) continue;
        const Kind& k = kinds[u.kind];
        if (k.regen != 0) u.hp = std::min(k.maxhp, u.hp + k.regen * dt);
        if (k.shmax != 0 && k.shregen != 0) u.shield = std::min(k.shmax, u.shield + k.shregen * dt);
      }
    }
    t += dt;
  }
  Result r;
  for (const Unit& u : us) {
    const Kind& k = kinds[u.kind];
    if (u.dead) {
      r.lost[u.side] += k.mass;
      r.dead[u.side] += 1;
    } else {
      r.lost[u.side] += k.mass * (1 - std::max(0.0, u.hp) / k.maxhp);
    }
  }
  r.seconds = t;
  return r;
}

// ---- [r17-tick] (2026-12-11; archive/ai-plans/ai-tick-S2.md section 7) Battle3 through cells -----------
// RunPlain above walks every enemy for each search: each gun with no target its nearest in reach, each unit whether it
// stops, the nearest to walk to or kite from; and every pair of units to keep them apart. With two large armies not yet
// in reach that is steps x N x M distances: one prediction of 10,088 units took 25 s (2026-12-11). RunCells below finds
// the same through grids of cells. The cells only skip units that a lower bound of their distance (with a margin far
// above the rounding) shows cannot count; each unit looked at is tested by the same expression as before; ties go to
// the lowest index, as the walk in index order gave them; the pairs are taken in the same order. So every choice, every
// number of the result and every unit's state at the end are RunPlain's to the bit (the engine's MOHO64_R17_BATTLE3=ab
// checks it call by call; work/ai-tick/b3grid on random and recorded fights). Positions or sizes that are not finite
// (or beyond 1e15): RunPlain's walk for that step.

// a fixed grid of square cells over some units: their indices, cell by cell, in the order given
struct Cells {
  double x0 = 0, y0 = 0, cs = 1, inv = 1, m = 0;
  int nx = 0, ny = 0;
  std::vector<int> start, items, at;
  int Col(double x) const {
    const double f = std::floor((x - x0) * inv);
    if (!(f > 0)) return 0;
    if (f >= nx - 1) return nx - 1;
    return static_cast<int>(f);
  }
  int Row(double y) const {
    const double f = std::floor((y - y0) * inv);
    if (!(f > 0)) return 0;
    if (f >= ny - 1) return ny - 1;
    return static_cast<int>(f);
  }
  // the distance from p to column c's span along x (0 within it); +inf for a column outside the grid
  double GapX(int c, double px) const {
    if (c < 0 || c >= nx) return HUGE_VAL;
    const double lo = x0 + c * cs, hi = x0 + (c + 1) * cs;
    return px < lo ? lo - px : (px > hi ? px - hi : 0.0);
  }
  double GapY(int r, double py) const {
    if (r < 0 || r >= ny) return HUGE_VAL;
    const double lo = y0 + r * cs, hi = y0 + (r + 1) * cs;
    return py < lo ? lo - py : (py > hi ? py - hi : 0.0);
  }
  // cell: the side wanted (0: from the units' spread, about 16 a cell); false: a position not finite or too far out
  bool Build(const std::vector<Unit>& us, const std::vector<int>& ids, double cell) {
    nx = ny = 0;
    items.clear();
    if (ids.empty()) return true;
    double ax = us[ids[0]].x, bx = ax, ay = us[ids[0]].y, by = ay;
    for (int i : ids) {
      const double x = us[i].x, y = us[i].y;
      if (!(std::isfinite(x) && std::isfinite(y))) return false;
      ax = std::min(ax, x);
      bx = std::max(bx, x);
      ay = std::min(ay, y);
      by = std::max(by, y);
    }
    const double sx = bx - ax, sy = by - ay;
    if (!(sx < 1e15 && sy < 1e15)) return false;
    const double n = static_cast<double>(ids.size());
    if (!(cell > 0)) cell = 4.0 * std::sqrt(std::max(sx, 1.0) * std::max(sy, 1.0) / n);
    cs = std::max(cell, 0.25);
    const double cap = 4.0 * n + 64;
    for (;;) {
      inv = 1.0 / cs;
      const double fx = std::floor(sx * inv) + 1, fy = std::floor(sy * inv) + 1;
      if (fx * fy <= cap) {
        nx = static_cast<int>(fx);
        ny = static_cast<int>(fy);
        break;
      }
      cs *= 2;
    }
    x0 = ax;
    y0 = ay;
    m = 1e-7 * (1 + std::fabs(x0) + std::fabs(y0) + cs * (nx + ny));
    const size_t cells = static_cast<size_t>(nx) * ny;
    start.assign(cells + 1, 0);
    at.resize(ids.size());
    for (size_t j = 0; j < ids.size(); ++j) {
      at[j] = Row(us[ids[j]].y) * nx + Col(us[ids[j]].x);
      ++start[at[j] + 1];
    }
    for (size_t c = 0; c < cells; ++c) start[c + 1] += start[c];
    items.resize(ids.size());
    for (size_t j = 0; j < ids.size(); ++j) items[start[at[j]]++] = ids[j];
    for (size_t c = cells; c > 0; --c) start[c] = start[c - 1];
    start[0] = 0;
    return true;
  }
};

// the units of g around (px, py), nearest cells first: ring k is the cells k away from (px, py)'s cell (the nearest
// cell of the grid when outside it). need(lb), with lb at most the distance from (px, py) to anything in a cell (or in
// all the rings not yet visited), says whether that may still count; visit(i) is given each unit of a cell that may.
template <class Need, class Visit>
inline void Near(const Cells& g, double px, double py, const Need& need, const Visit& visit) {
  if (g.nx <= 0) return;
  const double m = g.m + 1e-7 * (std::fabs(px) + std::fabs(py));
  const double bx = std::max(0.0, std::max(g.x0 - px, px - (g.x0 + g.nx * g.cs)));
  const double by = std::max(0.0, std::max(g.y0 - py, py - (g.y0 + g.ny * g.cs)));
  if (!need(std::sqrt(bx * bx + by * by) - m)) return;
  const int cc = g.Col(px), rr = g.Row(py);
  const int kmax = std::max(std::max(cc, g.nx - 1 - cc), std::max(rr, g.ny - 1 - rr));
  // (a cell: false when it is too far; then so is every cell beyond it along its row or column, away from (cc, rr):
  // a column's gap grows away from (px, py)'s column, which is cc or next to it, and every need is a bound on lb)
  auto cell = [&](int c, int r) {
    const double gx = g.GapX(c, px), gy = g.GapY(r, py);
    if (!need(std::sqrt(gx * gx + gy * gy) - m)) return false;
    const int id = r * g.nx + c;
    for (int j = g.start[id]; j < g.start[id + 1]; ++j) visit(g.items[j]);
    return true;
  };
  auto row = [&](int r, int c0, int c1) {
    for (int c = cc; c >= c0; --c)
      if (!cell(c, r)) break;
    for (int c = cc + 1; c <= c1; ++c)
      if (!cell(c, r)) break;
  };
  auto col = [&](int c, int r0, int r1) {
    for (int r = std::min(rr, r1); r >= r0; --r)
      if (!cell(c, r)) break;
    for (int r = std::max(rr, r0 - 1) + 1; r <= r1; ++r)
      if (!cell(c, r)) break;
  };
  for (int k = 0; k <= kmax; ++k) {
    const int c0 = std::max(0, cc - k), c1 = std::min(g.nx - 1, cc + k);
    if (rr - k >= 0) row(rr - k, c0, c1);
    if (k > 0) {
      if (rr + k < g.ny) row(rr + k, c0, c1);
      const int r0 = std::max(0, rr - k + 1), r1 = std::min(g.ny - 1, rr + k - 1);
      if (r0 <= r1) {
        if (cc - k >= 0) col(cc - k, r0, r1);
        if (cc + k < g.nx) col(cc + k, r0, r1);
      }
    }
    if (k == kmax) break;
    // (every cell not yet visited is k + 1 or more columns or rows away: at least the nearer of those columns' or
    // rows' gaps along that axis, and the grid's gap along the other)
    const double sx = std::min(g.GapX(cc - k - 1, px), g.GapX(cc + k + 1, px));
    const double sy = std::min(g.GapY(rr - k - 1, py), g.GapY(rr + k + 1, py));
    if (!need(std::min(std::sqrt(sx * sx + by * by), std::sqrt(bx * bx + sy * sy)) - m)) break;
  }
}

// a grid whose units move (the units keeping apart): each cell a list, each unit (by its place in `every`) its cell
struct Moving {
  double x0 = 0, y0 = 0, cs = 1, inv = 1;
  int nx = 0, ny = 0;
  std::vector<int> head, nxt, prv, at;
  std::vector<double> px, py;  // (each unit's place, kept with it: what the gathering reads)
  int Col(double x) const {
    const double f = std::floor((x - x0) * inv);
    if (!(f > 0)) return 0;
    if (f >= nx - 1) return nx - 1;
    return static_cast<int>(f);
  }
  int Row(double y) const {
    const double f = std::floor((y - y0) * inv);
    if (!(f > 0)) return 0;
    if (f >= ny - 1) return ny - 1;
    return static_cast<int>(f);
  }
  void Insert(int p, int c) {
    at[p] = c;
    prv[p] = -1;
    nxt[p] = head[c];
    if (head[c] >= 0) prv[head[c]] = p;
    head[c] = p;
  }
  void Remove(int p) {
    const int c = at[p];
    if (prv[p] >= 0)
      nxt[prv[p]] = nxt[p];
    else
      head[c] = nxt[p];
    if (nxt[p] >= 0) prv[nxt[p]] = prv[p];
  }
  void Moved(int p, double x, double y) {
    px[p] = x;
    py[p] = y;
    const int c = Row(y) * nx + Col(x);
    if (c != at[p]) {
      Remove(p);
      Insert(p, c);
    }
  }
  bool Build(const std::vector<Unit>& us, const std::vector<int>& every, double cell) {
    const int n = static_cast<int>(every.size());
    nx = ny = 0;
    if (n == 0) return true;
    double ax = us[every[0]].x, bx = ax, ay = us[every[0]].y, by = ay;
    for (int i : every) {
      const double x = us[i].x, y = us[i].y;
      if (!(std::isfinite(x) && std::isfinite(y))) return false;
      ax = std::min(ax, x);
      bx = std::max(bx, x);
      ay = std::min(ay, y);
      by = std::max(by, y);
    }
    const double sx = bx - ax, sy = by - ay;
    if (!(sx < 1e15 && sy < 1e15)) return false;
    cs = cell;
    const double cap = 4.0 * n + 64;
    for (;;) {
      inv = 1.0 / cs;
      const double fx = std::floor(sx * inv) + 1, fy = std::floor(sy * inv) + 1;
      if (fx * fy <= cap) {
        nx = static_cast<int>(fx);
        ny = static_cast<int>(fy);
        break;
      }
      cs *= 2;
    }
    x0 = ax;
    y0 = ay;
    head.assign(static_cast<size_t>(nx) * ny, -1);
    nxt.assign(n, -1);
    prv.assign(n, -1);
    at.assign(n, 0);
    px.resize(n);
    py.resize(n);
    for (int p = n - 1; p >= 0; --p) {
      px[p] = us[every[p]].x;
      py[p] = us[every[p]].y;
      Insert(p, Row(py[p]) * nx + Col(px[p]));
    }
    return true;
  }
};

// kinds: each with its weapons and reach (Kind::reach the longest maxR); units: their guns sized to their kind's
// weapons; shares: K x K x 2 (shooter s, target t: ((s * K) + t) * 2, +1 moving). The same as RunPlain, to the bit.
inline Result RunCells(const std::vector<Kind>& kinds, std::vector<Unit>& us, const std::vector<double>& shares, const Opts& o) {
  const int K = static_cast<int>(kinds.size());
  const int N = static_cast<int>(us.size());
  const double seconds = o.seconds, dt = o.dt, aim = o.aim, pad = o.pad, sep = o.sep, unarmedStop = o.unarmedStop;
  // (the bounds the cells need: the most a unit's size takes off a distance (pad x r, or r for a splash), the most two
  // units keep apart)
  bool finite = std::isfinite(pad) && std::isfinite(sep);
  double padR = 0, rMax = 0, rLo = HUGE_VAL, rHi = -HUGE_VAL;
  for (const Kind& k : kinds) {
    if (!std::isfinite(k.r)) finite = false;
    padR = std::max(padR, pad * k.r);
    rMax = std::max(rMax, k.r);
    rLo = std::min(rLo, k.r);
    rHi = std::max(rHi, k.r);
  }
  if (!finite || K == 0 || N == 0) return RunPlain(kinds, us, shares, o);
  const double wantMax = std::max(sep * (rHi + rHi), sep * (rLo + rLo)) + 0.3;
  const double slack = std::max(0.5, 0.25 * wantMax);
  const double reachSep = std::max(wantMax, 0.0) + slack;  // (a pair is looked at within this of each other)
  std::vector<Shot> shots, keep;
  std::vector<int> alive[2], every, cand;
  Cells G[2];
  Moving mv;
  double t = 0;
  while (t < seconds) {
    alive[0].clear();
    alive[1].clear();
    for (int i = 0; i < N; ++i)
      if (!us[i].dead) alive[us[i].side].push_back(i);
    if (alive[0].empty() || alive[1].empty()) break;
    bool fast = G[0].Build(us, alive[0], 0) && G[1].Build(us, alive[1], 0);
    // weapons: targets and fire, then whether each stops
    for (int s = 0; s < 2; ++s) {
      const std::vector<int>& foes = alive[1 - s];
      const Cells& F = G[1 - s];
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        const Kind& k = kinds[u.kind];
        bool engaged = false;
        for (size_t wi = 0; wi < k.ws.size(); ++wi) {
          const Weapon& w = k.ws[wi];
          Gun& g = u.guns[wi];
          if (g.target >= 0) {
            const Unit& tg = us[g.target];
            const double d = Dist(u, tg) - pad * kinds[tg.kind].r;
            if (tg.dead || d > w.maxR || d < w.minR) g.target = -1;
          }
          if (g.target < 0) {
            int best = -1;
            double bd = 1e9;
            if (fast) {
              Near(
                  F, u.x, u.y,
                  [&](double lb) {
                    const double lo = lb - padR;
                    return lo <= w.maxR && lo <= bd;
                  },
                  [&](int fi) {
                    const Unit& f = us[fi];
                    const double d = Dist(u, f) - pad * kinds[f.kind].r;
                    if (w.minR <= d && d <= w.maxR && (d < bd || (d == bd && best >= 0 && fi < best))) {
                      best = fi;
                      bd = d;
                    }
                  });
            } else {
              for (int fi : foes) {
                const Unit& f = us[fi];
                const double d = Dist(u, f) - pad * kinds[f.kind].r;
                if (w.minR <= d && d <= w.maxR && d < bd) {
                  best = fi;
                  bd = d;
                }
              }
            }
            if (best >= 0) {
              g.target = best;
              g.ready = std::max(g.ready, t + aim);
            }
          }
          if (g.target < 0) continue;
          if (w.maxR >= k.reach) engaged = true;
          if (t >= g.ready) {
            const Unit& tg = us[g.target];
            double flight = w.speed > 0 ? Dist(u, tg) / w.speed : 0.0;
            if (w.indirect && w.speed > 0) flight *= 1.6;
            const int moving = (tg.v > 0.5 && !tg.engaged) ? 1 : 0;
            const double sh = shares[(static_cast<size_t>(u.kind) * K + tg.kind) * 2 + moving];
            for (int q = 0; q < w.salvo; ++q) {
              g.acc += sh * w.hits;
              while (g.acc >= 1.0) {
                g.acc -= 1.0;
                shots.push_back(Shot{t + q * w.salvoDelay + flight, g.target, ui, w.dmg, w.splash});
              }
            }
            g.ready = t + w.cool;
          }
        }
        // (the nearest enemy's distance only decides whether it is within the stop: any one within it, as the
        // nearest started at 1e9)
        if (k.reach <= 0) {
          if (fast) {
            const double T = unarmedStop;
            bool hit = T >= 1e9;
            if (!hit)
              Near(
                  F, u.x, u.y, [&](double lb) { return !hit && lb <= T; },
                  [&](int fi) {
                    if (!hit && Dist(u, us[fi]) <= T) hit = true;
                  });
            engaged = hit;
          } else {
            double nd = 1e9;
            for (int fi : foes) nd = std::min(nd, Dist(u, us[fi]));
            engaged = nd <= unarmedStop;
          }
        } else if (engaged) {
          if (fast) {
            const double T = k.stop * k.reach;
            bool hit = T >= 1e9;
            if (!hit)
              Near(
                  F, u.x, u.y, [&](double lb) { return !hit && lb - padR <= T; },
                  [&](int fi) {
                    if (!hit && Dist(u, us[fi]) - pad * kinds[us[fi].kind].r <= T) hit = true;
                  });
            engaged = hit;
          } else {
            double nd = 1e9;
            for (int fi : foes) nd = std::min(nd, Dist(u, us[fi]) - pad * kinds[us[fi].kind].r);
            engaged = nd <= k.stop * k.reach;
          }
        }
        u.engaged = engaged;
      }
    }
    // shots arrive
    keep.clear();
    for (const Shot& sh : shots) {
      if (sh.arrive > t) {
        keep.push_back(sh);
        continue;
      }
      Unit& f = us[sh.target];
      if (sh.splash > 0) {
        // (round 12) on the target's place: every living unit of its side whose edge is within the splash (each hurt
        // alone: the order they are hurt in changes nothing)
        const double cx = f.x, cy = f.y;
        const int side = f.side;
        if (fast) {
          Near(
              G[side], cx, cy, [&](double lb) { return lb - rMax <= sh.splash; },
              [&](int i) {
                Unit& g = us[i];
                if (g.dead) return;
                const double dx = g.x - cx, dy = g.y - cy;
                if (std::sqrt(dx * dx + dy * dy) - kinds[g.kind].r <= sh.splash) Hurt(g, sh.dmg);
              });
        } else {
          for (int i = 0; i < N; ++i) {
            Unit& g = us[i];
            if (g.dead || g.side != side) continue;
            const double dx = g.x - cx, dy = g.y - cy;
            if (std::sqrt(dx * dx + dy * dy) - kinds[g.kind].r <= sh.splash) Hurt(g, sh.dmg);
          }
        }
        continue;
      }
      if (f.dead) continue;
      Hurt(f, sh.dmg);
    }
    shots.swap(keep);
    // movement: on to the nearest living enemy (side 0 first: side 1 then looks at where side 0 went)
    for (int s = 0; s < 2; ++s) {
      if (s == 1 && fast) fast = G[0].Build(us, alive[0], 0);
      const Cells& F = G[1 - s];
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        if (u.dead) continue;
        const Kind& k = kinds[u.kind];
        if (k.kite > 0 && k.reach > 0 && k.speed > 0) {
          // (round 12) the kiter: away from the nearest living enemy while it is within kite x reach (the nearest
          // only counts within it: the nearest of those within it)
          int near = -1;
          double nd = 0;
          if (fast) {
            const double T = k.kite * k.reach;
            Near(
                F, u.x, u.y,
                [&](double lb) {
                  const double lo = lb - padR;
                  return lo <= T && (near < 0 || lo <= nd);
                },
                [&](int fi) {
                  if (us[fi].dead) return;
                  const double d = Dist(u, us[fi]) - pad * kinds[us[fi].kind].r;
                  if (d < T && (near < 0 || d < nd || (d == nd && fi < near))) {
                    near = fi;
                    nd = d;
                  }
                });
          } else {
            for (int fi : alive[1 - s]) {
              if (us[fi].dead) continue;
              const double d = Dist(u, us[fi]) - pad * kinds[us[fi].kind].r;
              if (near < 0 || d < nd) {
                near = fi;
                nd = d;
              }
            }
          }
          if (near >= 0 && nd < k.kite * k.reach) {
            u.v = std::min(k.speed, u.v + k.accel * dt);
            const double dx = u.x - us[near].x, dy = u.y - us[near].y;
            const double d = std::sqrt(dx * dx + dy * dy);
            if (d > 0.01) {
              const double step = u.v * dt;
              u.x += dx / d * step;
              u.y += dy / d * step;
            }
            u.engaged = false;
            continue;
          }
        }
        if (u.engaged || k.speed <= 0) {
          u.v = 0;
          continue;
        }
        int near = -1;
        double nd = 0;
        if (fast) {
          Near(
              F, u.x, u.y, [&](double lb) { return near < 0 || lb <= 0 || lb * lb <= nd; },
              [&](int fi) {
                if (us[fi].dead) return;
                const double dx = us[fi].x - u.x, dy = us[fi].y - u.y;
                const double d2 = dx * dx + dy * dy;
                if (near < 0 || d2 < nd || (d2 == nd && fi < near)) {
                  near = fi;
                  nd = d2;
                }
              });
        } else {
          for (int fi : alive[1 - s]) {
            if (us[fi].dead) continue;
            const double dx = us[fi].x - u.x, dy = us[fi].y - u.y;
            const double d2 = dx * dx + dy * dy;
            if (near < 0 || d2 < nd) {
              near = fi;
              nd = d2;
            }
          }
        }
        if (near < 0) continue;
        u.v = std::min(k.speed, u.v + k.accel * dt);
        const double dx = us[near].x - u.x, dy = us[near].y - u.y;
        const double d = std::sqrt(dx * dx + dy * dy);
        if (d > 0.01) {
          const double step = std::min(d, u.v * dt);
          u.x += dx / d * step;
          u.y += dy / d * step;
        }
      }
    }
    // units keep out of each other: every pair (i, j > i) in the same order as RunPlain's. With the cells, i looks
    // only at those within reachSep of it (sorted); only i and those move while it does, so one left out stays out of
    // reach until i itself has moved `slack`: then it looks again from where it is
    every.clear();
    for (int s = 0; s < 2; ++s)
      for (int ui : alive[s])
        if (!us[ui].dead) every.push_back(ui);
    const int n = static_cast<int>(every.size());
    auto Pair = [&](int i, int j) -> double {
      Unit& a = us[every[i]];
      Unit& b = us[every[j]];
      double dx = b.x - a.x, dy = b.y - a.y;
      const double want = sep * (kinds[a.kind].r + kinds[b.kind].r) + 0.3;
      if (std::fabs(dx) < want && std::fabs(dy) < want) {
        double d = std::sqrt(dx * dx + dy * dy);
        if (d < want) {
          if (d < 1e-6) {
            dx = 0;
            dy = 1;
            d = 1;
          }
          const double push = (want - d) / 2;
          double ma = a.engaged ? 0.0 : 1.0, mb = b.engaged ? 0.0 : 1.0;
          if (ma + mb == 0) ma = mb = 1.0;
          const double kk = 2 * push / (ma + mb);
          a.x -= dx / d * kk * ma;
          a.y -= dy / d * kk * ma;
          b.x += dx / d * kk * mb;
          b.y += dy / d * kk * mb;
          // (how far a went, at most: kk < 0 for two on one spot with want under 1, d being taken as 1)
          return std::fabs(kk * ma) * 1.000001 + 1e-12;
        }
      }
      return -1.0;
    };
    if (fast && mv.Build(us, every, reachSep)) {
      for (int i = 0; i < n; ++i) {
        int after = i;
        for (;;) {
          const Unit& a = us[every[i]];
          const double ax = a.x, ay = a.y;
          cand.clear();
          const int c0 = mv.Col(ax - reachSep), c1 = mv.Col(ax + reachSep);
          const int r0 = mv.Row(ay - reachSep), r1 = mv.Row(ay + reachSep);
          for (int r = r0; r <= r1; ++r)
            for (int c = c0; c <= c1; ++c)
              for (int p = mv.head[static_cast<size_t>(r) * mv.nx + c]; p >= 0; p = mv.nxt[p]) {
                if (p <= after) continue;
                if (std::fabs(mv.px[p] - ax) < reachSep && std::fabs(mv.py[p] - ay) < reachSep) cand.push_back(p);
              }
          bool again = false;
          if (cand.size() * 4 > static_cast<size_t>(n - after)) {
            // (most of the rest near it: the walk over all of them, as RunPlain)
            for (int j = after + 1; j < n; ++j) {
              if (Pair(i, j) >= 0) {
                mv.Moved(i, us[every[i]].x, us[every[i]].y);
                mv.Moved(j, us[every[j]].x, us[every[j]].y);
              }
            }
          } else {
            std::sort(cand.begin(), cand.end());
            double moved = 0;
            for (int j : cand) {
              const double step = Pair(i, j);
              if (step >= 0) {
                mv.Moved(i, us[every[i]].x, us[every[i]].y);
                mv.Moved(j, us[every[j]].x, us[every[j]].y);
                moved += step;
                if (moved > 0.5 * slack) {
                  after = j;
                  again = true;
                  break;
                }
              }
            }
          }
          if (!again) break;
        }
      }
    } else {
      for (int i = 0; i < n; ++i)
        for (int j = i + 1; j < n; ++j) Pair(i, j);
    }
    // regeneration
    for (int s = 0; s < 2; ++s) {
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        if (u.dead) continue;
        const Kind& k = kinds[u.kind];
        if (k.regen != 0) u.hp = std::min(k.maxhp, u.hp + k.regen * dt);
        if (k.shmax != 0 && k.shregen != 0) u.shield = std::min(k.shmax, u.shield + k.shregen * dt);
      }
    }
    t += dt;
  }
  Result r;
  for (const Unit& u : us) {
    const Kind& k = kinds[u.kind];
    if (u.dead) {
      r.lost[u.side] += k.mass;
      r.dead[u.side] += 1;
    } else {
      r.lost[u.side] += k.mass * (1 - std::max(0.0, u.hp) / k.maxhp);
    }
  }
  r.seconds = t;
  return r;
}

// [r17-tick] Battle3's entry: a fight of fewer than kCellsFrom units by the walk (cheaper there: the 13 counted games'
// 10,138 calls took 13.2 s by the walk, 17.2 s through cells, 12.1 s split at 128), a larger one through cells. Both
// give the same to the bit, so where the split lies changes no result.
constexpr size_t kCellsFrom = 128;
inline Result Run(const std::vector<Kind>& kinds, std::vector<Unit>& us, const std::vector<double>& shares, const Opts& o) {
  return us.size() < kCellsFrom ? RunPlain(kinds, us, shares, o) : RunCells(kinds, us, shares, o);
}

}  // namespace b3

// ---- b4 (round 14 F1, 2026-12-04; C2's round-13 extended loop, tools/fight/b3x.cpp until now): the b3 loop with three
// optional parts, for ReforgedFast.Battle4. b3's loop above stays as it was (Battle3, flag-off games; [r17-tick] its
// searches through cells since 2026-12-11, the same to the bit; b4's are still walks over every unit).
//   * layers: a kind may fly (air); each weapon has a mask of what it can hit (1 ground, 2 air). A weapon takes only
//     what its mask allows; a unit walks to the nearest enemy one of its weapons can hit (with none it is an unarmed
//     escort, stopping at unarmedStop); flyers and walkers do not push each other apart; a splash hurts its own layer.
//   * bubbles: a kind may carry an area shield of a radius (a shield generator). A shot landing on a unit under a
//     living bubble of its side that is up goes into the bubble (no splash); a bubble knocked to zero is down for its
//     recharge time and comes back full. (The generator's own shield is the bubble.)
//   * missile defence: a kind may stop missiles (reach, seconds between two); a weapon may fire missiles. A missile
//     landing within reach of a ready missile defence of the target's side is stopped, and that defence waits.
// With every kind and weapon at the defaults (ground, mask 3, no bubble, no defence, no missile) the loop is b3's step
// for step (tools/fight/b3x.cpp --check). Stances (hold, kite) are the kinds' own: speed 0 holds, kite > 0 kites.
namespace b4 {


struct Weapon {
  double maxR = 0, minR = 0, dmg = 0, salvoDelay = 0, cool = 1, speed = 0, splash = 0;
  int salvo = 1, hits = 1, mask = 3;
  bool indirect = false, missile = false;
};
struct Kind {
  double mass = 0, maxhp = 1, regen = 0, shmax = 0, shregen = 0, speed = 0, accel = 10, r = 0.5, stop = 0.68, kite = 0;
  bool air = false;
  double bubble = 0, recharge = 0, tmdReach = 0, tmdCool = 0;
  double vision = 0;     // (round 15) how far it sees, with Opts::vision
  bool spotter = false;  // (round 15) a land scout: shot first by a side with Opts::spotFirst
  bool structure = false;  // (round 15) a building: with Opts::known, the enemy knows where it is without sight
  std::vector<Weapon> ws;
  double reach = 0;
  int mask = 0;  // (all its weapons' masks)
};
struct Gun {
  int target = -1;
  double ready = 0, acc = 0.5;
};
struct Unit {
  int side = 0, kind = 0;
  double x = 0, y = 0, hp = 1, shield = 0, v = 0;
  bool dead = false, engaged = false;
  double down = -1, tmdReady = 0;
  std::vector<Gun> guns;
};
struct Shot {
  double arrive;
  int target, shooter;
  double dmg;
  double splash;
  bool missile;
};
struct Opts {
  double seconds = 180, dt = 0.1, aim = 0.5, pad = 1, sep = 1, unarmedStop = 25;
  // (round 15, C2, 2026-12-04; both off by default, as round 14 had it)
  //   vision: a weapon takes, and keeps, only an enemy one of its own side sees (within that unit's kind's vision of
  //   it), and only those count as near for stopping;
  //   spotFirst[side]: that side's weapons take a spotter (a kind marked spotter) in reach before anything else, and
  //   leave another target for one.
  bool vision = false;
  bool spotFirst[2] = {false, false};
  //   known[side]: with vision, that side's buildings are known to the enemy without sight (a building once seen stays
  //   a target in the game)
  bool known[2] = {false, false};
  //   visionMin: with vision, only weapons reaching farther than this need their side to see the target (short guns
  //   see what they shoot); 0: every weapon
  double visionMin = 0;
};
struct Result {
  double lost[2] = {0, 0};
  int dead[2] = {0, 0};
  double seconds = 0;
  std::vector<double> byKind;
};

inline double Dist(const Unit& a, const Unit& b) {
  const double dx = b.x - a.x, dy = b.y - a.y;
  return std::sqrt(dx * dx + dy * dy);
}

inline void Hurt(Unit& f, double dmg) {
  double take = dmg;
  if (f.shield > 0) {
    const double a = std::min(f.shield, take);
    f.shield -= a;
    take -= a;
  }
  f.hp -= take;
  if (f.hp <= 0) f.dead = true;
}

inline bool CanHit(int mask, const Kind& t) { return (mask & (t.air ? 2 : 1)) != 0; }

inline Result Run(const std::vector<Kind>& kinds, std::vector<Unit>& us, const std::vector<double>& shares, const Opts& o) {
  const int K = static_cast<int>(kinds.size());
  const int N = static_cast<int>(us.size());
  const double seconds = o.seconds, dt = o.dt, aim = o.aim, pad = o.pad, sep = o.sep, unarmedStop = o.unarmedStop;
  std::vector<Shot> shots, keep;
  std::vector<int> alive[2];
  bool anyBubble = false, anyTmd = false;
  for (const Kind& k : kinds) {
    if (k.bubble > 0) anyBubble = true;
    if (k.tmdReach > 0) anyTmd = true;
  }
  // a bubble of this side over this unit that is up (the nearest; -1 none)
  auto Cover = [&](const Unit& f) {
    if (!anyBubble || kinds[f.kind].air) return -1;
    int best = -1;
    double bd = 1e9;
    for (int i = 0; i < N; ++i) {
      const Unit& g = us[i];
      if (g.dead || g.side != f.side || g.shield <= 0) continue;
      const Kind& gk = kinds[g.kind];
      if (gk.bubble <= 0) continue;
      const double d = Dist(g, f);
      if (d <= gk.bubble && d < bd) {
        best = i;
        bd = d;
      }
    }
    return best;
  };
  auto IntoBubble = [&](int gi, double dmg, double t) {
    Unit& g = us[gi];
    g.shield -= dmg;
    if (g.shield <= 0) {
      g.shield = 0;
      g.down = t + kinds[g.kind].recharge;
    }
  };
  std::vector<char> seen(o.vision ? N : 0, 0);
  double t = 0;
  while (t < seconds) {
    alive[0].clear();
    alive[1].clear();
    for (int i = 0; i < N; ++i)
      if (!us[i].dead) alive[us[i].side].push_back(i);
    if (alive[0].empty() || alive[1].empty()) break;
    // (round 15) who is seen by the other side: within the vision of one of its living units
    if (o.vision) {
      for (int s = 0; s < 2; ++s) {
        for (int fi : alive[s]) {
          char v = (o.known[s] && kinds[us[fi].kind].structure) ? 1 : 0;
          for (int gi : alive[1 - s]) {
            if (v) break;
            if (Dist(us[gi], us[fi]) <= kinds[us[gi].kind].vision) {
              v = 1;
              break;
            }
          }
          seen[fi] = v;
        }
      }
    }
    // weapons: targets and fire, then whether each stops
    for (int s = 0; s < 2; ++s) {
      const std::vector<int>& foes = alive[1 - s];
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        const Kind& k = kinds[u.kind];
        bool engaged = false;
        for (size_t wi = 0; wi < k.ws.size(); ++wi) {
          const Weapon& w = k.ws[wi];
          Gun& g = u.guns[wi];
          const bool spot = o.spotFirst[s];
          if (g.target >= 0) {
            const Unit& tg = us[g.target];
            const double d = Dist(u, tg) - pad * kinds[tg.kind].r;
            if (tg.dead || d > w.maxR || d < w.minR || (o.vision && w.maxR > o.visionMin && !seen[g.target])) g.target = -1;
          }
          // (round 15) spotters first: a spotter in reach, before another target or in place of it
          if (spot && (g.target < 0 || !kinds[us[g.target].kind].spotter)) {
            int best = -1;
            double bd = 1e9;
            for (int fi : foes) {
              const Unit& f = us[fi];
              if (!kinds[f.kind].spotter || !CanHit(w.mask, kinds[f.kind])) continue;
              if (o.vision && w.maxR > o.visionMin && !seen[fi]) continue;
              const double d = Dist(u, f) - pad * kinds[f.kind].r;
              if (w.minR <= d && d <= w.maxR && d < bd) {
                best = fi;
                bd = d;
              }
            }
            if (best >= 0) {
              g.target = best;
              g.ready = std::max(g.ready, t + aim);
            }
          }
          if (g.target < 0) {
            int best = -1;
            double bd = 1e9;
            for (int fi : foes) {
              const Unit& f = us[fi];
              if (!CanHit(w.mask, kinds[f.kind])) continue;
              if (o.vision && w.maxR > o.visionMin && !seen[fi]) continue;
              const double d = Dist(u, f) - pad * kinds[f.kind].r;
              if (w.minR <= d && d <= w.maxR && d < bd) {
                best = fi;
                bd = d;
              }
            }
            if (best >= 0) {
              g.target = best;
              g.ready = std::max(g.ready, t + aim);
            }
          }
          if (g.target < 0) continue;
          if (w.maxR >= k.reach) engaged = true;
          if (t >= g.ready) {
            const Unit& tg = us[g.target];
            double flight = w.speed > 0 ? Dist(u, tg) / w.speed : 0.0;
            if (w.indirect && w.speed > 0) flight *= 1.6;
            const int moving = (tg.v > 0.5 && !tg.engaged) ? 1 : 0;
            const double sh = shares[(static_cast<size_t>(u.kind) * K + tg.kind) * 2 + moving];
            for (int q = 0; q < w.salvo; ++q) {
              g.acc += sh * w.hits;
              while (g.acc >= 1.0) {
                g.acc -= 1.0;
                shots.push_back(Shot{t + q * w.salvoDelay + flight, g.target, ui, w.dmg, w.splash, w.missile});
              }
            }
            g.ready = t + w.cool;
          }
        }
        // (layers: what counts as near is what its weapons can hit; with nothing it can hit it is an escort)
        bool canAny = false;
        if (k.reach > 0)
          for (int fi : foes)
            if (CanHit(k.mask, kinds[us[fi].kind])) {
              canAny = true;
              break;
            }
        if (k.reach <= 0 || !canAny) {
          double nd = 1e9;
          for (int fi : foes) nd = std::min(nd, Dist(u, us[fi]));
          engaged = nd <= unarmedStop;
        } else if (engaged) {
          double nd = 1e9;
          for (int fi : foes)
            if (CanHit(k.mask, kinds[us[fi].kind]) && !(o.vision && k.reach > o.visionMin && !seen[fi])) nd = std::min(nd, Dist(u, us[fi]) - pad * kinds[us[fi].kind].r);
          engaged = nd <= k.stop * k.reach;
        }
        u.engaged = engaged;
      }
    }
    // shots arrive
    keep.clear();
    for (const Shot& sh : shots) {
      if (sh.arrive > t) {
        keep.push_back(sh);
        continue;
      }
      Unit& f = us[sh.target];
      if (sh.missile && anyTmd) {
        int stopper = -1;
        for (int i = 0; i < N; ++i) {
          const Unit& g = us[i];
          if (g.dead || g.side != f.side) continue;
          const Kind& gk = kinds[g.kind];
          if (gk.tmdReach <= 0 || g.tmdReady > t) continue;
          if (Dist(g, f) <= gk.tmdReach) {
            stopper = i;
            break;
          }
        }
        if (stopper >= 0) {
          us[stopper].tmdReady = t + kinds[us[stopper].kind].tmdCool;
          continue;
        }
      }
      if (anyBubble && (!f.dead || sh.splash > 0)) {
        const int b = Cover(f);
        if (b >= 0) {
          IntoBubble(b, sh.dmg, t);
          continue;
        }
      }
      if (sh.splash > 0) {
        const double cx = f.x, cy = f.y;
        const int side = f.side;
        for (int i = 0; i < N; ++i) {
          Unit& g = us[i];
          if (g.dead || g.side != side) continue;
          if (kinds[g.kind].air != kinds[f.kind].air) continue;
          const double dx = g.x - cx, dy = g.y - cy;
          if (std::sqrt(dx * dx + dy * dy) - kinds[g.kind].r <= sh.splash) Hurt(g, sh.dmg);
        }
        continue;
      }
      if (f.dead) continue;
      if (kinds[f.kind].bubble > 0) {
        // (a generator's own shield is its bubble: knocked down, it waits)
        const double before = f.shield;
        Hurt(f, sh.dmg);
        if (before > 0 && f.shield <= 0) f.down = t + kinds[f.kind].recharge;
        continue;
      }
      Hurt(f, sh.dmg);
    }
    shots.swap(keep);
    // movement: on to the nearest living enemy (one it can hit, if any)
    for (int s = 0; s < 2; ++s) {
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        if (u.dead) continue;
        const Kind& k = kinds[u.kind];
        if (k.kite > 0 && k.reach > 0 && k.speed > 0) {
          int near = -1;
          double nd = 0;
          for (int fi : alive[1 - s]) {
            if (us[fi].dead) continue;
            if (!CanHit(k.mask, kinds[us[fi].kind])) continue;
            const double d = Dist(u, us[fi]) - pad * kinds[us[fi].kind].r;
            if (near < 0 || d < nd) {
              near = fi;
              nd = d;
            }
          }
          if (near >= 0 && nd < k.kite * k.reach) {
            u.v = std::min(k.speed, u.v + k.accel * dt);
            const double dx = u.x - us[near].x, dy = u.y - us[near].y;
            const double d = std::sqrt(dx * dx + dy * dy);
            if (d > 0.01) {
              const double step = u.v * dt;
              u.x += dx / d * step;
              u.y += dy / d * step;
            }
            u.engaged = false;
            continue;
          }
        }
        if (u.engaged || k.speed <= 0) {
          u.v = 0;
          continue;
        }
        int near = -1;
        double nd = 0;
        for (int pass = 0; pass < 2 && near < 0; ++pass) {
          for (int fi : alive[1 - s]) {
            if (us[fi].dead) continue;
            if (pass == 0 && (k.reach <= 0 || !CanHit(k.mask, kinds[us[fi].kind]))) continue;
            const double dx = us[fi].x - u.x, dy = us[fi].y - u.y;
            const double d2 = dx * dx + dy * dy;
            if (near < 0 || d2 < nd) {
              near = fi;
              nd = d2;
            }
          }
        }
        if (near < 0) continue;
        u.v = std::min(k.speed, u.v + k.accel * dt);
        const double dx = us[near].x - u.x, dy = us[near].y - u.y;
        const double d = std::sqrt(dx * dx + dy * dy);
        if (d > 0.01) {
          const double step = std::min(d, u.v * dt);
          u.x += dx / d * step;
          u.y += dy / d * step;
        }
      }
    }
    // units keep out of each other (flyers and walkers apart)
    std::vector<int> every;
    for (int s = 0; s < 2; ++s)
      for (int ui : alive[s])
        if (!us[ui].dead) every.push_back(ui);
    for (size_t i = 0; i < every.size(); ++i) {
      Unit& a = us[every[i]];
      for (size_t j = i + 1; j < every.size(); ++j) {
        Unit& b = us[every[j]];
        if (kinds[a.kind].air != kinds[b.kind].air) continue;
        double dx = b.x - a.x, dy = b.y - a.y;
        const double want = sep * (kinds[a.kind].r + kinds[b.kind].r) + 0.3;
        if (std::fabs(dx) < want && std::fabs(dy) < want) {
          double d = std::sqrt(dx * dx + dy * dy);
          if (d < want) {
            if (d < 1e-6) {
              dx = 0;
              dy = 1;
              d = 1;
            }
            const double push = (want - d) / 2;
            double ma = a.engaged ? 0.0 : 1.0, mb = b.engaged ? 0.0 : 1.0;
            if (ma + mb == 0) ma = mb = 1.0;
            const double kk = 2 * push / (ma + mb);
            a.x -= dx / d * kk * ma;
            a.y -= dy / d * kk * ma;
            b.x += dx / d * kk * mb;
            b.y += dy / d * kk * mb;
          }
        }
      }
    }
    // regeneration (a bubble that is down waits, then comes back full)
    for (int s = 0; s < 2; ++s) {
      for (int ui : alive[s]) {
        Unit& u = us[ui];
        if (u.dead) continue;
        const Kind& k = kinds[u.kind];
        if (k.regen != 0) u.hp = std::min(k.maxhp, u.hp + k.regen * dt);
        if (k.bubble > 0) {
          if (u.down >= 0) {
            if (t >= u.down) {
              u.shield = k.shmax;
              u.down = -1;
            }
            continue;
          }
        }
        if (k.shmax != 0 && k.shregen != 0) u.shield = std::min(k.shmax, u.shield + k.shregen * dt);
      }
    }
    t += dt;
  }
  Result r;
  r.byKind.assign(K, 0.0);
  for (const Unit& u : us) {
    const Kind& k = kinds[u.kind];
    double l;
    if (u.dead) {
      l = k.mass;
      r.dead[u.side] += 1;
    } else {
      l = k.mass * (1 - std::max(0.0, u.hp) / k.maxhp);
    }
    r.lost[u.side] += l;
    r.byKind[u.kind] += l;
  }
  r.seconds = t;
  return r;
}

}  // namespace b4

}  // namespace moho
