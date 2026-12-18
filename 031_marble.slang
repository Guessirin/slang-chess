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

float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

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
        f.z);
}

// Fractional Brownian Motion for organic turbulence
float fbm(float3 p)
{
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 5; i++)
    {
        value += amplitude * noise3D(p);
        p = p * 2.02 + float3(0.13, 0.27, 0.41);
        amplitude *= 0.5;
    }
    return value;
}

// Procedural 3D Marble Color
float3 marbleTexture(float3 p)
{
    // Distort coordinates with fBM turbulence
    float turbulence = fbm(p * 2.5);
    
    // Sine wave creates the characteristic marble veins
    float veins = sin(p.x * 6.0 + p.y * 3.0 + turbulence * 6.5);
    veins = smoothstep(-0.8, 0.9, veins);

    // Secondary fine vein detail
    float fineVeins = sin(p.z * 12.0 + turbulence * 10.0);
    fineVeins = smoothstep(0.6, 1.0, fineVeins) * 0.25;

    // Blend deep charcoal/grey veins with creamy white stone
    float3 baseStone = float3(0.92, 0.91, 0.89);
    float3 darkVein  = float3(0.22, 0.24, 0.27);
    float3 goldAccent = float3(0.68, 0.58, 0.42);

    float3 col = lerp(darkVein, baseStone, veins);
    col = lerp(col, goldAccent, fineVeins * (1.0 - veins));
    return col;
}

// --- Signed Distance Field (SDF) ---

float sdSphere(float3 p, float r)
{
    return length(p) - r;
}

float mapScene(float3 p)
{
    return sdSphere(p, 1.0);
}

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy) - mapScene(p - e.xyy),
        mapScene(p + e.yxy) - mapScene(p - e.yxy),
        mapScene(p + e.yyx) - mapScene(p - e.yyx)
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

        // Slowly orbiting camera using playground's built-in `time` uniform
        float angle = time * 0.4;
        float3 ro = float3(sin(angle) * 2.6, 0.5, cos(angle) * 2.6);
        float3 target = float3(0.0, 0.0, 0.0);

        // Camera basis vectors
        float3 forward = normalize(target - ro);
        float3 right   = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up      = cross(forward, right);
        float3 rd      = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 80; i++)
        {
            float3 p = ro + rd * t;
            float d = mapScene(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Dark studio background gradient
        float3 color = lerp(float3(0.06, 0.07, 0.09), float3(0.14, 0.16, 0.20), 1.0 - length(uv) * 0.5);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;

            // Sample 3D marble using object-space position `p`
            float3 albedo = marbleTexture(p);

            // Key light + Rim light + Polished marble specular
            float3 lightDir = normalize(float3(1.5, 2.0, 1.8));
            float diff = max(dot(n, lightDir), 0.0);
            
            float3 halfVec = normalize(lightDir + v);
            float spec = pow(max(dot(n, halfVec), 0.0), 64.0); // High gloss polish

            float fresnel = pow(1.0 - max(dot(n, v), 0.0), 3.0);
            float3 ambient = float3(0.18, 0.20, 0.24);

            color = albedo * (ambient + diff * 0.95) + float3(1.0) * spec * 0.65 + fresnel * 0.15;
        }

        // Gamma correction
        color = pow(max(color, 0.0), float3(1.0 / 2.2));
        return float4(color, 1.0);
	});
}
