// Muse Light Leak — Metal 着色器（FxPlug 4，Metal 计算核函数）
// 与 Shared/MusePluginState.swift 里的 MuseParams 字段顺序必须一致：
//   p1, p2, p3, p4, time, progress, width, height（均为 float，共 32 字节）
// 着色器与分辨率无关（uv 归一化），1920x1080 及其他分辨率均适用。

#include <metal_stdlib>
using namespace metal;

struct MuseParams {
    float p1;
    float p2;
    float p3;
    float p4;
    float time;
    float progress;
    float width;
    float height;
};

float museHash(float2 p) {
    p = fract(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return fract(p.x * p.y);
}

float museHash1(float n) {
    return fract(sin(n) * 43758.5453f);
}

kernel void museLightLeak(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float leak = params.p2;     // 漏光 0..1
    float warmth = params.p3;   // 暖色 0..1
    float burn = params.p4;     // 烧蚀 0..1
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float4 c = inTexture.read(gid);
    // 漏光中心在右上角附近，随时间缓慢漂移。
    float2 leakPos = float2(0.85f + 0.1f * sin(time * 0.3f), 0.9f - 0.1f * cos(time * 0.23f));
    float dist = distance(uv, leakPos);
    float leakAmt = (1.0f - smoothstep(0.0f, 0.9f, dist)) * leak;
    float3 leakColor = float3(1.0f, 0.55f + 0.25f * warmth, 0.25f);
    float3 leaked = mix(c.rgb, leakColor, leakAmt * 0.8f);
    leaked += leakColor * leakAmt * 0.35f;
    // 烧蚀：暗部压暗、边缘发焦。
    float luma = dot(c.rgb, float3(0.299f, 0.587f, 0.114f));
    float burnAmt = (1.0f - smoothstep(0.0f, 0.45f, luma)) * burn;
    leaked *= 1.0f - burnAmt * 0.35f;
    float2 d = uv - 0.5f;
    leaked *= 1.0f - burn * 0.25f * dot(d, d) * 2.0f;
    outTexture.write(mix(c, float4(leaked, c.a), amount), gid);
}
