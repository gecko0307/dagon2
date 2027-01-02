#version 460

/*
 * Ground-Truth Ambient Occlusion (GTAO), after Jimenez et al.,
 * "Practical Realtime Strategies for Accurate Indirect Occlusion", 2016.
 *
 * Output: R = visibility, G = linear depth (used by the denoiser
 * and by disocclusion rejection in the next frame).
 */

#define PI 3.14159265359
#define HALF_PI 1.57079632679

layout(set = 2, binding = 0) uniform sampler2D depthBuffer;
layout(set = 2, binding = 1) uniform sampler2D normalBuffer;
layout(set = 2, binding = 2) uniform sampler2D prevOcclusionBuffer;
layout(set = 2, binding = 3) uniform sampler2D velocityBuffer;

#define FPARAM_RADIUS 1
#define FPARAM_POWER 2
#define IPARAM_NUM_SAMPLES 0
#define IPARAM_TEMPORAL_ACCUMULATION 1
#define IPARAM_FRAME 2

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    mat4 viewMatrix;
    mat4 invViewMatrix;
    mat4 invProjectionMatrix;
    mat4 prevViewMatrix;
    vec4 resolution;
    vec4 fparams;
    uvec4 iparams;
} ubo;

layout(location = 0) in vec2 texCoords;

layout(location = 0) out vec4 outColor;

// Full-resolution texel to eye space. uv must be the center of that texel
vec3 eyePosition(vec2 uv, float depth)
{
    vec3 ndc = vec3(uv.x, 1.0 - uv.y, depth) * 2.0 - 1.0;
    vec4 res = ubo.invProjectionMatrix * vec4(ndc, 1.0);
    return res.xyz / res.w;
}

// Cosine of the angle between the view vector and the direction to the sample,
// faded towards the unoccluded value as the sample leaves the radius
float horizonCos(vec2 pixel, vec2 fullSize, vec3 P, vec3 V, float radius, float lowCos, float current)
{
    float result = current;
    
    if (all(greaterThanEqual(pixel, vec2(0.0))) && all(lessThan(pixel, fullSize)))
    {
        ivec2 texel = ivec2(pixel);
        float depth = texelFetch(depthBuffer, texel, 0).x;
        if (depth != 1.0)
        {
            vec3 delta = eyePosition((vec2(texel) + 0.5) / fullSize, depth) - P;
            float dist = length(delta);
            if (dist >= 1e-5)
            {
                float weight = 1.0 - smoothstep(0.5 * radius, radius, dist);
                result = max(current, mix(lowCos, dot(delta / dist, V), weight));
            }
        }
    }
    
    return result;
}

float gtao(vec2 center, vec2 fullSize, vec3 P, vec3 N, float pixelRadius, float radius)
{
    vec3 V = normalize(-P);
    
    uint samples = ubo.iparams[IPARAM_NUM_SAMPLES];
    uint slices = samples >= 24u? 3 : 2;
    uint steps = max(2, int(samples) / (2 * slices));
    
    // 4x4 spatial pattern (cancelled by the denoiser) plus a temporal sequence
    ivec2 p = ivec2(gl_FragCoord.xy);
    float noiseSlice = float((((p.x + p.y) & 3) << 2) + (p.x & 3)) / 16.0;
    float noiseStep = float((p.y - p.x) & 3) / 4.0;
    if (ubo.iparams[IPARAM_TEMPORAL_ACCUMULATION] != 0u)
    {
        const float rotations[6] = float[](60.0, 300.0, 180.0, 240.0, 120.0, 0.0);
        const float offsets[4] = float[](0.0, 0.5, 0.25, 0.75);
        uint frame = ubo.iparams[IPARAM_FRAME];
        noiseSlice = fract(noiseSlice + rotations[frame % 6u] / 360.0);
        noiseStep = fract(noiseStep + offsets[(frame / 6u) % 4u]);
    }
    
    float visibility = 0.0;
    
    for (uint s = 0; s < slices; s++)
    {
        float phi = (float(s) + noiseSlice) * PI / float(slices);
        vec3 dir = vec3(cos(phi), sin(phi), 0.0);
        vec2 pixelDir = vec2(dir.x, -dir.y);
        
        // Project the normal onto the slice plane
        vec3 orthoDir = dir - V * dot(dir, V);
        vec3 axis = normalize(cross(dir, V));
        vec3 projN = N - axis * dot(N, axis);
        float projNLength = length(projN);
        float cosN = clamp(dot(projN, V) / max(projNLength, 1e-5), -1.0, 1.0);
        float n = sign(dot(orthoDir, projN)) * acos(cosN);
        
        // Horizons start at the tangent plane
        float lowCos1 = cos(n + HALF_PI);
        float lowCos2 = cos(n - HALF_PI);
        float cos1 = lowCos1;
        float cos2 = lowCos2;
        
        for (uint i = 0; i < steps; i++)
        {
            float t = (float(i) + fract(noiseStep + float(s) * 0.618034)) / float(steps);
            // Denser near the center; never sample the center texel itself
            vec2 offset = pixelDir * (t * t * pixelRadius + 1.3);
            cos1 = horizonCos(center + offset, fullSize, P, V, radius, lowCos1, cos1);
            cos2 = horizonCos(center - offset, fullSize, P, V, radius, lowCos2, cos2);
        }
        
        float h1 = acos(clamp(cos1, -1.0, 1.0));
        float h2 = -acos(clamp(cos2, -1.0, 1.0));
        
        // Analytic integral of the cosine-weighted visible arc
        float arc1 = -cos(2.0 * h1 - n) + cosN + 2.0 * h1 * sin(n);
        float arc2 = -cos(2.0 * h2 - n) + cosN + 2.0 * h2 * sin(n);
        visibility += projNLength * 0.25 * (arc1 + arc2);
    }
    
    return clamp(visibility / float(slices), 0.0, 1.0);
}

// Bilinear history lookup which drops texels belonging to other surfaces
vec2 history(vec2 uv, float expectedDepth)
{
    ivec2 size = textureSize(prevOcclusionBuffer, 0);
    vec2 pos = uv * vec2(size) - 0.5;
    ivec2 base = ivec2(floor(pos));
    vec2 f = pos - vec2(base);
    
    float sum = 0.0;
    float total = 0.0;
    for (uint y = 0; y <= 1; y++)
    for (uint x = 0; x <= 1; x++)
    {
        ivec2 texel = clamp(base + ivec2(x, y), ivec2(0), size - 1);
        vec2 h = texelFetch(prevOcclusionBuffer, texel, 0).rg;
        float w = (x == 0? 1.0 - f.x : f.x) * (y == 0? 1.0 - f.y : f.y);
        if (abs(h.g - expectedDepth) < 0.05 * expectedDepth)
        {
            sum += h.r * w;
            total += w;
        }
    }
    
    return total > 0.01? vec2(sum / total, 1.0) : vec2(0.0);
}

void main()
{
    vec2 fullSize = vec2(textureSize(depthBuffer, 0));
    ivec2 texel = ivec2(texCoords * fullSize);
    float depth = texelFetch(depthBuffer, texel, 0).x;
    
    if (depth == 1.0)
    {
        outColor = vec4(1.0, 60000.0, 0.0, 0.0);
        return;
    }
    
    vec2 center = vec2(texel) + 0.5;
    vec3 P = eyePosition(center / fullSize, depth);
    float linearDepth = -P.z;
    
    vec3 wN = normalize(texture(normalBuffer, center / fullSize).rgb * 2.0 - 1.0);
    vec3 N = normalize(mat3(ubo.viewMatrix) * wN);
    
    // radius is in world units
    float radius = ubo.fparams[FPARAM_RADIUS];
    float pixelRadius = 0.5 * radius * fullSize.y / (linearDepth * ubo.invProjectionMatrix[1][1]);
    pixelRadius = min(pixelRadius, 0.25 * fullSize.y);
    
    float occlusion = 1.0;
    if (pixelRadius > 1.5)
        occlusion = gtao(center, fullSize, P * 0.9999, N, pixelRadius, radius);
    
    occlusion = pow(occlusion, ubo.fparams[FPARAM_POWER]);
    occlusion = mix(occlusion, 1.0, clamp(linearDepth / 100.0, 0.0, 1.0));
    
    if (ubo.iparams[IPARAM_TEMPORAL_ACCUMULATION] != 0u)
    {
        vec2 prevUV = texCoords - texture(velocityBuffer, center / fullSize).xy;
        if (all(greaterThanEqual(prevUV, vec2(0.0))) && all(lessThanEqual(prevUV, vec2(1.0))))
        {
            vec4 world = ubo.invViewMatrix * vec4(P, 1.0);
            float expectedDepth = -(ubo.prevViewMatrix * world).z;
            vec2 h = history(prevUV, expectedDepth);
            if (h.y > 0.0)
                occlusion = mix(h.x, occlusion, 0.1);
        }
    }
    
    outColor = vec4(occlusion, linearDepth, 0.0, 0.0);
}
