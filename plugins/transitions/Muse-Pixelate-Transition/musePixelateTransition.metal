// Muse Pixelate Transition — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void musePixelateTransition(texture2d<float, access::read> inA [[texture(0)]],
                         texture2d<float, access::read> inB [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float progress = params.progress;  // 进度 0..1（A -> B）
    float amount = params.p2;          // 强度 0..1
    float pixel = params.p3;           // 像素大小 2..64
    float block = params.p4;           // 方块大小 0..1（翻块阈值 spread）
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float2 res = float2(float(w), float(h));
    float2 grid = res / pixel;
    float2 blockId = floor(uv * grid);
    float rnd = museHash(blockId);
    float2 cell = (blockId + 0.5f) / grid;
    uint2 pos = uint2(clamp(cell, float2(0.0f), float2(1.0f)) * float2(float(w - 1), float(h - 1)));
    float4 pa = inA.read(pos);
    float4 pb = inB.read(pos);
    // 方块按随机阈值依次翻到 B：进度 0 时全 A，进度 1 时全 B。
    float t = clamp(progress + (rnd - 0.5f) * block, 0.0f, 1.0f);
    float4 mosaic = mix(pa, pb, step(0.5f, t));
    float4 plain = mix(inA.read(gid), inB.read(gid), progress);
    outTexture.write(mix(plain, mosaic, amount), gid);
}
