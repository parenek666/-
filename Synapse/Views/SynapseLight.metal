#include <metal_stdlib>
using namespace metal;

// Premultiplied color. This runs on the artwork only, during the entrance.
[[ stitchable ]] half4 synapseLight(float2 pos, half4 color, float4 bounds, float phase) {
    float2 uv = (pos - bounds.xy) / max(bounds.zw, float2(1.0));
    float sweep = mix(-0.45f, 1.50f, phase);
    float center = uv.x + 0.26f * (uv.y - 0.5f) - sweep;
    float band = 0.14f * exp(-center * center * 32.0f) + 0.29f * exp(-center * center * 280.0f);
    half energy = half(band * smoothstep(0.0f, 0.17f, phase) * (1.0f - smoothstep(0.83f, 1.0f, phase)));
    return half4(mix(color.rgb, half3(0.84h, 0.95h, 1.0h) * color.a, energy), color.a);
}
