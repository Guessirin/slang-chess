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

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// Capsule / rounded segment SDF
float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

// Tapered capsule for the arched neck and snout
float sdRoundCone(float3 p, float3 a, float3 b, float r1, float r2)
{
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

// Capped cylinder for the pedestal base
float sdCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// Complete Chess Knight SDF
float mapKnight(float3 p)
{
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);
    
    // 1. Pedestal Base (tiered rings)
    float base1 = sdCylinder(p - float3(0.0, -0.82, 0.0), 0.07, 0.52) - 0.02;
    float base2 = sdCylinder(p - float3(0.0, -0.68, 0.0), 0.05, 0.44) - 0.02;
    float collar = sdCylinder(p - float3(0.0, -0.57, 0.0), 0.03, 0.34) - 0.015;
    float base = min(base1, min(base2, collar));

    // 2. Arched Chest & Neck
    float lowerNeck = sdRoundCone(p, float3(0.0, -0.52, -0.02), float3(0.0, -0.02, -0.14), 0.32, 0.22);
    float upperNeck = sdRoundCone(p, float3(0.0, -0.02, -0.14), float3(0.0,  0.46, -0.04), 0.22, 0.17);
    float neck = smin(lowerNeck, upperNeck, 0.08);

    // 3. Head & Snout (facing +Z)
    float cranium = length(p - float3(0.0, 0.48, 0.02)) - 0.18;
    float snout   = sdRoundCone(p, float3(0.0, 0.46, 0.04), float3(0.0, 0.24, 0.36), 0.15, 0.095);
    float jaw     = sdCapsule(p, float3(0.0, 0.34, 0.04), float3(0.0, 0.21, 0.28), 0.08);
    float head    = smin(cranium, smin(snout, jaw, 0.05), 0.06);

    float body = smin(neck, head, 0.07);
    body = smin(base, body, 0.04);

    // 4. Symmetric Ears (mirror X)
    float3 ep = float3(abs(p.x), p.y, p.z);
    float ear = sdRoundCone(ep, float3(0.09, 0.58, -0.03), float3(0.11, 0.78, 0.02), 0.055, 0.015);
    body = smin(body, ear, 0.03);

    // 5. Ridged Mane along the back (-Z)
    float mane1 = sdCapsule(p, float3(0.0, 0.56, -0.12), float3(0.0, -0.45, -0.26), 0.055);
    float mane2 = sdCapsule(p, float3(0.0, 0.63, -0.04), float3(0.0,  0.54, -0.14), 0.045);
    float mane = smin(mane1, mane2, 0.03);
    body = smin(body, mane, 0.03);

    // 6. Carved Eye Sockets & Nostrils (subtracted)
    float eye = length(ep - float3(0.135, 0.47, 0.11)) - 0.035;
    float nostril = length(ep - float3(0.055, 0.25, 0.37)) - 0.025;
    body = max(body, -eye);
    body = max(body, -nostril);

    return body;
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapKnight(p + e.xyy) - mapKnight(p - e.xyy),
        mapKnight(p + e.yxy) - mapKnight(p - e.yxy),
        mapKnight(p + e.yyx) - mapKnight(p - e.yyx)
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
        float angle = 0.65; // Adjust to rotate around the knight
        float3 ro = float3(sin(angle) * 2.3, 0.15, cos(angle) * 2.3);
        float3 ta = float3(0.0, -0.05, 0.02);

        float3 ww = normalize(ta - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float d = mapKnight(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 6.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), length(uv));

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);

            // Key light, rim light, and ambient fill
            float3 lightDir = normalize(float3(0.7, 0.9, 0.6));
            float diff = max(dot(n, lightDir), 0.0);
            float rim  = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

            // Ivory / marble piece material
            float3 baseColor = float3(0.92, 0.89, 0.82);
            col = baseColor * (0.18 + 0.82 * diff) + float3(0.35, 0.42, 0.55) * rim * 0.45;
        }

        return float4(pow(col, 1.0 / 2.2), 1.0);
	});
}
