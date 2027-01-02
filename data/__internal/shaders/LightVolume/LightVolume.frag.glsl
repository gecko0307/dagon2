#version 460

#define PI 3.14159265359
const float PI2 = PI * 2.0;
const float INVPI = 1.0 / PI;

// Converts normalized device coordinates to eye space position
vec3 unproject(mat4 invProjMatrix, vec3 ndc)
{
    vec4 clipPos = vec4(ndc * 2.0 - 1.0, 1.0);
    vec4 res = invProjMatrix * clipPos;
    return res.xyz / res.w;
}

vec3 toLinear(vec3 v)
{
    return pow(abs(v), vec3(2.2));
}

vec3 fresnel(float cosTheta, vec3 f0)
{
    return f0 + (1.0 - f0) * pow(clamp(1.0 - cosTheta, 0.0, 1.0), 5.0);
}

float distributionGGX(vec3 N, vec3 H, float roughness)
{
    float a = roughness * roughness;
    float a2 = a * a;
    float NdotH = max(dot(N, H), 0.0);
    float NdotH2 = NdotH * NdotH;
    float num = a2;
    float denom = max(NdotH2 * (a2 - 1.0) + 1.0, 0.00001);
    denom = PI * denom * denom;
    return num / denom;
}

float geometrySchlickGGX(float NdotV, float k)
{
    float num = NdotV;
    float denom = NdotV * (1.0 - k) + k;
    return num / denom;
}

float geometrySmith(vec3 N, vec3 V, vec3 L, float roughness)
{
    float r = (roughness + 1.0);
    float k = (r * r) / 8.0;
    float NdotV = max(dot(N, V), 0.0);
    float NdotL = max(dot(N, L), 0.0);
    float ggx2  = geometrySchlickGGX(NdotV, k);
    float ggx1  = geometrySchlickGGX(NdotL, k);
    return ggx1 * ggx2;
}

float schlickFresnel(float u)
{
    float m = clamp(1.0 - u, 0.0, 1.0);
    float m2 = m * m;
    return m2 * m2 * m;
}

layout(set = 2, binding = 0) uniform sampler2D colorBuffer;
layout(set = 2, binding = 1) uniform sampler2D normalBuffer;
layout(set = 2, binding = 2) uniform sampler2D roughnessMetallicBuffer;
layout(set = 2, binding = 3) uniform sampler2D depthBuffer;
layout(set = 2, binding = 4) uniform sampler2DArrayShadow dpsmShadowTextureArray;
layout(set = 2, binding = 5) uniform sampler2DShadow psmShadowTexture;
layout(set = 2, binding = 6) uniform sampler2D ltc_1;
layout(set = 2, binding = 7) uniform sampler2D ltc_2;

layout(std140, set = 3, binding = 0) uniform UniformBuffer
{
    mat4 viewMatrix;
    mat4 invViewMatrix;
    mat4 invModelMatrix;
    mat4 invProjectionMatrix;
    mat4 shadowMatrix;
    vec4 resolution;
    vec4 lightPosition;
    vec4 lightPosition2;
    vec4 lightPositionWorld;
    vec4 lightDirection;
    vec4 lightColor;
    vec4 lightParams; // volumeRadius, areaRadius, energy, paraboloid scale
    vec4 lightSpotParams; // spotCosCutoff, spotCosInnerCutoff, 0, 0
    vec4 shadowTile; // x, y, size, atlas size
    uvec4 iparams;
} ubo;

#define LIGHT_TYPE_AREA_SPHERE 1
#define LIGHT_TYPE_AREA_TUBE 2
#define LIGHT_TYPE_SUN 3
#define LIGHT_TYPE_SPOT 4

layout(location = 0) out vec4 outColor;

const float lightDiffuse = 1.0;
const float lightSpecular = 1.0;

// Linearly-transformed cosines

float Fpo(float d, float l)
{
    return l/(d*(d*d + l*l)) + atan(l/d)/(d*d);
}

float Fwt(float d, float l)
{
    return l*l/(d*(d*d + l*l));
}

float ltcLine(vec3 p1, vec3 p2, mat3 Minv, float radius)
{
    float result = 0.0;
    vec3 q1 = Minv * p1, q2 = Minv * p2;
    
    if (length(cross(p1, p2)) >= 1e-5 && (q1.z > 0.0 || q2.z > 0.0))
    {
        vec3 wt = normalize(q2 - q1);

        if (q1.z < 0.0) q1 = (q1*q2.z - q2*q1.z) / (q2.z - q1.z);
        if (q2.z < 0.0) q2 = (q2*q1.z - q1*q2.z) / (q1.z - q2.z);

        float l1 = dot(q1, wt), l2 = dot(q2, wt);
        vec3 po = q1 - l1*wt;
        float d = length(po);
        float I = (Fpo(d,l2) - Fpo(d,l1)) * po.z + (Fwt(d,l2) - Fwt(d,l1)) * wt.z;

        float w = 1.0 / length(inverse(transpose(Minv)) * normalize(cross(p1, p2)));
        result = radius * w * I / PI;
    }
    
    return result;
}

vec3 lightRadianceAreaSphere(
    in vec3 pos, 
    in vec3 N, 
    in vec3 E, 
    in vec3 baseColor,
    in float f0_scalar,
    in float roughness, 
    in float metallic, 
    in float subsurface,
    in float occlusion)
{
    vec3 R = reflect(E, N);
    
    vec3 f0 = mix(vec3(f0_scalar), baseColor, metallic);

    vec3 positionToLightSource = ubo.lightPosition.xyz - pos;
    float distanceToLight = length(positionToLightSource);
    float attenuation = pow(clamp(1.0 - (distanceToLight / max(ubo.lightParams.x, 0.001)), 0.0, 1.0), 4.0) * ubo.lightParams.z;

    vec3 Lpt = normalize(positionToLightSource);

    vec3 centerToRay = dot(positionToLightSource, R) * R - positionToLightSource;
    vec3 closestPoint = positionToLightSource + centerToRay * clamp(ubo.lightParams.y / max(length(centerToRay), 0.001), 0.0, 1.0);
    vec3 L = normalize(closestPoint);  

    float NL = max(dot(N, Lpt), 0.0);
    float NE = max(dot(N, E), 0.0);
    vec3 H = normalize(E + L);
    float LH = max(dot(L, H), 0.0);

    float NDF = distributionGGX(N, H, roughness);
    float G = geometrySmith(N, E, L, roughness);
    vec3 F = fresnel(max(dot(H, E), 0.0), f0);
    
    vec3 kD = vec3(1.0) - F;
    
    // Based on Hanrahan-Krueger BRDF approximation of isotropic BSSRDF
    // 1.25 scale is used to (roughly) preserve base color
    // fss90 used to "flatten" retroreflection based on roughness
    float FL = schlickFresnel(NL);
    float FV = schlickFresnel(NE);
    float fss90 = LH * LH * max(roughness, 0.00001);
    float fss = mix(1.0, fss90, FL) * mix(1.0, fss90, FV);
    float ss = 1.25 * (fss * (1.0 / max(NL + NE, 0.1) - 0.5) + 0.5);
    
    vec3 diffuse = baseColor * mix(kD * NL * occlusion, vec3(ss), subsurface) * (1.0 - metallic);

    vec3 numerator = NDF * G * F;
    float denominator = 4.0 * max(dot(N, E), 0.0) * NL;
    vec3 specular = numerator / max(denominator, 0.00001);
    
    vec3 lightColorLinear = toLinear(ubo.lightColor.rgb);
    
    vec3 incomingLight = lightColorLinear * attenuation;
    vec3 radiance = (diffuse * lightDiffuse + specular * lightSpecular * NL) * incomingLight;

    return radiance;
}

vec3 lightRadianceAreaTube(
    in vec3 pos, in vec3 N, in vec3 E, in vec3 baseColor,
    in float f0_scalar, in float roughness, in float metallic,
    in float subsurface, in float occlusion)
{
    vec3 f0 = mix(vec3(f0_scalar), baseColor, metallic);
    vec3 L0 = ubo.lightPosition.xyz - pos;
    vec3 L1 = ubo.lightPosition2.xyz - pos;
    vec3 Ld = L1 - L0;

    // Range window, measured from the nearest point on the tube
    float s = clamp(-dot(L0, Ld) / max(dot(Ld, Ld), 1e-5), 0.0, 1.0);
    float x = length(L0 + s * Ld) / max(ubo.lightParams.x, 0.001);
    float window = clamp(1.0 - x*x*x*x, 0.0, 1.0);
    float attenuation = window * window * ubo.lightParams.z;

    // Diffuse irradiance
    float a = length(L0), b = length(L1);
    float NLavg = clamp(0.5 * (dot(N, L0) / a + dot(N, L1) / b), 0.0, 1.0);
    float irr = 2.0 * NLavg / (a * b + dot(L0, L1) + 2.0);

    // LTC specular
    vec3 T1 = normalize(E - N * dot(N, E));
    vec3 T2 = cross(N, T1);
    mat3 toLocal = transpose(mat3(T1, T2, N));

    float NE = max(dot(N, E), 0.0);
    vec2 uv = vec2(roughness, sqrt(1.0 - min(NE, 1.0))) * (63.0 / 64.0) + 0.5 / 64.0;
    vec4 m = texture(ltc_1, uv);
    vec4 amp = texture(ltc_2, uv);
    mat3 Minv = mat3(vec3(m.x, 0, m.y), vec3(0, 1, 0), vec3(m.z, 0, m.w));

    float radius = max(ubo.lightParams.y, 0.001);
    float len = max(length(Ld), 0.001);
    vec3 specular = ltcLine(toLocal * L0, toLocal * L1, Minv, radius) / (2.0 * radius * len)
                  * (f0*amp.x + (1.0 - f0)*amp.y);

    // Diffuse and subsurface
    vec3 L = normalize(0.5 * (L0 + L1));
    vec3 H = normalize(E + L);
    float NL = max(dot(N, L), 0.0);
    float LH = max(dot(L, H), 0.0);
    vec3 kD = vec3(1.0) - fresnel(max(dot(H, E), 0.0), f0);

    float FL = schlickFresnel(NL);
    float FV = schlickFresnel(NE);
    float fss90 = LH * LH * max(roughness, 0.00001);
    float fss = mix(1.0, fss90, FL) * mix(1.0, fss90, FV);
    float ss = 1.25 * (fss * (1.0 / max(NL + NE, 0.1) - 0.5) + 0.5);
    ss /= dot(0.5 * (L0 + L1), 0.5 * (L0 + L1)) + 1.0;

    vec3 diffuse = baseColor * mix(kD * irr * occlusion, vec3(ss), subsurface) * (1.0 - metallic);

    return (diffuse * lightDiffuse + specular * lightSpecular)
           * toLinear(ubo.lightColor.rgb) * attenuation;
}

vec3 lightRadianceSpot(
    in vec3 pos, 
    in vec3 N, 
    in vec3 E, 
    in vec3 baseColor,
    in float f0_scalar,
    in float roughness, 
    in float metallic, 
    in float subsurface,
    in float occlusion)
{
    vec3 R = reflect(E, N);
    
    vec3 f0 = mix(vec3(f0_scalar), baseColor, metallic);

    vec3 positionToLightSource = ubo.lightPosition.xyz - pos;
    float distanceToLight = length(positionToLightSource);
    vec3 L = normalize(positionToLightSource);
    float attenuation = pow(clamp(1.0 - (distanceToLight / max(ubo.lightParams.x, 0.001)), 0.0, 1.0), 4.0) * ubo.lightParams.z;

    float spotCos = clamp(dot(L, normalize(ubo.lightDirection.xyz)), 0.0, 1.0);
    float spotValue = smoothstep(ubo.lightSpotParams.x, ubo.lightSpotParams.y, spotCos);
    attenuation *= spotValue;

    float NL = max(dot(N, L), 0.0);
    float NE = max(dot(N, E), 0.0);
    vec3 H = normalize(E + L);
    float LH = max(dot(L, H), 0.0);

    float NDF = distributionGGX(N, H, roughness);
    float G = geometrySmith(N, E, L, roughness);
    vec3 F = fresnel(max(dot(H, E), 0.0), f0);
    
    vec3 kD = vec3(1.0) - F;
    
    // Based on Hanrahan-Krueger BRDF approximation of isotropic BSSRDF
    // 1.25 scale is used to (roughly) preserve albedo
    // fss90 used to "flatten" retroreflection based on roughness
    float FL = schlickFresnel(NL);
    float FV = schlickFresnel(NE);
    float fss90 = LH * LH * max(roughness, 0.00001);
    float fss = mix(1.0, fss90, FL) * mix(1.0, fss90, FV);
    float ss = 1.25 * (fss * (1.0 / max(NL + NE, 0.1) - 0.5) + 0.5);
    
    vec3 diffuse = baseColor * mix(kD * NL * occlusion, vec3(ss), subsurface) * (1.0 - metallic);

    vec3 numerator = NDF * G * F;
    float denominator = 4.0 * max(dot(N, E), 0.0) * NL;
    vec3 specular = numerator / max(denominator, 0.00001);
    
    vec3 lightColorLinear = toLinear(ubo.lightColor.rgb);
    
    vec3 incomingLight = lightColorLinear * attenuation;
    vec3 radiance = (diffuse * lightDiffuse + specular * lightSpecular * NL) * incomingLight;

    return radiance;
}

// TODO: make uniform
const float shadowBias = 0.02; // in world units
const float shadowNormalOffset = 1.5; // in shadow map texels

float shadowMapDualParaboloid(vec3 worldPos, vec3 worldNormal)
{
    float radius = max(0.00001, ubo.lightParams.x);
    float scale = ubo.lightParams.w;
    vec2 tileOrigin = ubo.shadowTile.xy;
    float tileSize = ubo.shadowTile.z;
    float atlasSize = ubo.shadowTile.w;
    
    // Move the receiver along its normal by about one texel to avoid shadow acne
    float texelSize = length(worldPos - ubo.lightPositionWorld.xyz) * 4.0 / (tileSize * scale);
    vec3 pos = worldPos + worldNormal * texelSize * shadowNormalOffset;
    
    vec3 lightSpacePos = pos - ubo.lightPositionWorld.xyz;
    float dist = length(lightSpacePos);
    float layer = (lightSpacePos.y >= 0.0)? 0.0 : 1.0;
    vec2 p = lightSpacePos.xz / max(dist + abs(lightSpacePos.y), 0.000001) * scale;
    vec2 texel = tileOrigin + vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5) * tileSize;
    float z = (dist - shadowBias) / radius;
    
    // 4 taps of hardware PCF, which must not leave the tile
    float shadow = 0.0;
    for (int i = 0; i < 4; i++)
    {
        vec2 offset = vec2(float(i & 1), float(i >> 1)) * 1.5 - 0.75;
        vec2 uv = clamp(texel + offset, tileOrigin + 0.5, tileOrigin + tileSize - 0.5) / atlasSize;
        shadow += texture(dpsmShadowTextureArray, vec4(uv, layer, z));
    }
    return shadow * 0.25;
}

float shadowMapPerspective(in vec3 worldPos)
{
    vec4 clipPos = ubo.shadowMatrix * vec4(worldPos, 1.0);
    vec3 ndc = clipPos.xyz / clipPos.w;
    vec3 texCoord = ndc * 0.5 + 0.5;
    texCoord.y = 1.0 - texCoord.y;
    float shadow = texture(psmShadowTexture, texCoord);
    return shadow;
}

void main()
{
    vec2 gbufTexCoord = gl_FragCoord.xy / ubo.resolution.xy;
    
    float depth = texture(depthBuffer, gbufTexCoord).x;
    vec3 ndc = vec3(gbufTexCoord, depth);
    ndc.y = 1.0 - ndc.y;
    vec3 eyePos = unproject(ubo.invProjectionMatrix, ndc);
    
    vec3 worldPos = (ubo.invViewMatrix * vec4(eyePos, 1.0)).xyz;
    
    vec3 wN = normalize(texture(normalBuffer, gbufTexCoord).rgb * 2.0 - 1.0);
    
    vec3 N = mat3(ubo.viewMatrix) * wN;
    vec3 E = normalize(-eyePos);
    
    vec4 roughnessMetallic = texture(roughnessMetallicBuffer, gbufTexCoord);
    float f0_scalar = roughnessMetallic.r;
    float roughness = roughnessMetallic.g;
    float metallic = roughnessMetallic.b;
    float shadingMask = roughnessMetallic.a;
    vec4 color = texture(colorBuffer, gbufTexCoord);
    vec3 baseColor = toLinear(color.rgb);
    float sss = color.a;
    
    float shadow = 1.0;
    if (ubo.iparams.y == 1)
        shadow = shadowMapDualParaboloid(worldPos, wN);
    else if (ubo.iparams.y == 2)
        shadow = shadowMapPerspective(worldPos);
    
    vec3 radiance;
    if (ubo.iparams.x == LIGHT_TYPE_AREA_SPHERE)
        radiance = lightRadianceAreaSphere(eyePos, N, E, baseColor, f0_scalar, roughness, metallic, sss, 1.0);
    else if (ubo.iparams.x == LIGHT_TYPE_AREA_TUBE)
        radiance = lightRadianceAreaTube(eyePos, N, E, baseColor, f0_scalar, roughness, metallic, sss, 1.0);
    else if (ubo.iparams.x == LIGHT_TYPE_SPOT)
        radiance = lightRadianceSpot(eyePos, N, E, baseColor, f0_scalar, roughness, metallic, sss, 1.0);
    else
        radiance = vec3(0.0, 0.0, 0.0);
    
    outColor = vec4(radiance * shadow * shadingMask, 1.0);
}
