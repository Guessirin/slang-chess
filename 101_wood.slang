import playground;

// Simple 2D hash for pseudo-random noise
float hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

// Smooth 2D value noise
float valueNoise(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);

    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));

    return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
}

// 2D rotation matrix for distorting the grain domain
float2x2 rotate2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);

    if (dispatchThreadID.x >= width || dispatchThreadID.y >= height)
        return;

    // Normalize coordinates (0.0 to 1.0) and adjust aspect ratio
    float2 uv = float2(dispatchThreadID.xy) / float2(width, height);
    uv.x *= float(width) / float(height);

    // Scale coordinates to control plank/grain density
    float2 pos = uv * float2(12.0, 3.0);

    // Twist the coordinate space slightly with noise to warp the lines
    float n = valueNoise(pos);
    pos = mul(rotate2D(n * 0.45), pos);

    // Generate sharp, repeating wood grain lines using fractional sawtooth waves
    float grain = frac(pos.x * 3.5 + n * 2.0);
    // Smooth the transition so lines look organic rather than harsh steps
    float linePattern = smoothstep(0.15, 0.5, grain) - smoothstep(0.5, 0.85, grain);

    // Add fine micro-streaks along the Y axis
    float fineStreaks = valueNoise(float2(uv.x * 120.0, uv.y * 8.0)) * 0.15;

    // Blend light and dark wood tones
    float3 lightWood = float3(0.76, 0.54, 0.32);
    float3 darkWood  = float3(0.38, 0.21, 0.10);
    float3 color = lerp(darkWood, lightWood, linePattern) - fineStreaks;

    outputTexture[dispatchThreadID.xy] = float4(saturate(color), 1.0);
}
