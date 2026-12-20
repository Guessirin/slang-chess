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

float sdSphere(float3 p, float s)
{
    return length(p) - s;
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(max(1.0 - b * b, 0.0001));
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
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

// --- Chess Knight SDF ---

float sdChessKnight(float3 p)
{
    // 1. Pedestal Base
    float base1 = sdCappedCylinder(p - float3(0.0, -0.92, 0.0), 0.08, 0.58) - 0.02;
    float base2 = sdRoundCone(p - float3(0.0, -0.82, 0.0), 0.54, 0.42, 0.16);
    float collar = sdCappedCylinder(p - float3(0.0, -0.63, 0.0), 0.035, 0.45) - 0.015;
    float base = opSmoothUnion(base1, base2, 0.03);
    base = opSmoothUnion(base, collar, 0.02);

    // 2. Sculpted Chest & Arched Neck
    float3 neckP = p - float3(0.0, -0.25, -0.05);
    neckP.z -= 0.14 * sin((p.y + 0.6) * 2.4); // S-curve posture
    float chest = sdRoundCone(neckP - float3(0.0, -0.35, 0.02), 0.40, 0.25, 0.55);
    float upperNeck = sdCapsule(p, float3(0.0, 0.10, -0.08), float3(0.0, 0.56, 0.04), 0.21);
    float body = opSmoothUnion(chest, upperNeck, 0.12);

    // 3. Head, Snout & Jaw
    float3 headCenter = float3(0.0, 0.58, 0.08);
    float cranium = sdSphere(p - headCenter, 0.22);

    // Tapered muzzle pointing forward (+Z) and slightly downward
    float3 snoutStart = float3(0.0, 0.55, 0.14);
    float3 snoutEnd = float3(0.0, 0.40, 0.46);
    float snout = sdCapsule(p, snoutStart, snoutEnd, 0.125);
    // Taper the tip of the snout
    float muzzleTip = sdSphere(p - snoutEnd, 0.11);
    snout = opSmoothUnion(snout, muzzleTip, 0.05);

    // Jawbone definition
    float jaw = sdCapsule(p, float3(0.0, 0.44, 0.04), float3(0.0, 0.37, 0.36), 0.095);
    float head = opSmoothUnion(cranium, snout, 0.08);
    head = opSmoothUnion(head, jaw, 0.06);

    // Carve nostrils & mouth groove
    float3 symP = float3(abs(p.x), p.y, p.z);
    float nostril = sdSphere(symP - float3(0.055, 0.44, 0.52), 0.032);
    float mouth = sdRoundBox(p - float3(0.0, 0.34, 0.40), float3(0.14, 0.008, 0.10), 0.005);
    head = opSmoothSubtraction(nostril, head, 0.015);
    head = opSmoothSubtraction(mouth, head, 0.01);

    // Subtle eye sockets & brow ridge
    float eyeSocket = sdSphere(symP - float3(0.15, 0.59, 0.18), 0.045);
    head = opSmoothSubtraction(eyeSocket, head, 0.02);

    // 4. Pointed Ears (Symmetric on X)
    float3 earP = symP - float3(0.085, 0.82, -0.02);
    earP.xy = mul(rot2D(-0.22), earP.xy);
    earP.yz = mul(rot2D(0.18), earP.yz);
    float ear = sdRoundCone(earP, 0.055, 0.012, 0.19);
    head = opSmoothUnion(head, ear, 0.03);

    // 5. Stylized Crested Mane along the back (-Z)
    float3 maneP = p - float3(0.0, 0.18, -0.22);
    maneP.z -= 0.12 * sin((p.y + 0.5) * 2.6);
    float maneFin = sdRoundBox(maneP, float3(0.032, 0.52, 0.11), 0.02);
    // Add decorative notches along the mane edge
    float notchWave = sin(p.y * 28.0) * 0.015;
    maneFin += notchWave;

    float knight = opSmoothUnion(body, head, 0.09);
    knight = opSmoothUnion(knight, maneFin, 0.04);
    knight = opSmoothUnion(base, knight, 0.05);

    return knight;
}

// Returns float2(distance, materialID): 1.0 = Knight, 2.0 = Floor
float2 mapScene(float3 p, float time)
{
    // Slow turntable rotation
    float3 kp = p;
    kp.xz = mul(rot2D(time * 0.6), kp.xz);

    float dKnight = sdChessKnight(kp);
    float dFloor = p.y + 1.02;

    if (dKnight < dFloor)
        return float2(dKnight, 1.0);
    else
        return float2(dFloor, 2.0);
}

// --- Normals, Shadows & Shading ---

float3 calcNormal(float3 p, float time)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float k, float time)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48; i++)
    {
        float h = mapScene(ro + rd * t, time).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.01, 0.15);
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

        // Camera setup
        float3 ro = float3(0.0, 0.15, 2.75);
        float3 ta = float3(0.0, -0.08, 0.0);
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.55 * ww);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 120; i++)
        {
            float3 p = ro + rd * t;
            float2 hit = mapScene(p, time);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 12.0) break;
        }

        // Studio background gradient
        float3 col = lerp(float3(0.07, 0.08, 0.11), float3(0.16, 0.19, 0.24), clamp(uv.y + 0.5, 0.0, 1.0));

        if (matID > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p, time);
            float3 v = -rd;

            // Material albedo & roughness
            float3 albedo;
            float specPower;
            float specStrength;

            if (matID < 1.5)
            {
                // Warm carved ivory / boxwood finish with subtle procedural grain
                float grain = 0.96 + 0.04 * sin(p.y * 45.0 + sin(p.x * 12.0) * 2.0);
                albedo = float3(0.88, 0.81, 0.69) * grain;
                specPower = 48.0;
                specStrength = 0.45;
            }
            else
            {
                // Subtle chessboard tile pattern on the floor
                float2 tile = floor(p.xz * 1.25);
                float checker = fmod(abs(tile.x + tile.y), 2.0);
                albedo = lerp(float3(0.14, 0.15, 0.18), float3(0.24, 0.26, 0.30), checker);
                specPower = 24.0;
                specStrength = 0.15;
            }

            // Three-point lighting
            float3 keyDir = normalize(float3(0.65, 0.85, 0.55));
            float3 fillDir = normalize(float3(-0.75, 0.35, 0.30));
            float3 rimDir = normalize(float3(0.0, 0.55, -0.85));

            float shadow = calcSoftShadow(p + n * 0.005, keyDir, 0.02, 5.0, 16.0, time);

            float diffKey = max(dot(n, keyDir), 0.0) * shadow;
            float diffFill = max(dot(n, fillDir), 0.0);
            float diffRim = max(dot(n, rimDir), 0.0);

            float3 hKey = normalize(keyDir + v);
            float specKey = pow(max(dot(n, hKey), 0.0), specPower) * shadow;

            float fresnel = pow(1.0 - max(dot(n, v), 0.0), 4.0);

            float3 lighting = float3(0.0);
            lighting += albedo * float3(1.05, 0.98, 0.90) * diffKey;
            lighting += albedo * float3(0.32, 0.40, 0.52) * diffFill;
            lighting += albedo * float3(0.45, 0.50, 0.60) * diffRim * 0.5;
            lighting += float3(1.0, 0.96, 0.90) * specKey * specStrength;
            lighting += float3(0.35, 0.42, 0.55) * fresnel * 0.35;

            // Distance fog fade into background
            float fog = exp(-0.04 * t * t);
            col = lerp(col, lighting, fog);
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
