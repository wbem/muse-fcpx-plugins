// Muse Vintage Transition — Metal 着色器（FxPlug 4，Metal 计算核函数）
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

kernel void museVintageTransition(texture2d<float, access::read> inA [[texture(0)]],
                         texture2d<float, access::read> inB [[texture(1)]],
                         texture2d<float, access::write> outTexture [[texture(2)]],
                         constant MuseParams &params [[buffer(0)]],
                         uint2 gid [[thread_position_in_grid]]) {
    uint w = outTexture.get_width();
    uint h = outTexture.get_height();
    if (gid.x >= w || gid.y >= h) { return; }
    float progress = params.progress;  // 进度 0..1（A -> B）
    float amount = params.p2;          // 强度 0..1
    float grain = params.p3;           // 颗粒 0..1
    float fade = params.p4;            // 褪色 0..1
    float time = params.time;
    float2 uv = float2(float(gid.x) / float(w), float(gid.y) / float(h));
    float4 ca = inA.read(gid);
    float4 cb = inB.read(gid);
    // 两段素材先做同样的复古调色：褪色 + sepia。
    float3 gradeA = ca.rgb * (1.0f - 0.25f * fade) + 0.12f * fade;
    float3 gradeB = cb.rgb * (1.0f - 0.25f * fade) + 0.12f * fade;
    gradeA = mix(gradeA, float3(dot(gradeA, float3(0.393f, 0.769f, 0.189f)),
                                 dot(gradeA, float3(0.349f, 0.686f, 0.168f)),
                                 dot(gradeA, float3(0.272f, 0.534f, 0.131f))), 0.6f);
    gradeB = mix(gradeB, float3(dot(gradeB, float3(0.393f, 0.769f, 0.189f)),
                                 dot(gradeB, float3(0.349f, 0.686f, 0.168f)),
                                 dot(gradeB, float3(0.272f, 0.534f, 0.131f))), 0.6f);
    float4 graded = mix(float4(gradeA, ca.a), float4(gradeB, cb.a),
                        smoothstep(0.35f, 0.65f, progress));
    float4 plain = mix(ca, cb, progress);
    float4 mixed = mix(plain, graded, amount);
    // 颗粒。
    float n = museHash(uv * float2(float(w), float(h)) + fract(time * 7.0f) * 91.0f) - 0.5f;
    mixed.rgb += n * grain * 0.12f;
    outTexture.write(mixed, gid);
}
