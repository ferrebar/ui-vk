    float level = clamp(params[0].x, 0.0, 1.0);
    float bar = floor(uv.x * 40.0);
    float height = 0.22 + 0.71 * abs(sin(0.63 * bar + 0.28) * cos(0.15 * bar));
    float dx = (abs(frac(uv.x * 40.0) - 0.5) - 0.38) * size.x / 40.0;
    float dy = (abs(uv.y - 0.5) - height * 0.5) * size.y;
    float ink = clamp(0.5 - max(dx, dy), 0.0, 1.0);
    float activeBar = step((bar + 0.5) / 40.0, level);
    return float4(tint.rgb, tint.a * ink * lerp(0.16, 1.0, activeBar));
