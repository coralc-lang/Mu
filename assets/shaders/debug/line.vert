#version 450
layout(location = 0) in vec3 a_position;
layout(location = 1) in vec4 a_color0;
layout(location = 0) out vec4 v_color;
layout(std140, binding = 0) uniform U {
    mat4 uProj;
    mat4 uView;
    mat4 uModel;
} u;
void main() {
    vec4 pos = u.uModel * vec4(a_position, 1.0);
    v_color = a_color0;
    gl_Position = u.uProj * u.uView * pos;
}
