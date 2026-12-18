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

float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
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

float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// --- 3D Chess King SDF ---

float sdChessKing(float3 p)
{
    // Center the piece vertically around y = 0
    p.y += 0.95;

    // 1. Base Pedestal
    float base1 = sdCappedCylinder(p - float3(0.0, 0.06, 0.0), 0.06, 0.46);
    float base2 = sdTorus(p - float3(0.0, 0.14, 0.0), float2(0.40, 0.05));
    float base3 = sdCappedCylinder(p - float3(0.0, 0.22, 0.0), 0.05, 0.37);
    float d = opSmoothUnion(base1, base2, 0.02);
    d = opSmoothUnion(d, base3, 0.02);

    // 2. Tapered Stem (using radial profile along Y)
    float stemH = 0.85;
    float stemY = clamp(p.y - 0.27, 0.0, stemH);
    float t = stemY / stemH;
    // Concave curve tapering inward toward the neck
    float stemRadius = lerp(0.32, 0.15, pow(t, 0.75)) + 0.02 * sin(t * 3.14159);
    float stem = sdCappedCylinder(p - float3(0.0, 0.27 + stemH * 0.5, 0.0), stemH * 0.5, stemRadius);
    d = opSmoothUnion(d, stem, 0.03);

    // 3. Neck Collars (characteristic double ring on a King)
    float collar1 = sdTorus(p - float3(0.0, 1.14, 0.0), float2(0.22, 0.035));
    float collar2 = sdTorus(p - float3(0.0, 1.21, 0.0), float2(0.25, 0.04));
    d = opSmoothUnion(d, collar1, 0.015);
    d = opSmoothUnion(d, collar2, 0.015);

    // 4. Flared Crown Head
    float headH = 0.32;
    float headY = clamp(p.y - 1.24, 0.0, headH);
    float ht = headY / headH;
    float headRadius = lerp(0.18, 0.28, ht);
    float head = sdCappedCylinder(p - float3(0.0, 1.24 + headH * 0.5, 0.0), headH * 0.5, headRadius);
    float crownRim = sdTorus(p - float3(0.0, 1.56, 0.0), float2(0.26, 0.03));
    float dome = length((p - float3(0.0, 1.56, 0.0)) * float3(1.0, 1.8, 1.0)) - 0.24;

    d = opSmoothUnion(d, head, 0.02);
    d = opSmoothUnion(d, crownRim, 0.015);
    d = opSmoothUnion(d, dome, 0.02);

    // 5. Finial Orb & Cross (The defining feature of the King)
    float orb = length(p - float3(0.0, 1.72, 0.0)) - 0.065;
    float crossV = sdBox(p - float3(0.0, 1.88, 0.0), float3(0.032, 0.13, 0.032));
    float crossH = sdBox(p - float3(0.0, 1.90, 0.0), float3(0.11, 0.032, 0.032));
    float cross = min(crossV, crossH);

    d = opSmoothUnion(d, orb, 0.015);
    d = opSmoothUnion(d, cross, 0.01);

    return d;
}

// --- Raymarching & Shading ---

float map(float3 p)
{
    // Slow rotation over time using playground's built-in time if available, or static angle
    float angle = 0.55;
    float c = cos(angle);
    float s = sin(angle);
    float3 rotP = float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);

    float king = sdChessKing(rotP);
    float floorPlane = p.y + 0.95; // Ground plane at base of the king
    return min(king, floorPlane);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 32; i++)
    {
        float h = map(ro + rd * t);
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.02, 0.15);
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
        float3 ro = float3(0.0, 0.45, 2.8);
        float3 target = float3(0.0, 0.05, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward * 1.4 + uv.x * right + uv.y * up);

        // Raymarch loop
        float t = 0.0;
        float d = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            d = map(p);
            if (d < 0.001 || t > 10.0) break;
            t += d;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), length(uv));

        if (t < 10.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.7, 0.9, 0.6));
            float3 viewDir = -rd;

            // Differentiate floor vs. King piece
            bool isFloor = (p.y + 0.95) < 0.005;
            float3 albedo = isFloor ? float3(0.22, 0.24, 0.28) : float3(0.88, 0.84, 0.76); // Ivory / Marble tone

            // Lighting
            float diff = max(dot(n, lightDir), 0.0);
            float shadow = calcSoftShadow(p + n * 0.005, lightDir, 0.02, 4.0);
            float3 halfVec = normalize(lightDir + viewDir);
            float spec = pow(max(dot(n, halfVec), 0.0), 48.0) * (isFloor ? 0.1 : 0.55);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0) * 0.25;

            float3 ambient = float3(0.18, 0.20, 0.25);
            col = albedo * (ambient + diff * shadow * 0.95) + spec * shadow + rim;
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
