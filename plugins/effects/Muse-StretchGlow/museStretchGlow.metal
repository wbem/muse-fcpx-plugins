// Muse Stretch Glow — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museStretchGlow(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float stretch = params.p2;  // 拉伸 0..1
    float glow = params.p3;     // 辉光 0..1
    float dirMix = params.p4;   // 方向 0=横向 1=纵向
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float2 dir = normalize(mix(float2(1.0f, 0.0f), float2(0.0f, 1.0f), dirMix));
    // 沿方向拉伸采样：9 个点平均做辉光拖影。
    float4 acc = float4(0.0f);
    const int taps = 9;
    for (int i = -4; i <= 4; i++) {
        float2 suv = clamp(uv + dir * (float(i) * 0.004f * stretch * 10.0f), float2(0.0f), float2(1.0f));
        acc += inTexture.read(uint2(suv * float2(float(w - 1), float(h - 1))));
    }
    float4 blurred = acc / float(taps);
    float4 c = inTexture.read(gid);
    float4 stretched = mix(c, blurred, glow);
    stretched.rgb += blurred.rgb * glow * 0.25f * amount;
    outTexture.write(mix(c, stretched, amount), gid);
}
