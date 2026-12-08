// Muse Stretch Glow Transition — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museStretchGlowTransition(texture2d<float, access::read> inA [[texture(0)]],
                         texture2d<float, access::read> inB [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float progress = params.progress;  // 进度 0..1（A -> B）
    float amount = params.p2;          // 强度 0..1
    float stretch = params.p3;         // 拉伸 0..1
    float glow = params.p4;            // 辉光 0..1
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float env = sin(progress * 3.14159f);  // 中段辉光最强
    float2 dir = float2(1.0f, 0.0f);
    // 沿横向多点平均做辉光拖影。
    float4 gA = float4(0.0f);
    float4 gB = float4(0.0f);
    for (int i = -1; i <= 1; i++) {
        float off = float(i) * 0.01f * stretch * env;
        float2 suvA = clamp(uv + dir * off, float2(0.0f), float2(1.0f));
        float2 suvB = clamp(uv + dir * off, float2(0.0f), float2(1.0f));
        gA += inA.read(uint2(suvA * float2(float(w - 1), float(h - 1))));
        gB += inB.read(uint2(suvB * float2(float(w - 1), float(h - 1))));
    }
    gA /= 3.0f;
    gB /= 3.0f;
    float4 glowed = mix(gA, gB, smoothstep(0.3f, 0.7f, progress));
    glowed.rgb = glowed.rgb * (1.0f + glow * env * 0.4f);
    float4 plain = mix(inA.read(gid), inB.read(gid), progress);
    outTexture.write(mix(plain, glowed, amount * (0.4f + 0.6f * env)), gid);
}
