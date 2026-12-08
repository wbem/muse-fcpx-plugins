// Muse Light Leak Transition — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museLightLeakTransition(texture2d<float, access::read> inA [[texture(0)]],
                         texture2d<float, access::read> inB [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float progress = params.progress;  // 进度 0..1（A -> B）
    float amount = params.p2;          // 强度 0..1
    float leak = params.p3;            // 漏光 0..1
    float burn = params.p4;            // 烧蚀 0..1
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float4 ca = inA.read(gid);
    float4 cb = inB.read(gid);
    // 漏光带从左扫到右，扫过处 A 被漏光吞没、露出 B。
    float band = progress;
    float dist = abs(uv.x - band);
    float leakAmt = (1.0f - smoothstep(0.0f, 0.35f, dist)) * leak;
    float4 mixed = mix(ca, cb, smoothstep(band - 0.15f, band + 0.15f, uv.x));
    float3 leakColor = float3(1.0f, 0.6f, 0.3f);
    mixed.rgb = mix(mixed.rgb, leakColor, leakAmt * 0.7f);
    mixed.rgb += leakColor * leakAmt * 0.2f;
    // 烧蚀：扫过后的边缘略发焦。
    float burnAmt = (1.0f - smoothstep(0.0f, 0.5f, dist)) * burn;
    mixed.rgb *= 1.0f - burnAmt * 0.2f;
    float4 plain = mix(ca, cb, progress);
    outTexture.write(mix(plain, mixed, amount), gid);
}
