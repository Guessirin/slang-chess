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

// Smooth minimum and maximum for organic sculpting and carving
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k)
{
    return -smin(-a, -b, k);
}

// Capsule / tapered segment SDF
float sdCapsule(float3 p, float3 a, float3 b, float r1, float r2)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - lerp(r1, r2, h);
}

// Ellipsoid SDF
float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

// Returns float2(distance, materialID)
// materialID: 1.0 = Carved Knight Body, 2.0 = Inner Eyeball
float2 mapScene(float3 p)
{
    // Rotate slowly around Y axis
    float angle = time * 0.8;
    float s = sin(angle), c = cos(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);

    // Mirror across X for symmetric sculpting & eye carving
    float3 q = float3(abs(p.x), p.y, p.z);

    // 1. Base & Neck
    float dBase = sdCapsule(p, float3(0.0, -1.1, 0.0), float3(0.0, -0.85, 0.0), 0.65, 0.55);
    float dNeck = sdCapsule(p, float3(0.0, -0.85, -0.05), float3(0.0, 0.25, -0.15), 0.48, 0.34);
    float knight = smin(dBase, dNeck, 0.15);

    // 2. Cranium & Snout
    float dHead = sdEllipsoid(p - float3(0.0, 0.35, 0.02), float3(0.30, 0.32, 0.38));
    float dSnout = sdCapsule(p, float3(0.0, 0.30, 0.15), float3(0.0, 0.08, 0.58), 0.24, 0.15);
    knight = smin(knight, dHead, 0.14);
    knight = smin(knight, dSnout, 0.12);

    // 3. Ears & Mane Ridge
    float dEar = sdCapsule(q, float3(0.14, 0.58, -0.05), float3(0.18, 0.88, -0.12), 0.09, 0.02);
    float dMane = sdCapsule(p, float3(0.0, 0.55, -0.25), float3(0.0, -0.65, -0.42), 0.12, 0.16);
    knight = smin(knight, dEar, 0.06);
    knight = smin(knight, dMane, 0.08);

    // 4. CARVE EYE SOCKETS (CSG Smooth Subtraction)
    // Positioned symmetrically using `q` (abs(p.x))
    float3 eyePos = float3(0.21, 0.36, 0.22);
    float dSocket = sdEllipsoid(q - eyePos, float3(0.11, 0.085, 0.13));
    
    // Brow ridge indentation for deeper carved look
    float dBrowCut = sdCapsule(q, float3(0.18, 0.43, 0.14), float3(0.22, 0.38, 0.32), 0.045, 0.035);
    dSocket = smin(dSocket, dBrowCut, 0.03);

    // Smoothly carve the socket out of the knight's head
    knight = smax(knight, -dSocket, 0.035);

    // 5. Inner Eyeball seated inside the carved socket
    float dEyeball = length(q - (eyePos - float3(0.035, 0.005, 0.01))) - 0.075;

    if (dEyeball < knight)
        return float2(dEyeball, 2.0);

    return float2(knight, 1.0);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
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
        float3 ro = float3(0.0, 0.15, 3.3);
        float3 rd = normalize(float3(uv, -1.4));

        // Raymarch loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float2 res = mapScene(ro + rd * t);
            if (res.x < 0.001)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.04, 0.05, 0.07), length(uv));

        if (matID > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));
            float3 viewDir = -rd;

            float diff = max(dot(n, lightDir), 0.0);
            float3 halfVec = normalize(lightDir + viewDir);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
            float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            if (matID < 1.5)
            {
                // Carved stone / ivory knight material
                float3 baseColor = float3(0.84, 0.79, 0.70);
                col = baseColor * (0.18 + 0.82 * diff) + spec * 0.25 + fresnel * 0.15;
            }
            else
            {
                // Glossy dark obsidian eye inside the carved socket
                float3 eyeColor = float3(0.08, 0.18, 0.28);
                col = eyeColor * (0.2 + 0.8 * diff) + spec * 0.95;
            }
        }

        return float4(pow(max(col, 0.0), 1.0 / 2.2), 1.0);
	});
}
