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

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// Capsule / tapered segment SDF
float sdCapsule(float3 p, float3 a, float3 b, float r1, float r2)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - lerp(r1, r2, h);
}

// Ellipsoid SDF
float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

// 3D Chess Knight SDF with Mane & Eyes
// Returns float2(signedDistance, materialID)
float2 mapKnight(float3 p)
{
    // 1. Pedestal Base
    float dBase1 = length(float2(max(length(p.xz) - 0.55, 0.0), p.y + 0.90)) - 0.05;
    float dBase2 = length(float2(max(length(p.xz) - 0.45, 0.0), p.y + 0.78)) - 0.04;
    float dBody = smin(dBase1, dBase2, 0.03);

    // 2. Arched Neck & Chest
    float dChest = sdCapsule(p, float3(0.0, -0.72, -0.04), float3(0.0, -0.10, -0.14), 0.34, 0.22);
    float dNeck  = sdCapsule(p, float3(0.0, -0.10, -0.14), float3(0.0,  0.42, -0.02), 0.22, 0.16);
    dBody = smin(dBody, dChest, 0.06);
    dBody = smin(dBody, dNeck, 0.08);

    // 3. Head, Snout & Ears
    float dHead  = sdEllipsoid(p - float3(0.0, 0.45, 0.06), float3(0.16, 0.18, 0.22));
    float dSnout = sdCapsule(p, float3(0.0, 0.43, 0.10), float3(0.0, 0.26, 0.42), 0.14, 0.09);
    dBody = smin(dBody, dHead, 0.06);
    dBody = smin(dBody, dSnout, 0.05);

    // Symmetrical Ears
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float dEar = sdCapsule(pSym, float3(0.09, 0.58, -0.02), float3(0.11, 0.76, -0.06), 0.045, 0.015);
    dBody = smin(dBody, dEar, 0.03);

    // 4. Sculpted Mane (Ridged spine + wave-like hair locks down the back of the neck)
    float dManeSpine = sdCapsule(p, float3(0.0, -0.45, -0.24), float3(0.0, 0.56, -0.12), 0.08, 0.05);
    float maneWave = sin(p.y * 28.0 + p.z * 10.0) * 0.018;
    float dManeLocks = sdCapsule(p, float3(0.0, -0.35, -0.27), float3(0.0, 0.50, -0.16), 0.11, 0.07) + maneWave;
    float dMane = smin(dManeSpine, dManeLocks, 0.04);

    // 5. Eyes (Brow ridge + recessed eye socket + eyeball sphere)
    float dBrow = sdEllipsoid(pSym - float3(0.13, 0.50, 0.13), float3(0.04, 0.03, 0.07));
    dBody = smin(dBody, dBrow, 0.02);

    float dSocket = length(pSym - float3(0.135, 0.46, 0.14)) - 0.042;
    dBody = max(dBody, -dSocket); // Carve eye socket out of the head

    float dEye = length(pSym - float3(0.125, 0.46, 0.14)) - 0.032; // Eyeball inside socket

    // Combine materials: 1 = Ivory/Marble Body, 2 = Dark Mane, 3 = Glossy Eye
    float2 res = float2(dBody, 1.0);
    if (dMane < res.x) res = float2(dMane, 2.0);
    if (dEye  < res.x) res = float2(dEye,  3.0);

    return res;
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapKnight(p + e.xyy).x - mapKnight(p - e.xyy).x,
        mapKnight(p + e.yxy).x - mapKnight(p - e.yxy).x,
        mapKnight(p + e.yyx).x - mapKnight(p - e.yyx).x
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

        // Orbiting camera
        float angle = time * 0.7 + 0.6;
        float3 ro = float3(sin(angle) * 2.1, 0.15, cos(angle) * 2.1);
        float3 ta = float3(0.0, -0.05, 0.04);

        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Raymarching loop
        float t = 0.0;
        float mat = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float2 h = mapKnight(ro + rd * t);
            if (h.x < 0.001)
            {
                mat = h.y;
                break;
            }
            t += h.x;
            if (t > 6.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.22, 0.26, 0.34), uv.y * 0.5 + 0.5);

        if (mat > 0.5)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.7, 0.9, 0.6));

            float diff = max(dot(nor, lightDir), 0.0);
            float amb  = 0.25 + 0.25 * nor.y;
            float spec = pow(max(dot(reflect(-lightDir, nor), -rd), 0.0), 32.0);

            // Assign material colors
            float3 baseCol = float3(0.92, 0.88, 0.80); // Ivory body
            if (mat > 1.5 && mat < 2.5)
                baseCol = float3(0.25, 0.22, 0.20);    // Darker sculpted mane
            else if (mat > 2.5)
            {
                baseCol = float3(0.04, 0.04, 0.05);    // Dark glossy eye
                spec *= 2.5;
            }

            col = baseCol * (diff * 0.85 + amb) + float3(1.0) * spec * 0.35;
        }

        return float4(pow(col, float3(1.0 / 2.2)), 1.0);
	});
}
