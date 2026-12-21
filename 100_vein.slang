import playground;
import rendering;

// Simple 2D hash and value noise for procedural veins
float hash(float2 p) {
    return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

float noise(float2 p) {
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(hash(i + float2(0.0, 0.0)), hash(i + float2(1.0, 0.0)), u.x),
        lerp(hash(i + float2(0.0, 1.0)), hash(i + float2(1.0, 1.0)), u.x),
        u.y
    );
}

// Fractional Brownian Motion (fBm) to distort the vein lines
float fbm(float2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        value += amplitude * noise(p);
        p *= 2.0;
        amplitude *= 0.5;
    }
    return value;
}

float4 renderVeinPattern(int2 pixelCoord) {
    uint width, height;
    outputTexture.GetDimensions(width, height);
    float2 uv = float2(pixelCoord) / float2(width, height);

    // 1. Define base material color and vein color
    float3 base_col = float3(0.92, 0.90, 0.87); // Off-white marble base
    float3 vein_col = float3(0.22, 0.25, 0.30); // Dark slate vein

    // 2. Generate distorted sine waves to form veins
    float turbulence = fbm(uv * 6.0);
    float wave = sin((uv.x * 8.0 + turbulence * 4.5));
    
    // Sharpen the wave into thin veins (0.0 = base, 1.0 = vein)
    float vein_mask = 1.0 - smoothstep(0.0, 0.18, abs(wave));

    // 3. Mix (lerp) the base color and vein color using the mask
    float3 final_col = lerp(base_col, vein_col, vein_mask);

    return float4(final_col, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID) {
    drawPixel(dispatchThreadID.xy, renderVeinPattern);
}
