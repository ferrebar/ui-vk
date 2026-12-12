#version 450
layout(set=0, binding=0) uniform sampler2D atlas;
layout(location=0) in vec4 localSize;
layout(location=1) in vec2 texcoord;
layout(location=2) flat in vec4 color;
layout(location=3) flat in vec4 gradient;
layout(location=4) flat in vec4 border;
layout(location=5) flat in vec4 shape;
layout(location=6) flat in vec4 frame;
layout(location=7) flat in vec4 params[4];
layout(location=11) flat in vec4 clips[4];
layout(location=15) flat in vec4 corners;
layout(location=0) out vec4 pixel;

vec4 shade(vec2 uv, vec4 texel, vec4 tint, vec2 size, float seconds);

float distanceToBox(vec2 point, vec2 size, float radius) {
    vec2 halfSize = size * 0.5;
    float r = min(radius, min(halfSize.x, halfSize.y));
    vec2 q = abs(point - halfSize) - (halfSize - r);
    return length(max(q, vec2(0))) + min(max(q.x, q.y), 0.0) - r;
}

float coverage(float d) {
    return clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
}

vec4 premultiply(vec4 c) {
    return vec4(c.rgb * c.a, c.a);
}

// The input already contains premultiplied linear light. Use transparent
// samples outside the cropped target, including layers at a viewport edge.
vec4 blur(vec2 direction, float sigma) {
    int radius = int(ceil(3.0 * sigma));
    vec4 sum = vec4(0);
    float weights = 0;
    ivec2 dims = textureSize(atlas, 0);
    ivec2 center = ivec2(texcoord * vec2(dims));
    for (int i = -radius; i <= radius; ++i) {
        ivec2 pos = center + ivec2(direction * i);
        float weight = exp(-0.5 * float(i*i) / (sigma * sigma));
        if (all(greaterThanEqual(pos, ivec2(0))) && all(lessThan(pos, dims))) {
            sum += weight * texelFetch(atlas, pos, 0);
        }
        weights += weight;
    }
    return sum / weights;
}

void main() {
    vec2 uv = localSize.xy, size = localSize.zw;
    int kind = int(shape.x);
    float d = distanceToBox(uv * size, size, shape.y);
    float edge = coverage(d);
    float mask = frame.w;
    for (int i = 0; i < 4; ++i) {
        if (corners[i] > 0) {
            vec4 clip = clips[i];
            mask *= coverage(distanceToBox(gl_FragCoord.xy - clip.xy, clip.zw, corners[i]));
        }
    }
    vec4 result;
    if (kind == 0) {
        vec4 fill = mix(premultiply(color), premultiply(gradient), uv.y);
        float inner = coverage(d + shape.z);
        result = fill * inner + premultiply(border) * (edge - inner);
    } else if (kind == 1) {
        result = premultiply(texture(atlas, texcoord) * color) * edge;
    } else if (kind == 2) {
        result = premultiply(color) * texture(atlas, texcoord).a * edge;
    } else if (kind == 3) {
        float penumbra = shape.w > 0.0 ? 1.0 - smoothstep(-2.0 * shape.w, 2.0 * shape.w, d) : edge;
        result = premultiply(color) * penumbra;
    } else if (kind == 4) {
        result = texture(atlas, texcoord);
    } else if (kind == 5) {
        result = blur(vec2(1,0), shape.w);
    } else if (kind == 6) {
        result = blur(vec2(0,1), shape.w);
    } else if (kind == 8 || kind == 9) {
        vec4 filtered = kind == 8 ? blur(vec2(0,1), shape.w) : texture(atlas, texcoord);
        float inner = coverage(d + shape.z);
        result = filtered * inner + premultiply(border) * (edge - inner);
    } else {
        result = premultiply(shade(uv, texture(atlas, texcoord), color, size, frame.z)) * edge;
    }
    pixel = result * mask;
}

vec4 shade(vec2 uv, vec4 texel, vec4 tint, vec2 size, float seconds) {
#line 1
