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

// Smooth minimum for organic sculpting
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// 2D rotation matrix
float2x2 rot(float a)
{
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

// Capsule SDF for horse neck, snout, and flowing hair locks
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

// Evaluate Chess Knight + Beauty Mane SDF (returns float2(distance, materialID))
float2 map(float3 p)
{
    // Rotate slowly over time
    p.xz = mul(rot(time * 0.6), p.xz);

    // 1. Pedestal Base (Material ID = 1.0)
    float base1 = length(float2(length(p.xz) - 0.55, p.y + 0.85)) - 0.08;
    float base2 = length(float2(length(p.xz) - 0.45, p.y + 0.72)) - 0.06;
    float col   = sdCapsule(p, float3(0.0, -0.75, 0.0), float3(0.0, -0.45, 0.0), 0.44, 0.34);
    float dBase = smin(smin(base1, base2, 0.04), col, 0.05);

    // 2. Knight Neck & Head (Material ID = 2.0)
    float neck  = sdCapsule(p, float3(0.0, -0.45, -0.05), float3(0.0, 0.25, 0.10), 0.32, 0.20);
    float head  = sdCapsule(p, float3(0.0, 0.22, 0.08), float3(0.0, 0.02, 0.52), 0.20, 0.11);
    float chest = sdEllipsoid(p - float3(0.0, -0.22, 0.14), float3(0.24, 0.28, 0.26));
    
    // Ears
    float3 ep   = float3(abs(p.x), p.y, p.z);
    float ear   = sdCapsule(ep, float3(0.09, 0.32, 0.05), float3(0.12, 0.54, 0.02), 0.055, 0.015);
    
    float dBody = smin(smin(neck, head, 0.12), chest, 0.12);
    dBody       = smin(dBody, ear, 0.03);

    // 3. Flowing "Beauty" Mane (Material ID = 3.0)
    // Layered S-curved locks cascading down the back of the neck
    float dMane = 1e5;
    for (int i = 0; i < 6; i++)
    {
        float fi = float(i);
        float t  = fi / 5.0;
        
        // Cascade down the spine and flare outward gracefully
        float yTop = lerp(0.42, -0.15, t);
        float zTop = lerp(0.02, -0.12, t);
        float yBot = yTop - 0.35 - 0.05 * sin(fi);
        float zBot = zTop - 0.26 - 0.06 * cos(fi);
        float flareX = (fi % 2 == 0 ? 1.0 : -1.0) * (0.04 + 0.05 * t);

        // Add gentle wind wave animation
        float wave = sin(p.y * 10.0 - time * 2.5 + fi) * 0.025;
        float3 q = p - float3(wave + flareX, 0.0, 0.0);

        float lock = sdCapsule(
            q,
            float3(0.0, yTop, zTop),
            float3(flareX * 1.4, yBot, zBot),
            lerp(0.11, 0.08, t),
            0.018
        );

        // Fine hair strand ridges along the mane
        float strands = sin(q.x * 45.0 + q.y * 20.0 + fi * 2.0) * 0.006;
        lock += strands;

        dMane = smin(dMane, lock, 0.055);
    }

    // Forelock curl between the ears
    float forelock = sdCapsule(
        p,
        float3(0.0, 0.38, 0.08),
        float3(0.03, 0.26, 0.28),
        0.065,
        0.015
    );
    dMane = smin(dMane, forelock, 0.04);

    // Combine all parts and track material ID
    float2 res = float2(dBase, 1.0);
    if (dBody < res.x) res = float2(dBody, 2.0);
    if (dMane < res.x) res = float2(dMane, 3.0);

    // Smooth blend seam between neck and mane while keeping mane shading
    float seam = smin(dBody, dMane, 0.035);
    res.x = min(res.x, seam);

    return res;
}

// Central-difference surface normal
float3 calcNormal(float3 p)
{
    float2 e = float2(0.0015, 0.0);
    return normalize(float3(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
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
        float3 ro = float3(0.0, -0.05, 2.35);
        float3 rd = normalize(float3(uv, -1.35));

        // Raymarching loop
        float t = 0.0;
        float mat = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float2 h = map(p);
            if (h.x < 0.001)
            {
                mat = h.y;
                break;
            }
            t += h.x;
            if (t > 6.0) break;
        }

        // Studio backdrop gradient
        float3 col = lerp(float3(0.08, 0.09, 0.13), float3(0.18, 0.20, 0.27), uv.y + 0.5);

        if (mat > 0.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;

            // Key light & rim light
            float3 l1 = normalize(float3(0.7, 0.9, 0.8));
            float3 l2 = normalize(float3(-0.8, 0.4, -0.6));

            float diff1 = max(dot(n, l1), 0.0);
            float diff2 = max(dot(n, l2), 0.0);
            float fresnel = pow(1.0 - max(dot(n, v), 0.0), 3.0);

            // Material colors: Porcelain body, Satin Gold mane, Obsidian base
            float3 albedo = float3(0.92, 0.89, 0.84); // Ivory porcelain
            float specPower = 32.0;
            float specStrength = 0.4;

            if (mat == 1.0)
            {
                albedo = float3(0.15, 0.16, 0.19); // Dark slate pedestal
                specPower = 64.0;
                specStrength = 0.6;
            }
            else if (mat == 3.0)
            {
                // Warm rose-gold silky mane with anisotropic-style sheen
                albedo = float3(0.88, 0.66, 0.45);
                specPower = 48.0;
                specStrength = 0.85;
            }

            float3 h1 = normalize(l1 + v);
            float spec = pow(max(dot(n, h1), 0.0), specPower) * specStrength;

            col = albedo * (0.18 + diff1 * 0.85 + diff2 * 0.25)
                + float3(1.0, 0.96, 0.90) * spec
                + float3(0.45, 0.60, 0.85) * fresnel * 0.35;
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
