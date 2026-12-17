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
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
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

float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float3x3 rotateY(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float3x3(c, 0, s, 0, 1, 0, -s, 0, c);
}

// --- Chess Knight Assembly ---

float mapKnight(float3 p)
{
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);
    // Slow rotation around Y-axis
    p = mul(rotateY(0.6), p);

    // 1. Pedestal Base
    float baseLower = sdRoundCone(p - float3(0.0, -1.25, 0.0), 0.72, 0.65, 0.22);
    float baseCollar = sdRoundCone(p - float3(0.0, -1.03, 0.0), 0.62, 0.48, 0.18);
    float base = opSmoothUnion(baseLower, baseCollar, 0.04);

    // 2. Arched Neck & Chest
    float neckLower = sdCapsule(p, float3(0.0, -0.88, -0.05), float3(0.0, -0.15, -0.15), 0.36);
    float neckUpper = sdCapsule(p, float3(0.0, -0.15, -0.15), float3(0.0, 0.52, 0.02), 0.27);
    float chest = sdEllipsoid(p - float3(0.0, -0.45, 0.12), float3(0.34, 0.42, 0.36));
    float body = opSmoothUnion(neckLower, neckUpper, 0.15);
    body = opSmoothUnion(body, chest, 0.14);

    // 3. Head & Muzzle
    float cranium = sdEllipsoid(p - float3(0.0, 0.62, 0.06), float3(0.24, 0.28, 0.30));
    float snout = sdCapsule(p, float3(0.0, 0.60, 0.15), float3(0.0, 0.36, 0.62), 0.15);
    float jaw = sdCapsule(p, float3(0.0, 0.46, 0.12), float3(0.0, 0.32, 0.52), 0.11);
    float head = opSmoothUnion(cranium, snout, 0.10);
    head = opSmoothUnion(head, jaw, 0.08);

    // 4. Ears (Symmetric along X)
    float3 earP = float3(abs(p.x), p.y, p.z);
    float ears = sdCapsule(earP, float3(0.11, 0.78, -0.04), float3(0.15, 1.05, -0.08), 0.055);

    // 5. Ridged Mane along the back of the neck
    float mane = sdCapsule(p, float3(0.0, 0.72, -0.18), float3(0.0, -0.75, -0.36), 0.11);

    // Combine all parts
    float d = opSmoothUnion(base, body, 0.08);
    d = opSmoothUnion(d, head, 0.08);
    d = opSmoothUnion(d, ears, 0.04);
    d = opSmoothUnion(d, mane, 0.06);

    return d;
}

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, -0.001);
    return normalize(
        e.xyy * mapKnight(p + e.xyy) +
        e.yyx * mapKnight(p + e.yyx) +
        e.yxy * mapKnight(p + e.yxy) +
        e.xxx * mapKnight(p + e.xxx)
    );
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
        float3 ro = float3(0.0, -0.1, 3.2);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 pos = ro + rd * t;
            float d = mapKnight(pos);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.16, 0.18, 0.24), uv.y + 0.5);

        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 n = calcNormal(pos);

            // Key light & rim light
            float3 lightDir = normalize(float3(0.7, 0.8, 0.6));
            float diff = max(dot(n, lightDir), 0.0);
            float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

            // Half-vector specular
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);

            // Ivory / marble piece material
            float3 baseColor = float3(0.90, 0.86, 0.78);
            col = baseColor * (0.18 + 0.82 * diff) + float3(0.35) * spec + float3(0.15, 0.20, 0.30) * rim;
        }

        // Gamma correction
        col = pow(col, float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
