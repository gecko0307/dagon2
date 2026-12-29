#version 460

layout(set = 2, binding = 0) uniform sampler2D colorBuffer;
layout(set = 2, binding = 1) uniform sampler2D blurredBuffer;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    vec4 params; // intensity, 0, 0, 0
} ubo;

layout(location = 0) in vec2 texCoords;

layout(location = 0) out vec4 outColor;

void main()
{
    vec3 color = texture(colorBuffer, texCoords).rgb;
    vec3 blurred = texture(blurredBuffer, texCoords).rgb;

    outColor = vec4(color + blurred * ubo.params.x, 1.0);
}
