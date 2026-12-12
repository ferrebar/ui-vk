#version 450

// Material ABI v1, one 256-byte instance. Positions are target-relative pixels.
layout(location=0) in vec4 rect;
layout(location=1) in vec4 region;
layout(location=2) in vec4 tint;
layout(location=3) in vec4 bottomColor;
layout(location=4) in vec4 strokeColor;
layout(location=5) in vec4 style;
layout(location=6) in vec4 viewport;
layout(location=7) in vec4 slots[4];
layout(location=11) in vec4 masks[4];
layout(location=15) in vec4 radii;

layout(location=0) out vec4 localSize;
layout(location=1) out vec2 texcoord;
layout(location=2) flat out vec4 color;
layout(location=3) flat out vec4 gradient;
layout(location=4) flat out vec4 border;
layout(location=5) flat out vec4 shape;
layout(location=6) flat out vec4 frame;
layout(location=7) flat out vec4 params[4];
layout(location=11) flat out vec4 clips[4];
layout(location=15) flat out vec4 corners;

const vec2 quad[6] = vec2[](vec2(0,0),vec2(1,0),vec2(0,1),vec2(0,1),vec2(1,0),vec2(1,1));
void main() {
    vec2 corner = quad[gl_VertexIndex];
    float pad = style.x == 3.0 ? ceil(3.0 * style.w) : 0.0;
    vec2 local = corner * (rect.zw + 2.0 * pad) - pad;
    vec2 pos = rect.xy + local;
    gl_Position = vec4(2.0 * pos / viewport.xy - 1.0, 0, 1);
    localSize = vec4(local / rect.zw, rect.zw);
    texcoord = region.xy + localSize.xy * region.zw;
    color = tint;
    gradient = bottomColor;
    border = strokeColor;
    shape = style;
    frame = viewport;
    params = slots;
    clips = masks;
    corners = radii;
}
