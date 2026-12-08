// Muse Glitch — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museGlitch(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float shiftPx = params.p2;  // 错位像素 0..40
    float speed = params.p3;    // 速度 0..3
    float scan = params.p4;     // 扫描线 0..1
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    // 每 8 像素一行：按时间换种子，强度越高、错位的行越多。
    float band = floor(uv.y * float(h) / 8.0f);
    float rnd = museHash1(band + floor(time * 24.0f * speed) * 17.0f);
    float active = step(1.0f - amount, rnd);
    float dx = active * (rnd - 0.5f) * 2.0f * shiftPx / float(w);
    uint xR = uint(clamp(uv.x + dx, 0.0f, 1.0f) * float(w - 1));
    uint xB = uint(clamp(uv.x - dx, 0.0f, 1.0f) * float(w - 1));
    float4 c = inTexture.read(gid);
    float r = inTexture.read(uint2(xR, gid.y)).r;
    float b = inTexture.read(uint2(xB, gid.y)).b;
    float4 glitched = float4(r, c.g, b, c.a);
    float scanline = 0.5f + 0.5f * sin(uv.y * float(h) * 3.14159f);
    glitched.rgb *= 1.0f - scan * 0.25f * scanline;
    float n = museHash(uv * float2(float(w), float(h)) + fract(time) * 100.0f) - 0.5f;
    glitched.rgb += n * 0.08f * amount;
    outTexture.write(mix(c, glitched, amount), gid);
}
