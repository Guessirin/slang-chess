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

// --- Math & SDF Helpers ---
float sdSphere(float3 p, float r)
{
    return length(p) - r;
}

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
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

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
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

// --- Blink Timing Helper ---
// Returns 0.0 when fully open, 1.0 when fully closed
float getBlinkFactor(float time)
{
    float cycle = fmod(time, 3.2);
    // Double-blink occasionally, single quick blink normally
    float b1 = smoothstep(0.00, 0.08, cycle) * (1.0 - smoothstep(0.10, 0.22, cycle));
    float b2 = smoothstep(0.32, 0.39, cycle) * (1.0 - smoothstep(0.41, 0.52, cycle));
    float useDouble = step(3.2, fmod(time, 6.4));
    return saturate(b1 + b2 * useDouble);
}

// --- Scene SDF (Returns float2(distance, materialID)) ---
// Material IDs: 1 = Knight Marble/Stone, 2 = Eyeball Sclera, 3 = Pupil/Iris, 4 = Eyelid
float2 mapScene(float3 p, float time)
{
    // Slow turntable presentation
    p.xz = mul(rot2D(sin(time * 0.4) * 0.45 - 0.35), p.xz);

    // 1. Chess Base Pedestal
    float base1 = sdCappedCylinder(p - float3(0.0, -1.15, 0.0), 0.12, 0.72);
    float base2 = sdCappedCylinder(p - float3(0.0, -0.98, 0.0), 0.08, 0.58);
    float collar = sdRoundCone(p - float3(0.0, -0.88, 0.0), 0.52, 0.38, 0.18);
    float base = opSmoothUnion(opSmoothUnion(base1, base2, 0.04), collar, 0.05);

    // 2. Knight Body & Arched Neck
    float3 pNeck = p - float3(0.0, -0.45, -0.05);
    pNeck.yz = mul(rot2D(-0.22), pNeck.yz);
    float neck = sdRoundCone(pNeck, 0.42, 0.27, 0.85);

    // 3. Horse Head & Snout
    float3 pHead = p - float3(0.0, 0.42, 0.16);
    pHead.yz = mul(rot2D(0.48), pHead.yz);
    float cranium = sdEllipsoid(pHead, float3(0.26, 0.30, 0.34));
    float snout = sdRoundCone(pHead - float3(0.0, -0.10, 0.28), 0.22, 0.13, 0.42);
    float head = opSmoothUnion(cranium, snout, 0.12);

    // Mane ridge along the back of the neck
    float3 pMane = p - float3(0.0, 0.08, -0.32);
    pMane.yz = mul(rot2D(-0.18), pMane.yz);
    float mane = sdRoundBox(pMane, float3(0.045, 0.52, 0.12), 0.03);

    // Ears
    float3 pEar = pHead - float3(0.0, 0.28, -0.12);
    pEar.x = abs(pEar.x) - 0.12;
    pEar.xy = mul(rot2D(-0.15), pEar.xy);
    float ears = sdRoundCone(pEar, 0.065, 0.015, 0.22);

    // Combine Knight Body
    float knight = opSmoothUnion(base, neck, 0.08);
    knight = opSmoothUnion(knight, head, 0.10);
    knight = opSmoothUnion(knight, mane, 0.05);
    knight = opSmoothUnion(knight, ears, 0.04);

    // 4. Symmetric Eye Sockets
    float3 pEye = pHead - float3(0.0, 0.06, 0.12);
    pEye.x = abs(pEye.x) - 0.19; // Mirror left & right eyes

    // Carve eye socket out of the head
    float socket = sdSphere(pEye, 0.105);
    knight = opSmoothSubtraction(socket, knight, 0.03);

    // Eyeball
    float eyeball = sdSphere(pEye - float3(-0.01, 0.0, 0.0), 0.092);

    // 5. Animated Blinking Eyelids (Upper & Lower)
    float blink = getBlinkFactor(time);
    // Open angle ~ 0.65 rad, closed angle ~ 0.02 rad
    float openAngle = lerp(0.68, 0.01, blink);

    // Upper eyelid shell
    float3 pUpperLid = pEye;
    pUpperLid.yz = mul(rot2D(-openAngle), pUpperLid.yz);
    float upperLid = max(sdSphere(pUpperLid, 0.102), -pUpperLid.y);
    upperLid = max(upperLid, -sdSphere(pUpperLid, 0.093)); // Hollow shell

    // Lower eyelid shell
    float3 pLowerLid = pEye;
    pLowerLid.yz = mul(rot2D(openAngle * 0.75), pLowerLid.yz);
    float lowerLid = max(sdSphere(pLowerLid, 0.102), pLowerLid.y);
    lowerLid = max(lowerLid, -sdSphere(pLowerLid, 0.093));

    float eyelids = min(upperLid, lowerLid);

    // --- Material Selection ---
    float2 res = float2(knight, 1.0);

    if (eyeball < res.x)
    {
        // Subtle idle eye look-around when open
        float3 lookDir = normalize(float3(0.85, sin(time * 1.1) * 0.12, 0.45 + cos(time * 0.8) * 0.15));
        float3 eyeLocal = normalize(pEye - float3(-0.01, 0.0, 0.0));
        float mat = (dot(eyeLocal, lookDir) > 0.84) ? 3.0 : 2.0;
        res = float2(eyeball, mat);
    }

    if (eyelids < res.x)
    {
        res = float2(eyelids, 4.0);
    }

    return res;
}

float3 calcNormal(float3 p, float time)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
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
        float3 ro = float3(1.85, 0.15, 2.15);
        float3 ta = float3(0.0, -0.15, 0.05);
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float2 hit = mapScene(ro + rd * t, time);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.28), uv.y + 0.5);

        if (matID > 0.5)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos, time);
            float3 lightDir = normalize(float3(0.6, 0.85, 0.5));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            float diff = max(dot(nor, lightDir), 0.0);
            float rim = pow(1.0 - max(dot(nor, viewDir), 0.0), 3.0);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);

            float3 albedo = float3(0.85, 0.82, 0.76); // Ivory stone
            float specStrength = 0.25;

            if (matID == 2.0) // Eyeball sclera
            {
                albedo = float3(0.98, 0.97, 0.94);
                specStrength = 0.9;
            }
            else if (matID == 3.0) // Pupil / Iris
            {
                albedo = float3(0.06, 0.08, 0.12);
                specStrength = 1.2;
            }
            else if (matID == 4.0) // Eyelid
            {
                albedo = float3(0.76, 0.72, 0.66);
                specStrength = 0.15;
            }

            col = albedo * (diff * 0.85 + 0.18) + spec * specStrength + rim * float3(0.22, 0.28, 0.36);
        }

        // Gamma correction
        col = pow(saturate(col), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
