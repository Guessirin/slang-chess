import playground;
import rendering;

// Simple 2D hash and value noise for organic vein distortion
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
    f = f * f * (3.0 - 2.0 * f);

    float a = hash(i);
    float b = hash(i + float2(1.0, 0.0));
    float c = hash(i + float2(0.0, 1.0));
    float d = hash(i + float2(1.0, 1.0));

    return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
}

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

float4 render(int2 pixel)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);
    float2 uv = float2(pixel) / float2(width, height);

    // Domain-warped sine wave to create sharp veins
    float turbulence = fbm(uv * 5.0);
    float pattern = sin((uv.x * 3.0 + uv.y * 2.0 + turbulence * 2.5) * 3.14159);
    
    // Sharpen the transition so veins appear as thin, distinct lines
    float vein_mask = pow(1.0 - abs(pattern), 10.0);

    // Blend base stone color with the vein color (vein_col)
    float3 base_col = float3(0.92, 0.91, 0.89); // Off-white marble
    float3 vein_col = float3(0.22, 0.25, 0.30); // Dark slate vein
    float3 final_col = lerp(base_col, vein_col, vein_mask);

    return float4(final_col, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void main(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, render);
}
