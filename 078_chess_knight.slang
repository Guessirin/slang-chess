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

float hash(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3D(float3 x)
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

float fbm(float3 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++)
    {
        v += a * noise3D(p);
        p = p * 2.03 + float3(1.7, 9.2, 4.3);
        a *= 0.5;
    }
    return v;
}

// --- SDF Primitives & Operators ---

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k)
{
    return -smin(-a, -b, k);
}

float sdCapsule(float3 p, float3 a, float3 b, float r1, float r2)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - lerp(r1, r2, h);
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

// --- Chess Knight + Marble Mane SDF ---

// Returns float2(distance, materialID)
// materialID: 0 = floor, 1 = knight body/mane (Carrara marble), 2 = dark marble veins/accents
float2 mapScene(float3 p)
{
    // Floor plane
    float dFloor = p.y + 1.0;
    float2 res = float2(dFloor, 0.0);

    // 1. Pedestal Base
    float dBase1 = sdCappedCylinder(p - float3(0.0, -0.90, 0.0), 0.10, 0.72) - 0.02;
    float dBase2 = sdCappedCylinder(p - float3(0.0, -0.74, 0.0), 0.07, 0.58) - 0.02;
    float dCollar = sdCappedCylinder(p - float3(0.0, -0.62, 0.0), 0.04, 0.48) - 0.015;
    float dPedestal = smin(dBase1, dBase2, 0.04);
    dPedestal = smin(dPedestal, dCollar, 0.03);

    // 2. Arched Neck & Chest
    float dChest = sdCapsule(p, float3(0.0, -0.58, -0.05), float3(0.0, 0.15, -0.18), 0.40, 0.30);
    float dUpperNeck = sdCapsule(p, float3(0.0, 0.10, -0.18), float3(0.0, 0.75, -0.02), 0.30, 0.24);
    float dBody = smin(dPedestal, dChest, 0.08);
    dBody = smin(dBody, dUpperNeck, 0.12);

    // 3. Head & Muzzle
    float dSkull = sdEllipsoid(p - float3(0.0, 0.82, 0.06), float3(0.23, 0.26, 0.30));
    float dSnout = sdCapsule(p, float3(0.0, 0.78, 0.12), float3(0.0, 0.58, 0.52), 0.20, 0.13);
    float dHead = smin(dSkull, dSnout, 0.10);
    dBody = smin(dBody, dHead, 0.08);

    // Symmetric Z-mirror for ears, eyes, and nostrils
    float3 q = float3(abs(p.x), p.y, p.z);

    // Ears
    float dEar = sdCapsule(q, float3(0.11, 0.98, -0.04), float3(0.13, 1.24, 0.02), 0.065, 0.015);
    dBody = smin(dBody, dEar, 0.04);

    // Carved Eye Socket & Brow
    float dEyeCarve = sdEllipsoid(q - float3(0.19, 0.85, 0.16), float3(0.06, 0.045, 0.07));
    dBody = smax(dBody, -dEyeCarve, 0.02);

    // Nostril Carve
    float dNostril = length(q - float3(0.07, 0.61, 0.53)) - 0.035;
    dBody = smax(dBody, -dNostril, 0.015);

    // 4. Sculpted Marble Mane (Sweeping Crest + Fluted Locks)
    // Main crest spine along the back of the neck
    float dManeCrest = sdCapsule(p, float3(0.0, 1.02, -0.16), float3(0.0, -0.45, -0.44), 0.14, 0.18);
    
    // S-curve sweep for natural carved flow
    float wave = sin(p.y * 6.5 + p.z * 3.0) * 0.045;
    float3 pm = p + float3(wave, 0.0, 0.0);
    
    // Layered mane locks cascading down the sides
    float dLock1 = sdCapsule(float3(abs(pm.x), pm.y, pm.z), float3(0.14, 0.92, -0.16), float3(0.24, 0.35, -0.36), 0.08, 0.05);
    float dLock2 = sdCapsule(float3(abs(pm.x), pm.y, pm.z), float3(0.18, 0.55, -0.24), float3(0.28, -0.05, -0.42), 0.085, 0.05);
    float dLock3 = sdCapsule(float3(abs(pm.x), pm.y, pm.z), float3(0.16, 0.15, -0.30), float3(0.26, -0.45, -0.46), 0.08, 0.04);

    float dMane = smin(dManeCrest, dLock1, 0.06);
    dMane = smin(dMane, dLock2, 0.06);
    dMane = smin(dMane, dLock3, 0.06);

    // Chiseled flutes/grooves carved into the marble mane
    float flutePattern = sin((p.y * 18.0 - p.z * 10.0) + sin(p.x * 12.0) * 0.5);
    dMane += flutePattern * 0.012 * smoothstep(0.05, -0.15, p.z);

    // Blend mane smoothly onto the knight's neck
    float dKnight = smin(dBody, dMane, 0.05);

    if (dKnight < res.x)
    {
        res = float2(dKnight, 1.0);
    }

    return res;
}

// --- Procedural Carrara Marble Shading ---

float3 getMarbleColor(float3 p, float3 n)
{
    // Domain-warped FBM for organic mineral veins
    float3 q = p * 2.2;
    float warp = fbm(q + float3(0.0, 1.3, 2.7));
    float veinCoord = q.x * 2.5 + q.y * 1.8 - q.z * 1.5 + warp * 4.5;
    
    // Primary and secondary thin veins
    float v1 = abs(sin(veinCoord * 3.14159));
    float veinMask = smoothstep(0.92, 0.995, v1);

    float v2 = abs(sin((veinCoord * 2.1 + fbm(q * 3.0) * 2.0) * 3.14159));
    float fineVein = smoothstep(0.95, 0.998, v2) * 0.5;

    // Creamy white stone base + cool gray veins + warm subsurface undertone
    float3 baseMarble = float3(0.93, 0.92, 0.89);
    float3 veinColor = float3(0.32, 0.35, 0.39);
    float3 color = lerp(baseMarble, veinColor, clamp(veinMask + fineVein, 0.0, 0.85));

    // Subtle crystalline sparkle/grain
    float grain = noise3D(p * 45.0);
    color *= 0.97 + 0.05 * grain;

    return color;
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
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
    for (int i = 0; i < 48; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.02, 0.15);
        if (res < 0.001 || t > maxt) break;
    }
    return clamp(res, 0.0, 1.0);
}

float calcAO(float3 pos, float3 nor)
{
    float occ = 0.0;
    float sca = 1.0;
    for (int i = 0; i < 5; i++)
    {
        float h = 0.02 + 0.08 * float(i) / 4.0;
        float d = mapScene(pos + h * nor).x;
        occ += (h - d) * sca;
        sca *= 0.75;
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

        // Orbiting camera setup
        float angle = 0.65; // Three-quarter profile view showing both face and mane
        float3 ro = float3(sin(angle) * 3.1, 0.45, cos(angle) * 3.1);
        float3 target = float3(0.0, 0.15, 0.0);

        float3 cw = normalize(target - ro);
        float3 cp = float3(0.0, 1.0, 0.0);
        float3 cu = normalize(cross(cw, cp));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.5 * cw);

        // Raymarching loop
        float t = 0.0;
        float matID = -1.0;
        for (int i = 0; i < 128; i++)
        {
            float3 p = ro + rd * t;
            float2 hit = mapScene(p);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x * 0.85;
            if (t > 12.0) break;
        }

        // Background studio gradient
        float3 col = lerp(float3(0.12, 0.14, 0.17), float3(0.04, 0.05, 0.07), length(uv));

        if (matID >= 0.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;

            float3 albedo = float3(0.15);
            float roughness = 0.5;
            float sssStrength = 0.0;

            if (matID == 0.0)
            {
                // Dark slate chessboard floor
                float2 checker = floor(p.xz * 1.2);
                float isLight = fmod(abs(checker.x + checker.y), 2.0);
                albedo = lerp(float3(0.07, 0.08, 0.09), float3(0.18, 0.19, 0.21), isLight);
                roughness = 0.35;
            }
            else if (matID == 1.0)
            {
                // Polished Carrara Marble
                albedo = getMarbleColor(p, n);
                roughness = 0.16;
                sssStrength = 0.35; // Subsurface translucency for marble
            }

            // Studio 3-point lighting
            float3 keyDir = normalize(float3(0.7, 0.9, 0.6));
            float3 fillDir = normalize(float3(-0.8, 0.3, -0.4));
            float3 rimDir = normalize(float3(-0.3, 0.6, -0.9));

            float ao = calcAO(p, n);
            float shadow = calcSoftShadow(p + n * 0.005, keyDir, 0.02, 5.0, 16.0);

            // Key Light + Specular
            float diff = max(dot(n, keyDir), 0.0);
            float3 h = normalize(keyDir + v);
            float specPower = lerp(256.0, 16.0, roughness);
            float spec = pow(max(dot(n, h), 0.0), specPower) * (1.0 - roughness);

            // Fake Subsurface Scattering (wrap diffuse)
            float wrapDiff = max(0.0, (dot(n, keyDir) + 0.5) / 1.5);
            float3 sss = float3(0.95, 0.88, 0.80) * wrapDiff * sssStrength * ao;

            // Fill & Rim lights
            float fill = max(dot(n, fillDir), 0.0) * 0.25;
            float rim = pow(1.0 - max(dot(n, v), 0.0), 3.5) * max(dot(n, rimDir), 0.0) * 0.65;

            col = albedo * (diff * shadow * float3(1.05, 1.0, 0.95) + fill * float3(0.6, 0.75, 0.95) + 0.12 * ao);
            col += sss;
            col += float3(1.0, 0.98, 0.95) * spec * shadow * 0.6;
            col += float3(0.85, 0.92, 1.0) * rim * ao;
        }

        return float4(col, 1.0);  
	});
}
