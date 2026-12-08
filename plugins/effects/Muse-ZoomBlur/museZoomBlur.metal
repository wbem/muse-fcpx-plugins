// Muse Zoom Blur — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museZoomBlur(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;  // 强度 0..1
    float radius = params.p2;  // 模糊半径 0..30
    float2 center = float2(params.p3, params.p4);  // 中心 0..1
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float2 dir = uv - center;
    float4 acc = float4(0.0f);
    const int taps = 12;
    for (int i = 0; i < taps; i++) {
        float f = (float(i) / float(taps - 1)) * radius * 0.01f;
        float2 suv = clamp(center + dir * (1.0f - f), float2(0.0f), float2(1.0f));
        uint2 pos = uint2(suv * float2(float(w - 1), float(h - 1)));
        acc += inTexture.read(pos);
    }
    float4 blurred = acc / float(taps);
    float4 c = inTexture.read(gid);
    outTexture.write(mix(c, blurred, amount), gid);
}
