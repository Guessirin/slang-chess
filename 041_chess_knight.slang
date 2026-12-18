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

float sdCylinder(float3 p, float r, float h)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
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

float sdCapsule(float3 p, float3 a, float3 b, float r1, float r2)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - lerp(r1, r2, h);
}

// --- Procedural Fish Scale Displacement ---

// Returns height [0..1] of overlapping fish scales for 2D surface coordinates (u, v)
float fishScaleHeight(float2 uv)
{
    float2 grid = float2(8.0, 12.0);
    float2 p = uv * grid;

    // Offset every second row by 0.5 to stagger scales
    float row = floor(p.y);
    p.x += frac(row * 0.5);

    float2 cell = floor(p);
    float2 f = frac(p) - float2(0.5, 0.5);

    // Check neighboring scale centers to create authentic overlap
    float maxH = 0.0;
    for (int y = -1; y <= 1; y++)
    {
        for (int x = -1; x <= 1; x++)
        {
            float2 neighborOffset = float2(float(x), float(y));
            // Adjust horizontal stagger for odd/even neighbor rows
            float neighborRow = row + float(y);
            float rowShift = frac(neighborRow * 0.5) - frac(row * 0.5);
            
            float2 center = neighborOffset + float2(rowShift, 0.0);
            float2 d = f - center;
            
            // Stretch vertically for teardrop/shield scale profile
            d.y *= 0.85;
            float dist = length(d);

            if (dist < 0.62)
            {
                // Dome curvature + directional tilt so upper scales overlap lower ones
                float dome = sqrt(max(0.0, 0.62 * 0.62 - dist * dist));
                float tilt = clamp(0.5 - d.y * 0.65, 0.0, 1.0);
                float h = dome * tilt * 1.6;
                maxH = max(maxH, h);
            }
        }
    }
    return maxH;
}

// --- Scene SDF (Returns float2(distance, materialID)) ---
// Material IDs: 1.0 = Knight Body, 2.0 = Fish-Scale Mane

float2 mapScene(float3 p)
{
    // 1. Turned Chess Pedestal Base
    float base1 = sdCylinder(p - float3(0.0, -1.15, 0.0), 0.72, 0.10);
    float base2 = sdRoundCone(p - float3(0.0, -1.05, 0.0), 0.68, 0.48, 0.22);
    float collar = sdCylinder(p - float3(0.0, -0.80, 0.0), 0.52, 0.05);
    float dBase = smin(smin(base1, base2, 0.05), collar, 0.04);

    // 2. Arched Neck & Chest
    float chest = sdCapsule(p, float3(0.0, -0.78, 0.05), float3(0.0, 0.15, -0.15), 0.44, 0.30);
    float upperNeck = sdCapsule(p, float3(0.0, 0.10, -0.15), float3(0.0, 0.72, 0.05), 0.30, 0.24);
    float dNeck = smin(chest, upperNeck, 0.18);

    // 3. Horse Head, Snout & Ears
    float cranium = length(p - float3(0.0, 0.75, 0.08)) - 0.25;
    float snout = sdCapsule(p, float3(0.0, 0.72, 0.12), float3(0.0, 0.44, 0.58), 0.21, 0.13);
    
    // Symmetric Ears
    float3 pEar = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(pEar, float3(0.11, 0.90, -0.02), float3(0.14, 1.16, -0.08), 0.07, 0.02);

    float dHead = smin(cranium, snout, 0.14);
    dHead = smin(dHead, ear, 0.05);

    float dKnight = smin(dBase, smin(dNeck, dHead, 0.12), 0.10);

    // 4. Fish-Scale Mane along the dorsal spine
    // Spine curve from top of head down to collar
    float3 maneStart = float3(0.0, 0.92, -0.08);
    float3 maneMid   = float3(0.0, 0.25, -0.34);
    float3 maneEnd   = float3(0.0, -0.68, -0.26);

    float dManeUpper = sdCapsule(p, maneStart, maneMid, 0.14, 0.19);
    float dManeLower = sdCapsule(p, maneMid, maneEnd, 0.19, 0.15);
    float dManeCore  = smin(dManeUpper, dManeLower, 0.15);

    // Flatten sides slightly into a crest/fin ridge
    float crestPinch = abs(p.x) * 0.45;
    float dManeBase = dManeCore + crestPinch * 0.25;

    // Only compute expensive 3D scale displacement near the mane bounding volume
    float dMane = dManeBase;
    if (dManeBase < 0.15)
    {
        // Parameterize (u, v) along the mane crest: u = wrap angle around crest, v = vertical arc
        float u = atan2(p.x, -(p.z + 0.18)) * 0.35;
        float v = (p.y + 0.7) * 0.65;
        float scaleH = fishScaleHeight(float2(u, v));
        dMane -= scaleH * 0.055; // Displace outward by scale thickness
    }

    // Combine body and mane, tracking closest material ID
    if (dMane < dKnight)
    {
        return float2(dMane, 2.0);
    }
    return float2(dKnight, 1.0);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.0015, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float k)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 32; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.02, 0.2);
        if (res < 0.001 || t > maxt) break;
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

        // Orbit camera positioned to showcase the profile and fish-scale mane
        float angle = time * -0.85; // 3/4 rear-side angle
        float3 ro = float3(sin(angle) * 3.1, 0.15, cos(angle) * 3.1);
        float3 target = float3(0.0, -0.05, 0.0);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right * 1.1 + uv.y * up * 1.1);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        bool hit = false;

        for (int i = 0; i < 110; i++)
        {
            float3 p = ro + rd * t;
            float2 res = mapScene(p);
            if (res.x < 0.0015)
            {
                hit = true;
                matID = res.y;
                break;
            }
            t += res.x * 0.85; // Conservative step size for displaced SDF
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.10, 0.13), float3(0.16, 0.20, 0.25), uv.y + 0.5);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.85, 0.55));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            float diff = max(dot(n, lightDir), 0.0);
            float shadow = calcSoftShadow(p + n * 0.005, lightDir, 0.02, 4.0, 16.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            if (matID < 1.5)
            {
                // Knight Body: Warm Carved Ivory / Marble
                float3 albedo = float3(0.86, 0.82, 0.75);
                float spec = pow(max(dot(n, halfVec), 0.0), 32.0) * 0.35;
                col = albedo * (diff * shadow * 0.85 + 0.22) + spec * shadow + rim * float3(0.25, 0.30, 0.35) * 0.4;
            }
            else
            {
                // Fish-Scale Mane: Iridescent Deep Teal & Gold Rim
                float u = atan2(p.x, -(p.z + 0.18)) * 0.35;
                float v = (p.y + 0.7) * 0.65;
                float scaleH = fishScaleHeight(float2(u, v));

                float3 deepTeal = float3(0.05, 0.32, 0.38);
                float3 brightAqua = float3(0.18, 0.68, 0.65);
                float3 albedo = lerp(deepTeal, brightAqua, scaleH);

                float spec = pow(max(dot(n, halfVec), 0.0), 64.0) * 0.85;
                float3 fresnelTint = lerp(float3(0.1, 0.5, 0.6), float3(0.85, 0.75, 0.35), rim);

                col = albedo * (diff * shadow * 0.85 + 0.20) + spec * shadow * float3(0.8, 0.95, 0.9) + rim * fresnelTint * 0.65;
            }
        }

        // Gamma correction
        col = pow(clamp(col, 0.0, 1.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
