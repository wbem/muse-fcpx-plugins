// Muse Infinite Zoom — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museInfiniteZoom(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;   // 强度 0..1
    float speed = params.p2;    // 缩放速度 0..3
    float depth = params.p3;    // 缩放深度 0..1
    float rotate = params.p4;   // 旋转 0..1
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float2 center = float2(0.5f, 0.5f);
    // 循环缩放：每圈从 1 倍推到 1 + 深度倍，再跳回，形成无限推近感。
    float loop = fract(time * 0.25f * speed);
    float scale = 1.0f + loop * (0.4f + depth * 1.6f);
    float ang = loop * rotate * 0.6f;
    float c = cos(ang);
    float s = sin(ang);
    float2 d = uv - center;
    float2 rd = float2(d.x * c - d.y * s, d.x * s + d.y * c);
    float2 suv = clamp(center + rd / scale, float2(0.0f), float2(1.0f));
    float4 zoomed = inTexture.read(uint2(suv * float2(float(w - 1), float(h - 1))));
    float4 orig = inTexture.read(gid);
    outTexture.write(mix(orig, zoomed, amount), gid);
}
