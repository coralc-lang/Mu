#version 450
layout(location = 0) in vec3 vPos;
layout(location = 1) in vec3 vNormal;
layout(location = 2) in vec2 vTex;
layout(location = 0) out vec4 oColor;
layout(std140, binding = 0) uniform U {
    vec4 uBaseColor;
    vec3 uLightDir;
    vec3 uViewDir;
} u;
void main() {
    vec3 N = normalize(vNormal);
    vec3 L = normalize(u.uLightDir);
    vec3 V = normalize(u.uViewDir);
    float diff = max(dot(N, L), 0.0);
    float spec = pow(max(dot(reflect(-L, N), V), 0.0), 32.0);
    vec3 color = u.uBaseColor.rgb * (0.2 + 0.8 * diff) + vec3(1.0) * spec * 0.5;
    oColor = vec4(color, 1.0);
}
