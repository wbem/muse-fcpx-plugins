// Muse Vintage — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museVintage(texture2d<float, access::read> inTexture [[texture(0)]],
                         texture2d<float, access::write> outTexture [[texture(1)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float amount = params.p1;    // 强度 0..1
    float fade = params.p2;      // 褪色 0..1
    float grain = params.p3;     // 颗粒 0..1
    float vignette = params.p4;  // 暗角 0..1
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float4 c = inTexture.read(gid);
    // 褪色：黑场抬起、白场压下。
    float3 faded = c.rgb * (1.0f - 0.25f * fade) + 0.12f * fade;
    // 复古暖调（sepia 矩阵），与原色按 0.6 混合。
    float3 sepia = float3(dot(faded, float3(0.393f, 0.769f, 0.189f)),
                          dot(faded, float3(0.349f, 0.686f, 0.168f)),
                          dot(faded, float3(0.272f, 0.534f, 0.131f)));
    float3 graded = mix(faded, sepia, 0.6f);
    // 颗粒：随时间变化的哈希噪点。
    float n = museHash(uv * float2(float(w), float(h)) + fract(time * 7.0f) * 91.0f) - 0.5f;
    graded += n * grain * 0.12f;
    // 暗角。
    float2 d = uv - 0.5f;
    float vig = 1.0f - vignette * 0.55f * dot(d, d) * 2.0f;
    graded *= clamp(vig, 0.0f, 1.0f);
    outTexture.write(mix(c, float4(graded, c.a), amount), gid);
}
