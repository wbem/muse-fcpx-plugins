// Muse Glitch Transition — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museGlitchTransition(texture2d<float, access::read> inA [[texture(0)]],
                         texture2d<float, access::read> inB [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float progress = params.progress;  // 进度 0..1（A -> B）
    float amount = params.p2;          // 强度 0..1
    float shiftPx = params.p3;         // 错位像素 0..40
    float speed = params.p4;           // 速度 0..3
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    // 中段故障最强、两端干净。
    float env = sin(progress * 3.14159f);
    float band = floor(uv.y * float(h) / 8.0f);
    float rnd = museHash1(band + floor(time * 24.0f * speed) * 17.0f);
    float active = step(1.0f - amount * env, rnd);
    float dx = active * (rnd - 0.5f) * 2.0f * shiftPx / float(w);
    uint xR = uint(clamp(uv.x + dx, 0.0f, 1.0f) * float(w - 1));
    uint xB = uint(clamp(uv.x - dx, 0.0f, 1.0f) * float(w - 1));
    float4 ca = inA.read(gid);
    float4 cb = inB.read(gid);
    float4 ga = float4(inA.read(uint2(xR, gid.y)).r, ca.g, inA.read(uint2(xB, gid.y)).b, ca.a);
    float4 gb = float4(inB.read(uint2(xR, gid.y)).r, cb.g, inB.read(uint2(xB, gid.y)).b, cb.a);
    float4 mixed = mix(ga, gb, smoothstep(0.35f, 0.65f, progress));
    float4 plain = mix(ca, cb, progress);
    outTexture.write(mix(plain, mixed, amount * env), gid);
}
