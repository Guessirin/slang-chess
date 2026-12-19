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

float sdSphere(float3 p, float r) {
    return length(p) - r;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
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

float2x2 rot2D(float a)
{
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

// --- Chess Knight & Crest SDF ---

// Returns float2(distance, materialID)
// materialID: 1.0 = Knight Body, 2.0 = Ornamental Crest
float2 mapKnight(float3 p)
{
    // Rotate piece slowly for inspection
    p.xz = mul(rot2D(time * 0.65), p.xz);

    // 1. Turned Pedestal Base
    float dBase = sdRoundCone(p - float3(0.0, -1.25, 0.0), 0.65, 0.52, 0.22);
    float dCollar1 = length(float2(length(p.xz) - 0.50, p.y + 1.02)) - 0.07;
    float dStem = sdRoundCone(p - float3(0.0, -0.98, 0.0), 0.46, 0.34, 0.32);
    float dCollar2 = length(float2(length(p.xz) - 0.36, p.y + 0.64)) - 0.055;
    float dBody = opSmoothUnion(dBase, dCollar1, 0.04);
    dBody = opSmoothUnion(dBody, dStem, 0.06);
    dBody = opSmoothUnion(dBody, dCollar2, 0.03);

    // 2. Arched Neck & Chest
    float3 neckP = p;
    neckP.z -= 0.12 * sin(clamp((p.y + 0.6) * 1.4, 0.0, 3.14159));
    float dNeck = sdCapsule(neckP, float3(0.0, -0.58, -0.04), float3(0.0, 0.42, -0.10), 0.28 - 0.07 * clamp(p.y + 0.5, 0.0, 1.0));
    float dChest = sdEllipsoid(p - float3(0.0, -0.32, 0.14), float3(0.28, 0.36, 0.28));
    dBody = opSmoothUnion(dBody, dNeck, 0.14);
    dBody = opSmoothUnion(dBody, dChest, 0.16);

    // 3. Head & Snout
    float3 headP = p - float3(0.0, 0.44, 0.04);
    headP.yz = mul(rot2D(0.42), headP.yz); // Tilt snout downward
    float dCranium = sdEllipsoid(headP, float3(0.21, 0.24, 0.26));
    float dSnout = sdCapsule(headP, float3(0.0, -0.02, 0.10), float3(0.0, -0.05, 0.48), 0.13);
    float dJaw = sdCapsule(headP, float3(0.0, -0.11, 0.06), float3(0.0, -0.10, 0.42), 0.09);
    float dHead = opSmoothUnion(dCranium, dSnout, 0.12);
    dHead = opSmoothUnion(dHead, dJaw, 0.08);
    dBody = opSmoothUnion(dBody, dHead, 0.12);

    // Subtle Eye Socket Carve (Symmetric)
    float3 eyeP = float3(abs(headP.x), headP.y, headP.z) - float3(0.16, 0.08, 0.10);
    dBody = opSmoothSubtraction(length(eyeP) - 0.055, dBody, 0.03);

    // Ears
    float3 earP = float3(abs(p.x), p.y, p.z) - float3(0.11, 0.72, -0.08);
    earP.xy = mul(rot2D(-0.18), earP.xy);
    float dEar = sdRoundCone(earP, 0.055, 0.015, 0.18);
    dBody = opSmoothUnion(dBody, dEar, 0.04);

    // 4. Sculpted Dorsal Crest (Fin + Segmented Plume Ridges)
    float dCrest = 1e5;
    const int numWaves = 7;
    for (int i = 0; i < numWaves; i++) {
        float t = float(i) / float(numWaves - 1);
        
        // Spine anchor curve from crown down to base of neck
        float3 anchor = float3(
            lerp(0.24, 0.32, t) + sin(t * 3.14159) * 0.08,
            lerp(0.45, -0.78, t),
            0.0
        );

        // Animated wave motion trailing backward (+X) and rippling laterally (Z)
        float wavePhase = time * 3.5 - t * 4.5;
        float swayZ = sin(wavePhase) * 0.08 * (1.0 - t * 0.4);
        float swell = cos(wavePhase) * 0.03;

        float3 waveTip = anchor + float3(0.32 + swell, -0.08, swayZ);
        float radius = lerp(0.11, 0.15, sin(t * 3.14159)) + swell * 0.5;

        // Tapered wave crest capsule
        float crest = sdCapsule(p, anchor, waveTip, radius);
        
        // Carve a sharp curl/wave lip into each crest
        float curlCut = sdSphere(p - (waveTip + float3(0.05, 0.14, swayZ * 1.2)), 0.11);
        crest = opSmoothSubtraction(curlCut, crest, 0.04);

        dCrest = opSmoothUnion(dCrest, crest, 0.08);
    }

    // Blend crest base smoothly into the neck while tracking material ID
    float dTotal = opSmoothUnion(dBody, dCrest, 0.04);
    float matID = (dCrest < dBody + 0.01) ? 2.0 : 1.0;

    return float2(dTotal, matID);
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

float calcSoftShadow(float3 ro, float3 rd)
{
    float res = 1.0;
    float t = 0.02;
    for (int i = 0; i < 32; i++)
    {
        float h = mapKnight(ro + rd * t).x;
        res = min(res, 10.0 * h / t);
        t += clamp(h, 0.02, 0.15);
        if (res < 0.005 || t > 4.0) break;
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

        // Camera setup
        float3 ro = float3(0.0, -0.1, 2.8);
        float3 rd = normalize(float3(uv, -1.45));

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float2 res = mapKnight(ro + rd * t);
            if (res.x < 0.0015)
            {
                hit = true;
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 8.0) break;
        }

        // Studio gradient background
        float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.21, 0.27), uv.y + 0.5);

        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 viewDir = -rd;

            // Material colors: Dark Obsidian Marble body vs. Brushed Gold Crest
            float3 baseColor = (matID > 1.5)
                ? float3(0.88, 0.68, 0.28)  // Gold crest
                : float3(0.16, 0.18, 0.22); // Dark polished stone body

            float roughness = (matID > 1.5) ? 0.25 : 0.18;

            // Key light & Rim light
            float3 keyDir = normalize(float3(0.65, 0.85, 0.70));
            float3 rimDir = normalize(float3(-0.7, 0.4, -0.6));

            float diff = max(dot(nor, keyDir), 0.0);
            float shadow = calcSoftShadow(pos + nor * 0.005, keyDir);

            float3 halfVec = normalize(keyDir + viewDir);
            float specPower = lerp(64.0, 16.0, roughness);
            float spec = pow(max(dot(nor, halfVec), 0.0), specPower);

            float rim = pow(1.0 - max(dot(nor, viewDir), 0.0), 3.0) * max(dot(nor, rimDir), 0.0);

            float3 ambient = float3(0.12, 0.14, 0.18);
            col = baseColor * (ambient + diff * shadow * 1.15)
                + float3(1.0, 0.96, 0.88) * spec * shadow * 0.65
                + float3(0.45, 0.62, 0.95) * rim * 0.55;
        }

        // Gamma correction
        col = pow(clamp(col, 0.0, 1.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
