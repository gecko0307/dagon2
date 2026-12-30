#version 460

#define TONEMAPPER_NONE 0
#define TONEMAPPER_AGX_BASE 1
#define TONEMAPPER_AGX_CUSTOM 2

layout(set = 2, binding = 0) uniform sampler2D colorBuffer;
layout(set = 2, binding = 1) uniform sampler3D colorLookupTable;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    mat4 colorMatrix;
    vec4 hdrClampingParams;
    vec4 agxOffset;
    vec4 agxSlope;
    vec4 agxPowerSat;
    vec4 vignetteParams; // vec2 size, roundness, feathering
    vec4 fparams1; // vignetteStrength, 0, 0, 0
    uvec4 flags; // [0] - tonemapper function; [1] - color grading mode; [2] - linear output; [3] - vignette
} ubo;

layout(location = 0) in vec2 texCoords;

layout(location = 0) out vec4 outColor;

// Matrices for Rec. 2020 <> Rec. 709 color space conversion.
// Matrix provided in row-major order so it has been transposed.
// https://www.itu.int/pub/R-REP-BT.2407-2017
const mat3 LINEAR_REC2020_TO_LINEAR_SRGB = mat3(
    vec3(1.6605, -0.1246, -0.0182),
    vec3(-0.5876, 1.1329, -0.1006),
    vec3(-0.0728, -0.0083, 1.1187)
);

const mat3 LINEAR_SRGB_TO_LINEAR_REC2020 = mat3(
    vec3(0.6274, 0.0691, 0.0164),
    vec3(0.3293, 0.9195, 0.0880),
    vec3(0.0433, 0.0113, 0.8956)
);

// AgX Tone Mapping implementation based on Filament, which in turn is based
// on Blender's implementation using Rec. 2020 primaries
// https://github.com/google/filament/pull/7236
// Inputs and outputs are encoded as Linear-sRGB.

#define AGX_LOOK_BASE 0
#define AGX_LOOK_CUSTOM 1

// https://iolite-engine.com/blog_posts/minimal_agx_implementation
// Mean error^2: 3.6705141e-06
vec3 agxDefaultContrastApprox(vec3 x)
{
    vec3 x2 = x * x;
    vec3 x4 = x2 * x2;
    return + 15.5 * x4 * x2
        - 40.14 * x4 * x
        + 31.96 * x4
        - 6.868 * x2 * x
        + 0.4298 * x2
        + 0.1191 * x
        - 0.00232;
}

vec3 agxLook(vec3 color, int look)
{
    if (look == AGX_LOOK_BASE)
        return color;

    // Rec. 2020 luminance coefficients
    const vec3 lw = vec3(0.2626983, 0.6780088, 0.0592929);

    float luma = dot(color, lw);

    vec3 offset = ubo.agxOffset.xyz;
    vec3 slope = ubo.agxSlope.xyz;
    vec3 power = ubo.agxPowerSat.xyz;
    float sat = ubo.agxPowerSat.w;
    
    // ASC CDL
    color = pow(color * slope + offset, power);

    return luma + sat * (color - luma);
}

vec3 tonemapAgX(vec3 color, int look)
{
    // AgX constants
    const mat3 AgXInsetMatrix = mat3(
        vec3(0.856627153315983, 0.137318972929847, 0.11189821299995),
        vec3(0.0951212405381588, 0.761241990602591, 0.0767994186031903),
        vec3(0.0482516061458583, 0.101439036467562, 0.811302368396859)
    );

    // explicit AgXOutsetMatrix generated from Filaments AgXOutsetMatrixInv
    const mat3 AgXOutsetMatrix = mat3(
        vec3(1.1271005818144368, -0.1413297634984383, -0.14132976349843826),
        vec3(-0.11060664309660323, 1.157823702216272, -0.11060664309660294),
        vec3(-0.016493938717834573, -0.016493938717834257, 1.2519364065950405)
    );

    // LOG2_MIN = -10.0
    // LOG2_MAX =  +6.5
    // MIDDLE_GRAY = 0.18
    const float AgxMinEv = -12.47393; // log2(pow(2, LOG2_MIN) * MIDDLE_GRAY)
    const float AgxMaxEv = 4.026069;  // log2(pow(2, LOG2_MAX) * MIDDLE_GRAY)

    color = LINEAR_SRGB_TO_LINEAR_REC2020 * color;
    color = AgXInsetMatrix * color;

    // Log2 encoding
    color = max(color, 1e-10); // avoid 0 or negative numbers for log2
    color = log2(color);
    color = (color - AgxMinEv) / (AgxMaxEv - AgxMinEv);
    color = clamp(color, 0.0, 1.0);
    
    // Apply sigmoid
    color = agxDefaultContrastApprox(color);
    
    // Apply AgX look
    color = agxLook(color, look);
    
    // Inverse input transform (outset)
    color = AgXOutsetMatrix * color;
    
    // Linearize
    color = pow(max(vec3(0.0), color), vec3(2.2));

    // Back to sRGB
    color = LINEAR_REC2020_TO_LINEAR_SRGB * color;

    // Gamut mapping. Simple clamp for now
    color = clamp(color, 0.0, 1.0);

    return color;
}

// Based on distance functions found at:
// http://iquilezles.org/www/articles/distfunctions/distfunctions.htm
float sdSquare(vec2 point, float width)
{
    vec2 d = abs(point) - width;
    return min(max(d.x,d.y), 0.0) + length(max(d, 0.0));
}

// Function by Tyler Lindberg
// https://github.com/TyLindberg/glsl-vignette
float vignette(vec2 uv, vec2 size, float roundness, float feathering)
{
    // Center UVs
    uv -= 0.5;

    // Shift UVs based on the larger of width or height
    float minWidth = min(size.x, size.y);
    uv.x = sign(uv.x) * clamp(abs(uv.x) - abs(minWidth - size.x), 0.0, 1.0);
    uv.y = sign(uv.y) * clamp(abs(uv.y) - abs(minWidth - size.y), 0.0, 1.0);

    // Signed distance calculation
    float boxSize = minWidth * (1.0 - roundness);
    float dist = sdSquare(uv, boxSize) - (minWidth * roundness);

    return 1.0 - smoothstep(0.0, feathering, dist);
}

vec3 ccLUT(vec3 color, bool linearOut)
{
    vec3 outputColor = texture(colorLookupTable, color).rgb;
    if (linearOut)
        return pow(outputColor, vec3(2.2));
    else
        return outputColor;
}

vec3 ccMatrix(vec3 color, mat4 colorMatrix, bool linearOut)
{
    vec3 outputColor = (colorMatrix * vec4(color, 1.0)).rgb;
    if (linearOut)
        return pow(outputColor, vec3(2.2));
    else
        return outputColor;
}

void main()
{
    vec3 inputColor = texture(colorBuffer, texCoords).rgb;
    
    if (ubo.flags[3] != 0)
    {
        inputColor = mix(
            inputColor, inputColor * vignette(
                texCoords,
                vec2(ubo.vignetteParams.x, ubo.vignetteParams.y),
                ubo.vignetteParams.z, ubo.vignetteParams.w),
            ubo.fparams1[0]);
    }
    
    vec3 outputColor;
    if (ubo.flags[0] == TONEMAPPER_NONE)
        outputColor = clamp(inputColor, ubo.hdrClampingParams.x, ubo.hdrClampingParams.y);
    else if (ubo.flags[0] == TONEMAPPER_AGX_BASE)
        outputColor = tonemapAgX(inputColor, AGX_LOOK_BASE);
    else if (ubo.flags[0] == TONEMAPPER_AGX_CUSTOM)
        outputColor = tonemapAgX(inputColor, AGX_LOOK_CUSTOM);
    
    const bool linearOutput = ubo.flags[2] != 0;
    const uint gradingMode = ubo.flags[1];
    
    // Color grading
    if (gradingMode == 3)
    {
        // Use linear input
        outputColor = ccLUT(outputColor, linearOutput);
    }
    else if (gradingMode == 2)
    {
        // Use gamma-corrected input
        outputColor = pow(outputColor, vec3(1.0 / 2.2));
        outputColor = ccLUT(outputColor, linearOutput);
    }
    else if (gradingMode == 1)
    {
        outputColor = ccMatrix(outputColor, ubo.colorMatrix, linearOutput);
    }
    else if (!linearOutput)
        outputColor = pow(outputColor, vec3(1.0 / 2.2));
    
    outColor = vec4(outputColor, 1.0);
}
