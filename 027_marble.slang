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

// 3D hash and value noise for procedural marble veining
float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float3 x)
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
    for (int i = 0; i < 5; ++i)
    {
        v += a * noise(p);
        p = p * 2.02 + float3(0.13, 0.27, 0.41);
        a *= 0.5;
    }
    return v;
}

// 3D Signed Distance Function for the marble sphere
float sdSphere(float3 p, float radius)
{
    return length(p) - radius;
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

// Procedural marble pattern using domain turbulence
float3 getMarbleColor(float3 p)
{
    float turbulence = fbm(p * 2.5);
    float vein = sin((p.x * 3.0 + p.y * 2.0) + turbulence * 6.5);
    vein = smoothstep(-0.2, 0.85, vein);

    float3 darkVein = float3(0.18, 0.20, 0.24);
    float3 baseStone = float3(0.93, 0.92, 0.90);
    float3 goldAccent = float3(0.75, 0.62, 0.42);

    float goldMask = smoothstep(0.88, 0.98, fbm(p * 5.0 + 3.1));
    float3 albedo = lerp(darkVein, baseStone, vein);
    return lerp(albedo, goldAccent, goldMask * 0.45);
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

        // Orbiting camera
        float angle = time * 0.4;
        float3 ro = float3(2.6 * sin(angle), 0.6, 2.6 * cos(angle));
        float3 ta = float3(0.0, 0.0, 0.0);

        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.5 * cw);

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 80; ++i)
        {
            float3 pos = ro + rd * t;
            float d = mapScene(pos);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0)
                break;
        }

        float3 color = float3(0.08, 0.09, 0.11); // Dark studio backdrop

        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 normal = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            float3 viewDir = -rd;
            float3 halfDir = normalize(lightDir + viewDir);

            float3 albedo = getMarbleColor(pos);

            // Diffuse + polished marble specular + Fresnel rim
            float diff = max(dot(normal, lightDir), 0.0);
            float spec = pow(max(dot(normal, halfDir), 0.0), 64.0);
            float fresnel = pow(1.0 - max(dot(normal, viewDir), 0.0), 4.0);

            float3 ambient = albedo * 0.22;
            color = ambient + albedo * diff * 0.85 + float3(1.0) * spec * 0.55 + float3(0.6, 0.7, 0.8) * fresnel * 0.2;
        }

        // Gamma correction
        color = pow(saturate(color), 1.0 / 2.2);
        return float4(color, 1.0);
	});
}
