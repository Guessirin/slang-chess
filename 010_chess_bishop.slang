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

// --- Chess Bishop Assembly ---

float mapBishop(float3 p)
{
    // Base plinth
    float base1 = sdCappedCylinder(p - float3(0.0, -1.25, 0.0), 0.12, 0.65);
    float base2 = sdTorus(p - float3(0.0, -1.10, 0.0), float2(0.56, 0.08));
    float d = opSmoothUnion(base1, base2, 0.04);

    // Lower collar
    float base3 = sdCappedCone(p - float3(0.0, -0.90, 0.0), 0.15, 0.55, 0.36);
    d = opSmoothUnion(d, base3, 0.05);

    // Tapered stem
    float stem = sdCappedCone(p - float3(0.0, -0.25, 0.0), 0.55, 0.36, 0.20);
    d = opSmoothUnion(d, stem, 0.08);

    // Neck collar rings
    float collar1 = sdTorus(p - float3(0.0, 0.32, 0.0), float2(0.26, 0.05));
    float collar2 = sdTorus(p - float3(0.0, 0.42, 0.0), float2(0.22, 0.04));
    d = opSmoothUnion(d, collar1, 0.03);
    d = opSmoothUnion(d, collar2, 0.03);

    // Mitre (pointed bishop head)
    float3 headP = p - float3(0.0, 0.80, 0.0);
    // Squash Y slightly to form an elongated teardrop/oval
    float mitre = sdSphere(headP * float3(1.0, 0.68, 1.0), 0.32);

    // Diagonal miter slit cut
    float3 slitP = p - float3(0.14, 0.90, 0.0);
    float angle = -0.65;
    float c = cos(angle);
    float s = sin(angle);
    slitP.xy = float2(c * slitP.x - s * slitP.y, s * slitP.x + c * slitP.y);
    float slit = sdBox(slitP, float3(0.24, 0.035, 0.45));

    // Subtract slit from the mitre
    mitre = max(mitre, -slit);
    d = opSmoothUnion(d, mitre, 0.04);

    // Top finial ball
    float finial = sdSphere(p - float3(0.0, 1.32, 0.0), 0.085);
    d = opSmoothUnion(d, finial, 0.03);

    return d;
}

float mapScene(float3 p)
{
    // Slowly rotate the bishop around the Y axis
    float t = time * 0.001;
    float c = cos(t);
    float s = sin(t);
    float3 rotP = float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);

    float bishop = mapBishop(rotP);
    float floorPlane = p.y + 1.37;
    return min(bishop, floorPlane);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy) - mapScene(p - e.xyy),
        mapScene(p + e.yxy) - mapScene(p - e.yxy),
        mapScene(p + e.yyx) - mapScene(p - e.yyx)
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
        float3 ro = float3(0.0, 0.35, 3.6);
        float3 target = float3(0.0, -0.05, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float d = 0.0;
        for (int i = 0; i < 100; i++)
        {
            float3 p = ro + rd * t;
            d = mapScene(p);
            if (d < 0.001 || t > 15.0) break;
            t += d;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.16, 0.19, 0.25), uv.y + 0.5);

        if (t < 15.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            // Material color: Checkerboard floor vs. Ivory bishop
            float3 baseColor;
            if (p.y < -1.365)
            {
                float checker = fmod(floor(p.x * 1.5) + floor(p.z * 1.5), 2.0);
                baseColor = (checker == 0.0) ? float3(0.22, 0.24, 0.28) : float3(0.12, 0.13, 0.16);
            }
            else
            {
                baseColor = float3(0.92, 0.88, 0.80); // Ivory finish
            }

            // Blinn-Phong lighting
            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfVec), 0.0), 48.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            col = baseColor * (0.2 + 0.8 * diff) + float3(0.35) * spec + float3(0.12, 0.16, 0.22) * rim;
        }

        // Gamma correction
        col = pow(col, 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
