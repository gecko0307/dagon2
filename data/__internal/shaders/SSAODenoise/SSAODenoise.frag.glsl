#version 460

// Edge-aware filter matching the 4x4 noise pattern of the GTAO pass.
// Input: R = visibility, G = linear depth.

layout(set = 2, binding = 0) uniform sampler2D occlusionBuffer;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    vec4 resolution;
    vec4 fparams;
} ubo;

layout(location = 0) in vec2 texCoords;

layout(location = 0) out vec4 outColor;

vec2 fetch(ivec2 p)
{
    return texelFetch(occlusionBuffer, clamp(p, ivec2(0), textureSize(occlusionBuffer, 0) - 1), 0).rg;
}

// The smaller of two one-sided differences, so the gradient doesn't cross edges
float slope(float prev, float center, float next)
{
    float a = center - prev;
    float b = next - center;
    return abs(a) < abs(b)? a : b;
}

void main()
{
    ivec2 p = ivec2(gl_FragCoord.xy);
    vec2 center = fetch(p);
    
    vec2 gradient = vec2(
        slope(fetch(p - ivec2(1, 0)).g, center.g, fetch(p + ivec2(1, 0)).g),
        slope(fetch(p - ivec2(0, 1)).g, center.g, fetch(p + ivec2(0, 1)).g));
    
    float sum = 0.0;
    float total = 0.0;
    
    // 5x5 with half-weight borders: a centered 4x4 box
    for (int x = -2; x <= 2; x++)
    for (int y = -2; y <= 2; y++)
    {
        vec2 s = fetch(p + ivec2(x, y));
        float expected = center.g + dot(gradient, vec2(x, y));
        float w = exp(-abs(s.g - expected) / (0.01 * center.g));
        w *= (abs(x) == 2? 0.5 : 1.0) * (abs(y) == 2? 0.5 : 1.0);
        sum += s.r * w;
        total += w;
    }
    
    float result = mix(center.r, sum / max(total, 1e-4), ubo.fparams[0]);
    outColor = vec4(result, center.g, 0.0, 1.0);
}
