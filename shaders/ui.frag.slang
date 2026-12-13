[[vk::binding(0, 0)]] Sampler2D atlas;

struct FragmentIn {
  [[vk::location(0)]] float4 localSize : TEXCOORD0;
  [[vk::location(1)]] float2 texcoord : TEXCOORD1;
  [[vk::location(2)]] nointerpolation float4 color : TEXCOORD2;
  [[vk::location(3)]] nointerpolation float4 gradient : TEXCOORD3;
  [[vk::location(4)]] nointerpolation float4 border : TEXCOORD4;
  [[vk::location(5)]] nointerpolation float4 shape : TEXCOORD5;
  [[vk::location(6)]] nointerpolation float4 frame : TEXCOORD6;
  [[vk::location(7)]] nointerpolation float4 params[4] : TEXCOORD7;
  [[vk::location(11)]] nointerpolation float4 clips[4] : TEXCOORD11;
  [[vk::location(15)]] nointerpolation float4 corners : TEXCOORD15;
  float4 fragCoord : SV_Position;
};

static float4 params[4];
static float4 fragCoord;

float4 shade(float2 uv, float4 texel, float4 tint, float2 size, float seconds);

float distanceToBox(float2 point, float2 size, float radius) {
  float2 halfSize = size * 0.5;
  float r = min(radius, min(halfSize.x, halfSize.y));
  float2 q = abs(point - halfSize) - (halfSize - r);
  return length(max(q, float2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float coverage(float d) {
  return clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
}

float4 premultiply(float4 c) {
  return float4(c.rgb * c.a, c.a);
}

// The input already contains premultiplied linear light. Use transparent
// samples outside the cropped target, including layers at a viewport edge.
float4 blur(float2 texcoord, float2 direction, float sigma) {
  int radius = int(ceil(3.0 * sigma));
  float4 sum = float4(0.0);
  float weights = 0.0;
  uint w, h;
  atlas.GetDimensions(w, h);
  int2 dims = int2(w, h);
  int2 center = int2(texcoord * float2(dims));
  for (int i = -radius; i <= radius; ++i) {
    int2 pos = center + int2(direction * float(i));
    float weight = exp(-0.5 * float(i * i) / (sigma * sigma));
    if (all(pos >= int2(0)) && all(pos < dims)) {
      sum += weight * atlas.Load(int3(pos, 0));
    }
    weights += weight;
  }
  return sum / weights;
}

[shader("fragment")]
float4 main(FragmentIn input) : SV_Target0 {
  params = input.params;
  fragCoord = input.fragCoord;

  float2 uv = input.localSize.xy;
  float2 size = input.localSize.zw;
  int kind = int(input.shape.x);
  float d = distanceToBox(uv * size, size, input.shape.y);
  float edge = coverage(d);
  float mask = input.frame.w;
  for (int i = 0; i < 4; ++i) {
    if (input.corners[i] > 0.0) {
      float4 clip = input.clips[i];
      mask *= coverage(distanceToBox(input.fragCoord.xy - clip.xy, clip.zw, input.corners[i]));
    }
  }
  float4 result;
  if (kind == 0) {
    float4 fill = lerp(premultiply(input.color), premultiply(input.gradient), uv.y);
    float inner = coverage(d + input.shape.z);
    result = fill * inner + premultiply(input.border) * (edge - inner);
  } else if (kind == 1) {
    result = premultiply(atlas.Sample(input.texcoord) * input.color) * edge;
  } else if (kind == 2) {
    result = premultiply(input.color) * atlas.Sample(input.texcoord).a * edge;
  } else if (kind == 3) {
    float penumbra = input.shape.w > 0.0 ? 1.0 - smoothstep(-2.0 * input.shape.w, 2.0 * input.shape.w, d) : edge;
    result = premultiply(input.color) * penumbra;
  } else if (kind == 4) {
    result = atlas.Sample(input.texcoord);
  } else if (kind == 5) {
    result = blur(input.texcoord, float2(1.0, 0.0), input.shape.w);
  } else if (kind == 6) {
    result = blur(input.texcoord, float2(0.0, 1.0), input.shape.w);
  } else if (kind == 8 || kind == 9) {
    float4 filtered = kind == 8 ? blur(input.texcoord, float2(0.0, 1.0), input.shape.w) : atlas.Sample(input.texcoord);
    float inner = coverage(d + input.shape.z);
    result = filtered * inner + premultiply(input.border) * (edge - inner);
  } else if (kind == -1) {
    // Keep params[4] live in the SPIR-V interface for ABI v1 materials that do not read params.
    result = input.params[0];
  } else {
    result = premultiply(shade(uv, atlas.Sample(input.texcoord), input.color, size, input.frame.z)) * edge;
  }
  return result * mask;
}

float4 shade(float2 uv, float4 texel, float4 tint, float2 size, float seconds) {
#line 1
