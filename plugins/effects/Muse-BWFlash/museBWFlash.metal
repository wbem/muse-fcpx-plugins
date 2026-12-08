// Muse BW Flash — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museBWFlash(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float flash = params.p2;    // 闪切 0..1
    float contrast = params.p3; // 对比 0..1
    float speed = params.p4;    // 速度 0..3
    float time = params.time;
    float4 c = inTexture.read(gid);
    float luma = dot(c.rgb, float3(0.299f, 0.587f, 0.114f));
    float3 gray = float3(luma);
    // 对比：以 0.5 为中心拉开。
    float3 graded = (gray - 0.5f) * (1.0f + contrast * 0.8f) + 0.5f;
    // 闪切：随时间脉冲式闪白。
    float pulse = 0.5f + 0.5f * sin(time * 6.2831f * speed);
    float3 flashed = mix(graded, float3(1.0f), flash * pulse * 0.7f);
    outTexture.write(mix(c, float4(flashed, c.a), amount), gid);
}
