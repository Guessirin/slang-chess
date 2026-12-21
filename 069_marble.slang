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

// --- 3D Hash & Value Noise ---
float hash(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float3 x)
{
    float3 i = floor(x);
    float3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0, 0, 0)), hash(i + float3(1, 0, 0)), f.x),
             lerp(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x),
             lerp(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y),
        f.z);
}

// --- Fractional Brownian Motion (fBM) ---
float fbm(float3 p)
{
    float v = 0.0;
    float a = 0.5;
    float3 shift = float3(100.0);
    for (int i = 0; i < 5; ++i)
    {
        v += a * noise(p);
        p = p * 2.02 + shift;
        a *= 0.5;
    }
    return v;
}

// --- Signed Distance Functions ---
float sdSphere(float3 p, float s)
{
    return length(p) - s;
}

// Domain-warped SDF for swirling smoke ribbons
float sdSmoke(float3 p, float time)
{
    float3 q = p;
    // Rotate around Y axis
    float c = cos(time * 0.4);
    float s = sin(time * 0.4);
    q.xz = mul(float2x2(c, -s, s, c), q.xz);

    // Rising upward drift + turbulence warp
    float3 warp = float3(
        fbm(q * 1.4 - float3(0.0, time * 0.6, 0.0)),
        fbm(q * 1.4 + float3(5.2, -time * 0.5, 1.3)),
        fbm(q * 1.4 + float3(2.1, -time * 0.7, 8.4))
    );

    float3 warpedP = q + (warp - 0.5) * 1.15;
    // Hollow torus-like shell around the marble sphere
    float ring = length(float2(length(warpedP.xz) - 1.35, warpedP.y * 0.75)) - 0.35;
    float wisps = fbm(warpedP * 2.5 - float3(0.0, time * 0.9, 0.0)) - 0.48;
    return max(ring, wisps * 0.65);
}

// Scene map: returns float2(distance, materialID)
// ID 1.0 = Marble Sphere, ID 2.0 = Smoke
float2 mapScene(float3 p, float time)
{
    float dMarble = sdSphere(p, 0.85);
    float dSmoke = sdSmoke(p, time);

    if (dMarble < dSmoke)
        return float2(dMarble, 1.0);
    else
        return float2(dSmoke, 2.0);
}

float3 calcNormal(float3 p, float time)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
    ));
}

// --- Procedural 3D Marble Texture ---
float3 getMarbleColor(float3 p)
{
    float3 q = p * 2.4;
    float turbulence = fbm(q + fbm(q * 1.8));
    // Sine wave veining distorted by 3D fBM
    float veins = sin(q.x * 3.5 + q.y * 2.0 + turbulence * 6.5);
    veins = smoothstep(-0.2, 0.85, veins);

    float3 baseStone = float3(0.92, 0.91, 0.89);   // Carrara white
    float3 darkVein  = float3(0.22, 0.25, 0.30);   // Slate grey-blue
    float3 goldFleck = float3(0.75, 0.60, 0.35);   // Subtle mineral accent

    float3 col = lerp(darkVein, baseStone, veins);
    float goldMask = smoothstep(0.92, 0.98, fbm(p * 8.0));
    return lerp(col, goldFleck, goldMask * 0.6);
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
        float3 ro = float3(0.0, 0.2, 3.2);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop with volumetric smoke accumulation
        float t = 0.0;
        float3 smokeAccum = float3(0.0);
        float smokeAlpha = 0.0;
        bool hitMarble = false;
        float3 hitPos = float3(0.0);

        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float dMarble = sdSphere(p, 0.85);
            float dSmoke = sdSmoke(p, time);

            // Soft volumetric accumulation when passing near/through smoke SDF
            if (dSmoke < 0.08 && smokeAlpha < 0.95)
            {
                float density = clamp((0.08 - dSmoke) * 0.35, 0.0, 0.12);
                float heightFade = smoothstep(1.6, -1.0, p.y);
                float3 smokeCol = lerp(float3(0.45, 0.50, 0.58), float3(0.85, 0.88, 0.92), heightFade);
                smokeAccum += (1.0 - smokeAlpha) * smokeCol * density;
                smokeAlpha += (1.0 - smokeAlpha) * density;
            }

            // Solid marble intersection
            if (dMarble < 0.001)
            {
                hitMarble = true;
                hitPos = p;
                break;
            }

            // Step conservatively through smoke field, faster in empty space
            float stepDist = min(dMarble, max(abs(dSmoke) * 0.5, 0.03));
            t += stepDist;
            if (t > 8.0) break;
        }

        // Background gradient
        float3 bgCol = lerp(float3(0.06, 0.07, 0.09), float3(0.14, 0.16, 0.20), uv.y + 0.5);
        float3 finalCol = bgCol;

        if (hitMarble)
        {
            // Slowly rotate the marble sample point so veins are dynamic
            float rot = time * 0.25;
            float3 sampleP = hitPos;
            sampleP.xz = mul(float2x2(cos(rot), -sin(rot), sin(rot), cos(rot)), sampleP.xz);

            float3 n = normalize(hitPos);
            float3 lightDir = normalize(float3(0.7, 0.8, 0.6));
            float3 viewDir = -rd;
            float3 halfDir = normalize(lightDir + viewDir);

            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfDir), 0.0), 64.0);
            float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            float3 albedo = getMarbleColor(sampleP);
            finalCol = albedo * (diff * 0.85 + 0.18) + float3(0.9, 0.95, 1.0) * spec * 0.45 + float3(0.3, 0.35, 0.45) * fresnel;
        }

        // Composite accumulated smoke over the marble/background
        finalCol = finalCol * (1.0 - smokeAlpha) + smokeAccum;

        // Gamma correction
        finalCol = pow(saturate(finalCol), float3(1.0 / 2.2));
        return float4(finalCol, 1.0);
	});
}
