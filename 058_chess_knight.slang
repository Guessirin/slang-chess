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
    float x2 = dot(pa * l2 - ba * y, pa * l2 - ba * y);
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

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float3x3 rotateY(float a) {
    float s = sin(a), c = cos(a);
    return float3x3(c, 0, s, 0, 1, 0, -s, 0, c);
}

float3x3 rotateZ(float a) {
    float s = sin(a), c = cos(a);
    return float3x3(c, -s, 0, s, c, 0, 0, 0, 1);
}

float3x3 rotateX(float a) {
    float s = sin(a), c = cos(a);
    return float3x3(1, 0, 0, 0, c, -s, 0, s, c);
}

// --- Wing SDF ---
float sdWing(float3 p) {
    // Mirror across X axis for symmetrical left and right wings
    p.x = abs(p.x);
    
    // Anchor wing at the knight's shoulder/back
    p -= float3(0.24, 0.35, -0.08);
    
    // Subtle organic flap and sweep angle
    float flap = sin(time * 2.5) * 0.14;
    p = mul(rotateY(-0.48 - flap * 0.5), p);
    p = mul(rotateZ(0.22 + flap), p);
    p = mul(rotateX(-0.15), p);

    // Upper wing bone (leading edge)
    float wing = sdRoundCone(p, float3(0.0, 0.0, 0.0), float3(0.45, 0.42, -0.10), 0.075, 0.045);
    wing = smin(wing, sdRoundCone(p, float3(0.45, 0.42, -0.10), float3(0.95, 0.68, -0.25), 0.045, 0.02), 0.04);

    // Layered primary & secondary feathers
    for (int i = 0; i < 6; i++) {
        float t = float(i) / 5.0;
        float3 root = lerp(float3(0.12, 0.08, -0.02), float3(0.78, 0.58, -0.20), t);
        float featherLen = lerp(0.52, 0.92, sin(t * 2.3 + 0.4));
        float3 tip = root + float3(featherLen * 0.72, -featherLen * 0.48 + t * 0.38, -0.16 - t * 0.10);
        
        // Tapered feather blade
        float f = sdRoundCone(p, root, tip, 0.052, 0.012);
        wing = smin(wing, f, 0.035);
    }

    // Inner covert feathers for volume
    for (int j = 0; j < 4; j++) {
        float t = float(j) / 3.0;
        float3 root = lerp(float3(0.08, 0.05, 0.02), float3(0.55, 0.42, -0.10), t);
        float3 tip = root + float3(0.32, -0.22 + t * 0.15, -0.05);
        float f = sdRoundCone(p, root, tip, 0.048, 0.015);
        wing = smin(wing, f, 0.04);
    }

    return wing;
}

// --- Full Chess Knight Scene ---
float2 map(float3 p) {
    // Rotate entire piece slowly for display
    p = mul(rotateY(time * 0.5), p);

    // 1. Pedestal Base
    float base = sdCappedCylinder(p - float3(0.0, -0.85, 0.0), 0.08, 0.58);
    base = min(base, sdCappedCylinder(p - float3(0.0, -0.74, 0.0), 0.05, 0.50));
    float collar = sdRoundCone(p, float3(0.0, -0.70, 0.0), float3(0.0, -0.45, 0.0), 0.44, 0.34);
    float d = smin(base, collar, 0.04);

    // 2. Knight Torso & Arched Neck
    float chest = sdRoundCone(p, float3(0.0, -0.45, 0.02), float3(0.0, 0.25, -0.06), 0.35, 0.24);
    float neck = sdRoundCone(p, float3(0.0, 0.20, -0.05), float3(0.0, 0.72, 0.08), 0.24, 0.17);
    d = smin(d, chest, 0.08);
    d = smin(d, neck, 0.12);

    // 3. Horse Head & Muzzle
    float head = sdRoundCone(p, float3(0.0, 0.70, 0.06), float3(0.0, 0.46, 0.46), 0.18, 0.11);
    float jaw = sdCapsule(p, float3(0.0, 0.56, 0.05), float3(0.0, 0.42, 0.40), 0.09);
    d = smin(d, head, 0.08);
    d = smin(d, jaw, 0.07);

    // 4. Ears & Mane Ridge
    float3 ep = float3(abs(p.x), p.y, p.z);
    float ear = sdRoundCone(ep, float3(0.09, 0.80, 0.02), float3(0.11, 0.98, -0.04), 0.045, 0.01);
    float mane = sdCapsule(p, float3(0.0, 0.82, -0.06), float3(0.0, -0.10, -0.26), 0.065);
    d = smin(d, ear, 0.03);
    d = smin(d, mane, 0.06);

    // 5. Wings
    float wings = sdWing(p);
    d = smin(d, wings, 0.05);

    // 6. Ground plane (Material ID = 2.0)
    float floorDist = p.y + 0.93;
    if (floorDist < d) {
        return float2(floorDist, 2.0);
    }
    return float2(d, 1.0);
}

float3 calcNormal(float3 p) {
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

float calcShadow(float3 ro, float3 rd) {
    float res = 1.0;
    float t = 0.02;
    for (int i = 0; i < 32; i++) {
        float h = map(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.02, 0.2);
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

        // Camera setup
        float3 ro = float3(0.0, 0.35, 3.1);
        float3 ta = float3(0.0, 0.05, 0.0);
        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++) {
            float2 res = map(ro + rd * t);
            if (res.x < 0.001) {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.07, 0.09, 0.13), float3(0.16, 0.20, 0.28), uv.y + 0.5);

        if (matID > 0.5) {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.85, 0.5));

            // Material albedo (Ivory marble for knight, subtle checkerboard for floor)
            float3 albedo = float3(0.92, 0.89, 0.82);
            if (matID > 1.5) {
                float2 check = floor(pos.xz * 1.2);
                float tile = fmod(abs(check.x + check.y), 2.0);
                albedo = lerp(float3(0.15, 0.17, 0.20), float3(0.32, 0.35, 0.40), tile);
            }

            // Lighting (Diffuse + Specular + Rim + Soft Shadow)
            float diff = max(dot(nor, lightDir), 0.0);
            float sha = calcShadow(pos + nor * 0.002, lightDir);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);
            float rim = pow(1.0 - max(dot(nor, -rd), 0.0), 3.0);

            col = albedo * (diff * sha * 0.85 + 0.18);
            if (matID < 1.5) {
                col += float3(1.0, 0.96, 0.88) * spec * sha * 0.35;
                col += float3(0.45, 0.65, 0.95) * rim * 0.25;
            }

            // Distance fog
            col = lerp(col, float3(0.07, 0.09, 0.13), 1.0 - exp(-0.04 * t * t));
        }

        return float4(pow(col, 1.0 / 2.2), 1.0);
	});
}
