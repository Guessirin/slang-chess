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

float sdCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float2x2 rot2D(float a)
{
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

// --- Scene & Knight SDF ---
// Returns float2(distance, materialID)
// Materials: 1.0 = Knight Body/Eyelids, 2.0 = Eyeball Sclera, 3.0 = Pupil

float2 mapScene(float3 p)
{
    // Slow turntable rotation
    p.xz = mul(rot2D(sin(time * 0.4) * 0.6), p.xz);

    // 1. Base & Pedestal
    float base = sdCylinder(p - float3(0.0, -1.1, 0.0), 0.12, 0.72);
    float collar = sdCylinder(p - float3(0.0, -0.92, 0.0), 0.08, 0.56);
    float body = smin(base, collar, 0.06);

    // 2. Neck & Snout (Horse silhouette)
    float neck = sdCapsule(p, float3(0.0, -0.85, -0.05), float3(0.0, 0.25, 0.15), 0.34);
    float head = sdCapsule(p, float3(0.0, 0.25, 0.15), float3(0.0, 0.05, 0.75), 0.24);
    body = smin(body, neck, 0.15);
    body = smin(body, head, 0.12);

    // Ears
    float3 ep = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(ep, float3(0.14, 0.42, 0.05), float3(0.18, 0.72, -0.05), 0.065);
    body = smin(body, ear, 0.05);

    // 3. Eyes & Animated Eyelids (mirrored across X)
    float3 eyeCenter = float3(0.22, 0.26, 0.36);
    float3 pEye = ep - eyeCenter;

    // Eyeball sphere
    float eyeRadius = 0.115;
    float dEye = sdSphere(pEye, eyeRadius);

    // Blink animation curve (blinks roughly every 3 seconds)
    float cycle = fmod(time, 3.2);
    float blinkAmount = smoothstep(0.0, 0.12, cycle) * (1.0 - smoothstep(0.12, 0.28, cycle));
    // Add a subtle resting squint + full blink closure
    float openAngle = lerp(0.55, -0.02, blinkAmount);

    // Eyelids: Hollow spherical shell sliced by upper and lower lid planes
    float shellThickness = 0.018;
    float dShell = abs(sdSphere(pEye, eyeRadius + 0.012)) - shellThickness;

    // Rotate local eye coordinates slightly outward to align with head contour
    float3 pLid = pEye;
    pLid.xz = mul(rot2D(-0.35), pLid.xz);

    // Upper eyelid plane (closes downward)
    float3 upperNormal = normalize(float3(0.0, -cos(openAngle), sin(openAngle)));
    float dUpperLid = max(dShell, dot(pLid, upperNormal));

    // Lower eyelid plane (closes upward)
    float3 lowerNormal = normalize(float3(0.0, cos(openAngle * 0.7), sin(openAngle * 0.7)));
    float dLowerLid = max(dShell, dot(pLid, lowerNormal));

    float dEyelids = min(dUpperLid, dLowerLid);

    // Blend eyelids smoothly into the knight's face
    body = smin(body, dEyelids, 0.025);

    // Combine body/eyelids with eyeball material
    float2 res = float2(body, 1.0);
    if (dEye < res.x)
    {
        // Check if ray hits the dark pupil facing forward/outward
        float3 pupilDir = normalize(float3(0.35, 0.0, 0.93));
        float isPupil = dot(normalize(pEye), pupilDir) > 0.86 ? 3.0 : 2.0;
        res = float2(dEye, isPupil);
    }

    return res;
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
        float3 ro = float3(0.0, 0.1, 2.6);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float2 hit = mapScene(p);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 10.0)
                break;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.24, 0.28, 0.35), uv.y + 0.5);

        // Shading
        if (matID > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            float3 baseColor = float3(0.85, 0.78, 0.65); // Ivory piece
            if (matID > 2.5)
                baseColor = float3(0.05, 0.05, 0.08);    // Dark pupil
            else if (matID > 1.5)
                baseColor = float3(0.98, 0.98, 0.98);    // White sclera

            col = baseColor * (diff * 0.85 + 0.2) + float3(0.4) * spec + float3(0.15, 0.2, 0.25) * rim;
        }

        return float4(col, 1.0);
	});
}
