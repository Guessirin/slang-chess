// A simple shader ported from https://www.shadertoy.com/view/XdlSDs.
// Author: dynamite
// License: CC BY-NC-SA 3.0 https://creativecommons.org/licenses/by-nc-sa/3.0/deed.en

import playground;
import rendering;

[playground::TIME]
uniform float time;

[playground::FRAME_ID]
uniform float frame;

typealias vec2 = float2;
typealias vec3 = float3;
typealias vec4 = float4;

// 2D Hash for pseudo-random tile variations
float2 hash22(float2 p)
{
    p = float2(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)));
    return frac(sin(p) * 43758.5453123);
}

float hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

// Smooth 2D Value Noise
float noise(float2 p)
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

// Fractional Brownian Motion (FBM) for organic turbulence
float fbm(float2 p)
{
    float value = 0.0;
    float amp = 0.5;
    float2x2 rot = float2x2(0.8, -0.6, 0.6, 0.8);

    for (int i = 0; i < 5; i++)
    {
        value += amp * noise(p);
        p = mul(rot, p) * 2.03 + float2(1.7, 9.2);
        amp *= 0.5;
    }
    return value;
}

// Hexagon grid helper
// Returns: xy = local hex UV, zw = unique hex cell ID
float4 hexGrid(float2 uv, out float edgeDist)
{
    const float2 s = float2(1.0, 1.7320508); // sqrt(3)
    float4 hexCenter = floor(float4(uv, uv - float2(0.5, 1.0)) / s.xyxy) + 0.5;
    float4 offset = float4(uv - hexCenter.xy * s, uv - (hexCenter.zw + 0.5) * s);

    bool useFirst = dot(offset.xy, offset.xy) < dot(offset.zw, offset.zw);
    float2 localUV = useFirst ? offset.xy : offset.zw;
    float2 cellID  = useFirst ? hexCenter.xy : hexCenter.zw + 0.5;

    // Distance to the closest hexagon border (0.5 at center, 0.0 at edge)
    float2 p = abs(localUV);
    edgeDist = 0.5 - max(dot(p, s * 0.5), p.x);

    return float4(localUV, cellID);
}

// Procedural Marble Shader per Tile
float3 marbleTexture(float2 uv, float2 cellID, float time)
{
    // Offset coordinates per tile so veins don't awkwardly repeat identically
    float2 randOffset = hash22(cellID) * 25.0;
    float angle = hash21(cellID + 7.1) * 6.28318;
    float ca = cos(angle), sa = sin(angle);
    float2 p = mul(float2x2(ca, -sa, sa, ca), uv * 2.2) + randOffset;

    // Domain warping for natural mineral veins
    float warp1 = fbm(p + time * 0.05);
    float warp2 = fbm(p + 3.2 * warp1 + float2(4.1, 2.3));

    // Primary and secondary marble vein ridges
    float vein = sin((p.x + p.y) * 3.0 + warp2 * 6.5);
    vein = 1.0 - abs(vein);
    vein = pow(saturate(vein), 6.0);

    float fineVein = sin((p.x - p.y * 1.5) * 6.0 + warp1 * 8.0);
    fineVein = pow(saturate(1.0 - abs(fineVein)), 10.0);

    // Base stone palette (Carrara white/grey with subtle gold/charcoal veins)
    float tileTint = hash21(cellID + 13.7);
    float3 baseLight = lerp(float3(0.92, 0.91, 0.89), float3(0.84, 0.83, 0.81), tileTint);
    float3 cloudCol  = float3(0.70, 0.71, 0.73);
    float3 veinDark  = float3(0.28, 0.30, 0.33);
    float3 veinGold  = float3(0.72, 0.62, 0.45);

    float3 col = lerp(baseLight, cloudCol, smoothstep(0.25, 0.85, warp2));
    col = lerp(col, veinDark, vein * 0.65);
    col = lerp(col, veinGold, fineVein * 0.35 * step(0.55, tileTint));

    return col;
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID: SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, (int2 screenSize) => {
		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		float tau = float.getPi() * 2.0;
		float a = atan2(p.x,p.y);
		float r = length(p)*0.75;
		vec2 uv = vec2(a / tau, r);
		float t = frame / 60.f;

        float scale = 5.5;
        float edgeDist;
        float4 hex = hexGrid(uv * scale, edgeDist);
        float2 localUV = hex.xy;
        float2 cellID  = hex.zw;

        // Compute marble color for the current hex tile
        float3 stoneColor = marbleTexture(localUV, cellID, time);

        // Subtle 3D bevel highlight/shadow near tile edges
        float bevel = smoothstep(0.015, 0.06, edgeDist);
        float lightDir = dot(normalize(localUV + 1e-5), normalize(float2(-0.6, 0.8)));
        stoneColor += lightDir * (1.0 - bevel) * 0.12;

        // Grout line mask
        float groutMask = smoothstep(0.012, 0.022, edgeDist);
        float3 groutColor = float3(0.18, 0.18, 0.19);

        float3 finalColor = lerp(groutColor, stoneColor, groutMask);

        // Simple sRGB gamma correction
        finalColor = pow(saturate(finalColor), 1.0 / 2.2);

        return float4(finalColor, 1.0);
	});
}
