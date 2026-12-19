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

float sdRoundBox(float3 p, float3 b, float r) {
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdCappedCylinder(float3 p, float h, float r) {
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// --- Procedural Noise for Lava Flow ---

float hash(float3 p) {
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float3 x) {
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);
    return lerp(
        lerp(lerp(hash(i + float3(0,0,0)), hash(i + float3(1,0,0)), f.x),
             lerp(hash(i + float3(0,1,0)), hash(i + float3(1,1,0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0,0,1)), hash(i + float3(1,0,1)), f.x),
             lerp(hash(i + float3(0,1,1)), hash(i + float3(1,1,1)), f.x), f.y), f.z);
}

float fbm(float3 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.04 + float3(0.1, -0.3, 0.2);
        a *= 0.5;
    }
    return v;
}

// --- Scene SDF (Returns float2(distance, materialID)) ---
// Material IDs: 0.0 = Obsidian Knight Body, 1.0 = Molten Lava Mane

float2 mapScene(float3 p, float time) {
    // 1. Pedestal Base
    float dBase = sdCappedCylinder(p - float3(0.0, -1.15, 0.0), 0.12, 0.72);
    dBase = smin(dBase, sdCappedCylinder(p - float3(0.0, -0.98, 0.0), 0.08, 0.58), 0.04);
    dBase = smin(dBase, sdCappedCylinder(p - float3(0.0, -0.82, 0.0), 0.10, 0.45), 0.05);

    // 2. Sculpted Horse Neck & Chest
    float dNeck = sdCapsule(p, float3(0.0, -0.75, -0.05), float3(0.0, 0.15, -0.15), 0.34);
    dNeck = smin(dNeck, sdCapsule(p, float3(0.0, 0.15, -0.15), float3(0.0, 0.72, 0.02), 0.26), 0.15);

    // 3. Horse Head, Snout & Ears
    float dHead = sdCapsule(p, float3(0.0, 0.68, 0.02), float3(0.0, 0.42, 0.56), 0.17);
    // Cheekbones & Brow
    dHead = smin(dHead, sdSphere(p - float3(0.0, 0.66, 0.08), 0.23), 0.08);
    // Pointed Ears
    float3 pEar = float3(abs(p.x), p.y, p.z);
    float dEars = sdCapsule(pEar, float3(0.11, 0.80, -0.02), float3(0.13, 1.06, 0.04), 0.045);
    dHead = smin(dHead, dEars, 0.04);

    float dBody = smin(dBase, dNeck, 0.12);
    dBody = smin(dBody, dHead, 0.08);

    // 4. Molten Lava Mane (Flowing Tendrils along the back crest)
    float dLava = 1e5;
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float t = fi / 5.0;
        
        // Spine anchor points from crown down to base of neck
        float3 anchor = lerp(float3(0.0, 0.86, -0.10), float3(0.0, -0.55, -0.36), t);
        
        // Animated magma wave displacement
        float waveZ = sin(time * 2.2 - fi * 1.1) * 0.08;
        float waveX = cos(time * 1.7 + fi * 1.5) * 0.06;
        float3 tip = anchor + float3(waveX, -0.22 - 0.12 * sin(t * 3.1415), -0.32 + waveZ);
        
        float radius = lerp(0.09, 0.14, sin(t * 3.1415)) + 0.02 * sin(time * 3.0 + fi);
        float tendril = sdCapsule(p, anchor, tip, radius);
        
        // Drip droplets falling from lower mane
        float dripPhase = frac(time * 0.45 + fi * 0.37);
        float3 dripPos = tip - float3(0.0, dripPhase * 0.65, 0.03 * dripPhase);
        float drip = sdSphere(p - dripPos, (1.0 - dripPhase) * 0.045);
        tendril = smin(tendril, drip, 0.08);

        dLava = smin(dLava, tendril, 0.11);
    }

    // Displace lava surface with animated FBM turbulence
    float turb = fbm(p * 4.5 + float3(0.0, time * 1.4, time * 0.6));
    dLava -= turb * 0.065;

    // Combine body and lava while tracking material ID
    if (dLava < dBody) {
        return float2(dLava, 1.0);
    }
    return float2(dBody, 0.0);
}

// --- Normal Calculation ---

float3 calcNormal(float3 p, float time) {
    float2 e = float2(0.002, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
    ));
}

// --- Lava Color Ramp (Black Crust -> Red -> Orange -> White-Hot Core) ---

float3 getLavaColor(float3 p, float3 n, float time) {
    float flow = fbm(p * 5.0 + float3(0.0, time * 1.8, 0.0));
    float detail = fbm(p * 12.0 - float3(time * 0.8, time * 2.2, 0.0));
    float heat = clamp(flow * 0.75 + detail * 0.45, 0.0, 1.0);

    // Cool volcanic crust on outer ridges
    float3 crust = float3(0.06, 0.02, 0.02);
    float3 redMagma = float3(0.85, 0.08, 0.01);
    float3 orangeGlow = float3(1.8, 0.45, 0.03);
    float3 whiteHot = float3(3.2, 2.4, 1.1);

    float3 col = lerp(crust, redMagma, smoothstep(0.25, 0.48, heat));
    col = lerp(col, orangeGlow, smoothstep(0.48, 0.72, heat));
    col = lerp(col, whiteHot, smoothstep(0.72, 0.92, heat));
    return col;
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

        // Animate camera orbit slowly
        float camAngle = time * 0.45 + 0.6;
        float3 ro = float3(sin(camAngle) * 2.7, 0.25, cos(camAngle) * 2.7);
        float3 target = float3(0.0, -0.05, 0.0);

        // Camera basis vectors
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        bool hit = false;

        for (int i = 0; i < 96; i++) {
            float3 p = ro + rd * t;
            float2 res = mapScene(p, time);
            if (res.x < 0.002) {
                hit = true;
                matID = res.y;
                break;
            }
            t += res.x * 0.85; // Conservative step for displaced lava SDF
            if (t > 10.0) break;
        }

        // Dark smoky background gradient
        float3 col = lerp(float3(0.03, 0.02, 0.025), float3(0.09, 0.04, 0.03), 1.0 - length(uv * 0.7));

        if (hit) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p, time);

            if (matID > 0.5) {
                // Emissive Lava Mane
                col = getLavaColor(p, n, time);
            } else {
                // Dark Obsidian / Basalt Knight Body
                float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
                float diff = max(dot(n, lightDir), 0.0);
                
                // Specular highlight
                float3 halfVec = normalize(lightDir - rd);
                float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
                
                // Rim light
                float fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

                // Simulated warm underglow from the lava mane behind/above the neck
                float lavaGlowMask = clamp(dot(n, normalize(float3(0.0, 0.3, -1.0))) * 0.5 + 0.5, 0.0, 1.0);
                float pulse = 0.85 + 0.15 * sin(time * 3.0);
                float3 lavaBounce = float3(1.1, 0.25, 0.03) * lavaGlowMask * pulse;

                float3 baseStone = float3(0.06, 0.065, 0.075);
                col = baseStone * (0.2 + diff * 0.8) + float3(0.35, 0.38, 0.42) * spec + lavaBounce * 0.65 + fresnel * float3(0.25, 0.12, 0.08);
            }
        }

        // Subtle ACES-like tone mapping & gamma correction
        col = col / (1.0 + col * 0.35);
        col = pow(max(col, 0.0), float3(1.0 / 2.2));

        return float4(col, 1.0);
	});
}
