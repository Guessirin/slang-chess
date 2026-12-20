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

float sdCylinder(float3 p, float h, float r) {
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdEllipsoid(float3 p, float3 r) {
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

float sdCone(float3 p, float2 c, float h) {
    float2 q = h * float2(c.x / c.y, -1.0);
    float2 w = float2(length(p.xz), p.y);
    float2 a = w - q * clamp(dot(w, q) / dot(q, q), 0.0, 1.0);
    float2 b = w - q * float2(clamp(w.x / q.x, 0.0, 1.0), 1.0);
    float k = sign(q.y);
    float d = min(dot(a, a), dot(b, b));
    float s = max(k * (w.x * q.y - w.y * q.x), k * (w.y - q.y));
    return sqrt(d) * sign(s);
}

// Smooth minimum for organic blending
float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// Smooth subtraction for carving details (eyes, nostrils, jaw)
float smax(float a, float b, float k) {
    return -smin(-a, -b, k);
}

float2x2 rot2D(float a) {
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

// --- Chess Knight Signed Distance Field ---

float mapKnight(float3 p) {
    // 1. Pedestal Base
    float base1 = sdCylinder(p - float3(0.0, -1.25, 0.0), 0.12, 0.72) - 0.03;
    float base2 = sdCylinder(p - float3(0.0, -1.05, 0.0), 0.08, 0.58) - 0.03;
    float collar = sdCylinder(p - float3(0.0, -0.88, 0.0), 0.05, 0.48) - 0.03;
    float pedestal = smin(base1, base2, 0.04);
    pedestal = smin(pedestal, collar, 0.03);

    // 2. Arched Neck & Chest
    float chest = sdEllipsoid(p - float3(0.0, -0.45, 0.05), float3(0.42, 0.50, 0.46));
    float neck = sdCapsule(p, float3(0.0, -0.55, 0.08), float3(0.0, 0.35, -0.10), 0.33);
    float body = smin(chest, neck, 0.18);

    // 3. Head & Snout (tilted downward slightly)
    float3 hp = p - float3(0.0, 0.42, -0.05);
    hp.yz = mul(rot2D(0.35), hp.yz); // Tilt head forward
    float cranium = sdEllipsoid(hp, float3(0.26, 0.30, 0.34));
    float snout = sdCapsule(hp, float3(0.0, -0.02, 0.10), float3(0.0, -0.08, 0.58), 0.17);
    // Taper snout tip
    snout = smin(snout, sdSphere(hp - float3(0.0, -0.09, 0.60), 0.14), 0.08);
    float head = smin(cranium, snout, 0.14);

    // 4. Symmetric Features (Ears, Eyes, Nostrils)
    float3 symP = float3(abs(hp.x), hp.y, hp.z);

    // Pointed Ears
    float3 earP = symP - float3(0.13, 0.34, -0.12);
    earP.xy = mul(rot2D(-0.18), earP.xy);
    earP.yz = mul(rot2D(-0.25), earP.yz);
    float ear = sdCone(earP, float2(0.35, 0.93), 0.28) - 0.015;
    head = smin(head, ear, 0.04);

    // Carved Eye Sockets & Brow Ridge
    float eyeSocket = sdSphere(symP - float3(0.21, 0.07, 0.16), 0.065);
    head = smax(head, -eyeSocket, 0.025);
    float eyeBall = sdSphere(symP - float3(0.18, 0.065, 0.15), 0.042);
    head = min(head, eyeBall);

    // Nostrils & Mouth Groove
    float nostril = sdSphere(symP - float3(0.09, -0.05, 0.68), 0.035);
    head = smax(head, -nostril, 0.015);
    float mouth = sdCapsule(hp, float3(-0.15, -0.16, 0.42), float3(0.15, -0.16, 0.64), 0.015);
    head = smax(head, -mouth, 0.01);

    // 5. Stylized Ridge Mane along back of neck
    float mane = sdCapsule(p, float3(0.0, 0.65, -0.24), float3(0.0, -0.60, -0.34), 0.08);
    // Add subtle ridges along the mane
    float wave = sin(p.y * 28.0) * 0.012;
    mane += wave;

    float knight = smin(body, head, 0.10);
    knight = smin(knight, mane, 0.05);
    knight = smin(knight, pedestal, 0.04);

    return knight;
}

// Scene distance (Knight + Floor plane)
float2 mapScene(float3 p) {
    float knight = mapKnight(p);
    float floorDist = p.y + 1.40;
    if (knight < floorDist) return float2(knight, 1.0);
    return float2(floorDist, 2.0);
}

float3 calcNormal(float3 p) {
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

// Soft shadows
float calcShadow(float3 ro, float3 rd) {
    float res = 1.0;
    float t = 0.02;
    for (int i = 0; i < 48; i++) {
        float h = mapScene(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.01, 0.2);
        if (res < 0.001 || t > 5.0) break;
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

        // Orbiting Camera
        float angle = time * 0.6 + 0.8;
        float3 ro = float3(sin(angle) * 3.2, 0.35, cos(angle) * 3.2);
        float3 target = float3(0.0, -0.25, 0.0);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 100; i++) {
            float2 hit = mapScene(ro + rd * t);
            if (hit.x < 0.001) {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.18, 0.20, 0.26), uv.y + 0.5);

        if (matID > 0.5) {
            float3 pos = ro + rd * t;
            float3 n = calcNormal(pos);
            float3 lightDir = normalize(float3(1.5, 2.5, 1.8));
            float3 viewDir = -rd;
            float3 halfDir = normalize(lightDir + viewDir);

            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfDir), 0.0), 48.0);
            float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);
            float shadow = calcShadow(pos + n * 0.005, lightDir);

            if (matID < 1.5) {
                // Glossy Ivory / Marble Knight Material
                float3 baseColor = float3(0.92, 0.88, 0.80);
                col = baseColor * (0.22 + 0.85 * diff * shadow)
                    + float3(1.0, 0.96, 0.90) * spec * 0.65 * shadow
                    + float3(0.4, 0.5, 0.7) * fresnel * 0.25;
            } else {
                // Checkered Chessboard Floor
                float2 tile = floor(pos.xz * 1.1);
                float checker = fmod(abs(tile.x + tile.y), 2.0);
                float3 boardCol = lerp(float3(0.15, 0.16, 0.19), float3(0.75, 0.72, 0.66), checker);
                float fade = exp(-0.08 * t * t);
                col = lerp(col, boardCol * (0.3 + 0.7 * diff * shadow), fade);
            }
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
