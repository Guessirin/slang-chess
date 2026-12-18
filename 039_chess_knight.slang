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

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// --- Chess Knight & Silky Mane SDF ---

struct HitInfo
{
    float dist;
    int materialID; // 0 = Floor, 1 = Knight Body, 2 = Silky Mane
    float3 hairTangent;
};

HitInfo mapScene(float3 p)
{
    // 1. Floor
    float dFloor = p.y + 1.0;

    // Slow turntable rotation
    float angle = time * 0.6;
    float c = cos(angle), s = sin(angle);
    float3 q = float3(c * p.x - s * p.z, p.y, s * p.x + c * p.z);

    // 2. Knight Base & Body (Material 1)
    float base1 = sdCappedCylinder(q - float3(0.0, -0.88, 0.0), 0.12, 0.62);
    float base2 = sdCappedCylinder(q - float3(0.0, -0.70, 0.0), 0.08, 0.50);
    float neck  = sdCapsule(q, float3(0.0, -0.65, -0.05), float3(0.0, 0.35, 0.12), 0.30);
    float chest = sdSphere(q - float3(0.0, -0.25, 0.15), 0.34);
    float head  = sdCapsule(q, float3(0.0, 0.32, 0.08), float3(0.0, 0.16, 0.55), 0.19);
    float jaw   = sdCapsule(q, float3(0.0, 0.22, 0.12), float3(0.0, 0.12, 0.52), 0.13);

    // Ears
    float3 earP = float3(abs(q.x), q.y, q.z);
    float ears = sdCapsule(earP, float3(0.11, 0.42, 0.02), float3(0.14, 0.65, -0.06), 0.045);

    float dKnight = opSmoothUnion(base1, base2, 0.05);
    dKnight = opSmoothUnion(dKnight, neck, 0.12);
    dKnight = opSmoothUnion(dKnight, chest, 0.15);
    dKnight = opSmoothUnion(dKnight, head, 0.10);
    dKnight = opSmoothUnion(dKnight, jaw, 0.08);
    dKnight = opSmoothUnion(dKnight, ears, 0.04);

    // 3. Silky Flowing Mane (Material 2)
    // Layered S-curve hair locks along the back crest of the neck
    float dMane = 1e5;
    float3 tangent = float3(0.0, -1.0, 0.0);

    for (int i = 0; i < 7; i++)
    {
        float fi = float(i);
        float t = fi / 6.0;

        // Crest anchor points from crown down to shoulders
        float3 p0 = float3(0.0, lerp(0.48, -0.42, t), lerp(-0.08, -0.26, t));
        // Flowing S-curve control points
        float wave = sin(fi * 1.4 + q.y * 5.0) * 0.06;
        float3 p1 = p0 + float3(wave, -0.22, -0.18 - 0.05 * sin(t * 3.14));
        float3 p2 = p1 + float3(-wave * 0.8, -0.25, -0.08);

        float thickness = lerp(0.085, 0.055, t);
        float lock1 = sdCapsule(q, p0, p1, thickness);
        float lock2 = sdCapsule(q, p1, p2, thickness * 0.75);
        float strand = opSmoothUnion(lock1, lock2, 0.06);

        // Fine silk-strand fluting along the hair flow
        float grooves = sin(q.x * 55.0 + sin(q.y * 12.0) * 3.0 + fi) * 0.006;
        strand += grooves;

        if (strand < dMane)
        {
            dMane = strand;
            tangent = normalize(p2 - p0);
        }
    }

    // Combine results
    HitInfo res;
    res.dist = dFloor;
    res.materialID = 0;
    res.hairTangent = float3(0.0, 1.0, 0.0);

    if (dKnight < res.dist)
    {
        res.dist = dKnight;
        res.materialID = 1;
    }
    if (dMane < res.dist)
    {
        res.dist = dMane;
        res.materialID = 2;
        res.hairTangent = float3(c * tangent.x + s * tangent.z, tangent.y, -s * tangent.x + c * tangent.z);
    }

    return res;
}

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).dist - mapScene(p - e.xyy).dist,
        mapScene(p + e.yxy).dist - mapScene(p - e.yxy).dist,
        mapScene(p + e.yyx).dist - mapScene(p - e.yyx).dist
    ));
}

// Kajiya-Kay anisotropic highlight for silky hair sheen
float3 shadeSilkyHair(float3 n, float3 t, float3 v, float3 l, float3 baseColor)
{
    // Shift tangent slightly along normal for realistic cuticle reflection
    float3 tShift = normalize(t + n * 0.35);
    float3 h = normalize(l + v);

    float tDotH = dot(tShift, h);
    float sinTH = sqrt(max(0.0, 1.0 - tDotH * tDotH));

    // Primary sharp white silk sheen + secondary warm tinted sheen
    float spec1 = pow(sinTH, 90.0) * 0.85;
    float spec2 = pow(sinTH, 24.0) * 0.35;

    float diff = lerp(0.25, 1.0, max(dot(n, l), 0.0));
    float rim = pow(1.0 - max(dot(n, v), 0.0), 3.0) * 0.4;

    return baseColor * diff + float3(1.0, 0.96, 0.90) * spec1 + baseColor * 1.4 * spec2 + float3(0.8, 0.85, 1.0) * rim;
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
        float3 ro = float3(1.65, 0.25, 1.85);
        float3 ta = float3(0.0, -0.15, 0.05);
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

        // Raymarching loop
        float t = 0.0;
        HitInfo hit;
        bool found = false;

        for (int i = 0; i < 110; i++)
        {
            float3 p = ro + rd * t;
            hit = mapScene(p);
            if (hit.dist < 0.001)
            {
                found = true;
                break;
            }
            t += hit.dist * 0.85; // Conservative step for fine hair grooves
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.03, 0.04, 0.06), length(uv));

        if (found)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;
            float3 l = normalize(float3(1.2, 2.0, 1.5));

            if (hit.materialID == 0)
            {
                // Checkered marble floor
                float2 check = floor(p.xz * 1.5);
                float pattern = fmod(abs(check.x + check.y), 2.0);
                float3 floorCol = lerp(float3(0.18, 0.20, 0.24), float3(0.42, 0.44, 0.48), pattern);
                float diff = max(dot(n, l), 0.15);
                col = floorCol * diff * exp(-t * 0.12);
            }
            else if (hit.materialID == 1)
            {
                // Polished obsidian/ebony knight body
                float3 bodyCol = float3(0.12, 0.13, 0.16);
                float diff = max(dot(n, l), 0.1);
                float3 h = normalize(l + v);
                float spec = pow(max(dot(n, h), 0.0), 48.0) * 0.6;
                float fresnel = pow(1.0 - max(dot(n, v), 0.0), 4.0) * 0.35;
                col = bodyCol * diff + float3(0.9, 0.95, 1.0) * (spec + fresnel);
            }
            else if (hit.materialID == 2)
            {
                // Silky platinum-silver mane
                float3 silkBase = float3(0.68, 0.65, 0.62);
                col = shadeSilkyHair(n, hit.hairTangent, v, l, silkBase);
            }
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
