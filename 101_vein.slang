import playground;
import rendering;

// Optional UI sliders in Slang Playground
[playground::SLIDER(5.0, 1.0, 15.0)]
uniform float vein_scale;

[playground::SLIDER(0.18, 0.01, 0.5)]
uniform float vein_thickness;

// Hash & 2D Value Noise for procedural turbulence
float hash(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

float noise(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);

    float a = hash(i);
    float b = hash(i + float2(1.0, 0.0));
    float c = hash(i + float2(0.0, 1.0));
    float d = hash(i + float2(1.0, 1.0));

    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

// Fractional Brownian Motion (fBm) for organic mineral distortion
float fbm(float2 p)
{
    float value = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 5; i++)
    {
        value += amp * noise(p);
        p *= 2.02;
        amp *= 0.5;
    }
    return value;
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);
    if (dispatchThreadID.x >= width || dispatchThreadID.y >= height)
        return;

    // Normalized coordinates with aspect ratio correction
    float2 uv = float2(dispatchThreadID.xy) / float2(width, height);
    uv.x *= float(width) / float(height);

    // Colors: Warm Carrara white base and dark charcoal/gold-tinted vein_col
    float3 base_col = float3(0.95, 0.94, 0.91);
    float3 vein_col = float3(0.16, 0.18, 0.21);
    float3 secondary_vein_col = float3(0.45, 0.43, 0.40);

    // Domain warping for marble flow
    float2 p = uv * vein_scale;
    float turb = fbm(p + float2(fbm(p * 1.5), fbm(p * 1.5 + 4.2)));

    // Primary sharp veins using sine wave distortion
    float wave = sin((p.x + p.y * 0.7) * 3.14159 + turb * 6.5);
    float primary_vein = 1.0 - smoothstep(0.0, vein_thickness, abs(wave));

    // Secondary softer mineral streaks
    float sub_wave = sin((p.x * 2.0 - p.y) * 3.14159 + fbm(p * 2.5) * 5.0);
    float secondary_vein = (1.0 - smoothstep(0.0, vein_thickness * 2.2, abs(sub_wave))) * 0.35;

    // Blend base stone with secondary streaks and primary vein_col
    float3 color = lerp(base_col, secondary_vein_col, secondary_vein);
    color = lerp(color, vein_col, primary_vein);

    drawPixel(dispatchThreadID.xy, float4(color, 1.0));
}
