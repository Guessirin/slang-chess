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

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float2 q = float2(length(p.xz), p.y);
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

float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k)
{
    return -smin(-a, -b, k);
}

float2x2 rot2D(float a)
{
    float s = sin(a);
    float c = cos(a);
    return float2x2(c, -s, s, c);
}

// --- Chess Knight SDF (Base, Neck, Muzzle, Mane, Eyes) ---

struct HitInfo
{
    float dist;
    int matID; // 1 = body/mane, 2 = eyeball, 3 = pupil
};

HitInfo mapKnight(float3 p)
{
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);

    // Rotate knight slowly over time
    //p.xz = mul(rot2D(time * 0.0008 + 0.6), p.xz);

    // 1. Pedestal Base
    float base = sdCappedCylinder(p - float3(0.0, -1.25, 0.0), 0.12, 0.72);
    base = smin(base, sdTorus(p - float3(0.0, -1.10, 0.0), float2(0.62, 0.09)), 0.04);
    base = smin(base, sdRoundCone(p - float3(0.0, -1.02, 0.0), 0.56, 0.36, 0.35), 0.06);

    // 2. Arched Neck & Head
    float3 qNeck = p - float3(0.0, -0.68, -0.05);
    qNeck.yz = mul(rot2D(-0.22), qNeck.yz);
    float neck = sdRoundCone(qNeck, 0.36, 0.24, 0.85);

    float3 qHead = p - float3(0.0, 0.22, 0.05);
    qHead.yz = mul(rot2D(0.42), qHead.yz);
    float cranium = sdEllipsoid(qHead, float3(0.24, 0.28, 0.32));

    // Snout / Muzzle
    float3 qSnout = p - float3(0.0, 0.06, 0.34);
    qSnout.yz = mul(rot2D(0.55), qSnout.yz);
    float snout = sdRoundCone(qSnout, 0.19, 0.12, 0.36);

    // Nostrils (carved)
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float nostril = sdSphere(pSym - float3(0.075, -0.06, 0.58), 0.042);

    float body = smin(base, neck, 0.08);
    body = smin(body, cranium, 0.10);
    body = smin(body, snout, 0.08);
    body = smax(body, -nostril, 0.02);

    // 3. Sculpted Thorn / Layered Mane along the back crest
    float mane = 1e5;
    for (int i = 0; i < 6; i++)
    {
        float t = float(i) / 5.0;
        // Arc along the back of the neck up to the crown
        float yPos = lerp(-0.62, 0.42, t);
        float zPos = -0.30 + sin(t * 3.14159) * -0.08 + t * 0.14;
        float size = lerp(0.14, 0.19, sin(t * 2.5 + 0.4));

        float3 qTuft = p - float3(0.0, yPos, zPos);
        qTuft.yz = mul(rot2D(-0.65 - t * 0.45), qTuft.yz);
        // Tapered fin/thorn tuft
        float tuft = sdRoundCone(qTuft, size * 0.85, 0.015, size * 2.1);
        tuft = max(tuft, abs(qTuft.x) - 0.055); // Flatten into a sharp mane ridge
        mane = smin(mane, tuft, 0.035);
    }
    body = smin(body, mane, 0.045);

    // 4. Ears
    float3 qEar = pSym - float3(0.11, 0.45, -0.04);
    qEar.xy = mul(rot2D(-0.18), qEar.xy);
    qEar.yz = mul(rot2D(-0.20), qEar.yz);
    float ear = sdRoundCone(qEar, 0.075, 0.012, 0.24);
    body = smin(body, ear, 0.03);

    // 5. Eye Socket, Eyelids & Eyeball
    float3 eyeCenter = float3(0.165, 0.22, 0.17);
    float socket = sdSphere(pSym - (eyeCenter + float3(0.02, 0.0, 0.02)), 0.082);
    body = smax(body, -socket, 0.025);

    // Upper & Lower Eyelid ridges
    float3 qLid = pSym - eyeCenter;
    qLid.xz = mul(rot2D(-0.45), qLid.xz);
    float upperLid = sdTorus(qLid.xzy - float3(0.0, 0.01, 0.015), float2(0.068, 0.018));
    upperLid = max(upperLid, -qLid.y - 0.005); // Keep only upper arch
    body = smin(body, upperLid, 0.015);

    // Eyeball sphere
    float eyeball = sdSphere(pSym - eyeCenter, 0.062);

    // Combine materials
    HitInfo res;
    res.dist = body;
    res.matID = 1;

    if (eyeball < res.dist)
    {
        res.dist = eyeball;
        // Check pupil orientation facing outward-forward
        float3 eyeDir = normalize(pSym - eyeCenter);
        float pupilDot = dot(eyeDir, normalize(float3(0.75, 0.05, 0.65)));
        res.matID = (pupilDot > 0.86) ? 3 : 2;
    }

    return res;
}

// --- Raymarching & Shading ---

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapKnight(p + e.xyy).dist - mapKnight(p - e.xyy).dist,
        mapKnight(p + e.yxy).dist - mapKnight(p - e.yxy).dist,
        mapKnight(p + e.yyx).dist - mapKnight(p - e.yyx).dist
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
        float3 ro = float3(0.0, -0.15, 2.7);
        float3 rd = normalize(float3(uv, -1.35));

        float dO = 0.0;
        int matID = 0;

        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * dO;
            HitInfo hit = mapKnight(p);
            dO += hit.dist;
            matID = hit.matID;
            if (hit.dist < 0.0015 || dO > 20.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.18, 0.21, 0.26), uv.y + 0.5);

        if (dO < 20.0)
        {
            float3 p = ro + rd * dO;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.85, 0.7));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            // Material albedo & glossiness
            float3 albedo = float3(0.86, 0.82, 0.75); // Carved ivory/stone knight
            float specPower = 32.0;
            float specStrength = 0.35;

            if (matID == 2) // Sclera / Iris
            {
                albedo = float3(0.95, 0.90, 0.78);
                specPower = 96.0;
                specStrength = 0.85;
            }
            else if (matID == 3) // Pupil
            {
                albedo = float3(0.04, 0.04, 0.06);
                specPower = 128.0;
                specStrength = 1.0;
            }

            float diff = max(dot(n, lightDir), 0.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0) * 0.25;
            float spec = pow(max(dot(n, halfVec), 0.0), specPower) * specStrength;
            float ambient = 0.22;

            col = albedo * (ambient + diff * 0.85) + float3(1.0, 0.96, 0.9) * spec + float3(0.4, 0.5, 0.7) * rim;
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
