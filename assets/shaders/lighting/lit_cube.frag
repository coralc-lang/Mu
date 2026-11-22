#version 450
layout(location = 1) in vec3 v_normal;
layout(location = 2) in vec2 v_texcoord0;
layout(location = 0) out vec4 o_color;
layout(std140, binding = 0) uniform U {
    vec4 uBaseColor;
    vec4 uLightDir;
    vec4 uViewDir;
} u;
void main() {
    vec3 N = normalize(v_normal);
    vec3 L = normalize(u.uLightDir.xyz);
    vec3 V = normalize(u.uViewDir.xyz);
    float diff = max(dot(N, L), 0.0);
    float spec = pow(max(dot(reflect(-L, N), V), 0.0), 48.0);
    float checker = mod(floor(v_texcoord0.x * 8.0) + floor(v_texcoord0.y * 8.0), 2.0);
    vec3 albedo = u.uBaseColor.rgb * (0.85 + 0.15 * checker);
    vec3 color = albedo * (0.18 + 0.82 * diff) + vec3(1.0) * spec * 0.35;
    o_color = vec4(color, u.uBaseColor.a);
}
