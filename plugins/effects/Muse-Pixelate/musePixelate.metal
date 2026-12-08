// Muse Pixelate — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void musePixelate(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float pixel = params.p2;    // 像素大小 2..64
    float jitter = params.p3;   // 方块错位 0..1
    float speed = params.p4;    // 速度 0..3
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float2 res = float2(float(w), float(h));
    float2 grid = res / pixel;
    float2 block = floor(uv * grid);
    // 部分方块按时间随机错位一格。
    float rnd = museHash(block + floor(time * 8.0f * speed));
    float2 shift = float2(0.0f);
    if (rnd < jitter * 0.5f) { shift = float2(1.0f, 0.0f); }
    if (rnd > 1.0f - jitter * 0.25f) { shift = float2(0.0f, 1.0f); }
    float2 cell = (block + shift + 0.5f) / grid;
    float4 pix = inTexture.read(uint2(clamp(cell, float2(0.0f), float2(1.0f)) * float2(float(w - 1), float(h - 1))));
    float4 c = inTexture.read(gid);
    outTexture.write(mix(c, pix, amount), gid);
}
