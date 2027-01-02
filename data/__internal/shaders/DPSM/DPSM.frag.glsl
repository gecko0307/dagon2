#version 460

layout(location = 0) in vec2 texCoords;
layout(location = 1) in vec3 lightSpacePos;

layout(set = 2, binding = 0) uniform sampler2D baseColorTexture;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    vec4 baseColor;
    vec4 materialOptions;
    vec4 lightParams; // volumeRadius, direction, paraboloid scale
    vec4 tile; // x, y, size
    uvec4 flags;
} ubo;

// Indices in ubo.materialOptions
#define OPT_ALPHA 0
#define OPT_ALPHA_CLIP_THRESHOLD 1
#define OPT_MOTION_BLUR_MASK 2
#define OPT_SKYBOX_MIP_LEVEL 3

// Indices in ubo.flags
#define FLAGS_TEXTURE 0
#define FLAGS_OUTPUT 1
#define FLAGS_ENTITY 2
#define FLAGS_MISC 3

// Bit masks for FLAGS_TEXTURE flag
#define TEXFLAG_HAS_BASECOLOR_TEXTURE 1 << 0
#define TEXFLAG_HAS_NORMAL_TEXTURE 1 << 1
#define TEXFLAG_HAS_HEIGHT_TEXTURE 1 << 2
#define TEXFLAG_HAS_ROUGHNESSMETALLIC_TEXTURE 1 << 3
#define TEXFLAG_HAS_EMISSION_TEXTURE 1 << 4
#define TEXFLAG_HAS_SKYBOX_TEXTURE 1 << 5
#define TEXFLAG_HAS_AMBIENT_TEXTURE 1 << 6

/*
 * Exact distance from the light to the surface seen through this texel.
 *
 * The paraboloid projection is not linear, so interpolating depth over a
 * large triangle gives wrong values. But the interpolated position always
 * stays in the plane of the triangle, so we can get the plane from its
 * derivatives and intersect it with the ray that belongs to the texel.
 */
float surfaceDistance(vec3 normal)
{
    vec2 p = (gl_FragCoord.xy - ubo.tile.xy) / ubo.tile.z * 2.0 - 1.0;
    p.y = -p.y;
    p /= ubo.lightParams.z;
    
    float r2 = dot(p, p);
    vec2 xz = 2.0 * p / (1.0 + r2);
    float h = (1.0 - r2) / (1.0 + r2);
    vec3 ray = vec3(xz.x, h * ubo.lightParams.y, xz.y);
    
    float denom = dot(normal, ray);
    float result = length(lightSpacePos);
    if (abs(denom) > 0.000001)
        result = dot(normal, lightSpacePos) / denom;

    return result;
}

void main()
{
    // Derivatives have to be taken before any discard
    vec3 normal = cross(dFdx(lightSpacePos), dFdy(lightSpacePos));
    float normalLength = length(normal);
    if (normalLength > 0.0)
        normal /= normalLength;
    
    // Reject geometry from the other hemisphere
    if (lightSpacePos.y * ubo.lightParams.y < -0.1 * length(lightSpacePos))
        discard;
    
    vec4 baseColor = ubo.baseColor;
    if ((ubo.flags[FLAGS_TEXTURE] & TEXFLAG_HAS_BASECOLOR_TEXTURE) != 0)
        baseColor *= texture(baseColorTexture, texCoords);
    
    float alpha = baseColor.a * ubo.materialOptions[OPT_ALPHA];
    if (alpha < ubo.materialOptions[OPT_ALPHA_CLIP_THRESHOLD])
        discard;
    
    float dist = surfaceDistance(normal);
    if (dist <= 0.0)
        discard;
    
    gl_FragDepth = clamp(dist / ubo.lightParams.x, 0.0, 1.0);
}
