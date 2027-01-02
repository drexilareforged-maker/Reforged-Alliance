// The painted ground (ground_paint.h): four compute passes. "hills": the map's heights with ever broader averages; "shape":
// the small shapes carved into the slopes and the runoff below them; "paint": colour and relief; "kinds": which grain lies
// where; and the grain itself, once. The numbers the colours follow (how dark a slope of a given steepness is, how much a
// hollow or a rise takes or adds) were measured on painted maps of other games, which have them from erosion tools.
#include "ground_paint.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <sstream>

#include "view.h"

namespace render {
namespace {

const char kCommon[] = R"hlsl(
cbuffer PaintConstants : register(b1) {
  float4 mapSize;   // width, height, 1 / width, 1 / height
  float4 picture;   // the pictures' width and height in texels, world units a texel, the first row of this band
  float4 info;      // x the height of the largest height value, y 1 = the second mask is used, z the water's level, w which (detail)
  float4 kindA[10]; // per layer: snow, mud, sand, grass
  float4 kindB[10]; // dirt, hard ground; of the last its w: the sun's red over its green
};
uint Mix(uint x) { x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; return x ^ (x >> 16); }
uint At(int2 c, uint seed, int period) {
  if (period > 0) c = ((c % period) + period) % period;
  return Mix(uint(c.x) * 0x9E3779B1u ^ Mix(uint(c.y) * 0x85EBCA77u + seed * 0xC2B2AE3Du));
}
float2 Two(uint h) { return float2(h & 0xffffu, h >> 16) / 65535.0; }
// smooth noise, -1..1 (about -0.7..0.7 as a rule); `period`: it repeats after so many units (0: never)
float Noise(float2 p, uint seed, int period) {
  int2 c = int2(floor(p));
  float2 f = p - c, u = f * f * f * (f * (f * 6 - 15) + 10);
  float v[4];
  for (int k = 0; k < 4; ++k) {
    int2 o = int2(k & 1, k >> 1);
    float a = Two(At(c + o, seed, period)).x * 6.2831853;
    v[k] = dot(float2(cos(a), sin(a)), f - o);
  }
  return lerp(lerp(v[0], v[1], u.x), lerp(v[2], v[3], u.x), u.y) * 1.5;
}
float Fbm(float2 p, int octaves, uint seed, int period) {
  float sum = 0, a = 0.5;
  for (int k = 0; k < octaves; ++k) { sum += Noise(p, seed + k, period) * a; p *= 2; period *= 2; a *= 0.5; }
  return sum;
}
float Ridges(float2 p, int octaves, uint seed, int period) {  // 0..1, sharp crests
  float sum = 0, a = 0.5, last = 1;
  for (int k = 0; k < octaves; ++k) { float n = 1 - abs(Noise(p, seed + k, period)); n *= n; sum += n * a * last; last = saturate(n * 1.4); p *= 2; period *= 2; a *= 0.5; }
  return sum;
}
// cells: x how far to the nearest wall between two, y the nearest point's distance, z a number of the cell's own
float3 Cells(float2 p, uint seed, int period) {
  int2 c = int2(floor(p));
  float2 f = p - c, best = 0;
  float near = 9, own = 0;
  int2 cell = 0;
  int x, y;
  for (y = -1; y <= 1; ++y) for (x = -1; x <= 1; ++x) {
    uint h = At(c + int2(x, y), seed, period);
    float2 d = int2(x, y) + 0.1 + 0.8 * Two(h) - f;
    float l = dot(d, d);
    if (l < near) near = l, best = d, cell = int2(x, y), own = Two(Mix(h + 7)).x;
  }
  float wall = 9;
  for (y = -2; y <= 2; ++y) for (x = -2; x <= 2; ++x) {
    int2 o = cell + int2(x, y);
    float2 d = o + 0.1 + 0.8 * Two(At(c + o, seed, period)) - f, between = d - best;
    if (dot(between, between) > 1e-5) wall = min(wall, dot(0.5 * (best + d), normalize(between)));
  }
  return float3(wall, sqrt(near), own);
}
float Lum(float3 c) { return dot(c, float3(0.3, 0.59, 0.11)); }
)hlsl";

const char kHills[] = R"hlsl(
Texture2D<float> heightMap : register(t0);
RWTexture2D<float> to : register(u0);
[numthreads(8, 8, 1)] void CS(uint3 id : SV_DispatchThreadID) {
  int2 p = id.xy;
  if (p.x >= int(mapSize.x) || p.y >= int(mapSize.y)) return;
  to[p] = (heightMap.Load(int3(p, 0)) + heightMap.Load(int3(p + int2(1, 0), 0)) + heightMap.Load(int3(p + int2(0, 1), 0)) + heightMap.Load(int3(p + 1, 0))) * 0.25 * info.x;
}
)hlsl";

// the heights read smoothly, at a level of their averages
const char kHillRead[] = R"hlsl(
Texture2D<float> hills : register(t4);
float HillAt(float2 xz, int lod) {
  float2 size = max(floor(mapSize.xy / float(1 << lod)), 1), p = xz * mapSize.zw * size - 0.5, i = floor(p), f = p - i;
  float2 w0 = (1 - f) * (1 - f) * (1 - f) / 6, w1 = (4 - 6 * f * f + 3 * f * f * f) / 6, w3 = f * f * f / 6, w2 = 1 - w0 - w1 - w3;
  float2 a = w0 + w1, b = w2 + w3, pa = (i - 0.5 + w1 / a + 0.0) / size, pb = (i + 1.5 + w3 / b) / size;
  #define TAP(x, y) hills.SampleLevel(samplerLinearClamp, float2(x, y), lod)
  return (TAP(pa.x, pa.y) * a.x + TAP(pb.x, pa.y) * b.x) * a.y + (TAP(pa.x, pb.y) * a.x + TAP(pb.x, pb.y) * b.x) * b.y;
}
float3 Hill(float2 xz, int lod) {  // height, and its slope in x and z
  float e = 0.5 * float(1 << lod);
  return float3(HillAt(xz, lod), (HillAt(xz + float2(e, 0), lod) - HillAt(xz - float2(e, 0), lod)) / (2 * e), (HillAt(xz + float2(0, e), lod) - HillAt(xz - float2(0, e), lod)) / (2 * e));
}
)hlsl";

const char kShape[] = R"hlsl(
RWTexture2D<float2> shape : register(u0);
// Furrows across a slope: stripes that run straight down it, joined from cell to cell (each cell's stripes start at its own
// point, so that they part and meet): value -1..1 and its slope.
float3 Furrows(float2 p, float2 across, uint seed) {
  int2 c = int2(floor(p));
  float2 f = p - c;
  float3 sum = 0;
  float all = 1e-4;
  for (int y = -2; y <= 2; ++y) for (int x = -2; x <= 2; ++x) {
    float2 d = f - int2(x, y) - Two(At(c + int2(x, y), seed, 0));
    float w = saturate(1 - dot(d, d) * 0.42);
    w *= w * w;
    float s, k;
    sincos(6.2831853 * dot(d, across), s, k);
    sum += w * float3(k, -6.2831853 * s * across);
    all += w;
  }
  return sum / all;
}
[numthreads(8, 8, 1)] void CS(uint3 id : SV_DispatchThreadID) {
  int2 at = int2(id.x, id.y + uint(picture.w));
  if (at.x >= int(picture.x) || at.y >= int(picture.y)) return;
  float2 xz = (at + 0.5) * picture.z;
  float3 h0 = Hill(xz, 0), h1 = Hill(xz, 1), h3 = Hill(xz, 3);
  float s = lerp(length(h0.yz), length(h1.yz), 0.5);
  float steep = smoothstep(0.22, 0.85, s + 0.12 * Noise(xz * 0.35, 3, 0));
  float carved = 0;
  [branch] if (s > 0.12) {
    // furrows down the slope, each finer set following the last one's sides too
    float2 way = h1.yz;
    float wave = 8, much = 0.06;
    for (int k = 0; k < 6; ++k) {
      if (wave < 3 * picture.z) break;
      float2 across = normalize(float2(-way.y, way.x) + 1e-5);
      float3 f = Furrows(xz / wave, across, 11 + k);
      carved += f.x * much * wave;
      way += f.yz * much * 1.6;
      wave *= 0.5;
      much *= 0.92;
    }
    carved *= steep;
    // the rock between them, and its layers showing as ledges
    float2 warp = xz + 0.8 * float2(Noise(xz * 0.4, 21, 0), Noise(xz * 0.4, 22, 0));
    carved += steep * 0.34 * (Ridges(warp * 0.33, 5, 31, 0) - 0.45);
    float layer = h0.x * 0.55 + 0.9 * Noise(xz * 0.11, 41, 0) + 0.25 * Noise(xz * 0.5, 42, 0), t = frac(layer);
    carved += steep * 0.10 * (smoothstep(0, 0.75, t) - smoothstep(0.75, 1, t) - 0.5) * smoothstep(-0.2, 0.4, Noise(xz * 0.07, 43, 0));
  }
  // flat ground: barely any swell
  carved += (1 - steep) * (0.035 * Fbm(xz * 0.22, 3, 51, 0) + 0.012 * Fbm(xz * 1.3, 3, 55, 0));
  // thin cracks, in some places only: the walls of large warped cells, broken up
  float2 bent = xz * 0.085 + 0.16 * float2(Fbm(xz * 0.35, 3, 61, 0), Fbm(xz * 0.35, 3, 65, 0));
  float wall = Cells(bent, 71, 0).x / 0.085;
  float where = smoothstep(0.12, 0.34, Noise(xz * 0.021, 73, 0) + 0.35 * Noise(xz * 0.12, 74, 0));
  float crack = where * (1 - steep) * (1 - smoothstep(0.5 * picture.z + 0.02, 0.5 * picture.z + 0.14, wall * (1 + 0.8 * Noise(xz * 0.9, 75, 0))));
  carved -= 0.09 * crack;
  // runoff: a fine noise drawn out along the way down (of the broad slope), below and at the foot of what is steep
  float2 down = -h3.yz;
  float run = length(down), near = smoothstep(0.05, 0.32, run) * (1 - 0.75 * steep), streak = 0;
  [branch] if (near > 0.01) {
    float2 a = xz, b = xz;
    float sum = Noise(xz * 2.1, 81, 0), all = 1;
    for (int k = 1; k <= 12; ++k) {
      float w = 1 - k / 13.0;
      a += normalize(-Hill(a, 2).yz + down * 0.3 + 1e-5) * 0.55;
      b -= normalize(-Hill(b, 2).yz + down * 0.3 + 1e-5) * 0.55;
      sum += w * (Noise(a * 2.1, 81, 0) + Noise(b * 2.1, 81, 0));
      all += 2 * w;
    }
    streak = clamp(sum / all * 3.2, -1, 1) * near;
  }
  shape[at] = float2(carved, streak - 2.5 * crack);
}
)hlsl";

const char kLayers[] = R"hlsl(
Texture2D maskLow : register(t2);
Texture2D maskHigh : register(t3);
Texture2D<float2> shape : register(t5);
Texture2D albedoMaps[10] : register(t6);
#define MEAN(n) albedoMaps[n].SampleLevel(samplerLinear, float2(0.5, 0.5), 16).rgb
// the layers' mean colour here and what kind of ground they are; the map's edge between two layers made ragged
void Layers(float2 xz, out float3 c, out float4 kA, out float4 kB) {
  float2 uv = saturate((xz + 0.9 * float2(Fbm(xz * 0.5, 3, 101, 0), Fbm(xz * 0.5, 3, 105, 0))) * mapSize.zw);
  float4 low = saturate(maskLow.SampleLevel(samplerLinearClamp, uv, 0) * 2 - 1), high = saturate(maskHigh.SampleLevel(samplerLinearClamp, uv, 0) * info.y * 2 - 1);
  c = MEAN(0), kA = kindA[0], kB = kindB[0];
  #define LAY(n, w) { c = lerp(c, MEAN(n), w); kA = lerp(kA, kindA[n], w); kB = lerp(kB, kindB[n], w); }
  LAY(1, low.x) LAY(2, low.y) LAY(3, low.z) LAY(4, low.w) LAY(5, high.x) LAY(6, high.y) LAY(7, high.z) LAY(8, high.w)
}
)hlsl";

const char kPaint[] = R"hlsl(
RWTexture2D<float4> colour : register(u0);
RWTexture2D<float4> relief : register(u1);
[numthreads(8, 8, 1)] void CS(uint3 id : SV_DispatchThreadID) {
  int2 at = int2(id.x, id.y + uint(picture.w)), most = int2(picture.xy) - 1;
  if (at.x > most.x || at.y > most.y) return;
  float2 xz = (at + 0.5) * picture.z;
  float2 here = shape.Load(int3(at, 0));
  float2 tilt = float2(shape.Load(int3(min(at + int2(1, 0), most), 0)).x - shape.Load(int3(max(at - int2(1, 0), 0), 0)).x,
                       shape.Load(int3(min(at + int2(0, 1), most), 0)).x - shape.Load(int3(max(at - int2(0, 1), 0), 0)).x) / (2 * picture.z);
  float3 h0 = Hill(xz, 0), h2 = Hill(xz, 2), h3 = Hill(xz, 3);
  float3 base;
  float4 kA, kB;
  Layers(xz, base, kA, kB);
  // cracks belong to sand, earth, rock and ice, not to grass: neither their dark nor their relief there
  float grass = smoothstep(0.25, 0.6, kA.w), snow = smoothstep(0.2, 0.6, kA.x), soft = max(grass, snow), torn = 0;
  [branch] if (soft > 0) {
    for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x) torn = max(torn, saturate(-0.9 - shape.Load(int3(clamp(at + int2(x, y), 0, most), 0)).y));
    tilt *= 1 - soft * saturate(torn * 3);
  }
  float s = length(h0.yz + 0.45 * tilt), broad = length(h3.yz);
  // the map's rock: the mean of its hard layers, toward a plain warm grey (a layer called hard may be any colour)
  float3 rock = float3(0.40, 0.36, 0.31) * 0.6;
  float rocks = 0.6;
  for (int n = 1; n < 9; ++n) { float w = kindB[n].y * kindB[n].y; rock += MEAN(n) * w; rocks += w; }
  rock /= rocks;

  // flat ground: as light as its kind is, its own hue kept, its strongest colours calmed
  float l = max(Lum(base), 0.02);
  float aim = kA.x * 0.80 + kA.y * 0.40 + kA.z * 0.63 + kA.w * 0.43 + kB.x * 0.52 + kB.y * 0.48;
  float3 flat = lerp(base / l, 1, 0.12) * lerp(l, aim, 0.7);
  // steep ground: the rock's hue and the ground's, darker the steeper
  float r = smoothstep(0.30, 0.95, s + 0.25 * broad + 0.18 * Noise(xz * 0.6, 111, 0));
  float3 stone = lerp(lerp(rock / max(Lum(rock), 0.02), base / l, 0.35), float3(1.13, 0.98, 0.80), 0.55 * (1 - saturate(kA.x + kA.y))) * 0.56;  // (rock: warm, but under snow)
  // (rock beside grass: cool slate against the warm green; what of the land round here is grass, at twelve places)
  float green8 = grass;
  for (int q = 0; q < 12; ++q) { float a = q * 2.0944 + (q / 3) * 0.7, far = 5 + 7 * (q / 3); float3 nc; float4 nA, nB; Layers(xz + far * float2(cos(a), sin(a)), nc, nA, nB); green8 = max(green8, smoothstep(0.25, 0.6, nA.w) * (1 - far / 40)); }
  stone = lerp(stone, float3(0.94, 0.98, 1.16) * 0.56, 0.6 * green8 * (1 - saturate(kA.x + kA.y)));
  float3 c = lerp(flat, stone, r);
  float dark = lerp(1, 0.82, smoothstep(0.18, 0.4, s));
  dark = lerp(dark, 0.56, smoothstep(0.4, 0.9, s));
  dark = lerp(dark, 0.36, smoothstep(0.9, 1.7, s));
  dark = lerp(dark, 0.27, smoothstep(1.7, 3.2, s));
  c *= dark;
  // hollows darker, rises lighter: the carving's own, then the land's at three widths
  float own = clamp(here.x / 0.35, -1, 1);
  float hollow = clamp((h2.x - h0.x) / 1.6, -1, 1) * 0.5 + clamp((h3.x - h0.x) / 3.5, -1, 1) * 0.6 + clamp((HillAt(xz, 4) - h0.x) / 8, -1, 1) * 0.5;
  c *= 1 + 0.38 * own * (own > 0 ? r : 1);
  c *= hollow > 0 ? 1 - 0.34 * min(hollow, 1.3) : 1 - 0.13 * max(hollow, -1.3) * (1 - r);
  // the pale rim of a height's edge, and the dark stain round the foot of what is steep
  float edge = smoothstep(0.12, 0.45, broad) * (1 - smoothstep(0.15, 0.5, s));
  c = lerp(c, lerp(c, Lum(c), 0.3) * 1.16, edge * saturate(-hollow * 1.5));
  c *= 1 - 0.38 * edge * saturate(hollow * 1.5);
  // what makes a height stand out from far up: the land darker toward its foot, a bright bare rim round its top
  float h4 = HillAt(xz, 4), h5 = HillAt(xz, 5), level = 1 - smoothstep(0.3, 0.8, s);
  float foot = saturate(0.6 * (h3.x - h0.x) / 2.0 + 0.5 * (h4 - h0.x) / 3.5 + 0.35 * (h5 - h0.x) / 7.0), rim = saturate(0.5 * (h3.x - h0.x) / -1.6 + 0.5 * (h4 - h0.x) / -3.5) * smoothstep(0.1, 0.5, length(Hill(xz, 4).yz) + broad);
  float ring = grass * (1 - r) * level * smoothstep(0.10, 0.34, length(Hill(xz, 4).yz)) * saturate(0.35 + foot * 1.6);
  c *= 1 - 0.42 * foot * (0.5 + 0.5 * level) * (1 - 0.85 * ring);
  c = lerp(c, c * float3(1.50, 1.38, 1.05), ring * 0.85);
  c = lerp(c, lerp(c, rock / max(Lum(rock), 0.02) * 0.62, 0.45) * 1.22, rim * level * 0.8);
  // runoff (pale) and cracks (dark: below -1)
  float streak = here.y, crack = saturate(-streak - 0.9);
  streak = crack > 0 ? 0 : clamp(streak, -1, 1);
  c *= 1 + (streak > 0 ? 0.17 : 0.13) * streak * (1 - 0.6 * r);
  crack *= 1 - soft;
  c *= 1 - 0.62 * crack;
  // the land's large calm patches, lighter and darker, warmer and cooler
  float wide = Fbm(xz * 0.018, 3, 121, 0), mid = Fbm(xz * 0.13, 4, 125, 0);
  c *= 1 + (0.20 * wide + 0.12 * mid) * (1 - 0.5 * r);
  c *= 1 + float3(0.05, 0, -0.07) * clamp(2 * Fbm(xz * 0.03, 2, 131, 0), -1, 1);
  // grass and snow in the whole of the sun: the green calmer and deeper, the snow nearly white
  // (green grass that leans to yellow: as green as the rest)
  float3 green = float3(0.77, 1.10, 0.42) * (Lum(c) / Lum(float3(0.77, 1.10, 0.42)));
  c = lerp(c, green, 0.62 * smoothstep(0.90, 1.05, kindB[9].w) * grass * (1 - r) * smoothstep(0.84, 0.96, c.g / max(c.r, 0.01)) * smoothstep(0.76, 0.88, c.r / max(c.g, 0.01)));
  float peak = max(c.r, max(c.g, c.b)), strong = (peak - min(c.r, min(c.g, c.b))) / max(peak, 0.01);
  c = lerp(c, lerp(Lum(c), c, 0.66) * float3(0.86, 0.80, 0.74), grass * (1 - r) * smoothstep(0.42, 0.78, strong));
  c = lerp(c, Lum(c) * float3(0.99, 1, 1.02 * lerp(1, 1 / clamp(kindB[9].z, 0.9, 1.5), 0.6)), max(0.6 * saturate(kA.x + 0.6 * kA.y), 0.92 * snow * (1 - r)));
  // red ground under a red sun: rust, not neon (its green and blue lifted to what rust has, its brightness kept)
  float red = saturate(kindB[9].w - 0.9) * (1 - grass) * (1 - snow);
  float3 rust = max(c, c.r * float3(0, 0.50, 0.36) * min(kindB[9].w, 1.75));
  c = lerp(c, rust * (Lum(c) / max(Lum(rust), 0.01)), saturate(red * 2.5));
  // under the water: the map's own colours, calm
  float under = smoothstep(0.3, 2.5, info.z - h0.x);
  c = lerp(c, base * lerp(1, dark, 0.6) * (1 + 0.12 * mid), under);
  float open = saturate(1 - 0.35 * saturate(hollow) - 0.35 * r * saturate(-own) - 0.3 * crack);
  colour[at] = float4(saturate(c), saturate(streak * 0.5 + 0.5));
  relief[at] = float4(saturate(clamp(tilt, -1.6, 1.6) / 3.2 + 0.5), open, lerp(0.86, 0.95, r));
}
)hlsl";

const char kKinds[] = R"hlsl(
RWTexture2D<float4> kinds : register(u0);
[numthreads(8, 8, 1)] void CS(uint3 id : SV_DispatchThreadID) {
  int2 at = int2(id.xy);
  if (at.x >= int(picture.x) || at.y >= int(picture.y)) return;
  float2 xz = (at + 0.5) * picture.z;
  float3 c;
  float4 kA, kB;
  Layers(xz, c, kA, kB);
  float s = length(Hill(xz, 0).yz);
  float r = max(smoothstep(0.28 + 0.12 * kA.w, 0.75 + 0.2 * kA.w, s + 0.15 * Noise(xz * 0.6, 111, 0)), kB.y * 0.7);
  // (stony patches in the sand and the grass, as they come)
  float stony = smoothstep(0.1, 0.45, Fbm(xz * 0.09, 4, 141, 0) + 0.25 * smoothstep(0.05, 0.3, length(Hill(xz, 3).yz)));
  // (a water's bed: silt)
  float under = smoothstep(0.3, 2.0, info.z - Hill(xz, 0).x);
  float snow = smoothstep(0.2, 0.6, kA.x);
  r *= 1 - 0.85 * under, stony *= (1 - under) * (1 - snow);
  float sand = kA.z + kA.x + kA.y * 0.5 + under, dirt = kB.x + kA.y * 0.5, grass = kA.w;
  dirt += stony * (0.75 * sand + 0.35 * grass);
  sand *= 1 - 0.75 * stony;
  grass *= 1 - 0.35 * stony;
  float4 k = float4(float3(sand, dirt, 0) * (1 - r), 0);
  k.z = r, k.w = grass * (1 - r);
  kinds[at] = k / max(dot(k, 1), 0.01);
}
)hlsl";

const char kDetail[] = R"hlsl(
RWTexture2D<float4> detail : register(u0);
// the grain's height (x) and how light it is (y) at a place of its tile (0..1); all of it repeats
float2 Grain(float2 p, int which) {
  float h = 0, l = 0;
  if (which == 0) {  // sand: fine grains, faint ripples, a few small stones
    float2 q = p + 0.012 * float2(Noise(p * 8, 201, 8), Noise(p * 8, 202, 8));
    float ripple = sin(6.2831853 * (q.x * 11 + q.y * 26) + 2.5 * Noise(p * 6, 203, 6)) * smoothstep(-0.1, 0.5, Noise(p * 4, 204, 4));
    h = 0.20 * Fbm(p * 24, 5, 205, 24) + 0.045 * ripple;
    l = 0.5 * Fbm(p * 48, 4, 211, 48) + 0.35 * Fbm(p * 6, 3, 215, 6) + 0.05 * ripple;
    float3 c = Cells(p * 46, 221, 46);
    float stone = c.z > 0.86 ? saturate(1 - c.y / (0.16 + 0.22 * frac(c.z * 57))) : 0;
    h += 0.30 * sqrt(stone);
    l += stone > 0 ? 0.5 * (frac(c.z * 91) - 0.55) : 0;
  } else if (which == 1) {  // dirt: clods and pebbles of three sizes on rough soil
    h = 0.30 * Fbm(p * 14, 6, 231, 14);
    l = 0.55 * Fbm(p * 20, 5, 237, 20) + 0.3 * h;
    for (int k = 0; k < 3; ++k) {
      int n = 16 << k;
      float3 c = Cells(p * n + 0.15 * Noise(p * n, 245 + k, n), 241 + k, n);
      float stone = c.z > 0.55 - 0.12 * k ? saturate(1 - c.y / (0.22 + 0.26 * frac(c.z * 57))) : 0;
      stone = 1 - (1 - stone) * (1 - stone);
      h = max(h, stone * (0.55 / (1 << k)) + 0.4 * h);
      l = stone > 0.05 ? lerp(l, 0.9 * (frac(c.z * 91) - 0.45), 0.75) : l;
    }
  } else if (which == 2) {  // rock: broken faces with sharp edges
    float2 q = p + 0.035 * float2(Fbm(p * 7, 4, 251, 7), Fbm(p * 7, 4, 255, 7));
    float3 a = Cells(q * 7, 261, 7), b = Cells(q * 19, 262, 19);
    h = 0.55 * smoothstep(0, 0.16, a.x) * (0.6 + 0.4 * a.z) + 0.24 * smoothstep(0, 0.2, b.x) * (0.5 + 0.5 * b.z) + 0.5 * Ridges(q * 9, 5, 263, 9) + 0.15 * Fbm(p * 50, 3, 268, 50);
    l = 0.8 * (h - 0.72) + 0.35 * (a.z - 0.5) + 0.3 * Fbm(p * 30, 4, 271, 30);
    h *= 0.9;
  } else {  // grass: many short blades over soil, in tufts
    float tuft = Fbm(p * 9, 4, 281, 9);
    h = 0.15 * Fbm(p * 30, 3, 285, 30);
    l = -0.35 + 0.5 * tuft;
    for (int k = 0; k < 3; ++k) {
      int n = 58 + 22 * k;
      int2 c = int2(floor(p * n));
      float2 f = p * n - c;
      for (int y = -1; y <= 1; ++y) for (int x = -1; x <= 1; ++x) {
        uint u = At(c + int2(x, y), 291 + k, n);
        float2 d = f - int2(x, y) - Two(u), v = Two(Mix(u + 3));
        float turn = (v.x + 0.3 * k) * 6.2831853;
        float2 way = float2(cos(turn), sin(turn));
        float along = dot(d, way), side = abs(dot(d, float2(-way.y, way.x)));
        float blade = saturate(1 - side / 0.16) * saturate(1 - abs(along) / 1.05);
        float tall = (0.25 + 0.55 * v.y + 0.7 * tuft) * (0.5 + 0.5 * along) * saturate(blade * 2.5);
        if (tall > h) h = tall, l = -0.25 + 0.65 * tall + 0.35 * (v.y - 0.5) + 0.35 * tuft;
      }
    }
    h *= 0.8;
  }
  return float2(h, l);
}
[numthreads(8, 8, 1)] void CS(uint3 id : SV_DispatchThreadID) {
  int2 at = int2(id.x, id.y + uint(picture.w));
  if (at.x >= int(picture.x) || at.y >= int(picture.y)) return;
  const float deep[4] = {0.020, 0.030, 0.050, 0.022};  // how deep the grain is, in tiles
  int which = int(info.w);
  float e = 1 / picture.x;
  float2 p = (at + 0.5) * e, a = Grain(p, which);
  float2 tilt = float2(Grain(p + float2(e, 0), which).x - a.x, Grain(p + float2(0, e), which).x - a.x) / e * deep[which];
  tilt /= sqrt(1 + dot(tilt, tilt) * 0.5);
  detail[at] = float4(saturate(tilt * 0.4 + 0.5), saturate(0.5 + 0.5 * a.y), saturate(a.x * 0.7 + 0.2));
}
)hlsl";

// The next level down of a picture (each texel the mean of four), and a level's copy: a picture's levels are made through
// a second one, since a dispatch does not read what it writes (gfx.h).
const char kDown[] = R"hlsl(
Texture2D<TEXEL> from : register(t0);
RWTexture2D<TEXEL> to : register(u0);
[numthreads(8, 8, 1)] void CS(uint3 id : SV_DispatchThreadID) {
  uint w, h, n;
  to.GetDimensions(w, h);
  if (id.x >= w || id.y >= h) return;
  uint level = uint(picture.w);
#ifdef COPY
  to[id.xy] = from.Load(int3(id.xy, level));
#else
  uint fw, fh;
  from.GetDimensions(level, fw, fh, n);
  int2 p = id.xy * 2, most = int2(fw, fh) - 1;
  to[id.xy] = (from.Load(int3(min(p, most), level)) + from.Load(int3(min(p + int2(1, 0), most), level)) + from.Load(int3(min(p + int2(0, 1), most), level)) + from.Load(int3(min(p + 1, most), level))) * 0.25;
#endif
}
)hlsl";

struct PaintConstants {
  float mapSize[4], picture[4], info[4], kindA[10][4], kindB[10][4];
};

int LevelsOf(int width, int height) {
  int n = 1;
  for (int m = std::max(width, height); m > 1; m /= 2) ++n;
  return n;
}

}  // namespace

bool GroundPaint::Ready(gfx::Device* device) {
  if (tried_) return ready_;
  tried_ = true;
  std::string head = std::string(kViewShaderBlock), paint = std::string(kCommon), layers = kLayers;
  std::string shape = kShape, colours = kPaint, kind = kKinds, detail = kDetail;
#ifndef REFORGED_RELEASE
  // (while the looks are worked on: MOHO64_GROUND_PAINT a folder whose shape.hlsl, paint.hlsl ... stand in for the above)
  if (const char* dir = std::getenv("MOHO64_GROUND_PAINT"))
    for (auto& [name, text] : {std::pair<const char*, std::string*>{"shape", &shape}, {"paint", &colours}, {"kinds", &kind}, {"detail", &detail}, {"layers", &layers}}) {
      std::ifstream f(std::string(dir) + "/" + name + ".hlsl", std::ios::binary);
      std::stringstream s;
      if (f && s << f.rdbuf()) *text = s.str(), printf("render: painted ground: %s from a file\n", name);
    }
#endif
  auto make = [&](const char* name, const std::string& source) {
    gfx::ComputeDesc cd;
    cd.name = name;
    cd.source = source;
    std::string error;
    gfx::Pipeline p = device->CreateCompute(cd, &error);
    if (!p) fprintf(stderr, "render: the painted ground cannot be made (%s): %s\n", name, error.c_str());
    return p;
  };
  hills_ = make("painted ground: hills", head + paint + kHills);
  shape_ = make("painted ground: shapes", head + paint + kHillRead + shape);
  paint_ = make("painted ground: colours", head + paint + kHillRead + layers + colours);
  kindsPass_ = make("painted ground: kinds", head + paint + kHillRead + layers + kind);
  detailPass_ = make("painted ground: grain", head + paint + detail);
  down_ = make("painted ground: levels", head + "#define TEXEL float4\n" + paint + kDown);
  downOne_ = make("painted ground: levels, one", head + "#define TEXEL float\n" + paint + kDown);
  copy_ = make("painted ground: copy", head + "#define TEXEL float4\n#define COPY 1\n" + paint + kDown);
  copyOne_ = make("painted ground: copy, one", head + "#define TEXEL float\n#define COPY 1\n" + paint + kDown);
  ready_ = hills_ && shape_ && paint_ && kindsPass_ && detailPass_ && down_ && downOne_ && copy_ && copyOne_;
  return ready_;
}

void GroundPaint::Levels(gfx::Device* device, gfx::Texture of, int width, int height, int mips, gfx::Format format, bool single) {
  if (mips < 2) return;
  gfx::TargetDesc td;
  td.storage = true;
  td.width = std::max(width / 2, 1);
  td.height = std::max(height / 2, 1);
  td.format = format;
  td.mips = mips - 1;
  gfx::Texture other = device->CreateTarget(td);
  if (!other) return;
  PaintConstants c = {};
  for (int k = 0; k + 1 < mips; ++k) {
    const uint32_t gx = static_cast<uint32_t>((std::max(width >> (k + 1), 1) + 7) / 8), gy = static_cast<uint32_t>((std::max(height >> (k + 1), 1) + 7) / 8);
    c.picture[3] = static_cast<float>(k);
    device->SetPipeline(single ? downOne_ : down_);
    device->SetConstants(1, &c, sizeof c);
    device->SetTexture(0, of);
    device->SetStorage(0, other, k);
    device->Dispatch(gx, gy, 1);
    device->SetStorage(0, {});
    device->SetPipeline(single ? copyOne_ : copy_);
    device->SetTexture(0, other);
    device->SetStorage(0, of, k + 1);
    device->Dispatch(gx, gy, 1);
    device->SetStorage(0, {});
  }
  device->SetTexture(0, {});
  spent_.push_back(other);
}

void GroundPaint::Tidy(gfx::Device* device) {
  for (gfx::Texture t : spent_) device->Destroy(t);
  spent_.clear();
}

bool GroundPaint::Make(gfx::Device* device, const GroundPaintInput& in, int across) {
  Clear(device);
  if (in.width <= 0 || in.height <= 0 || !in.heights || !Ready(device)) return false;
  const auto start = std::chrono::steady_clock::now();
  const float scale = static_cast<float>(across) / static_cast<float>(std::max(in.width, in.height));
  const int w = std::max(static_cast<int>(static_cast<float>(in.width) * scale), 8), h = std::max(static_cast<int>(static_cast<float>(in.height) * scale), 8);
  auto target = [&](int width, int height, gfx::Format format, int mips) {
    gfx::TargetDesc td;
    td.storage = true;
    td.width = width;
    td.height = height;
    td.format = format;
    td.mips = mips;
    return device->CreateTarget(td);
  };
  PaintConstants c = {};
  c.mapSize[0] = static_cast<float>(in.width), c.mapSize[1] = static_cast<float>(in.height);
  c.mapSize[2] = 1 / c.mapSize[0], c.mapSize[3] = 1 / c.mapSize[1];
  c.info[0] = in.heightScale, c.info[1] = in.secondMask ? 1.0f : 0.0f, c.info[2] = in.water;
  for (int i = 0; i < 10; ++i) {
    std::copy(in.kinds[i], in.kinds[i] + 4, c.kindA[i]);
    std::copy(in.kinds[i] + 4, in.kinds[i] + 6, c.kindB[i]);
  }
  c.kindB[9][2] = in.lightBlue;
  c.kindB[9][3] = in.sunYellow;
  // a pass over a picture, in bands (a slow card answers between them)
  auto run = [&](gfx::Pipeline pipeline, int width, int height, float unit) {
    c.picture[0] = static_cast<float>(width), c.picture[1] = static_cast<float>(height), c.picture[2] = unit;
    const int band = 256;
    for (int y = 0; y < height; y += band) {
      c.picture[3] = static_cast<float>(y);
      device->SetPipeline(pipeline);
      device->SetConstants(1, &c, sizeof c);
      device->Dispatch(static_cast<uint32_t>((width + 7) / 8), static_cast<uint32_t>((std::min(band, height - y) + 7) / 8), 1);
    }
  };
  auto release = [&] {
    for (int i = 0; i < 4; ++i) device->SetStorage(i, {});
    for (int i = 0; i < 16; ++i) device->SetTexture(i, {});
  };

  if (!detailsMade_) {
    const int size = 1024, mips = LevelsOf(size, size);
    for (int k = 0; k < kDetails; ++k) {
      if (!detail[k]) detail[k] = target(size, size, gfx::Format::RGBA8, mips);
      if (!detail[k]) return false;
      c.info[3] = static_cast<float>(k);
      device->SetStorage(0, detail[k]);
      run(detailPass_, size, size, 1);
      release();
      Levels(device, detail[k], size, size, mips, gfx::Format::RGBA8, false);
    }
    detailsMade_ = true;
  }

  const int hillMips = std::min(LevelsOf(in.width, in.height), 7);
  gfx::Texture hills = target(in.width, in.height, gfx::Format::R32F, hillMips), shape = target(w, h, gfx::Format::RG16F, 1);
  const int mips = LevelsOf(w, h);
  gfx::Texture a = target(w, h, gfx::Format::RGBA8, mips), b = target(w, h, gfx::Format::RGBA8, mips), k = target(w / 2, h / 2, gfx::Format::RGBA8, LevelsOf(w / 2, h / 2));
  const bool ok = hills && shape && a && b && k;
  if (ok) {
    device->SetTexture(0, in.heights);
    device->SetStorage(0, hills);
    c.picture[3] = 0;
    device->SetPipeline(hills_);
    device->SetConstants(1, &c, sizeof c);
    device->Dispatch(static_cast<uint32_t>((in.width + 7) / 8), static_cast<uint32_t>((in.height + 7) / 8), 1);
    release();
    Levels(device, hills, in.width, in.height, hillMips, gfx::Format::R32F, true);
    device->SetTexture(4, hills);
    device->SetStorage(0, shape);
    run(shape_, w, h, 1 / scale);
    release();
    auto layers = [&] {
      device->SetTexture(2, in.maskLow);
      device->SetTexture(3, in.maskHigh);
      device->SetTexture(4, hills);
      for (int i = 0; i < 10; ++i) device->SetTexture(6 + i, in.albedo[i]);
    };
    layers();
    device->SetTexture(5, shape);
    device->SetStorage(0, a);
    device->SetStorage(1, b);
    run(paint_, w, h, 1 / scale);
    release();
    layers();
    device->SetStorage(0, k);
    c.picture[0] = static_cast<float>(w / 2), c.picture[1] = static_cast<float>(h / 2), c.picture[2] = 2 / scale, c.picture[3] = 0;
    device->SetPipeline(kindsPass_);
    device->SetConstants(1, &c, sizeof c);
    device->Dispatch(static_cast<uint32_t>((w / 2 + 7) / 8), static_cast<uint32_t>((h / 2 + 7) / 8), 1);
    release();
    Levels(device, a, w, h, mips, gfx::Format::RGBA8, false);
    Levels(device, b, w, h, mips, gfx::Format::RGBA8, false);
    Levels(device, k, w / 2, h / 2, LevelsOf(w / 2, h / 2), gfx::Format::RGBA8, false);
    colour = a, relief = b, kinds = k;
  } else {
    fprintf(stderr, "render: the painted ground's pictures (%d x %d) cannot be made\n", w, h);
    for (gfx::Texture t : {a, b, k})
      if (t) device->Destroy(t);
  }
  for (gfx::Texture t : {hills, shape})
    if (t) spent_.push_back(t);
  seconds = std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
  if (ok) printf("render: painted ground: %d x %d (%.1f texels a unit), handed over in %.0f ms\n", w, h, static_cast<double>(scale), seconds * 1000);
  return ok;
}

void GroundPaint::Clear(gfx::Device* device) {
  for (gfx::Texture* t : {&colour, &relief, &kinds})
    if (*t) {
      device->Destroy(*t);
      *t = {};
    }
}

}  // namespace render
