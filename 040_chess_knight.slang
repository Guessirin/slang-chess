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

float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

// Sharp curved thorn / cone along a segment with tapered tip
float sdThorn(float3 p, float3 a, float3 b, float rBase, float bend) {
    float3 ba = b - a;
    float len = length(ba);
    float3 dir = ba / len;
    
    // Construct local orthonormal basis
    float3 up = abs(dir.y) < 0.99 ? float3(0, 1, 0) : float3(1, 0, 0);
    float3 right = normalize(cross(up, dir));
    up = cross(dir, right);
    
    float3 pa = p - a;
    float h = dot(pa, dir);
    float t = clamp(h / len, 0.0, 1.0);
    
    // Apply upward/backward curve along the thorn length
    float3 localP = pa - dir * h - up * (bend * t * t);
    float radialDist = length(localP);
    
    // Sharp exponential-like taper to a thorn point
    float radius = rBase * pow(1.0 - t, 1.35);
    
    // Distance to tapered profile + end caps
    float dSide = radialDist - radius;
    float dCaps = max(-h, h - len);
    return max(dSide, dCaps);
}

float opSmoothUnion(float d1, float d2, float k) {
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k) {
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- Chess Knight & Thorny Mane Scene ---

// Returns float2(signedDistance, materialID)
// materialID: 1.0 = Knight Body, 2.0 = Thorn Mane, 3.0 = Floor
float2 mapScene(float3 p) {
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);
    
    // 1. Pedestal Base
    float base1 = sdCappedCylinder(p - float3(0.0, -1.15, 0.0), 0.12, 0.72) - 0.03;
    float base2 = sdCappedCylinder(p - float3(0.0, -0.96, 0.0), 0.08, 0.58) - 0.03;
    float collar = sdCappedCylinder(p - float3(0.0, -0.78, 0.0), 0.05, 0.44) - 0.02;
    float dBody = opSmoothUnion(base1, base2, 0.06);
    dBody = opSmoothUnion(dBody, collar, 0.05);

    // 2. Arched Neck & Chest
    float neckLower = sdCapsule(p, float3(0.0, -0.75, 0.05), float3(0.0, 0.05, -0.15), 0.36);
    float neckUpper = sdCapsule(p, float3(0.0, 0.05, -0.15), float3(0.0, 0.65, -0.05), 0.27);
    float chest = sdSphere(p - float3(0.0, -0.35, 0.22), 0.34);
    float dNeck = opSmoothUnion(neckLower, neckUpper, 0.18);
    dNeck = opSmoothUnion(dNeck, chest, 0.16);
    dBody = opSmoothUnion(dBody, dNeck, 0.08);

    // 3. Head, Snout & Ears
    float cranium = sdSphere(p - float3(0.0, 0.68, 0.02), 0.26);
    float snout = sdCapsule(p, float3(0.0, 0.62, 0.08), float3(0.0, 0.35, 0.56), 0.17);
    float jaw = sdCapsule(p, float3(0.0, 0.46, 0.05), float3(0.0, 0.32, 0.46), 0.13);
    float dHead = opSmoothUnion(cranium, snout, 0.12);
    dHead = opSmoothUnion(dHead, jaw, 0.08);

    // Symmetric Ears
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(pSym, float3(0.11, 0.85, -0.06), float3(0.16, 1.12, -0.14), 0.045);
    dHead = opSmoothUnion(dHead, ear, 0.04);

    // Eye socket indentations
    float eyeCut = sdSphere(pSym - float3(0.21, 0.66, 0.16), 0.065);
    dHead = opSmoothSubtraction(eyeCut, dHead, 0.03);

    dBody = opSmoothUnion(dBody, dHead, 0.1);

    // 4. Thorny Mane (Spikes curving out along the back ridge of the neck)
    float dThorns = 1e5;
    const int NUM_THORNS = 9;
    for (int i = 0; i < NUM_THORNS; i++) {
        float t = float(i) / float(NUM_THORNS - 1); // 0 (top of head) to 1 (base of neck)
        
        // Spine curve along the back of the knight's neck
        float yPos = lerp(0.86, -0.58, t);
        float zPos = -0.18 - 0.14 * sin(t * 3.14159);
        
        // Thorn length & thickness vary naturally along the crest
        float sizeScale = sin(t * 2.6 + 0.35) * 0.65 + 0.55;
        float thornLen = 0.42 * sizeScale;
        float thornRad = 0.075 * sizeScale;
        
        // Direction sweeps backward and slightly downward as it goes down the neck
        float3 root = float3(0.0, yPos, zPos + 0.06);
        float3 dir = normalize(float3(0.0, lerp(0.35, -0.35, t), -1.0));
        float3 tip = root + dir * thornLen;
        
        float thorn = sdThorn(p, root, tip, thornRad, 0.08 * sizeScale);
        dThorns = min(dThorns, thorn);
    }

    // 5. Floor plane
    float dFloor = p.y + 1.30;

    // Combine materials
    float2 res = float2(dBody, 1.0);
    if (dThorns < res.x) {
        // Blend thorns slightly into the neck while keeping sharp tips
        res = float2(opSmoothUnion(dBody, dThorns, 0.025), 2.0);
    }
    if (dFloor < res.x) {
        res = float2(dFloor, 3.0);
    }
    return res;
}

float3 calcNormal(float3 p) {
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float k) {
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48; i++) {
        float h = mapScene(ro + rd * t).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.02, 0.15);
        if (res < 0.005 || t > maxt) break;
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

        // Camera setup (3/4 angle to clearly show both profile and thorny mane)
        float3 ro = float3(2.35, 0.25, 1.85);
        float3 target = float3(0.0, -0.12, -0.05);
        float3 fwd = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), fwd));
        float3 up = cross(fwd, right);
        float3 rd = normalize(fwd * 1.45 + uv.x * right + uv.y * up);

        // Raymarching
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 110; i++) {
            float3 p = ro + rd * t;
            float2 hit = mapScene(p);
            if (hit.x < 0.001) {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.18, 0.20, 0.26), uv.y + 0.5);

        if (matID > 0.0) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;

            // Material colors
            float3 albedo = float3(0.8);
            float roughness = 0.35;
            if (matID == 1.0) {
                // Obsidian / dark slate marble for the knight body
                albedo = float3(0.16, 0.17, 0.21);
                roughness = 0.25;
            } else if (matID == 2.0) {
                // Crimson-bronze metallic sheen for the thorny mane
                albedo = float3(0.65, 0.16, 0.14);
                roughness = 0.20;
            } else if (matID == 3.0) {
                // Subtle chessboard tile pattern on the floor
                float checker = fmod(floor(p.x * 1.2) + floor(p.z * 1.2), 2.0);
                albedo = lerp(float3(0.12, 0.13, 0.15), float3(0.24, 0.25, 0.28), abs(checker));
                roughness = 0.6;
            }

            // Key light & Rim light
            float3 lightDir = normalize(float3(1.8, 2.6, 1.5));
            float3 rimDir = normalize(float3(-1.5, 1.0, -2.0));
            float shadow = calcSoftShadow(p + n * 0.005, lightDir, 0.02, 5.0, 12.0);

            float diff = max(dot(n, lightDir), 0.0) * shadow;
            float3 halfVec = normalize(lightDir + v);
            float spec = pow(max(dot(n, halfVec), 0.0), lerp(64.0, 8.0, roughness)) * shadow;
            float rim = pow(1.0 - max(dot(n, v), 0.0), 3.0) * max(dot(n, rimDir), 0.0);

            float3 ambient = float3(0.14, 0.16, 0.22);
            col = albedo * (ambient + diff * float3(1.0, 0.96, 0.90))
                + float3(0.95, 0.92, 0.88) * spec * 0.55
                + float3(0.45, 0.55, 0.85) * rim * 0.45;

            // Distance fog
            col = lerp(col, float3(0.08, 0.09, 0.12), smoothstep(4.0, 11.0, t));
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
