#version 450
layout(location = 1) in vec3 v_normal;
layout(location = 2) in vec2 v_texcoord0;
layout(location = 3) in vec3 v_world;
layout(location = 0) out vec4 o_color;
layout(std140, binding = 0) uniform U {
    vec4 uBaseColor;
    vec4 uLightDir;
    vec4 uLightColor;
    vec4 uViewPos;
    vec4 uPointPos[4];
    vec4 uPointColor[4];
    vec4 uAlphaState;
    vec4 uMaterial;
    vec4 uDebug;
} u;

const float PI = 3.14159265359;

vec3 albedo() {
    return u.uBaseColor.rgb;
}

// uMaterial.x: metallic [0,1], uMaterial.y: roughness [0,1].
// GGX/Smith/cook-torrance BRDF; radiance already includes distance
// attenuation for point lights (pass 1.0 for the directional light).
vec3 shade(vec3 N, vec3 V, vec3 L, vec3 radiance, float atten) {
    float ndl = max(dot(N, L), 0.0);
    if (ndl <= 0.0) return vec3(0.0);
    vec3 H = normalize(L + V);
    float ndv = max(dot(N, V), 1e-4);
    float ndh = max(dot(N, H), 0.0);
    float vdh = max(dot(V, H), 0.0);
    float metallic = clamp(u.uMaterial.x, 0.0, 1.0);
    float roughness = clamp(u.uMaterial.y, 0.001, 1.0);
    vec3 alb = albedo();
    vec3 diffuse = alb * (1.0 - metallic) / PI;
    vec3 f0 = mix(vec3(0.04), alb, metallic);
    float a = roughness * roughness;
    float a2 = a * a;
    float dd = ndh * ndh * (a2 - 1.0) + 1.0;
    float dTerm = a2 / (PI * dd * dd);
    float k = (roughness + 1.0);
    k = (k * k) / 8.0;
    float gTerm = (ndl / (ndl * (1.0 - k) + k)) * (ndv / (ndv * (1.0 - k) + k));
    vec3 fTerm = f0 + (1.0 - f0) * pow(1.0 - vdh, 5.0);
    vec3 spec = dTerm * gTerm * fTerm / max(4.0 * ndl * ndv, 1e-4);
    return (diffuse + spec) * radiance * ndl * atten;
}

void main() {
    vec3 N = normalize(v_normal);
    // uDebug.x > 0.5: channel probe — r proves the flag arrived,
    // g = uBaseColor.r, b = lit(uLightDir.y). Magenta-ish readout.
    if (u.uDebug.x > 0.5) {
        o_color = vec4(1.0, u.uBaseColor.r, step(0.1, u.uLightDir.y), 1.0);
        return;
    }
    vec3 V = normalize(u.uViewPos.xyz - v_world);
    vec3 L = normalize(u.uLightDir.xyz);
    // Ambient: sun-tinted fill plus a small constant sky term so shadowed
    // sides stay readable; the PBR diffuse/spec terms add on top.
    vec3 ambient = u.uLightColor.rgb * 0.35 + vec3(0.05);
    vec3 light = albedo() * ambient * 0.6;
    light += shade(N, V, L, u.uLightColor.rgb, 1.0);
    for (int i = 0; i < 4; i++) {
        if (u.uPointPos[i].w <= 0.0) continue;
        vec3 lp = u.uPointPos[i].xyz - v_world;
        float d = length(lp);
        vec3 ld = lp / max(d, 1e-4);
        float att = u.uPointPos[i].w / (1.0 + 0.08 * d * d);
        light += shade(N, V, ld, u.uPointColor[i].rgb, att);
    }
    // Linear -> display: exposure then gamma encode (swapchain is not
    // sRGB-aware, so encode manually or mids crush to black).
    vec3 ldr = pow(light * 1.3, vec3(0.4545));
    vec4 col = vec4(ldr, u.uBaseColor.a);
    // uAlphaState.x: 0 opaque, 1 mask, 2 blend. MASK discards below y.
    if (u.uAlphaState.x > 0.5 && u.uAlphaState.x < 1.5 &&
        col.a < u.uAlphaState.y)
        discard;
    o_color = col;
}
