#version 460

layout(set = 2, binding = 0) uniform sampler2D colorBuffer;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    vec4 params; // viewSize.xy, direction.xy
} ubo;

layout(location = 0) in vec2 texCoords;

layout(location = 0) out vec4 outColor;

/*
 * Gaussian blur implementation is based on code by Matt DesLauriers:
 * https://github.com/Jam3/glsl-fast-gaussian-blur
 */
void main()
{
    vec2 invViewSize = 1.0 / ubo.params.xy;
    vec2 direction = ubo.params.zw;

    vec2 off1 = vec2(1.3846153846) * direction * invViewSize;
    vec2 off2 = vec2(3.2307692308) * direction * invViewSize;

    vec3 color = texture(colorBuffer, texCoords).rgb * 0.2270270270;
    color += texture(colorBuffer, texCoords + off1).rgb * 0.3162162162;
    color += texture(colorBuffer, texCoords - off1).rgb * 0.3162162162;
    color += texture(colorBuffer, texCoords + off2).rgb * 0.0702702703;
    color += texture(colorBuffer, texCoords - off2).rgb * 0.0702702703;

    outColor = vec4(max(color, vec3(0.0)), 1.0);
}
