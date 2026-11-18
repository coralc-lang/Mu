#version 450
layout(location = 0) in vec3 aPos;
layout(location = 1) in vec3 aNormal;
layout(location = 2) in vec2 aTex;
layout(location = 0) out vec3 vPos;
layout(location = 1) out vec3 vNormal;
layout(location = 2) out vec2 vTex;
layout(std140, binding = 0) uniform U {
    mat4 uProj;
    mat4 uView;
    mat4 uModel;
} u;
void main() {
    vec4 pos = u.uModel * vec4(aPos, 1.0);
    vPos = pos.xyz;
    vNormal = mat3(u.uModel) * aNormal;
    vTex = aTex;
    gl_Position = u.uProj * u.uView * pos;
}
