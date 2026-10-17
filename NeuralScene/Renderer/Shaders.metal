#include <metal_stdlib>
using namespace metal;

struct SceneVertexOut {
    float4 position [[position]];
    half4 color;
};

// Vertex buffer is interleaved; read it directly by vertex_id.
struct SceneVertex {
    float4 position;
    float4 color;
};

vertex SceneVertexOut vertex_scene(
    uint vertexID [[vertex_id]],
    const device SceneVertex *vertices [[buffer(0)]]) {
    SceneVertexOut out;
    SceneVertex v = vertices[vertexID];
    out.position = v.position;
    out.color = half4(v.color);
    return out;
}

fragment half4 fragment_scene(SceneVertexOut in [[stage_in]]) {
    return in.color;
}

struct DisplayVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex DisplayVertexOut vertex_display(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[3] = {
        float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0)
    };
    constexpr float2 uvs[3] = {
        float2(0.0, 1.0), float2(2.0, 1.0), float2(0.0, -1.0)
    };
    DisplayVertexOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = uvs[vertexID];
    return out;
}

fragment half4 fragment_display(
    DisplayVertexOut in [[stage_in]],
    texture2d<half, access::sample> processedTexture [[texture(0)]],
    sampler textureSampler [[sampler(0)]]) {
    return processedTexture.sample(textureSampler, in.uv);
}

kernel void color_process(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::write> outputTexture [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= outputTexture.get_width() || gid.y >= outputTexture.get_height()) {
        return;
    }
    half4 color = inputTexture.read(gid);
    half3 adjusted = (color.rgb - half3(0.5h)) * 1.15h + half3(0.5h);
    adjusted.b = saturate(adjusted.b + 0.04h);
    adjusted.r = saturate(adjusted.r - 0.02h);
    outputTexture.write(half4(adjusted, color.a), gid);
}

// GPU-side smoke test: compare one fixed pixel against the deterministic transform.
kernel void validate_color_process(
    texture2d<half, access::read> inputTexture [[texture(0)]],
    texture2d<half, access::read> outputTexture [[texture(1)]],
    device atomic_uint *result [[buffer(0)]],
    uint gid [[thread_position_in_grid]]) {
    if (gid != 0) { return; }
    uint2 samplePosition = uint2(inputTexture.get_width() / 2, inputTexture.get_height() / 2);
    half4 source = inputTexture.read(samplePosition);
    half4 actual = outputTexture.read(samplePosition);
    half3 expected = (source.rgb - half3(0.5h)) * 1.15h + half3(0.5h);
    expected.b = saturate(expected.b + 0.04h);
    expected.r = saturate(expected.r - 0.02h);
    bool rgbMatches = all(abs(actual.rgb - expected) < half3(0.015h));
    bool alphaMatches = abs(actual.a - source.a) < 0.015h;
    atomic_store_explicit(result, (rgbMatches && alphaMatches) ? 1u : 0u, memory_order_relaxed);
}
