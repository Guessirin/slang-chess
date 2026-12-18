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

float sdSphere(float3 p, float r)
{
    return length(p) - r;
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float2 q = float2(length(p.xz), p.y);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k)
{
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- 3D Chess Knight SDF ---

float sdKnight(float3 p)
{
    // 1. Pedestal Base (stacked rings & tapered column)
    float base1 = sdCappedCylinder(p - float3(0.0, -1.10, 0.0), 0.08, 0.62) - 0.02;
    float base2 = sdCappedCylinder(p - float3(0.0, -0.96, 0.0), 0.06, 0.54) - 0.02;
    float collar = sdRoundCone(p - float3(0.0, -0.88, 0.0), 0.48, 0.34, 0.25);
    float ring = sdCappedCylinder(p - float3(0.0, -0.60, 0.0), 0.03, 0.38) - 0.015;
    
    float dBase = opSmoothUnion(base1, base2, 0.03);
    dBase = opSmoothUnion(dBase, collar, 0.04);
    dBase = opSmoothUnion(dBase, ring, 0.02);

    // 2. Chest & Arched Neck
    float chest = sdEllipsoid(p - float3(0.0, -0.32, 0.04), float3(0.32, 0.34, 0.38));
    float neck = sdCapsule(p, float3(0.0, -0.35, 0.05), float3(0.0, 0.48, -0.10), 0.24);
    // Taper neck slightly toward the top
    neck += (p.y * 0.08);

    float dBody = opSmoothUnion(dBase, chest, 0.08);
    dBody = opSmoothUnion(dBody, neck, 0.12);

    // 3. Head & Muzzle (extending forward along +Z)
    float cranium = sdSphere(p - float3(0.0, 0.55, -0.02), 0.23);
    float snout = sdCapsule(p, float3(0.0, 0.54, 0.02), float3(0.0, 0.30, 0.46), 0.14);
    // Taper snout tip
    snout += max(0.0, p.z - 0.1) * 0.12;
    
    float dHead = opSmoothUnion(cranium, snout, 0.09);
    dBody = opSmoothUnion(dBody, dHead, 0.07);

    // 4. Symmetric Details (Ears, Eyes, Nostrils)
    float3 symP = float3(abs(p.x), p.y, p.z);

    // Pointed Ears
    float ear = sdCapsule(symP, float3(0.11, 0.68, -0.08), float3(0.14, 0.92, -0.04), 0.055);
    ear += max(0.0, symP.y - 0.72) * 0.18;
    dBody = opSmoothUnion(dBody, ear, 0.04);

    // Carved Eye Sockets
    float eyeSocket = sdSphere(symP - float3(0.15, 0.58, 0.12), 0.055);
    dBody = opSmoothSubtraction(eyeSocket, dBody, 0.02);

    // Carved Nostrils
    float nostril = sdSphere(symP - float3(0.06, 0.33, 0.48), 0.035);
    dBody = opSmoothSubtraction(nostril, dBody, 0.015);

    // 5. Dorsal Mane Ridge along the back of the neck
    float mane = sdCapsule(p, float3(0.0, 0.74, -0.16), float3(0.0, -0.35, -0.26), 0.07);
    // Add subtle ridges along the mane
    mane -= 0.012 * sin(p.y * 32.0);
    dBody = opSmoothUnion(dBody, mane, 0.05);

    // 6. Mouth Cleft
    float mouth = sdCapsule(p, float3(-0.15, 0.25, 0.34), float3(0.15, 0.25, 0.34), 0.018);
    dBody = opSmoothSubtraction(mouth, dBody, 0.01);

    return dBody;
}

// Scene Map: Returns float2(distance, materialID)
float2 mapScene(float3 p)
{
    float knightDist = sdKnight(p);
    float floorDist = p.y + 1.20; // Plane at y = -1.20

    if (knightDist < floorDist)
        return float2(knightDist, 1.0);
    else
        return float2(floorDist, 2.0);
}

// --- Raymarching & Lighting ---

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float tmax)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.02, 0.2);
        if (res < 0.005 || t > tmax) break;
    }
    return clamp(res, 0.0, 1.0);
}

float calcAO(float3 pos, float3 nor)
{
    float occ = 0.0;
    float sca = 1.0;
    for (int i = 0; i < 5; i++)
    {
        float h = 0.02 + 0.12 * float(i) / 4.0;
        float d = mapScene(pos + h * nor).x;
        occ += (h - d) * sca;
        sca *= 0.85;
    }
    return clamp(1.0 - 2.5 * occ, 0.0, 1.0);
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

        // Orbiting Camera
        float angle = time * 0.6 + 0.65;
        float camDist = 3.4;
        float3 ro = float3(sin(angle) * camDist, 0.45, cos(angle) * camDist);
        float3 ta = float3(0.0, -0.15, 0.05);

        // Camera matrix
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = normalize(cross(uu, ww));
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Raymarch loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 128; i++)
        {
            float3 pos = ro + rd * t;
            float2 res = mapScene(pos);
            if (res.x < 0.001)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 20.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.28), uv.y + 0.5);

        if (matID > 0.5)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));

            // Base material colors
            float3 albedo = float3(0.92, 0.88, 0.80); // Ivory Knight
            if (matID > 1.5)
            {
                // Checkered Board Floor
                float2 grid = floor(pos.xz * 1.1);
                float checker = fmod(abs(grid.x + grid.y), 2.0);
                albedo = lerp(float3(0.18, 0.20, 0.24), float3(0.75, 0.76, 0.78), checker);
            }

            // Lighting components
            float diff = max(dot(nor, lightDir), 0.0);
            float shadow = calcSoftShadow(pos + nor * 0.002, lightDir, 0.01, 5.0);
            float ao = calcAO(pos, nor);
            float rim = pow(1.0 - max(dot(nor, -rd), 0.0), 3.0);

            // Specular highlight
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);

            col = albedo * (diff * shadow * 0.85 + 0.18 * ao);
            col += float3(1.0, 0.96, 0.90) * spec * shadow * 0.35;
            col += float3(0.25, 0.35, 0.50) * rim * ao * 0.3;

            // Distance fog on the floor
            if (matID > 1.5)
            {
                float fog = 1.0 - exp(-0.015 * t * t);
                col = lerp(col, float3(0.08, 0.10, 0.14), fog);
            }
        }

        // Gamma correction
        col = pow(clamp(col, 0.0, 1.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
