// Muse Flash — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museFlash(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float flash = params.p1;     // 闪光 0..1
    float exposure = params.p2;  // 曝光 0..1
    float warmth = params.p3;    // 暖色 0..1
    float glow = params.p4;      // 柔光 0..1
    float4 c = inTexture.read(gid);
    // 柔光：上下左右 4 像素的邻点平均。
    uint xm = gid.x > 4 ? gid.x - 4 : 0;
    uint ym = gid.y > 4 ? gid.y - 4 : 0;
    uint xp = min(gid.x + 4, w - 1);
    uint yp = min(gid.y + 4, h - 1);
    float4 g = (inTexture.read(uint2(xp, gid.y)) + inTexture.read(uint2(xm, gid.y))
              + inTexture.read(uint2(gid.x, yp)) + inTexture.read(uint2(gid.x, ym))) * 0.25f;
    float4 lifted = c + float4(exposure * 0.35f);
    lifted.rgb = mix(lifted.rgb, g.rgb, glow * 0.5f);
    float3 warm = float3(1.0f, 1.0f - 0.10f * warmth, 1.0f - 0.22f * warmth);
    lifted.rgb *= warm;
    float4 flashed = mix(lifted, float4(1.0f), flash * 0.6f);
    outTexture.write(mix(c, flashed, 0.9f), gid);
}
