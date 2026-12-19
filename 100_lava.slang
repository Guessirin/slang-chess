import playground;
import rendering;

[playground::TIME]
uniform float time;

[playground::SLIDER(3.5, 1.0, 10.0)]
uniform float scale;

[playground::SLIDER(0.35, 0.0, 2.0)]
uniform float flowSpeed;

[playground::SLIDER(0.48, 0.1, 0.9)]
uniform float crustThreshold;

[playground::COLOR_PICK(1.0, 0.25, 0.02)]
uniform float3 magmaColor;

// 2D hash for procedural noise
float hash21(float2 p)
{
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Smooth 2D value noise
float noise(float2 p)
{
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);

    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));

    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

// Fractal Brownian Motion (fBM) for organic rock and magma detail
float fbm(float2 p)
{
    float value = 0.0;
    float amplitude = 0.5;
    float2x2 rot = float2x2(0.8, -0.6, 0.6, 0.8);

    for (int i = 0; i < 5; i++)
    {
        value += amplitude * noise(p);
        p = mul(rot, p) * 2.05;
        amplitude *= 0.5;
    }
    return value;
}

float4 render(int2 dispatchThreadID)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);

    float2 resolution = float2(width, height);
    float2 uv = (float2(dispatchThreadID) - 0.5 * resolution) / resolution.y;
    float2 p = uv * scale;

    float t = time * flowSpeed;

    // Domain warping to create churning, viscous fluid motion
    float2 warp1 = float2(
        fbm(p + float2(t * 0.4, -t * 0.2)),
        fbm(p + float2(-t * 0.3, t * 0.5) + 5.2)
    );

    float2 warp2 = float2(
        fbm(p + 2.5 * warp1 + float2(1.7, 9.2) + t * 0.25),
        fbm(p + 2.5 * warp1 + float2(8.3, 2.8) - t * 0.20)
    );

    float heat = fbm(p + 2.0 * warp2);

    // Sharpen transitions between cooled basalt crust and molten cracks
    float molten = smoothstep(crustThreshold - 0.12, crustThreshold + 0.18, heat);
    float coreHeat = smoothstep(crustThreshold + 0.12, crustThreshold + 0.42, heat);

    // Cooled dark volcanic rock with subtle surface grain
    float rockDetail = fbm(p * 4.0 + warp1);
    float3 crustColor = float3(0.05, 0.04, 0.04) * (0.6 + 0.8 * rockDetail);

    // Temperature gradient: dark crust -> glowing magma -> white-hot core
    float3 glow = magmaColor * (molten * 1.8);
    float3 hotCore = float3(1.0, 0.92, 0.55) * (coreHeat * 1.6);

    float3 color = lerp(crustColor, glow + hotCore, molten);

    // Subtle vignette and tone mapping
    float vignette = 1.0 - 0.35 * dot(uv, uv);
    color *= saturate(vignette);
    color = color / (1.0 + color * 0.35);

    return float4(color, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, render);
}
