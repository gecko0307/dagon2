#version 460

layout(location = 0) in vec3 va_position;
layout(location = 1) in vec2 va_texcoords;
layout(location = 2) in vec3 va_normal;

layout(std140, set = 1, binding = 0) uniform UniformBuffer
{
    mat4 modelMatrix;
    vec4 lightPosition;
    vec4 lightParams; // volumeRadius, direction, paraboloid scale
} ubo;

layout(location = 0) out vec2 texCoords;
layout(location = 1) out vec3 lightSpacePos;

// The paraboloids look up (+Y) and down (-Y)
void main()
{
    texCoords = va_texcoords;
    
    vec4 worldPos = ubo.modelMatrix * vec4(va_position, 1.0);
    lightSpacePos = worldPos.xyz - ubo.lightPosition.xyz;
    
    float dist = length(lightSpacePos);
    float h = lightSpacePos.y * ubo.lightParams.y;
    
    // The clamp keeps vertices behind the paraboloid at a finite position
    vec2 xy = lightSpacePos.xz / max(dist + h, max(0.1 * dist, 0.000001));
    
    // Depth is computed in the fragment shader
    gl_Position = vec4(xy * ubo.lightParams.z, 0.5, 1.0);
}
