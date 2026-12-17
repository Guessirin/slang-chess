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

float sdSphere(float3 p, float r) {
    return length(p) - r;
}

float sdCappedCylinder(float3 p, float h, float r) {
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdCappedCone(float3 p, float h, float r1, float r2) {
    float2 q = float2(length(p.xz), p.y);
    float2 k1 = float2(r2, h);
    float2 k2 = float2(r2 - r1, 2.0 * h);
    float2 ca = float2(q.x - min(q.x, (q.y < 0.0) ? r1 : r2), abs(q.y) - h);
    float2 cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    float s = (cb.x < 0.0 && ca.y < 0.0) ? -1.0 : 1.0;
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

float sdBox(float3 p, float3 b) {
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float opSmoothUnion(float d1, float d2, float k) {
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k) {
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- Bishop Scene SDF ---

float mapBishop(float3 p) {
    // Base pedestal
    float base1 = sdCappedCylinder(p - float3(0.0, -1.25, 0.0), 0.08, 0.55);
    float base2 = sdCappedCone(p - float3(0.0, -1.10, 0.0), 0.10, 0.52, 0.40);
    float d = opSmoothUnion(base1, base2, 0.04);

    // Tapered stem
    float stem = sdCappedCone(p - float3(0.0, -0.35, 0.0), 0.65, 0.36, 0.18);
    d = opSmoothUnion(d, stem, 0.08);

    // Collar ring below the head
    float collar = sdCappedCylinder(p - float3(0.0, 0.32, 0.0), 0.04, 0.28);
    d = opSmoothUnion(d, collar, 0.03);

    // Mitre (pointed bishop head)
    float3 headPos = p - float3(0.0, 0.72, 0.0);
    // Elongate sphere vertically to form an ovoid mitre
    float mitre = sdSphere(headPos * float3(1.15, 0.68, 1.15), 0.30);
    d = opSmoothUnion(d, mitre, 0.05);

    // Diagonal miter slit (rotated 45 degrees on Z)
    float3 slitPos = p - float3(0.14, 0.82, 0.0);
    float c = 0.70710678;
    float s = 0.70710678;
    slitPos.xy = float2(c * slitPos.x - s * slitPos.y, s * slitPos.x + c * slitPos.y);
    float slit = sdBox(slitPos, float3(0.22, 0.025, 0.40));
    d = opSmoothSubtraction(slit, d, 0.015);

    // Finial ball on top
    float finial = sdSphere(p - float3(0.0, 1.18, 0.0), 0.08);
    d = opSmoothUnion(d, finial, 0.02);

    return d;
}

float mapScene(float3 p, out int matID) {
    float bishopDist = mapBishop(p);
    float floorDist = p.y + 1.33;

    if (bishopDist < floorDist) {
        matID = 1; // Bishop material
        return bishopDist;
    } else {
        matID = 2; // Checkered floor material
        return floorDist;
    }
}

float3 calcNormal(float3 p) {
    int dummy;
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, dummy) - mapScene(p - e.xyy, dummy),
        mapScene(p + e.yxy, dummy) - mapScene(p - e.yxy, dummy),
        mapScene(p + e.yyx, dummy) - mapScene(p - e.yyx, dummy)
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

        // Orbiting camera
        float angle = time * 0.6;
        float3 ro = float3(sin(angle) * 3.2, 0.4, cos(angle) * 3.2);
        float3 ta = float3(0.0, -0.1, 0.0);

        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.6 * cw);

        // Raymarching loop
        float t = 0.0;
        int matID = 0;
        for (int i = 0; i < 96; i++) {
            float3 p = ro + rd * t;
            float d = mapScene(p, matID);
            if (d < 0.001 || t > 15.0) break;
            t += d;
        }

        float3 col = float3(0.12, 0.14, 0.18); // Background

        if (t < 15.0) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));

            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(reflect(-lightDir, n), -rd), 0.0), 32.0);
            float amb = 0.25;

            if (matID == 1) {
                // Ivory/marble bishop finish
                float3 baseColor = float3(0.92, 0.88, 0.80);
                col = baseColor * (amb + diff * 0.85) + float3(1.0) * spec * 0.4;
            } else {
                // Subtle chessboard floor pattern
                float checker = fmod(floor(p.x * 1.2) + floor(p.z * 1.2), 2.0);
                float3 tileCol = (checker == 0.0) ? float3(0.22, 0.24, 0.28) : float3(0.35, 0.38, 0.42);
                float fog = exp(-0.08 * t * t);
                col = lerp(col, tileCol * (amb + diff * 0.7), fog);
            }
        }

        // Gamma correction
        col = pow(col, float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
