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

float fbm(float3 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++)
    {
        v += a * noise3D(p);
        p = p * 2.03 + float3(1.7, 9.2, 5.4);
        a *= 0.5;
    }
    return v;
}

float3 getMarbleColor(float3 p)
{
    // Domain-warped turbulence for natural veining
    float turb = fbm(p * 2.2);
    float fine = fbm(p * 8.0 + turb * 2.0);
    float veinPattern = sin((p.x * 2.5 + p.y * 1.5 + p.z * 2.0) + turb * 6.5);
    
    // Sharp dark mineral veins vs. creamy stone base
    float vein = smoothstep(-0.25, 0.85, veinPattern);
    float goldAccent = smoothstep(0.92, 0.99, abs(veinPattern));

    float3 darkVein  = float3(0.12, 0.14, 0.17);
    float3 whiteBase = float3(0.93, 0.91, 0.88);
    float3 warmGold  = float3(0.75, 0.58, 0.32);

    float3 col = lerp(darkVein, whiteBase, vein);
    col = lerp(col, warmGold, goldAccent * 0.45);
    col *= 0.9 + 0.2 * fine;
    return col;
}

// --- 3D Signed Distance Function (Capsule / Rounded Line) ---

float sdLine3D(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float mapScene(float3 p)
{
    float t = time;
    
    // Rotate the 3D line endpoints slowly over time
    float c = cos(t * 0.6);
    float s = sin(t * 0.6);
    float3 a = float3(-0.75 * c, -0.55, -0.75 * s);
    float3 b = float3( 0.75 * c,  0.55,  0.75 * s);

    return sdLine3D(p, a, b, 0.26);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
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

        // Camera setup
        float3 ro = float3(0.0, 0.1, 2.3);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarch loop
        float t = 0.0;
        float d = 0.0;
        bool hit = false;

        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            d = mapScene(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0)
                break;
        }

        float3 color = float3(0.06, 0.07, 0.09); // Dark studio background

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;
            float3 lightDir = normalize(float3(0.7, 0.9, 0.6));
            float3 halfVec  = normalize(lightDir + v);

            // Rotate sample coordinates with the line so the marble texture stays anchored to the object
            float ang = time * 0.6;
            float3 localP = float3(
                p.x * cos(ang) - p.z * sin(ang),
                p.y,
                p.x * sin(ang) + p.z * cos(ang)
            );

            float3 albedo = getMarbleColor(localP * 1.8);

            // Lighting (Diffuse + Polished Specular + Fresnel rim)
            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfVec), 0.0), 64.0);
            float fresnel = pow(1.0 - max(dot(n, v), 0.0), 4.0);
            float ambient = 0.25 + 0.15 * n.y;

            color = albedo * (ambient + diff * 0.85) + float3(1.0) * (spec * 0.45 + fresnel * 0.15);
        }

        // Gamma correction & output
        color = pow(saturate(color), 1.0 / 2.2);
        return float4(color, 1.0);
	});
}
