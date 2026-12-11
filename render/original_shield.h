// [ogshield] The original game's shields, each faction's bubble as its own shaders draw it (medium detail): the sums the
// game makes over its own textures, read from the game and written anew here. Shared by the original look's shields
// (mesh_renderer.cpp) and the modern look's energy shields (energy_shields.cpp), which start from this look and add the
// world's light to it (Chris, 2026-10-28: the modern shields an evolution of the base game's, in its colours).
//
// OriginalShieldLook(whose, uv, N, T, B, view, s, health, computedSky, back, cover, ...): whose 0 UEF, 1 Aeon, 2 Cybran,
// 3 Seraphim; `uv` the sphere's coordinates (the game's shields read their first set in all four places); N the sphere's
// way out, T and B its surface's ways (the mesh's tangent and binormal); `view` from the eye to the place; `s` seconds;
// `health` how much of the shield is left (1: full; the game tints a weakened one toward red); `computedSky`: the Aeon
// mirrors the computed sky (which follows the hour) instead of the map's cube. Returns the colour as the game has it (on a
// screen's scale, not light's) and its alpha.
// [shieldlook] (2026-12-11, a player's report on ui-57: "the shields are blocking too much vision") As the game's own
// effects/mesh.fx draws them, read anew: `back` says the place is on the dome's far side (its outward normal turned from
// the eye: seen through the near side, or from inside); the game draws the Aeon's, the Cybran's and the Seraphim's from
// their near side alone (Rasterizer_Cull_CW, the units' own culling), the UEF's from both (Rasterizer_Cull_None).
// `cover` (out): how much of what is behind the game's blending hides there. The game's blend of the place is
// colour * alpha + behind * (1 - cover): the UEF's and the Aeon's blend over what is behind (AlphaBlend_SrcAlpha_
// InvSrcAlpha: cover = alpha); the Cybran's two passes (P0, P1) do too, given here as the one layer they make together;
// the Seraphim's adds its light (AlphaBlend_SrcAlpha_One: cover 0). The UEF's alpha takes its mask's blue too (the
// game's `color += colorMask.b * 0.95` adds to all four, alpha included), and its weakening's alpha is the game's. Before:
// both sides of every faction, the Seraphim's laid over what is behind as the others', the Cybran's one pass a side, the
// UEF's alpha without its mask's blue.
#pragma once

namespace render {

inline const char kOriginalShieldBlock[] = R"hlsl(
float3 OriginalShieldNormal(Texture2D map, float2 uv, float3 N, float3 T, float3 B) {  // (its normal map: green, alpha)
  float3 t = 2 * map.Sample(samplerAniso, uv).gaa - 1;
  t.z = sqrt(saturate(1 - t.x * t.x - t.y * t.y));
  return normalize(t.x * B + t.y * T + t.z * N);
}
// [shieldlook] One of the Cybran's two passes, its colour and alpha: P0 (FourUVTexShiftScaleVS(1,1,2,1, -0.01,0,
// -0.002,0, 0,0.0012, 0.001,-0.0015)) or P1 (ShieldPositionNormalOffsetVS(0.01, 1,1,4,1, 0.01,0, -0.002,0, 0,0.0012,
// 0.001,-0.003); its shell 0.01 of the dome's size further out, not moved here), both ShieldCybranPS(0.17).
float4 OriginalCybranPass(float2 uv, float s, float health, float specScale, float2 albedoShift, float2 spec2Shift, Texture2D albedoTex,
                          Texture2D specularTex) {
  static const float kPi = 3.14159265;
  float4 albedo = albedoTex.Sample(samplerAniso, uv + albedoShift * s);
  float4 albedo2 = albedoTex.Sample(samplerAniso, uv + float2(-0.002, 0) * s);
  float3 spec = specularTex.Sample(samplerAniso, uv * specScale + float2(0, 0.0012) * s).rgb;
  float3 spec2 = specularTex.Sample(samplerAniso, uv + spec2Shift * s).rgb;
  float3 a = albedo2.b * spec2.g * 3, b = spec2.g * albedo.a, d = (albedo2.g - spec2.b) * spec.b * albedo.a;
  float3 c = float3(0.05, 0, 0.3) + d - a * b;
  float3 weak = lerp(float3(0.2, 0, 0), c, 0.5);
  weak = lerp(c, (weak - c) + (d + weak), sin(frac(0.06 * s) * kPi));
  c = lerp(weak, c, health);
  c += (albedo.r + albedo2.r) * 0.1 - (1 - albedo.a);
  float sum = c.r + c.g + c.b;
  c = sum < 0.1 ? float3(0.15, 0.15, 0.3) : sum < 0.2 ? spec.bbb : c;
  c += (albedo.r + albedo2.r) * float3(0, 0, 0.3);
  return float4(max(c, 0), saturate(0.17 + (albedo.r + albedo2.r) * 0.2));
}
float4 OriginalShieldLook(int whose, float2 uv, float3 N, float3 T, float3 B, float3 view, float s, float health, bool computedSky, bool back,
                          out float cover, Texture2D albedoTex, Texture2D normalsTex, Texture2D specularTex, Texture2D secondaryTex,
                          TextureCube environment) {
  static const float kPi = 3.14159265;
  cover = 0;
  if (back && whose != 0) return float4(0, 0, 0, 0);  // [shieldlook] (the near side alone: Rasterizer_Cull_CW)
  if (whose == 1) {  // Aeon: the sky mirrored in a rippled surface, laced by two drifting noises
    float4 albedo = albedoTex.Sample(samplerAniso, uv);
    float3 spec = specularTex.Sample(samplerAniso, uv * 12 + float2(0, 0.032) * s).rgb;
    float3 spec2 = specularTex.Sample(samplerAniso, uv * 8 + float2(0.012, -0.032) * s).rgb;
    float3 n = OriginalShieldNormal(normalsTex, (uv * 3 + float2(0, 0.0012) * s) * 4, N, T, B);
    float3 R = reflect(view, n);
    float phong = saturate(dot(R, -view)) * 0.6;
    float3 env = computedSky ? pow(saturate(ComputedSky(R)), 1 / 2.2) : environment.Sample(samplerLinear, R).rgb;
    float3 c = (phong + env - albedo.ggg) * (spec.rrr * lerp(0.6, 1.3, sin(frac(0.015 * s) * kPi))) *
               (spec2.rrr * lerp(2.0, 2.2, sin(frac(0.0045 * s) * kPi)));
    c = (c * n * 0.65 + c) * env * albedo.a;
    c = lerp(lerp(float3(0.7, 0.3, 0.3), c, 0.9), c, health);
    float alpha = saturate(0.707 * dot(env, 0.25) + albedo.b * 0.5);
    cover = alpha;
    return float4(max(c, 0), alpha);
  }
  if (whose == 2) {  // Cybran: a dark violet with its noises' bright threads; [shieldlook] its two passes as one layer
    float4 p0 = OriginalCybranPass(uv, s, health, 2, float2(-0.01, 0), float2(0.001, -0.0015), albedoTex, specularTex);
    float4 p1 = OriginalCybranPass(uv, s, health, 4, float2(0.01, 0), float2(0.001, -0.003), albedoTex, specularTex);
    float alpha = 1 - (1 - p0.a) * (1 - p1.a);  // (P1 laid over P0 laid over what is behind)
    float3 c = (p1.rgb * p1.a + (1 - p1.a) * p0.rgb * p0.a) / max(alpha, 1e-4);
    cover = alpha;
    return float4(c, alpha);
  }
  if (whose == 3) {  // Seraphim: pale blue veins drifting through a rippled surface, clearer toward its top
    float2 at = uv * 11 + float2(-0.005, -0.045) * s;
    float4 pixel = normalsTex.Sample(samplerAniso, at);
    float3 n = OriginalShieldNormal(normalsTex, at, N, T, B);
    float4 address = normalsTex.Sample(samplerAniso, uv + float2(0.003, -0.0045) * s);
    float3 spec = specularTex.Sample(samplerAniso, uv * 5 + float2(-0.00153, -0.0159) * s + address.rb * 0.1).rgb;
    float dp = abs(cos(n.y));
    float channel = 0.453 - clamp(1 - dp, 0, 0.453);
    float t = abs(N.y);
    float m = t < 0.753 ? 1 : 1 - 0.7 * (t - 0.753) / (1 - 0.753);
    float alpha = m * (abs(dot(view, n)) * 0.3 + channel) * 1.75;
    return float4(float3(0.425, 0.76274, 1.0) * dp * dp * spec, saturate(alpha));  // ([shieldlook] it adds: cover 0)
  }
  // UEF: blue, its see-through changing in patches by three noises against each other
  float4 mask = albedoTex.Sample(samplerAniso, uv);
  float4 albedo = albedoTex.Sample(samplerAniso, uv * 3 + float2(0.0003, 0.005) * s);
  float3 n = 2 * secondaryTex.Sample(samplerAniso, uv * 32 + float2(-0.001, -0.005) * s).gaa - 1;
  n.z = sqrt(saturate(1 - n.x * n.x - n.y * n.y));
  float3 spec = specularTex.Sample(samplerAniso, uv * 6 + float2(-0.0003, -0.0008) * s).rgb;
  float4 c = float4(dot(albedo.rgr, n) + float3(0, 0, 0.25), 1);
  float w = sin(frac(0.01 * s) * kPi);
  if (spec.g <= albedo.r) c.a = spec.b >= albedo.g ? (c.b >= n.b ? 0.12 : lerp(0.05, 0, w)) : (n.b >= albedo.r ? 0.2 : lerp(0.01, 0.1, w));
  else c.a = spec.r >= albedo.r ? (spec.b >= albedo.r ? 0.025 : 0.1) : (spec.g >= albedo.g ? 0.02 : lerp(0.37, 0.46, w));
  c.rgb += float3(0, 0, 0.15);
  // ([shieldlook] the weakening and the mask's blue on all four, alpha too, as the game's ShieldPS)
  float4 weak = lerp(float4(0.5, 0, 0, 0.05), c, 0.5);
  weak = lerp(c, weak + c, sin(frac(0.06 * s) * kPi));
  c = lerp(weak, c, health) + mask.b * 0.95;
  float alpha = saturate(c.a * mask.a);
  cover = alpha;
  return float4(max(c.rgb, 0), alpha);
}
)hlsl";

}  // namespace render
