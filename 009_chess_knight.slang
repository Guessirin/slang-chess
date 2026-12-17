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

float sdCylinder(float3 p, float h, float r)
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
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - lerp(r1, r2, h);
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

float2x2 rot2D(float a)
{
    float s = sin(a);
    float c = cos(a);
    return float2x2(c, -s, s, c);
}

// --- Chess Knight SDF ---

float sdKnight(float3 p)
{
    // 1. Pedestal Base
    float base1 = sdCylinder(p - float3(0.0, -0.88, 0.0), 0.07, 0.56) - 0.02;
    float base2 = sdRoundCone(p - float3(0.0, -0.78, 0.0), 0.52, 0.40, 0.14) - 0.015;
    float collar = sdCylinder(p - float3(0.0, -0.60, 0.0), 0.035, 0.42) - 0.015;
    float d = min(min(base1, base2), collar);

    // 2. Lower Chest & Curved Neck
    float body = sdRoundCone(p - float3(0.0, -0.58, 0.02), 0.37, 0.25, 0.52);
    float neck = sdCapsule(p, float3(0.0, -0.15, 0.04), float3(0.0, 0.44, -0.06), 0.26, 0.19);
    float chest = sdEllipsoid(p - float3(0.0, -0.18, 0.14), float3(0.24, 0.30, 0.22));
    
    float torso = opSmoothUnion(body, neck, 0.12);
    torso = opSmoothUnion(torso, chest, 0.10);

    // 3. Head & Snout
    float cranium = sdSphere(p - float3(0.0, 0.48, -0.03), 0.21);
    float snout = sdCapsule(p, float3(0.0, 0.48, 0.04), float3(0.0, 0.27, 0.44), 0.16, 0.095);
    float jaw = sdCapsule(p, float3(0.0, 0.34, 0.04), float3(0.0, 0.23, 0.38), 0.13, 0.07);
    
    float head = opSmoothUnion(cranium, snout, 0.08);
    head = opSmoothUnion(head, jaw, 0.06);
    torso = opSmoothUnion(torso, head, 0.07);

    // 4. Ears (Symmetrical along X)
    float3 ep = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(ep, float3(0.09, 0.62, -0.07), float3(0.12, 0.82, -0.12), 0.055, 0.012);
    torso = opSmoothUnion(torso, ear, 0.03);

    // 5. Sculpted Mane Ridge
    float mane = sdCapsule(p, float3(0.0, -0.45, -0.24), float3(0.0, 0.56, -0.22), 0.07, 0.04);
    // Subtle ridges along the mane
    mane -= 0.015 * sin(p.y * 28.0);
    torso = opSmoothUnion(torso, mane, 0.04);

    // 6. Eye Sockets (Carved indentation)
    float eyeCut = sdSphere(ep - float3(0.16, 0.49, 0.10), 0.045);
    torso = max(torso, -eyeCut);

    return opSmoothUnion(d, torso, 0.03);
}

// --- Scene & Raymarching ---

float2 mapScene(float3 p)
{
    // Rotate knight slowly over time
    float3 kp = p;
    kp.xz = mul(rot2D(time * 0.7), kp.xz);

    float knight = sdKnight(kp);
    float floorPlane = p.y + 0.97;

    if (knight < floorPlane)
        return float2(knight, 1.0); // Material 1: Chess piece
    else
        return float2(floorPlane, 2.0); // Material 2: Checkered board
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

float calcShadow(float3 ro, float3 rd, float mint, float maxt, float k)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48 && t < maxt; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.01, 0.2);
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

        float3 ro = float3(0.0, 0.15, 2.6);
        float3 ta = float3(0.0, -0.1, 0.0);
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

        // Raymarch loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 128; i++)
        {
            float2 hit = mapScene(ro + rd * t);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 15.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), length(uv));

        if (matID > 0.5)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.7, 0.9, 0.6));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            // Material albedo
            float3 albedo = float3(0.92, 0.89, 0.83); // Ivory knight
            float specPower = 64.0;
            float specStrength = 0.45;

            if (matID > 1.5)
            {
                // Checkered board floor
                float2 checker = floor(pos.xz * 1.2);
                float pat = fmod(abs(checker.x + checker.y), 2.0);
                albedo = lerp(float3(0.18, 0.20, 0.23), float3(0.75, 0.73, 0.69), pat);
                specPower = 16.0;
                specStrength = 0.15;
            }

            // Lighting
            float diff = max(dot(nor, lightDir), 0.0);
            float spec = pow(max(dot(nor, halfVec), 0.0), specPower) * specStrength;
            float fresnel = pow(1.0 - max(dot(nor, viewDir), 0.0), 4.0) * 0.2;
            float sh = calcShadow(pos + nor * 0.005, lightDir, 0.02, 5.0, 16.0);
            float amb = 0.25 + 0.15 * nor.y;

            col = albedo * (amb + diff * sh * 0.95) + float3(1.0, 0.96, 0.9) * (spec * sh + fresnel);

            // Distance fog on the board
            col = lerp(col, float3(0.06, 0.07, 0.09), 1.0 - exp(-0.04 * t * t));
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
