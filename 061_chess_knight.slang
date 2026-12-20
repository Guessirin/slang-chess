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

float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdRoundCone(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 ba = b - a;
    float l2 = dot(ba, ba);
    float rr = r1 - r2;
    float a2 = l2 - rr * rr;
    float il2 = 1.0 / l2;

    float3 pa = p - a;
    float y = dot(pa, ba);
    float z = y - l2;
    float3 d = pa * l2 - ba * y;
    float x2 = dot(d, d);
    float y2 = y * y * l2;
    float z2 = z * z * l2;

    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) return sqrt(x2 + z2) * il2 - r2;
    if (sign(y) * a2 * y2 < k) return sqrt(x2 + y2) * il2 - r1;
    return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1;
}

float sdCappedCylinder(float3 p, float h, float r) {
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdTorus(float3 p, float2 t) {
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float opSmoothUnion(float d1, float d2, float k) {
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k) {
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- Chess Knight Scene SDF ---

float mapKnight(float3 p) {
    // 1. Pedestal Base
    float base = sdCappedCylinder(p - float3(0.0, -1.15, 0.0), 0.12, 0.62);
    float rim1 = sdTorus(p - float3(0.0, -1.03, 0.0), float2(0.58, 0.06));
    float rim2 = sdTorus(p - float3(0.0, -0.88, 0.0), float2(0.46, 0.05));
    float waist = sdRoundCone(p, float3(0.0, -0.95, 0.0), float3(0.0, -0.55, 0.0), 0.48, 0.34);
    float collar = sdTorus(p - float3(0.0, -0.55, 0.0), float2(0.35, 0.045));

    float d = opSmoothUnion(base, rim1, 0.03);
    d = opSmoothUnion(d, waist, 0.05);
    d = opSmoothUnion(d, rim2, 0.03);
    d = opSmoothUnion(d, collar, 0.03);

    // 2. Arched Chest & Neck
    float lowerNeck = sdRoundCone(p, float3(0.0, -0.55, 0.02), float3(0.0, 0.15, -0.14), 0.34, 0.25);
    float upperNeck = sdRoundCone(p, float3(0.0, 0.15, -0.14), float3(0.0, 0.65, 0.04), 0.25, 0.21);
    float chest = sdSphere(p - float3(0.0, -0.15, 0.14), 0.26);

    float body = opSmoothUnion(lowerNeck, upperNeck, 0.14);
    body = opSmoothUnion(body, chest, 0.15);
    d = opSmoothUnion(d, body, 0.08);

    // 3. Head, Muzzle & Jaw
    float cranium = sdSphere(p - float3(0.0, 0.68, 0.02), 0.23);
    float muzzle = sdRoundCone(p, float3(0.0, 0.64, 0.08), float3(0.0, 0.36, 0.48), 0.20, 0.12);
    float jaw = sdCapsule(p, float3(0.0, 0.42, 0.12), float3(0.0, 0.33, 0.42), 0.09);

    float head = opSmoothUnion(cranium, muzzle, 0.08);
    head = opSmoothUnion(head, jaw, 0.07);
    d = opSmoothUnion(d, head, 0.06);

    // 4. Symmetric Ears & Carved Eyes
    float3 symP = float3(abs(p.x), p.y, p.z);
    float ear = sdRoundCone(symP, float3(0.11, 0.84, -0.04), float3(0.15, 1.12, -0.08), 0.065, 0.015);
    d = opSmoothUnion(d, ear, 0.03);

    // Subtle eye socket & brow ridge
    float eyeSocket = sdSphere(symP - float3(0.16, 0.64, 0.16), 0.055);
    d = opSmoothSubtraction(eyeSocket, d, 0.02);

    float brow = sdCapsule(symP, float3(0.13, 0.70, 0.10), float3(0.15, 0.67, 0.22), 0.025);
    d = opSmoothUnion(d, brow, 0.02);

    // 5. Stylized Mane Crest
    float mane = sdCapsule(p, float3(0.0, 0.85, -0.14), float3(0.0, -0.42, -0.24), 0.075);
    // Add segmented notches along the mane
    float notch = sin(p.y * 28.0) * 0.015;
    d = opSmoothUnion(d, mane + notch, 0.04);

    return d;
}

float mapScene(float3 p, float time) {
    // Slowly rotate the knight around the Y axis
    float angle = time * 0.7;
    float c = cos(angle);
    float s = sin(angle);
    float3 rotP = float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);

    float knight = mapKnight(rotP);
    float floorPlane = p.y + 1.27;
    return min(knight, floorPlane);
}

// --- Normals, Shadows & Rendering ---

float3 calcNormal(float3 p, float time) {
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time) - mapScene(p - e.xyy, time),
        mapScene(p + e.yxy, time) - mapScene(p - e.yxy, time),
        mapScene(p + e.yyx, time) - mapScene(p - e.yyx, time)
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float time) {
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 32; i++) {
        float h = mapScene(ro + rd * t, time);
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.02, 0.2);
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
        float3 ro = float3(0.0, 0.15, 3.1);
        float3 ta = float3(0.0, -0.1, 0.0);
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Raymarch loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++) {
            float3 p = ro + rd * t;
            float d = mapScene(p, time);
            if (d < 0.001) {
                hit = true;
                break;
            }
            t += d;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), length(uv));

        if (hit) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p, time);
            float3 lightDir = normalize(float3(1.5, 2.5, 2.0));

            // Check if we hit the floor or the knight
            bool isFloor = (p.y < -1.265);
            float3 albedo;
            if (isFloor) {
                // Subtle chessboard tile pattern on the floor
                float2 tile = floor(p.xz * 1.2);
                float checker = fmod(abs(tile.x + tile.y), 2.0);
                albedo = lerp(float3(0.18, 0.20, 0.24), float3(0.32, 0.34, 0.38), checker);
            } else {
                // Warm ivory/marble tone for the knight
                albedo = float3(0.92, 0.88, 0.80);
            }

            // Lighting (Diffuse + Specular + Rim + Soft Shadow)
            float diff = max(dot(n, lightDir), 0.0);
            float shadow = calcSoftShadow(p + n * 0.005, lightDir, 0.02, 5.0, time);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), isFloor ? 16.0 : 64.0);
            float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

            float3 ambient = float3(0.16, 0.18, 0.22);
            col = albedo * (ambient + diff * shadow * float3(1.0, 0.96, 0.90));
            col += spec * shadow * (isFloor ? 0.15 : 0.45);
            col += rim * float3(0.25, 0.35, 0.50) * (isFloor ? 0.1 : 0.4);

            // Distance fog on the floor
            col = lerp(col, float3(0.04, 0.05, 0.07), smoothstep(3.0, 10.0, t));
        }

        // Gamma correction
        col = pow(col, float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
