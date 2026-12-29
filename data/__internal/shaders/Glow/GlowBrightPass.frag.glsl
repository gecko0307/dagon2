#version 460

layout(set = 2, binding = 0) uniform sampler2D colorBuffer;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    vec4 params; // luminanceThreshold, softKnee, maxEnergy, 0
} ubo;

layout(location = 0) in vec2 texCoords;

layout(location = 0) out vec4 outColor;

void main()
{
    float luminanceThreshold = ubo.params.x;
    float softKnee = ubo.params.y;
    float maxEnergy = ubo.params.z;

    vec3 color = texture(colorBuffer, texCoords).rgb;
    color = min(color, vec3(maxEnergy));
    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));

    // Soft knee formula
    float knee = softKnee + 1e-5;
    float soft = lum - luminanceThreshold + knee;
    soft = clamp(soft, 0.0, 2.0 * knee);
    soft = (soft * soft) / (4.0 * knee);

    float weight = max(lum - luminanceThreshold, soft) / max(lum, 1e-4);
    outColor = vec4(max(color * weight, vec3(0.0)), 1.0);
}
