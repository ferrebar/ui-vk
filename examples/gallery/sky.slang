// Body of shade(uv, texel, tint, size, seconds). Save this file to reload.
// Try changing the drift speed, the moon radius, or the height of the ridge.
float speed = 0.38;
float moonRadius = 0.100;
float drift = seconds * speed;
float preset = params[0].x;
float3 accent = tint.rgb;
float3 second = params[1].rgb;
float aspect = size.x / size.y;
float2 p = float2(uv.x, 1.0 - uv.y);
float x = p.x;
float y = p.y;
float phase = preset * 2.7 - drift * 0.38;
float horizon = 0.38 + 0.06 * sin(x * 7.0 + phase);

// A softly lit atmosphere, fine grain, and pinpoints with independent phases.
float3 sky = lerp(float3(0.003, 0.007, 0.023), second * 0.44, exp(-abs(y - horizon) * 4.0));
float2 grid = p * float2(aspect, 1.0) * 49.0;
float seed = frac(sin(dot(floor(grid), float2(173.3, 67.7))) * 12587.43);
float star = 1.0 - smoothstep(0.0, max(0.1, 35.0 / size.y), length(frac(grid) - 0.5));
sky += float3(0.58, 0.77, 1.0) * star * step(0.88, seed) * (0.6 + 0.35 * sin(seed * 1371.0 + 2.0 * drift));

// The two color stops and orbit phase vary per instance.
float2 moon = (p - float2(0.805 - 0.24 * preset, 0.69 + 0.03 * sin(drift))) * float2(aspect, 1.0);
float d = length(moon);
sky += accent * (0.55 * exp(-d * 13.0) + 0.11 * exp(-d * 4.0));
float disk = 1.0 - smoothstep(moonRadius - 0.8 / size.y, moonRadius + 0.8 / size.y, d);
sky = lerp(sky, lerp(accent * 0.55, float3(1.0), clamp(0.65 + 3.8 * moon.y, 0.0, 1.0)), disk);

// Interleaved contours of a flowing aurora. The broad glow survives minification.
float wave = 0.14 * sin(6.0 * x + phase) + 0.055 * sin(13.0 * x + phase + sin(drift));
float fold = 0.55 + wave + 0.125 * sin(9.0 * x - drift + 2.0 * y);
float offset = y - fold;
float shape = offset * (1.0 + 0.42 * sin(11.0 * x - phase + 4.2 * y));
float distanceToRibbon = abs(shape);
float streak = 0.5 + 0.5 * cos(420.0 * shape + 9.0 * sin(x * 5.0 + drift));
float light = exp(-distanceToRibbon * 11.0) * (0.4 + 0.6 * streak);
float crest = exp(-distanceToRibbon * 74.0);
float veil = exp(-abs(offset - 0.09) * 8.0) * (0.33 + 0.27 * sin(8.0 * x - phase));
float3 hue = lerp(second, accent, smoothstep(-0.05, 0.1, offset + 0.085 * sin(6.0 * x - phase)));
sky += hue * (light + crest * 0.8) + veil * accent;
sky += second * 0.53 * exp(-abs(y - horizon - 0.05 * sin(12.0 * x - phase + y * 6.0)) * 19.0);

// Layered silhouettes and a local scrim below the title.
float ridge = 0.245 + 0.067 * sin(x * 10.0 + preset) + 0.035 * cos(x * 26.0 - preset);
ridge += 0.016 * sin(63.0 * x) + 0.009 * cos(116.0 * x) + 0.004 * sin(313.0 * x);
float nearRidge = 0.16 + 0.092 * cos(x * 8.0 + 0.6) + 0.027 * sin(27.0 * x + preset) + 0.009 * sin(87.0 * x);
float edge = 0.75 / size.y;
sky = lerp(sky, second * 0.076 + float3(0.003, 0.006, 0.016), 1.0 - smoothstep(ridge - edge, ridge + edge, y));
sky = lerp(sky, float3(0.002, 0.005, 0.015), 1.0 - smoothstep(nearRidge - edge, nearRidge + edge, y));
sky *= 0.19 + 0.81 * smoothstep(0.0, 0.55, y + 0.5 * x);
float grain = frac(sin(dot(fragCoord.xy, float2(12.9898, 78.233))) * 43758.5453);
return float4(sky * (0.95 + grain * 0.10), 1.0);
