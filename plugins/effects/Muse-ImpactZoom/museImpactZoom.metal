// Muse Impact Zoom — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museImpactZoom(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float punch = params.p2;    // 冲击 0..1
    float shake = params.p3;    // 震动 0..1
    float speed = params.p4;    // 速度 0..3
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float2 center = float2(0.5f, 0.5f);
    // 冲击脉冲：每拍快速推近再回落。
    float beat = fract(time * 0.5f * speed);
    float punchScale = 1.0f + punch * 0.45f * (1.0f - beat);
    float shx = (museHash1(floor(time * 24.0f * speed)) - 0.5f) * shake * 0.03f * (1.0f - beat);
    float shy = (museHash1(floor(time * 24.0f * speed) + 7.0f) - 0.5f) * shake * 0.03f * (1.0f - beat);
    float2 suv = clamp(center + (uv - center) / punchScale + float2(shx, shy), float2(0.0f), float2(1.0f));
    // 少量径向模糊，强化动态模糊感。
    float2 dir = uv - center;
    float4 acc = float4(0.0f);
    const int taps = 6;
    for (int i = 0; i < taps; i++) {
        float f = (float(i) / float(taps - 1)) * 0.02f * punch;
        float2 sp = clamp(suv - dir * f, float2(0.0f), float2(1.0f));
        acc += inTexture.read(uint2(sp * float2(float(w - 1), float(h - 1))));
    }
    float4 zoomed = acc / float(taps);
    float4 orig = inTexture.read(gid);
    outTexture.write(mix(orig, zoomed, amount), gid);
}
