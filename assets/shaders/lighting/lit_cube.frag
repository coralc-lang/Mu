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
} u;

void main() {
    vec3 N = normalize(v_normal);
    vec3 V = normalize(u.uViewPos.xyz - v_world);
    vec3 L = normalize(u.uLightDir.xyz);
    float diff = max(dot(N, L), 0.0);
    float spec = pow(max(dot(reflect(-L, N), V), 0.0), 48.0);
    vec3 light = u.uLightColor.rgb * (0.18 + 0.82 * diff);
    light += vec3(1.0) * spec * 0.35 * u.uLightColor.rgb;
    for (int i = 0; i < 4; i++) {
        if (u.uPointPos[i].w <= 0.0) continue;
        vec3 lp = u.uPointPos[i].xyz - v_world;
        float d = length(lp);
        vec3 ld = lp / max(d, 1e-4);
        float nd = max(dot(N, ld), 0.0);
        float att = 1.0 / (1.0 + 0.08 * d * d);
        light += u.uPointColor[i].rgb * u.uPointPos[i].w * att * nd;
    }
    float checker = mod(floor(v_texcoord0.x * 8.0) + floor(v_texcoord0.y * 8.0), 2.0);
    vec3 albedo = u.uBaseColor.rgb * (0.85 + 0.15 * checker);
    vec4 col = vec4(albedo * light, u.uBaseColor.a);
    // uAlphaState.x: 0 opaque, 1 mask, 2 blend. MASK discards below y.
    if (u.uAlphaState.x > 0.5 && u.uAlphaState.x < 1.5 &&
        col.a < u.uAlphaState.y)
        discard;
    o_color = col;
}
