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
inline Result Run(const std::vector<Kind>& kinds, std::vector<Unit>& us, const std::vector<double>& shares, const Opts& o) {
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

}  // namespace b3

// ---- b4 (round 14 F1, 2026-12-04; C2's round-13 extended loop, tools/fight/b3x.cpp until now): the b3 loop with three
// optional parts, for ReforgedFast.Battle4. b3::Run above stays exactly as it was (Battle3, flag-off games).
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
