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

// 3D Hash & Value Noise for organic marble veining
float hash31(float3 p)
{
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}

float noise3D(float3 p)
{
    float3 i = floor(p);
    float3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    float n000 = hash31(i + float3(0, 0, 0));
    float n100 = hash31(i + float3(1, 0, 0));
    float n010 = hash31(i + float3(0, 1, 0));
    float n110 = hash31(i + float3(1, 1, 0));
    float n001 = hash31(i + float3(0, 0, 1));
    float n101 = hash31(i + float3(1, 0, 1));
    float n011 = hash31(i + float3(0, 1, 1));
    float n111 = hash31(i + float3(1, 1, 1));

    float nx00 = lerp(n000, n100, f.x);
    float nx10 = lerp(n010, n110, f.x);
    float nx01 = lerp(n001, n101, f.x);
    float nx11 = lerp(n011, n111, f.x);

    float nxy0 = lerp(nx00, nx10, f.y);
    float nxy1 = lerp(nx01, nx11, f.y);

    return lerp(nxy0, nxy1, f.z);
}

// Fractional Brownian Motion (turbulence)
float fbm(float3 p)
{
    float value = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 5; i++)
    {
        value += amp * noise3D(p);
        p = p * 2.03 + float3(13.1, 7.4, 5.2);
        amp *= 0.5;
    }
    return value;
}

// Procedural Striped Marble Pattern
float3 stripedMarble(float3 p)
{
    // Distort coordinates with fBM turbulence
    float turb = fbm(p * 2.2);
    
    // Create directional stripes warped by turbulence
    float stripePhase = (p.x * 3.5 + p.y * 2.5 - p.z * 1.5) + 4.5 * turb;
    float wave = sin(stripePhase * 3.14159);
    
    // Sharpen and layer veins
    float primaryVein = smoothstep(-0.2, 0.85, wave);
    float fineVein = smoothstep(0.92, 1.0, abs(sin(stripePhase * 6.28318)));

    // Color palette: warm cream base, slate-grey stripes, gold/charcoal accents
    float3 baseColor   = float3(0.93, 0.91, 0.87);
    float3 stripeColor = float3(0.28, 0.32, 0.38);
    float3 accentVein  = float3(0.65, 0.53, 0.36);

    float3 col = lerp(stripeColor, baseColor, primaryVein);
    col = lerp(col, accentVein, fineVein * 0.65);
    return col;
}

// 3D Signed Distance Function (Sphere + Pedestal)
float map(float3 p)
{
    // Slow rotation over time
    float a = time * 0.4;
    float s = sin(a), c = cos(a);
    float3 rp = float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);

    float sphere = length(rp - float3(0.0, 0.15, 0.0)) - 1.05;
    float floorPlane = p.y + 1.0;
    return min(sphere, floorPlane);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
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
        float3 ro = float3(0.0, 0.35, 3.0);
        float3 rd = normalize(float3(uv, -1.4));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float d = map(ro + rd * t);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 20.0) break;
        }

        float3 bg = lerp(float3(0.08, 0.09, 0.11), float3(0.16, 0.18, 0.22), uv.y + 0.5);
        if (!hit) return float4(bg, 1.0);

        float3 pp = ro + rd * t;
        float3 n = calcNormal(pp);
        float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
        float3 viewDir = -rd;

        // Rotate sample position with object so marble texture sticks to surface
        float a = time * 0.4;
        float s = sin(a), c = cos(a);
        float3 localP = float3(c * pp.x + s * pp.z, pp.y, -s * pp.x + c * pp.z);

        // Choose material (Sphere vs Floor)
        float3 albedo = (pp.y < -0.99) 
            ? float3(0.18, 0.19, 0.21) * (0.8 + 0.2 * stripedMarble(pp * 0.5).r)
            : stripedMarble(localP);

        // Blinn-Phong Lighting + Fresnel Rim
        float diff = max(dot(n, lightDir), 0.0);
        float3 halfVec = normalize(lightDir + viewDir);
        float spec = pow(max(dot(n, halfVec), 0.0), 64.0); // Polished marble gloss
        float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

        float3 color = albedo * (0.18 + 0.82 * diff) 
                    + float3(1.0, 0.98, 0.95) * spec * 0.45 
                    + bg * fresnel * 0.25;

        // Distance fog
        color = lerp(color, bg, smoothstep(5.0, 18.0, t));
        return float4(color, 1.0);
	});
}
