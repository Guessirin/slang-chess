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

// Smooth minimum to blend organic shapes (neck, snout, and mane)
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// 3D Capsule / Line Segment SDF
float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

// 3D Round Box SDF (used for flat, stylized mane plates)
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

// 3D Capped Cylinder SDF (used for the pedestal base)
float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// 2D Rotation helper
float2 rot2D(float2 p, float a)
{
    float s = sin(a), c = cos(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Combined Knight + Mane SDF
// Returns float2(signedDistance, materialID)
float2 mapKnight(float3 p)
{
    // Rotate slowly over time using playground's built-in uniform
    p.xz = rot2D(p.xz, time * 0.6);

    // 1. Pedestal Base
    float base1 = sdCappedCylinder(p - float3(0.0, -0.85, 0.0), 0.08, 0.58);
    float base2 = sdCappedCylinder(p - float3(0.0, -0.72, 0.0), 0.06, 0.46);
    float collar = sdCappedCylinder(p - float3(0.0, -0.60, 0.0), 0.05, 0.36);
    float dBase = min(min(base1, base2), collar);

    // 2. Arched Neck & Chest
    float neck = sdCapsule(p, float3(0.0, -0.58, 0.05), float3(0.0, 0.25, -0.10), 0.27);
    float chest = sdCapsule(p, float3(0.0, -0.45, 0.14), float3(0.0, 0.05, 0.12), 0.23);
    float dBody = smin(neck, chest, 0.14);

    // 3. Head & Snout
    float cranium = sdCapsule(p, float3(0.0, 0.22, -0.08), float3(0.0, 0.42, 0.02), 0.21);
    float snout = sdCapsule(p, float3(0.0, 0.32, 0.04), float3(0.0, 0.18, 0.44), 0.14);
    float dHead = smin(cranium, snout, 0.10);
    dBody = smin(dBody, dHead, 0.08);

    // 4. Ears (symmetric on X)
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(pSym, float3(0.11, 0.44, -0.04), float3(0.14, 0.64, -0.10), 0.045);
    dBody = smin(dBody, ear, 0.04);

    // 5. Sculpted Mane Ridge (running down the back of the neck)
    float dMane = 1e5;
    for (int i = 0; i < 6; i++)
    {
        float t = float(i) / 5.0; // 0 = top of head, 1 = lower neck
        float3 manePos = float3(
            0.0,
            lerp(0.45, -0.45, t),
            lerp(-0.18, -0.32, t) - sin(t * 3.14159) * 0.08
        );

        float3 q = p - manePos;
        // Tilt each mane tuft slightly downward
        q.yz = rot2D(q.yz, lerp(0.55, 0.15, t));

        // Add subtle ridged notches along the mane spine
        float tuft = sdRoundBox(q, float3(0.045, 0.085, 0.12), 0.025);
        dMane = smin(dMane, tuft, 0.04);
    }

    // Blend the mane smoothly into the back of the neck, keeping distinct material ID
    float dKnight = smin(min(dBase, dBody), dMane, 0.035);
    float matID = (dMane < dBody - 0.005) ? 2.0 : 1.0;

    // Ground plane
    float dFloor = p.y + 0.93;
    if (dFloor < dKnight)
        return float2(dFloor, 0.0);

    return float2(dKnight, matID);
}

// Central-difference surface normal
float3 calcNormal(float3 p)
{
    const float eps = 0.0015;
    float2 e = float2(1.0, -1.0) * 0.5773;
    return normalize(
        e.xyy * mapKnight(p + e.xyy * eps).x +
        e.yyx * mapKnight(p + e.yyx * eps).x +
        e.yxy * mapKnight(p + e.yxy * eps).x +
        e.xxx * mapKnight(p + e.xxx * eps).x
    );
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
        float3 ro = float3(0.0, 0.1, 2.35);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        float matID = -1.0;
        for (int i = 0; i < 96; i++)
        {
            float2 res = mapKnight(ro + rd * t);
            if (res.x < 0.001)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 10.0)
                break;
        }

        // Sky / background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.22, 0.26, 0.34), uv.y + 0.5);

        if (matID >= 0.0)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            float3 viewDir = -rd;

            // Material colors: Floor (0), Ivory Body (1), Highlighted Mane (2)
            float3 baseCol = float3(0.18, 0.20, 0.24);
            if (matID == 1.0)
                baseCol = float3(0.90, 0.86, 0.78);
            else if (matID == 2.0)
                baseCol = float3(0.76, 0.68, 0.54);

            // Diffuse + Specular + Rim lighting
            float diff = max(dot(nor, lightDir), 0.0);
            float3 halfVec = normalize(lightDir + viewDir);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);
            float rim = pow(1.0 - max(dot(nor, viewDir), 0.0), 3.0);

            col = baseCol * (0.22 + 0.78 * diff) + float3(0.35) * spec + float3(0.15, 0.18, 0.25) * rim;
        }

        // Gamma correction & output via rendering module
        col = pow(saturate(col), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
