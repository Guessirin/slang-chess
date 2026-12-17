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

float sdCylinder(float3 p, float r, float h)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdCappedCone(float3 p, float h, float r1, float r2)
{
    float2 q = float2(length(p.xz), p.y);
    float2 k1 = float2(r2, h);
    float2 k2 = float2(r2 - r1, 2.0 * h);
    float2 ca = float2(q.x - min(q.x, (q.y < 0.0) ? r1 : r2), abs(q.y) - h);
    float2 cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    float s = (cb.x < 0.0 && ca.y < 0.0) ? -1.0 : 1.0;
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// --- Chess Rook SDF ---

float sdRook(float3 p)
{
    // Rotate slowly around Y axis
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);

    // 1. Base plinth and molded step
    float base = sdCylinder(p - float3(0.0, -1.05, 0.0), 0.62, 0.12);
    float baseRim = sdTorus(p - float3(0.0, -0.92, 0.0), float2(0.56, 0.07));
    float d = opSmoothUnion(base, baseRim, 0.04);

    // 2. Tapered main column body
    float body = sdCappedCone(p - float3(0.0, -0.1, 0.0), 0.78, 0.48, 0.34);
    d = opSmoothUnion(d, body, 0.08);

    // 3. Collar ring below the crown
    float collar = sdTorus(p - float3(0.0, 0.65, 0.0), float2(0.38, 0.055));
    d = opSmoothUnion(d, collar, 0.03);

    // 4. Turret crown (outer cylinder minus inner cup)
    float crownOuter = sdCylinder(p - float3(0.0, 0.90, 0.0), 0.46, 0.22);
    float crownInner = sdCylinder(p - float3(0.0, 0.98, 0.0), 0.30, 0.18);
    float crown = max(crownOuter, -crownInner);

    // 5. Battlement notches (4 merlons / 2 orthogonal slots)
    float notch1 = sdBox(p - float3(0.0, 1.06, 0.0), float3(0.60, 0.10, 0.11));
    float notch2 = sdBox(p - float3(0.0, 1.06, 0.0), float3(0.11, 0.10, 0.60));
    crown = max(crown, -min(notch1, notch2));

    d = opSmoothUnion(d, crown, 0.02);
    return d;
}

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        sdRook(p + e.xyy) - sdRook(p - e.xyy),
        sdRook(p + e.yxy) - sdRook(p - e.yxy),
        sdRook(p + e.yyx) - sdRook(p - e.yyx)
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
        float3 ro = float3(0.0, 0.35, 3.1);
        float3 target = float3(0.0, -0.05, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right * 0.85 + uv.y * up * 0.85);

        // Raymarch loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; ++i)
        {
            float3 p = ro + rd * t;
            float d = sdRook(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.16, 0.19, 0.25), uv.y * 0.5 + 0.5);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            // Warm ivory chess piece shading
            float3 albedo = float3(0.92, 0.87, 0.78);
            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            col = albedo * (0.22 + 0.78 * diff) + float3(0.35) * spec + float3(0.12, 0.15, 0.2) * rim;
        }

        return float4(pow(saturate(col), 1.0 / 2.2), 1.0);
	});
}
