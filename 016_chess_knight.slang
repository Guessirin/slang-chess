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

// Smooth minimum to blend organic horse shapes
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// Capsule / Round Cone SDF for neck, snout, and ears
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
    float3 w = pa * l2 - ba * y;
    float x2 = dot(w, w);
    float y2 = y * y * l2;
    float z2 = z * z * l2;

    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) return sqrt(x2 + z2) * il2 - r2;
    if (sign(y) * a2 * y2 < k) return sqrt(x2 + y2) * il2 - r1;
    return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1;
}

// Ellipsoid SDF for head and mane volume
float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

// Vertical Cylinder SDF for the pedestal base
float sdCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// Composite 3D Chess Knight SDF
float mapKnight(float3 p)
{
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);
    
    // 1. Pedestal Base & Collar
    float base1 = sdCylinder(p - float3(0.0, -0.85, 0.0), 0.12, 0.55) - 0.03;
    float base2 = sdCylinder(p - float3(0.0, -0.68, 0.0), 0.07, 0.44) - 0.02;
    float collar = sdCylinder(p - float3(0.0, -0.56, 0.0), 0.04, 0.34) - 0.02;
    float base = min(min(base1, base2), collar);

    // 2. Arched Neck & Chest
    float neckLower = sdRoundCone(p, float3(0.0, -0.52, 0.02), float3(0.0, 0.05, -0.12), 0.30, 0.22);
    float neckUpper = sdRoundCone(p, float3(0.0, 0.05, -0.12), float3(0.0, 0.48, -0.02), 0.22, 0.17);
    float neck = smin(neckLower, neckUpper, 0.12);

    // 3. Head & Snout
    float cranium = sdEllipsoid(p - float3(0.0, 0.48, 0.04), float3(0.16, 0.19, 0.22));
    float snout = sdRoundCone(p, float3(0.0, 0.46, 0.10), float3(0.0, 0.26, 0.44), 0.14, 0.09);
    float head = smin(cranium, snout, 0.08);

    // 4. Mane Ridge along the back of the neck
    float mane = sdRoundCone(p, float3(0.0, -0.45, -0.18), float3(0.0, 0.55, -0.16), 0.10, 0.07);
    
    // 5. Symmetrical Ears (mirror across X)
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float ear = sdRoundCone(pSym, float3(0.08, 0.60, -0.04), float3(0.11, 0.78, -0.02), 0.045, 0.012);

    // Combine body parts smoothly
    float body = smin(base, neck, 0.08);
    body = smin(body, head, 0.08);
    body = smin(body, mane, 0.05);
    body = smin(body, ear, 0.03);

    // 6. Subtle Eye Indentation (carved out via smooth subtraction)
    float eyeSocket = length(pSym - float3(0.13, 0.48, 0.14)) - 0.045;
    body = -smin(-body, eyeSocket, 0.02);

    return body;
}

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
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

        // 3/4 Camera setup looking at the knight
        float3 ro = float3(1.65, 0.25, 1.85);
        float3 target = float3(0.0, -0.05, 0.05);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float d = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            d = mapKnight(p);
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
            float3 lightDir = normalize(float3(0.8, 1.2, 0.9));
            float3 viewDir = -rd;
            float3 halfVec = normalize(lightDir + viewDir);

            // Lighting (Diffuse + Blinn-Phong Specular + Rim Light)
            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfVec), 0.0), 48.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            float3 ivoryAlbedo = float3(0.92, 0.88, 0.80);
            float3 ambient = float3(0.18, 0.20, 0.25);

            col = ivoryAlbedo * (ambient + diff * 0.85) + float3(1.0, 0.96, 0.90) * spec * 0.45 + float3(0.4, 0.5, 0.7) * rim * 0.25;
        }

        // Gamma correction & output
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
