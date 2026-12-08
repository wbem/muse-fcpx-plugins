// Muse BW Flash Transition — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museBWFlashTransition(texture2d<float, access::read> inA [[texture(0)]],
                         texture2d<float, access::read> inB [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float progress = params.progress;  // 进度 0..1（A -> B）
    float amount = params.p2;          // 强度 0..1
    float peak = params.p3;            // 闪切峰值 0..1
    float contrast = params.p4;        // 对比 0..1
    float4 ca = inA.read(gid);
    float4 cb = inB.read(gid);
    float3 ga = float3(dot(ca.rgb, float3(0.299f, 0.587f, 0.114f)));
    float3 gb = float3(dot(cb.rgb, float3(0.299f, 0.587f, 0.114f)));
    ga = (ga - 0.5f) * (1.0f + contrast * 0.8f) + 0.5f;
    gb = (gb - 0.5f) * (1.0f + contrast * 0.8f) + 0.5f;
    float4 mixed = mix(float4(ga, ca.a), float4(gb, cb.a), smoothstep(0.3f, 0.65f, progress));
    // 中段闪白到峰值。
    float env = sin(progress * 3.14159f);
    mixed.rgb = mix(mixed.rgb, float3(1.0f), env * peak * amount);
    outTexture.write(mixed, gid);
}
