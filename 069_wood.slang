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
float hash31(float3 p)
{
    p = frac(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return frac((p.x + p.y) * p.z);
}

float noise3D(float3 p)
{
    float3 i = floor(p);
    float3 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);

    float n000 = hash31(i + float3(0, 0, 0));
    float n100 = hash31(i + float3(1, 0, 0));
    float n010 = hash31(i + float3(0, 1, 0));
    float n110 = hash31(i + float3(1, 1, 0));
    float n001 = hash31(i + float3(0, 0, 1));
    float n101 = hash31(i + float3(1, 0, 1));
    float n011 = hash31(i + float3(0, 1, 1));
    float n111 = hash31(i + float3(1, 1, 1));

    float nx00 = lerp(n000, n100, f.x);
    float nx10 = lerp(n010, n110, f.x);
    float nx01 = lerp(n001, n101, f.x);
    float nx11 = lerp(n011, n111, f.x);

    float nxy0 = lerp(nx00, nx10, f.y);
    float nxy1 = lerp(nx01, nx11, f.y);

    return lerp(nxy0, nxy1, f.z);
}

float fbm(float3 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++)
    {
        v += a * noise3D(p);
        p = p * 2.03 + float3(0.0, -1.2, 0.0);
        a *= 0.5;
    }
    return v;
}

// --- 3D SDF Primitives ---
float sdCappedCylinderX(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.yz), p.x)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// Scene SDF: Wood log + ground plane
// Returns float2(distance, materialID): 1.0 = wood, 2.0 = ground
float2 mapScene(float3 p)
{
    // Wood log lying along X axis, slightly displaced by noise for bark roughness
    float3 logPos = p - float3(0.0, -0.35, 0.0);
    float barkDisp = (noise3D(logPos * 8.0) - 0.5) * 0.025;
    // Smooth end-cuts so bark displacement is mostly on the radial surface
    float radialMask = smoothstep(0.95, 0.75, abs(logPos.x));
    float dWood = sdCappedCylinderX(logPos, 0.95, 0.36) + barkDisp * radialMask;

    // Ground plane
    float dGround = p.y + 0.71;

    if (dWood < dGround)
        return float2(dWood, 1.0);
    return float2(dGround, 2.0);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.002, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

// Procedural 3D Wood Grain & Bark Material
float3 shadeWood(float3 p, float3 n)
{
    float3 localP = p - float3(0.0, -0.35, 0.0);
    // Concentric growth rings along the X axis distorted by 3D noise
    float turb = fbm(localP * float3(2.5, 6.0, 6.0)) * 0.45;
    float radialDist = length(localP.yz) + turb * 0.18;
    float rings = frac(radialDist * 14.0);
    float ringPattern = smoothstep(0.15, 0.5, rings) * (1.0 - smoothstep(0.65, 0.95, rings));

    float3 lightWood = float3(0.68, 0.46, 0.25);
    float3 darkWood  = float3(0.32, 0.17, 0.07);
    float3 innerWood = lerp(darkWood, lightWood, ringPattern);

    // Dark rough bark on the outer cylinder radius, cut grain on the flat ends
    float isEndCap = smoothstep(0.88, 0.94, abs(localP.x));
    float barkNoise = fbm(localP * float3(6.0, 18.0, 18.0));
    float3 barkColor = lerp(float3(0.11, 0.07, 0.04), float3(0.24, 0.16, 0.10), barkNoise);

    // Subtle charring near the top center where smoke rises
    float charMask = smoothstep(0.45, 0.05, length(localP - float3(0.0, 0.34, 0.0)));
    float3 baseCol = lerp(barkColor, innerWood, isEndCap);
    return lerp(baseCol, float3(0.04, 0.03, 0.03), charMask * 0.85);
}

// 3D Smoke Density Field rising from top of the log
float smokeDensity(float3 p, float time)
{
    // Anchor smoke plume above the center of the log
    float3 q = p - float3(0.0, -0.05, 0.0);
    if (q.y < -0.1 || q.y > 2.4) return 0.0;

    // Widen plume as it rises and drift upward with time
    float heightFactor = saturate(q.y / 2.2);
    float plumeRadius = lerp(0.16, 0.75, heightFactor);

    float3 flowP = q * 2.4 - float3(0.0, time * 1.15, 0.0);
    float n = fbm(flowP);

    // Curl/swirl offset
    float2 offset = float2(n - 0.5, fbm(flowP + 5.2) - 0.5) * (0.35 + heightFactor * 0.6);
    float distFromAxis = length(q.xz + offset);

    float radialFalloff = smoothstep(plumeRadius, plumeRadius * 0.1, distFromAxis);
    float verticalFade = smoothstep(-0.05, 0.2, q.y) * smoothstep(2.3, 0.6, q.y);

    float dens = radialFalloff * verticalFade * smoothstep(0.32, 0.78, n);
    return dens * 1.6;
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

        // Slowly orbit camera around the smoking wood log
        float angle = time * 0.25 + 0.5;
        float3 ro = float3(sin(angle) * 2.6, 0.55, cos(angle) * 2.6);
        float3 ta = float3(0.0, 0.15, 0.0);

        float3 forward = normalize(ta - ro);
        float3 right   = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up      = cross(forward, right);
        float3 rd      = normalize(forward + uv.x * right * 0.85 + uv.y * up * 0.85);

        // 1. Raymarch Solid 3D SDF Scene
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 80; i++)
        {
            float3 p = ro + rd * t;
            float2 res = mapScene(p);
            if (res.x < 0.002)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 12.0) break;
        }

        // Background sky gradient
        float3 col = lerp(float3(0.10, 0.12, 0.15), float3(0.22, 0.26, 0.32), saturate(rd.y * 0.5 + 0.5));
        float maxDist = (matID > 0.5) ? t : 6.0;

        // Shade hit surface
        if (matID > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.4));

            float3 albedo = (matID < 1.5) ? shadeWood(p, n) : float3(0.14, 0.13, 0.12);
            float diff = max(dot(n, lightDir), 0.0);
            float amb = 0.25 + 0.15 * n.y;

            // Warm ember glow near top-center char spot
            float emberDist = length(p - float3(0.0, 0.01, 0.0));
            float emberGlow = smoothstep(0.35, 0.02, emberDist) * (0.6 + 0.4 * sin(time * 5.0));

            col = albedo * (diff * float3(1.0, 0.95, 0.88) + amb) + float3(1.0, 0.28, 0.04) * emberGlow * 0.65;
        }

        // 2. Raymarch Volumetric 3D Smoke in front of the solid hit
        float transmittance = 1.0;
        float3 smokeAccum = float3(0.0, 0.0, 0.0);
        float stepSize = 0.06;
        // Jitter start distance slightly to reduce banding
        float tSmoke = 0.2 + hash31(float3(dispatchThreadID.xy, time)) * stepSize;

        for (int i = 0; i < 64; i++)
        {
            if (tSmoke >= maxDist || transmittance < 0.02)
                break;

            float3 p = ro + rd * tSmoke;
            float dens = smokeDensity(p, time);

            if (dens > 0.001)
            {
                // Light scattering + warm ember under-lighting near the log
                float heightGrad = saturate((p.y + 0.05) / 1.8);
                float3 smokeCol = lerp(float3(0.55, 0.48, 0.45), float3(0.82, 0.85, 0.88), heightGrad);

                float alpha = 1.0 - exp(-dens * stepSize * 3.5);
                smokeAccum += transmittance * alpha * smokeCol;
                transmittance *= (1.0 - alpha);
            }

            tSmoke += stepSize;
        }

        col = col * transmittance + smokeAccum;
        col = pow(saturate(col), 1.0 / 2.2); // Gamma correction

        return float4(col, 1.0);
	});
}
