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

float sdSphere(float3 p, float s)
{
    return length(p) - s;
}

float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Vertical capped cone (r1 = bottom radius, r2 = top radius, h = half-height)
float sdCappedCone(float3 p, float h, float r1, float r2)
{
    float2 q = float2(length(p.xz), p.y);
    float2 k1 = float2(r2, h);
    float2 k2 = float2(r2 - r1, 2.0 * h);
    float2 ca = float2(q.x - min(q.x, (q.y < 0.0) ? r1 : r2), abs(q.y) - h);
    float2 cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    float s = (cb.x < 0.0 && ca.y < 0.0) ? -1.0 : 1.0;
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

// Smooth union for organic collar transitions
float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// --- Chess King SDF ---

float sdChessKing(float3 p)
{
    // 1. Base plinth & lower step
    float d = sdCappedCone(p - float3(0.0, -1.15, 0.0), 0.12, 0.52, 0.50);
    d = opSmoothUnion(d, sdCappedCone(p - float3(0.0, -0.95, 0.0), 0.10, 0.48, 0.36), 0.03);

    // 2. Main tapered body column
    d = opSmoothUnion(d, sdCappedCone(p - float3(0.0, -0.25, 0.0), 0.62, 0.34, 0.19), 0.05);

    // 3. Neck collar rings
    d = opSmoothUnion(d, sdCappedCone(p - float3(0.0, 0.38, 0.0), 0.04, 0.30, 0.30), 0.02);
    d = opSmoothUnion(d, sdCappedCone(p - float3(0.0, 0.46, 0.0), 0.03, 0.24, 0.24), 0.02);

    // 4. Flared crown head
    d = opSmoothUnion(d, sdCappedCone(p - float3(0.0, 0.68, 0.0), 0.19, 0.19, 0.31), 0.03);
    // Crown rim lip
    d = opSmoothUnion(d, sdCappedCone(p - float3(0.0, 0.88, 0.0), 0.03, 0.32, 0.29), 0.02);
    // Domed top cap
    d = opSmoothUnion(d, sdSphere(p - float3(0.0, 0.85, 0.0), 0.23), 0.03);

    // 5. Cross finial on top
    float crossV = sdBox(p - float3(0.0, 1.22, 0.0), float3(0.045, 0.16, 0.045)) - 0.01;
    float crossH = sdBox(p - float3(0.0, 1.24, 0.0), float3(0.13, 0.045, 0.045)) - 0.01;
    float crossFinial = min(crossV, crossH);

    d = opSmoothUnion(d, crossFinial, 0.02);
    return d;
}

// --- Scene & Shading ---

float mapScene(float3 p)
{
    // Rotate king slowly around Y-axis
    float angle = time * 0.8;
    float c = cos(angle);
    float s = sin(angle);
    float3 rotP = float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);

    float king = sdChessKing(rotP);
    float floorPlane = p.y + 1.27;
    return min(king, floorPlane);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy) - mapScene(p - e.xyy),
        mapScene(p + e.yxy) - mapScene(p - e.yxy),
        mapScene(p + e.yyx) - mapScene(p - e.yyx)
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
        float3 ro = float3(0.0, 0.25, 3.6);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float d = mapScene(ro + rd * t);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 15.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.22, 0.26, 0.34), uv.y + 0.5);

        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));

            // Base material: ivory king vs dark board surface
            bool isFloor = pos.y < -1.265;
            float3 baseColor = isFloor ? float3(0.18, 0.20, 0.24) : float3(0.92, 0.87, 0.78);

            // Diffuse + specular + rim lighting
            float diff = max(dot(nor, lightDir), 0.0);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);
            float rim = pow(1.0 - max(dot(nor, -rd), 0.0), 3.0);

            col = baseColor * (0.22 + 0.78 * diff) + float3(0.35) * spec + float3(0.15, 0.18, 0.22) * rim;
        }

        return float4(pow(col, 1.0 / 2.2), 1.0);
	});
}
