#include <metal_stdlib>
using namespace metal;

struct VertexIn { float4 position; float4 uv; };
struct Uniforms { float4x4 mvp; float4 color; float4 options; };
struct VertexOut { float4 position [[position]]; float2 uv; };

vertex VertexOut place(uint id [[vertex_id]], constant VertexIn *vertices [[buffer(0)]],
                       constant Uniforms &u [[buffer(1)]]) {
    return {u.mvp * vertices[id].position, vertices[id].uv.xy};
}

fragment float4 surface(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(1)]],
                        texture2d<float> art [[texture(0)]]) {
    constexpr sampler sampleArt(filter::linear, address::clamp_to_edge);
    float4 texel = art.sample(sampleArt, in.uv);
    if (u.options.y > 0) {
        float edge = abs(in.uv.y * 2 - 1);
        return u.color * exp(-edge * edge * u.options.y);
    }
    float sheen = mix(1.0, 1.04 - 0.12 * in.uv.y + 0.035 * sin(in.uv.x * 3.14), u.options.x);
    return float4(texel.rgb * u.color.rgb * sheen, texel.a * u.color.a);
}

vertex VertexOut fullscreen(uint id [[vertex_id]]) {
    float2 xy = id == 0 ? float2(-1, 1) : id == 1 ? float2(-1, -3) : float2(3, 1);
    return {float4(xy, 0.99999, 1), float2((xy.x + 1) * 0.5, (1 - xy.y) * 0.5)};
}

float hash21(float2 a) {
    float3 p = fract(float3(a.xyx) * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise2(float2 p) {
    float2 a = floor(p), u = fract(p);
    u = u * u * (3 - 2 * u);
    return mix(mix(hash21(a), hash21(a + float2(1, 0)), u.x),
               mix(hash21(a + float2(0, 1)), hash21(a + 1), u.x), u.y);
}

float3 starGrid(float2 p, float cells, float t, float offset) {
    float2 q = p * cells + offset;
    float2 cell = floor(q);
    float n = hash21(cell);
    float2 center = 0.18 + 0.64 * float2(hash21(cell + 5.12), hash21(cell - 9.17));
    float d = length(fract(q) - center);
    float peak = smoothstep(0.92, 0.995, n);
    float glow = exp(-d * d * (cells > 100 ? 68 : 175)) * peak;
    float blink = 0.66 + 0.34 * sin(t * (0.8 + 2 * n) + n * 260);
    float3 tint = mix(float3(0.28, 0.61, 1), float3(1, 0.74, 0.45), step(0.973, n));
    return tint * glow * blink;
}

fragment float4 space(VertexOut in [[stage_in]], constant float4 &f [[buffer(0)]]) {
    float2 uv = in.uv;
    float2 p = (uv - 0.5) * float2(1.777778, 1);
    float t = f.x, power = f.y;
    float2 drift = float2(t * 0.010, sin(t * 0.45) * 0.040);
    float2 clouds = p * 3.2 + drift;
    float layered = noise2(clouds) * 0.52 + noise2(clouds * 2.2 + 4.5) * 0.26
                    + noise2(clouds * 4.7 + 9.7) * 0.12 + noise2(clouds * 12.2) * 0.10;
    float band = p.y + p.x * 0.35 + 0.085 * sin(p.x * 5.0 + t * 0.31);
    float cloud = exp(-band * band * 25) * smoothstep(0.31, 0.84, layered);
    float cold = exp(-dot((p - float2(-0.35, 0.02)) * 1.85, (p - float2(-0.35, 0.02)) * 1.85));
    float warm = exp(-dot((p - float2(0.73, 0.23)) * 2.05, (p - float2(0.73, 0.23)) * 2.05));
    float3 color = float3(0.015, 0.025, 0.062) + cold * float3(0.012, 0.069, 0.146)
                 + warm * float3(0.078, 0.041, 0.053) + cloud * mix(float3(0.02, 0.25, 0.40),
                     float3(0.37, 0.14, 0.13), smoothstep(0, 0.9, p.x + 0.3));
    color += starGrid(p + drift * 0.24, 79, t, 8) * 0.64;
    color += starGrid(p + drift * 0.44, 151, t, 2) * 0.39;
    color += starGrid(p + drift * 0.64, 39, t, 13) * 0.70;

    float2 ray = p - float2(f.z, f.w);
    float r = max(0.001, length(ray));
    float angle = atan2(ray.y, ray.x);
    float lane = angle * 36.0 + 0.38 * sin(t * 0.6);
    float rayID = floor(lane);
    float radial = fract(log(r) * 1.15 - t * (1.2 + 0.18 * hash21(float2(rayID, 7)))
                         + hash21(float2(rayID, 41)));
    float streak = exp(-abs(fract(lane) - 0.5) * (13 + r * 29)) *
                   exp(-radial * (4.8 - 3.75 * power)) *
                   pow(hash21(float2(rayID, 17)), 2.6) *
                   smoothstep(0.08, 0.80, r) * power;
    color += streak * mix(float3(0.23, 0.66, 1.2), float3(1.1, 0.59, 0.31),
                          step(0.79, hash21(float2(rayID, 5)))) * 1.8;
    color *= 1 - smoothstep(0.40, 1.12, length(p)) * 0.43;
    color *= 1 - 0.34 * smoothstep(0.69, 1.0, uv.y);
    color += (hash21(in.position.xy + t * 1.82) - 0.5) * 0.014;
    return float4(max(0.0, color), 1);
}
