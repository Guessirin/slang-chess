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

float sdSphere(float3 p, float r)
{
    return length(p) - r;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Polynomial smooth union
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// --- Chess Knight + Mane SDF ---

float sdKnightWithMane(float3 p)
{
    // 1. Pedestal Base
    float base = sdRoundCone(p - float3(0.0, -0.75, 0.0), 0.42, 0.34, 0.14);
    float collar = sdRoundCone(p - float3(0.0, -0.61, 0.0), 0.33, 0.25, 0.10);
    float d = smin(base, collar, 0.03);

    // 2. Arched Neck & Chest
    float neck = sdCapsule(p, float3(0.0, -0.52, -0.02), float3(0.0, 0.18, 0.05), 0.21);
    // Taper the upper neck slightly by pinching Z/X
    float upperNeck = sdCapsule(p, float3(0.0, 0.05, 0.04), float3(0.0, 0.35, 0.02), 0.16);
    d = smin(d, neck, 0.08);
    d = smin(d, upperNeck, 0.06);

    // 3. Head & Snout
    float cranium = sdSphere(p - float3(0.0, 0.36, 0.04), 0.155);
    float snout = sdCapsule(p, float3(0.0, 0.35, 0.06), float3(0.0, 0.20, 0.34), 0.105);
    float jaw = sdCapsule(p, float3(0.0, 0.26, 0.06), float3(0.0, 0.17, 0.28), 0.085);
    float head = smin(cranium, snout, 0.06);
    head = smin(head, jaw, 0.05);
    d = smin(d, head, 0.05);

    // 4. Symmetric Ears
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(pSym, float3(0.075, 0.46, 0.0), float3(0.095, 0.62, -0.04), 0.032);
    d = smin(d, ear, 0.025);

    // 5. Sculpted Layered Mane (Ridge + Tuft Locks)
    // Main central crest running down the back of the neck
    float maneCrest = sdCapsule(p, float3(0.0, 0.45, -0.08), float3(0.0, -0.45, -0.22), 0.075);
    
    // Carved hair grooves along the mane using sine-wave displacement along Y
    float wave = sin(p.y * 38.0 + p.z * 12.0) * 0.012;
    maneCrest += wave;

    // Individual overlapping mane locks/tufts cascading down the spine
    float tuft1 = sdCapsule(p, float3(0.0, 0.42, -0.10), float3(0.0, 0.26, -0.22), 0.065);
    float tuft2 = sdCapsule(p, float3(0.0, 0.25, -0.13), float3(0.0, 0.06, -0.26), 0.072);
    float tuft3 = sdCapsule(p, float3(0.0, 0.05, -0.16), float3(0.0, -0.16, -0.28), 0.075);
    float tuft4 = sdCapsule(p, float3(0.0, -0.15, -0.18), float3(0.0, -0.38, -0.27), 0.070);

    float mane = smin(maneCrest, tuft1, 0.03);
    mane = smin(mane, tuft2, 0.03);
    mane = smin(mane, tuft3, 0.03);
    mane = smin(mane, tuft4, 0.03);

    // Blend the mane cleanly into the back of the neck and head
    d = smin(d, mane, 0.045);

    return d;
}

float mapScene(float3 p)
{
    // Slow turntable rotation around Y axis
    float angle = time * 0.65;
    float c = cos(angle);
    float s = sin(angle);
    float3 rotP = float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);

    float knight = sdKnightWithMane(rotP);
    float floorPlane = p.y + 0.75;
    return min(knight, floorPlane);
}

// Central-difference normal estimation
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    return normalize(float3(
        mapScene(p + float3(eps, 0.0, 0.0)) - mapScene(p - float3(eps, 0.0, 0.0)),
        mapScene(p + float3(0.0, eps, 0.0)) - mapScene(p - float3(0.0, eps, 0.0)),
        mapScene(p + float3(0.0, 0.0, eps)) - mapScene(p - float3(0.0, 0.0, eps))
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

        // Camera setup (3/4 profile view to showcase the mane silhouette)
        float3 ro = float3(0.0, 0.05, 2.15);
        float3 rd = normalize(float3(uv, -1.4));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float d = mapScene(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.22, 0.26, 0.34), uv.y + 0.5);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);

            // Key light + rim light to highlight mane ridges
            float3 keyDir = normalize(float3(0.7, 0.85, 0.6));
            float3 rimDir = normalize(float3(-0.6, 0.4, -0.7));

            float diff = max(dot(n, keyDir), 0.0);
            float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0) * max(dot(n, rimDir), 0.0);
            float ambient = 0.22;

            // Ivory marble vs dark slate floor
            bool isFloor = (p.y < -0.748);
            float3 albedo = isFloor ? float3(0.16, 0.18, 0.21) : float3(0.90, 0.86, 0.78);

            col = albedo * (ambient + diff * 0.85) + float3(0.95, 0.90, 0.80) * rim * 0.65;
        }

        // Gamma correction
        col = pow(saturate(col), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
