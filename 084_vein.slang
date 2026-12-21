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

// 3D hash and value noise for procedural marble turbulence
float hash31(float3 p)
{
    p = frac(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return frac((p.x + p.y) * p.z);
}

float noise3D(float3 x)
{
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash31(i + float3(0, 0, 0)), hash31(i + float3(1, 0, 0)), f.x),
             lerp(hash31(i + float3(0, 1, 0)), hash31(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash31(i + float3(0, 0, 1)), hash31(i + float3(1, 0, 1)), f.x),
             lerp(hash31(i + float3(0, 1, 1)), hash31(i + float3(1, 1, 1)), f.x), f.y),
        f.z
    );
}

// Fractional Brownian Motion (fBm) to distort vein paths
float fbm(float3 p)
{
    float value = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 5; i++)
    {
        value += amp * noise3D(p);
        p = p * 2.03 + float3(0.17, 0.31, 0.23);
        amp *= 0.5;
    }
    return value;
}

// 3D Signed Distance Function (Rounded Box / Pedestal)
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

float mapScene(float3 p)
{
    return sdRoundBox(p, float3(0.85, 0.85, 0.85), 0.15);
}

// Estimate surface normal via central differences
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    return normalize(float3(
        mapScene(p + float3(eps, 0, 0)) - mapScene(p - float3(eps, 0, 0)),
        mapScene(p + float3(0, eps, 0)) - mapScene(p - float3(0, eps, 0)),
        mapScene(p + float3(0, 0, eps)) - mapScene(p - float3(0, 0, eps))
    ));
}

// Procedural 3D vein color blending
float3 getMarbleColor(float3 p)
{
    float3 base_col = float3(0.93, 0.92, 0.89); // Warm off-white stone
    float3 vein_col = float3(0.16, 0.19, 0.23); // Dark slate/charcoal vein
    float3 gold_col = float3(0.72, 0.58, 0.32); // Subtle warm mineral accent

    // Domain-warped sine wave for primary veins
    float warp = fbm(p * 2.4);
    float primary_wave = abs(sin((p.x * 2.5 + p.y * 1.8 + p.z * 1.2) + warp * 5.5));
    float vein_mask = pow(1.0 - smoothstep(0.0, 0.22, primary_wave), 2.5);

    // Secondary fine mineral veins
    float secondary_wave = abs(sin((p.z * 4.0 - p.x * 3.0) + fbm(p * 5.0) * 4.0));
    float fine_mask = pow(1.0 - smoothstep(0.0, 0.08, secondary_wave), 3.0);

    float3 col = lerp(base_col, vein_col, vein_mask * 0.85);
    col = lerp(col, gold_col, fine_mask * 0.35);
    return col;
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
        float3 ro = float3(1.9, 1.4, 2.3);
        float3 target = float3(0.0, 0.0, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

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
            if (t > 10.0) break;
            t += d;
        }

        // Background color
        float3 col = float3(0.12, 0.13, 0.15);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.9, 0.5));

            float3 albedo = getMarbleColor(p);
            float diff = max(dot(n, lightDir), 0.0);
            float amb = 0.25;

            // Specular highlight for polished stone look
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 48.0);

            col = albedo * (diff + amb) + float3(1.0, 0.98, 0.95) * spec * 0.35;
        }

        return float4(pow(saturate(col), 1.0 / 2.2), 1.0);
	});
}
