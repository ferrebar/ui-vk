// Material ABI v1, one 256-byte instance. Positions are target-relative pixels.
struct VertexIn {
  [[vk::location(0)]] float4 rect : TEXCOORD0;
  [[vk::location(1)]] float4 region : TEXCOORD1;
  [[vk::location(2)]] float4 tint : COLOR0;
  [[vk::location(3)]] float4 bottomColor : COLOR1;
  [[vk::location(4)]] float4 strokeColor : COLOR2;
  [[vk::location(5)]] float4 style : TEXCOORD2;
  [[vk::location(6)]] float4 viewport : TEXCOORD3;
  [[vk::location(7)]] float4 slots[4] : TEXCOORD4;
  [[vk::location(11)]] float4 masks[4] : TEXCOORD8;
  [[vk::location(15)]] float4 radii : TEXCOORD12;
};

struct VertexOut {
  float4 position : SV_Position;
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
};

static const float2 quad[6] = {
  float2(0, 0), float2(1, 0), float2(0, 1),
  float2(0, 1), float2(1, 0), float2(1, 1)
};

[shader("vertex")]
VertexOut main(VertexIn input, uint vertexIndex : SV_VulkanVertexID) {
  float2 corner = quad[vertexIndex];
  float pad = input.style.x == 3.0 ? ceil(3.0 * input.style.w) : 0.0;
  float2 local = corner * (input.rect.zw + 2.0 * pad) - pad;
  float2 pos = input.rect.xy + local;

  VertexOut out;
  out.position = float4(2.0 * pos / input.viewport.xy - 1.0, 0.0, 1.0);
  out.localSize = float4(local / input.rect.zw, input.rect.zw);
  out.texcoord = input.region.xy + out.localSize.xy * input.region.zw;
  out.color = input.tint;
  out.gradient = input.bottomColor;
  out.border = input.strokeColor;
  out.shape = input.style;
  out.frame = input.viewport;
  out.params = input.slots;
  out.clips = input.masks;
  out.corners = input.radii;
  return out;
}
