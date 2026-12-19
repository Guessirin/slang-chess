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

float sdSphere(float3 p, float s) {
    return length(p) - s;
}

float sdRoundCone(float3 p, float r1, float r2, float h) {
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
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

float opSmoothUnion(float d1, float d2, float k) {
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k) {
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- Material & Scene Evaluation ---
// Returns float2(distance, materialID)
// 1.0 = Marble Stone Body, 2.0 = Sclera (Eye White), 3.0 = Iris, 4.0 = Pupil, 5.0 = Floor
float2 map(float3 p) {
    // 1. Pedestal Base
    float base1 = sdRoundCone(p - float3(0.0, -0.95, 0.0), 0.56, 0.50, 0.14);
    float base2 = sdRoundCone(p - float3(0.0, -0.80, 0.0), 0.46, 0.36, 0.16);
    float body = opSmoothUnion(base1, base2, 0.04);

    // 2. Arched Neck & Chest
    float neck = sdCapsule(p, float3(0.0, -0.68, -0.05), float3(0.0, 0.25, -0.14), 0.31);
    float chest = sdEllipsoid(p - float3(0.0, -0.25, 0.10), float3(0.32, 0.38, 0.34));
    body = opSmoothUnion(body, neck, 0.12);
    body = opSmoothUnion(body, chest, 0.14);

    // 3. Head, Snout & Cheekbones
    float cranium = sdEllipsoid(p - float3(0.0, 0.34, -0.04), float3(0.26, 0.28, 0.30));
    float snout = sdCapsule(p, float3(0.0, 0.30, 0.04), float3(0.0, 0.08, 0.48), 0.16);
    float muzzleTip = sdSphere(p - float3(0.0, 0.06, 0.50), 0.17);
    body = opSmoothUnion(body, cranium, 0.10);
    body = opSmoothUnion(body, snout, 0.10);
    body = opSmoothUnion(body, muzzleTip, 0.06);

    // Symmetry along X for paired facial features
    float3 sp = float3(abs(p.x), p.y, p.z);

    // Nostrils
    float nostril = sdSphere(sp - float3(0.085, 0.08, 0.61), 0.045);
    body = opSmoothSubtraction(nostril, body, 0.02);

    // 4. Eye Sockets & Sculpted Brow Ridge
    float3 eyeCenter = float3(0.185, 0.33, 0.14);
    float socket = sdSphere(sp - eyeCenter, 0.095);
    body = opSmoothSubtraction(socket, body, 0.025);

    // Brow ridge arching over the socket
    float brow = sdCapsule(sp, float3(0.11, 0.43, 0.22), float3(0.24, 0.39, 0.06), 0.042);
    body = opSmoothUnion(body, brow, 0.035);

    // Lower eyelid rim
    float lowerLid = sdCapsule(sp, float3(0.12, 0.25, 0.21), float3(0.23, 0.26, 0.07), 0.032);
    body = opSmoothUnion(body, lowerLid, 0.03);

    // 5. Ears & Stylized Mane Crest
    float ear = sdCapsule(sp, float3(0.11, 0.55, -0.10), float3(0.14, 0.78, -0.06), 0.045);
    body = opSmoothUnion(body, ear, 0.03);

    float mane = sdCapsule(p, float3(0.0, 0.56, -0.18), float3(0.0, -0.62, -0.34), 0.11);
    float maneRidge = sdCapsule(p, float3(0.0, 0.60, -0.22), float3(0.0, -0.58, -0.39), 0.065);
    body = opSmoothUnion(body, mane, 0.06);
    body = opSmoothUnion(body, maneRidge, 0.03);

    float2 res = float2(body, 1.0);

    // 6. Detailed Eyeball (Sclera, Iris, Pupil)
    float eyeball = sdSphere(sp - eyeCenter, 0.078);
    if (eyeball < res.x) {
        res = float2(eyeball, 2.0);
    }

    // Gaze direction (angled outward and slightly forward)
    float3 gazeDir = normalize(float3(0.75, -0.05, 0.65));
    float3 irisCenter = eyeCenter + gazeDir * 0.048;
    float iris = sdSphere(sp - irisCenter, 0.044);
    if (iris < res.x + 0.001 && eyeball < 0.005) {
        res = float2(min(res.x, iris), 3.0);
    }

    float3 pupilCenter = eyeCenter + gazeDir * 0.068;
    float pupil = sdSphere(sp - pupilCenter, 0.022);
    if (pupil < res.x + 0.001 && eyeball < 0.005) {
        res = float2(min(res.x, pupil), 4.0);
    }

    // 7. Ground Plane
    float floorDist = p.y + 0.96;
    if (floorDist < res.x) {
        res = float2(floorDist, 5.0);
    }

    return res;
}

float3 calcNormal(float3 p) {
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float tmax) {
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48; i++) {
        float h = map(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.01, 0.15);
        if (res < 0.005 || t > tmax) break;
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

        // Three-quarter camera angle to showcase both the profile and the eyes
        float3 ro = float3(1.45, 0.42, 1.75);
        float3 target = float3(0.0, -0.05, 0.08);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(forward, float3(0.0, 1.0, 0.0)));
        float3 up = cross(right, forward);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 120; i++) {
            float2 hit = map(ro + rd * t);
            if (hit.x < 0.001) {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.03, 0.04, 0.06), length(uv));

        if (matID > 0.5) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 viewDir = -rd;

            // Key light & Rim light
            float3 lightDir = normalize(float3(0.7, 0.9, 0.6));
            float3 rimLightDir = normalize(float3(-0.8, 0.5, -0.6));

            float diff = max(dot(n, lightDir), 0.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0) * max(dot(n, rimLightDir), 0.0);
            float shadow = calcSoftShadow(p + n * 0.005, lightDir, 0.02, 4.0);

            float3 baseColor = float3(0.85, 0.82, 0.76);
            float specPower = 32.0;
            float specIntensity = 0.35;

            if (matID == 1.0) {
                // Subtle stone grain on the knight's body
                float grain = sin(p.x * 18.0 + sin(p.y * 12.0)) * 0.03;
                baseColor = float3(0.86, 0.83, 0.78) + grain;
            } else if (matID == 2.0) {
                // Glossy Sclera (Eye White)
                baseColor = float3(0.96, 0.95, 0.93);
                specPower = 128.0;
                specIntensity = 1.2;
            } else if (matID == 3.0) {
                // Amber/Gold Iris
                baseColor = float3(0.82, 0.48, 0.12);
                specPower = 160.0;
                specIntensity = 1.4;
            } else if (matID == 4.0) {
                // Deep Glossy Pupil
                baseColor = float3(0.02, 0.02, 0.03);
                specPower = 200.0;
                specIntensity = 1.6;
            } else if (matID == 5.0) {
                // Checkered Board Floor
                float2 checker = floor(p.xz * 1.4);
                float pattern = fmod(abs(checker.x + checker.y), 2.0);
                baseColor = lerp(float3(0.18, 0.20, 0.24), float3(0.42, 0.44, 0.48), pattern);
                specIntensity = 0.1;
            }

            // Specular highlight (Blinn-Phong)
            float3 halfVec = normalize(lightDir + viewDir);
            float spec = pow(max(dot(n, halfVec), 0.0), specPower) * specIntensity;

            // Ambient occlusion approximation along the y-axis
            float ao = clamp(0.65 + 0.35 * n.y, 0.2, 1.0);

            col = baseColor * (0.22 * ao + 0.85 * diff * shadow);
            col += float3(1.0, 0.97, 0.92) * spec * shadow;
            col += float3(0.35, 0.45, 0.65) * rim * 0.6;
        }

        // Gamma correction
        col = pow(clamp(col, 0.0, 1.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
