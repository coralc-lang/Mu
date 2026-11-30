#version 450
layout(location = 0) in vec3 a_position;
layout(location = 1) in vec3 a_normal;
layout(location = 2) in vec2 a_texcoord0;
layout(location = 1) out vec3 v_normal;
layout(location = 2) out vec2 v_texcoord0;
layout(location = 3) out vec3 v_world;
layout(std140, binding = 0) uniform U {
    mat4 uProj;
    mat4 uView;
    mat4 uModel;
} u;
void main() {
    vec4 pos = u.uModel * vec4(a_position, 1.0);
    // Inverse-transpose keeps normals perpendicular under non-uniform
    // scale; normalize in the fragment shader after interpolation.
    v_normal = mat3(transpose(inverse(u.uModel))) * a_normal;
    v_texcoord0 = a_texcoord0;
    v_world = pos.xyz;
    gl_Position = u.uProj * u.uView * pos;
}
