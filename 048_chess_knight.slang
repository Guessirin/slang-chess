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

struct HitInfo
{
    float dist;
    int matID; // 0 = Sky, 1 = Board, 2 = Knight Body, 3 = Mane, 4 = Eye Sclera, 5 = Eye Pupil
};

// --- Math & SDF Primitives ---

float2x2 rot(float a)
{
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

float sdSphere(float3 p, float s)
{
    return length(p) - s;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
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

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k)
{
    return -smin(-a, -b, k);
}

HitInfo opU(HitInfo d1, HitInfo d2)
{
    return (d1.dist < d2.dist) ? d1 : d2;
}

// --- Chess Knight SDF (Base + Head + Eyes + Flowing Mane) ---

HitInfo mapKnight(float3 p)
{
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);
    
    // 1. Pedestal Base
    float base = sdRoundCone(p - float3(0.0, 0.0, 0.0), 0.58, 0.52, 0.14);
    float collar1 = sdRoundCone(p - float3(0.0, 0.14, 0.0), 0.50, 0.42, 0.10);
    float collar2 = sdRoundCone(p - float3(0.0, 0.24, 0.0), 0.44, 0.36, 0.08);
    float dBody = smin(base, collar1, 0.02);
    dBody = smin(dBody, collar2, 0.02);

    // 2. Arched Neck & Chest
    float neck = sdCapsule(p, float3(0.0, 0.28, -0.04), float3(0.0, 1.08, -0.14), 0.30);
    float chest = sdEllipsoid(p - float3(0.0, 0.58, 0.10), float3(0.30, 0.36, 0.34));
    dBody = smin(dBody, neck, 0.08);
    dBody = smin(dBody, chest, 0.10);

    // 3. Head, Snout & Brow
    float cranium = sdSphere(p - float3(0.0, 1.16, -0.05), 0.27);
    float muzzle = sdCapsule(p, float3(0.0, 1.12, 0.04), float3(0.0, 0.94, 0.44), 0.17);
    // Taper the muzzle tip slightly
    float snoutTip = sdSphere(p - float3(0.0, 0.92, 0.46), 0.14);
    float head = smin(cranium, muzzle, 0.08);
    head = smin(head, snoutTip, 0.05);
    dBody = smin(dBody, head, 0.06);

    // Symmetrical X coordinate for paired features (ears, nostrils, eyes)
    float3 symP = float3(abs(p.x), p.y, p.z);

    // 4. Sculpted Ears
    float ear = sdCapsule(symP, float3(0.11, 1.32, -0.12), float3(0.15, 1.56, -0.18), 0.045);
    dBody = smin(dBody, ear, 0.03);

    // 5. Carve Eye Sockets & Nostrils
    float3 eyePos = float3(0.19, 1.15, 0.11);
    float socketCut = sdSphere(symP - eyePos, 0.078);
    float nostrilCut = sdSphere(symP - float3(0.075, 0.95, 0.55), 0.032);
    float mouthCut = sdCapsule(p, float3(-0.15, 0.87, 0.36), float3(0.15, 0.87, 0.36), 0.018);

    dBody = smax(dBody, -socketCut, 0.025);
    dBody = smax(dBody, -nostrilCut, 0.015);
    dBody = smax(dBody, -mouthCut, 0.012);

    // Brow ridge above eye
    float brow = sdCapsule(symP, float3(0.12, 1.23, 0.06), float3(0.21, 1.20, 0.17), 0.032);
    dBody = smin(dBody, brow, 0.02);

    HitInfo res = { dBody, 2 };

    // 6. Eyeballs & Pupils (Seated inside the carved sockets)
    float3 eyeballCenter = eyePos - float3(0.02, 0.0, 0.01);
    float dEyeball = sdSphere(symP - eyeballCenter, 0.056);
    float dPupil = sdSphere(symP - (eyeballCenter + float3(0.025, 0.005, 0.035)), 0.028);

    res = opU(res, { dEyeball, 4 });
    res = opU(res, { dPupil, 5 });

    // 7. Layered Flowing Mane along the back of the neck
    float dMane = 1e5;
    for (int i = 0; i < 6; i++)
    {
        float t = float(i) / 5.0;
        // Follow the curve of the neck from crown down to base
        float y = lerp(1.36, 0.36, t);
        float z = lerp(-0.20, -0.32, t) - sin(t * 3.14159) * 0.06;

        // Wave motion in the mane locks
        float wave = sin(t * 7.0 + p.y * 6.0) * 0.025;
        float3 lockStart = float3(0.0, y, z + 0.06);
        float3 lockEnd   = float3(wave, y - 0.14, z - 0.14 - (1.0 - t) * 0.06);
        float radius     = lerp(0.085, 0.115, sin(t * 3.14159));

        float lockSeg = sdCapsule(p, lockStart, lockEnd, radius);
        // Carve subtle hair grooves along the mane
        lockSeg += sin(p.x * 45.0 + p.y * 20.0) * 0.004;

        dMane = smin(dMane, lockSeg, 0.045);
    }

    res = opU(res, { dMane, 3 });
    return res;
}

HitInfo mapScene(float3 p)
{
    // Ground chessboard plane at y = 0
    HitInfo board = { p.y, 1 };
    HitInfo knight = mapKnight(p);
    return opU(board, knight);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).dist - mapScene(p - e.xyy).dist,
        mapScene(p + e.yxy).dist - mapScene(p - e.yxy).dist,
        mapScene(p + e.yyx).dist - mapScene(p - e.yyx).dist
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float k)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 32 && t < maxt; i++)
    {
        float h = mapScene(ro + rd * t).dist;
        res = min(res, k * h / t);
        t += clamp(h, 0.02, 0.15);
        if (res < 0.001) break;
    }
    return clamp(res, 0.0, 1.0);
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

        // Camera setup: 3/4 profile view to showcase both the eye and the mane
        float3 target = float3(0.0, 0.78, 0.02);
        float3 ro = float3(1.85, 1.25, 1.55);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        int matID = 0;
        for (int i = 0; i < 110; i++)
        {
            HitInfo hit = mapScene(ro + rd * t);
            if (hit.dist < 0.001)
            {
                matID = hit.matID;
                break;
            }
            t += hit.dist;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.28), uv.y + 0.5);

        if (matID > 0)
        {
            float3 pos = ro + rd * t;
            float3 n = calcNormal(pos);
            float3 lightDir = normalize(float3(1.2, 2.0, 1.4));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            float diff = max(dot(n, lightDir), 0.0);
            float shadow = calcSoftShadow(pos + n * 0.003, lightDir, 0.02, 4.0, 12.0);
            float spec = pow(max(dot(n, halfVec), 0.0), 48.0);
            float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            float3 albedo = float3(0.8);
            float specStrength = 0.35;

            if (matID == 1) // Chessboard tiles
            {
                float2 tile = floor(pos.xz * 1.1);
                float checker = fmod(abs(tile.x + tile.y), 2.0);
                albedo = lerp(float3(0.16, 0.17, 0.20), float3(0.78, 0.76, 0.72), checker);
                specStrength = 0.2;
            }
            else if (matID == 2) // Knight Body (Polished Ivory / Maple Wood)
            {
                albedo = float3(0.88, 0.80, 0.66);
                specStrength = 0.45;
            }
            else if (matID == 3) // Flowing Mane (Dark Walnut / Ebony Accent)
            {
                albedo = float3(0.24, 0.16, 0.12);
                specStrength = 0.55;
            }
            else if (matID == 4) // Eye Sclera (Glossy White)
            {
                albedo = float3(0.96, 0.96, 0.98);
                specStrength = 0.9;
            }
            else if (matID == 5) // Eye Iris / Pupil (Amber Gold)
            {
                albedo = float3(0.85, 0.45, 0.08);
                specStrength = 1.0;
            }

            float3 ambient = float3(0.22, 0.25, 0.30) * albedo;
            col = ambient + (albedo * diff + spec * specStrength) * shadow;
            col += fresnel * float3(0.25, 0.30, 0.40) * 0.35; // Rim light
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
