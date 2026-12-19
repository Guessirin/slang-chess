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

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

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

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// --- Chess Knight + Wavy Mane SDF ---

// Returns float2(signed_distance, material_id)
// material_id: 0.0 = Knight Body, 1.0 = Wavy Mane, 2.0 = Floor
float2 mapScene(float3 p, float time)
{
    // Slow turntable rotation
    float angle = time * 0.4;
    float ca = cos(angle), sa = sin(angle);
    p.xz = float2(ca * p.x - sa * p.z, sa * p.x + ca * p.z);

    // 1. Pedestal Base
    float base1 = sdCappedCylinder(p - float3(0.0, -0.95, 0.0), 0.07, 0.58);
    float base2 = sdCappedCylinder(p - float3(0.0, -0.84, 0.0), 0.05, 0.48);
    float collar = sdCappedCylinder(p - float3(0.0, -0.74, 0.0), 0.04, 0.36);
    float base = smin(smin(base1, base2, 0.03), collar, 0.03);

    // 2. Knight Neck, Head & Snout
    float neck = sdRoundCone(p, float3(0.0, -0.70, -0.05), float3(0.0, 0.25, -0.12), 0.33, 0.21);
    float head = sdRoundCone(p, float3(0.0, 0.22, -0.10), float3(0.0, 0.38, 0.05), 0.22, 0.17);
    float snout = sdRoundCone(p, float3(0.0, 0.32, 0.05), float3(0.0, 0.14, 0.44), 0.16, 0.095);

    // Ears
    float3 earP = float3(abs(p.x), p.y, p.z);
    float ear = sdRoundCone(earP, float3(0.09, 0.38, -0.06), float3(0.11, 0.56, -0.12), 0.055, 0.015);

    float body = smin(base, neck, 0.07);
    body = smin(body, head, 0.06);
    body = smin(body, snout, 0.06);
    body = smin(body, ear, 0.03);

    // 3. Flowing Wavy Mane along the back ridge (-Z)
    float mane = 1e5;
    const int STRANDS = 9;
    for (int i = 0; i < STRANDS; i++)
    {
        float t = float(i) / float(STRANDS - 1); // 0 (top) to 1 (bottom)
        
        // Spine anchor curve from crown down to collar
        float yAnchor = lerp(0.42, -0.62, t);
        float zAnchor = lerp(-0.18, -0.30, t) - sin(t * 3.14159) * 0.06;
        
        // Animated wave displacement
        float wavePhase = t * 6.5 - time * 3.5;
        float waveX = sin(wavePhase) * 0.08 * sin(t * 3.14159 + 0.2);
        float waveY = cos(wavePhase * 0.8) * 0.035;
        float waveZ = cos(wavePhase) * 0.04;

        float3 pStart = float3(0.0, yAnchor, zAnchor);
        float3 pEnd   = float3(waveX, yAnchor - 0.12 + waveY, zAnchor - 0.22 + waveZ);

        // Taper thickness at top and bottom of the mane
        float thickness = lerp(0.045, 0.085, sin(t * 3.14159));
        float strand = sdCapsule(p, pStart, pEnd, thickness);
        mane = smin(mane, strand, 0.06);
    }

    // Add subtle high-frequency ripple across the mane surface
    float ripple = sin(p.y * 28.0 - time * 4.5 + p.x * 12.0) * 0.008;
    mane += ripple;

    // Combine body and mane while tracking material ID
    float2 res = (body < mane) ? float2(body, 0.0) : float2(mane, 1.0);

    // 4. Checkerboard Floor Plane
    float floorDist = p.y + 1.02;
    if (floorDist < res.x)
    {
        res = float2(floorDist, 2.0);
    }

    return res;
}

float3 calcNormal(float3 p, float time)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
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
        float3 ro = float3(1.5, 0.25, 1.9);
        float3 ta = float3(0.0, -0.2, 0.0);

        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.6 * cw);

        // Raymarch loop
        float t = 0.0;
        float matID = -1.0;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float2 hit = mapScene(p, time);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x * 0.85; // Conservative step factor for wave displacement
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.28), uv.y + 0.5);

        if (matID >= 0.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p, time);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            float3 viewDir = -rd;
            float3 halfDir = normalize(lightDir + viewDir);

            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfDir), 0.0), 32.0);
            float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            if (matID < 0.5)
            {
                // Carved Obsidian / Dark Marble Knight Body
                float3 baseColor = float3(0.14, 0.15, 0.18);
                col = baseColor * (0.25 + 0.75 * diff) + float3(0.7, 0.8, 1.0) * spec * 0.45 + float3(0.2, 0.3, 0.45) * fresnel;
            }
            else if (matID < 1.5)
            {
                // Glowing / Iridescent Wavy Mane
                float waveTint = 0.5 + 0.5 * sin(p.y * 8.0 - time * 3.0);
                float3 maneColor = lerp(float3(0.15, 0.55, 0.95), float3(0.45, 0.85, 1.0), waveTint);
                col = maneColor * (0.3 + 0.7 * diff) + float3(1.0) * spec * 0.6 + maneColor * fresnel * 0.5;
            }
            else
            {
                // Subtle Chessboard Floor
                float2 check = floor(p.xz * 1.5);
                float checker = fmod(abs(check.x + check.y), 2.0);
                float3 floorCol = lerp(float3(0.12, 0.13, 0.16), float3(0.24, 0.26, 0.30), checker);
                float fog = exp(-0.12 * t * t);
                col = lerp(col, floorCol * (0.3 + 0.7 * diff), fog);
            }
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
