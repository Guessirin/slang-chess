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

// 3D Hash for procedural value noise
float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Smooth 3D Value Noise
float noise3D(float3 x)
{
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0, 0, 0)), hash(i + float3(1, 0, 0)), f.x),
             lerp(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x),
             lerp(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y),
        f.z
    );
}

// Multi-octave Fractional Brownian Motion (fBm) for rocky crags
float fbm(float3 p)
{
    float value = 0.0;
    float amp = 0.5;
    float3 shift = float3(100.0);
    for (int i = 0; i < 5; i++)
    {
        value += amp * noise3D(p);
        p = p * 2.05 + shift;
        amp *= 0.48;
    }
    return value;
}

// Signed Distance Function (SDF) for a 3D Rock
float sdRock(float3 p)
{
    // Rotate the rock slowly over time
    float c = cos(time * 0.4);
    float s = sin(time * 0.4);
    p.xz = mul(float2x2(c, -s, s, c), p.xz);

    // Base slightly flattened ellipsoid shape
    float3 rad = float3(1.15, 0.85, 1.0);
    float baseDist = (length(p / rad) - 1.0) * min(min(rad.x, rad.y), rad.z);

    // Displace the surface with multi-octave fBm noise
    // Multiply by 0.55 to maintain a conservative distance bound for raymarching
    float displacement = fbm(p * 1.8) * 0.42;
    
    // Add sharp ridges using absolute noise (billow/ridged effect)
    float ridges = abs(noise3D(p * 3.5) - 0.5) * 0.18;

    return (baseDist + displacement - ridges) * 0.55;
}

// Central-difference normal estimation
float3 calcNormal(float3 p)
{
    float2 e = float2(0.002, 0.0);
    return normalize(float3(
        sdRock(p + e.xyy) - sdRock(p - e.xyy),
        sdRock(p + e.yxy) - sdRock(p - e.yxy),
        sdRock(p + e.yyx) - sdRock(p - e.yyx)
    ));
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID: SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, (int2 screenSize) => {
		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
		//float t = frame / 60.f;
        vec2 uv = p;

        // Camera setup
        float3 ro = float3(0.0, 0.2, 2.8); // Ray origin
        float3 rd = normalize(float3(uv.x, -uv.y, -1.5)); // Ray direction (Y-flipped for screen space)

        // Sphere-tracing / Raymarching loop
        float t = 0.0;
        float maxDist = 10.0;
        bool hit = false;

        for (int i = 0; i < 128; i++)
        {
            float3 p = ro + rd * t;
            float d = sdRock(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > maxDist) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), length(uv) * 0.5);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);

            // Rotate sample point to match rock rotation for procedural texturing
            float c = cos(time * 0.4);
            float s = sin(time * 0.4);
            float3 localP = p;
            localP.xz = mul(float2x2(c, -s, s, c), localP.xz);

            // Procedural rock coloration (granite/slate tones + crevices)
            float grain = fbm(localP * 6.0);
            float micro = noise3D(localP * 24.0);
            float3 baseRock = lerp(float3(0.22, 0.21, 0.20), float3(0.48, 0.46, 0.43), grain);
            baseRock += (micro - 0.5) * 0.08;

            // Subtle moss/lichen tint on upward-facing surfaces
            float upMask = smoothstep(0.45, 0.85, n.y) * smoothstep(0.4, 0.7, grain);
            baseRock = lerp(baseRock, float3(0.24, 0.30, 0.18), upMask * 0.6);

            // Two-point lighting (warm key light + cool sky fill)
            float3 keyDir = normalize(float3(0.8, 1.0, 0.6));
            float diff = max(dot(n, keyDir), 0.0);
            float fill = max(dot(n, normalize(float3(-0.6, 0.4, -0.5))), 0.0);

            // Fake ambient occlusion based on noise depth
            float ao = clamp(0.4 + 0.6 * fbm(localP * 1.8) * 2.0, 0.2, 1.0);

            col = baseRock * (diff * float3(1.1, 1.05, 0.95) + fill * float3(0.25, 0.32, 0.45) + 0.08) * ao;
        }

        // Simple gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
