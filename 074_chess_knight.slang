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

float2x2 rot2D(float a)
{
    float s = sin(a);
    float c = cos(a);
    return float2x2(c, -s, s, c);
}

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// --- 3D Chess Knight SDF ---

float sdKnight(float3 p)
{
    // Pedestal base
    float base1 = sdCappedCylinder(p - float3(0.0, -0.62, 0.0), 0.06, 0.34);
    float base2 = sdCappedCylinder(p - float3(0.0, -0.52, 0.0), 0.05, 0.27);
    float collar = sdCappedCylinder(p - float3(0.0, -0.43, 0.0), 0.03, 0.21);
    float d = smin(base1, base2, 0.03);
    d = smin(d, collar, 0.025);

    // Chest & arched neck
    float lowerNeck = sdCapsule(p, float3(0.0, -0.40, -0.02), float3(0.0, -0.05, -0.06), 0.16);
    float upperNeck = sdCapsule(p, float3(0.0, -0.05, -0.06), float3(0.0, 0.28, 0.02), 0.13);
    float neck = smin(lowerNeck, upperNeck, 0.08);
    d = smin(d, neck, 0.05);

    // Head & snout
    float3 headP = p - float3(0.0, 0.28, 0.08);
    headP.yz = mul(rot2D(0.38), headP.yz);
    float head = sdEllipsoid(headP, float3(0.11, 0.13, 0.23));
    d = smin(d, head, 0.05);

    // Sculpted mane ridge along the back of the neck
    float mane = sdCapsule(p, float3(0.0, -0.32, -0.15), float3(0.0, 0.33, -0.08), 0.045);
    mane += 0.008 * sin(p.y * 45.0); // Subtle ribbed mane texture
    d = smin(d, mane, 0.03);

    // Ears
    float3 earP = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(earP, float3(0.06, 0.36, -0.02), float3(0.08, 0.48, -0.05), 0.025);
    d = smin(d, ear, 0.02);

    return d;
}

// --- Glass Enclosure SDF ---

float sdGlassBlock(float3 p)
{
    return sdRoundBox(p, float3(0.55, 0.80, 0.55), 0.06);
}

// Returns float2(distance, materialID)
// 1.0 = Inner Knight, 2.0 = Glass Block, 3.0 = Floor
float2 mapScene(float3 p, float time, bool includeGlass)
{
    float3 objP = p;
    objP.xz = mul(rot2D(time * 0.6), objP.xz);

    float dKnight = sdKnight(objP);
    float2 res = float2(dKnight, 1.0);

    if (includeGlass)
    {
        float dGlass = sdGlassBlock(objP);
        if (dGlass < res.x)
            res = float2(dGlass, 2.0);
    }

    float dFloor = p.y + 0.88;
    if (dFloor < res.x)
        res = float2(dFloor, 3.0);

    return res;
}

float3 calcNormal(float3 p, float time, bool includeGlass)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time, includeGlass).x - mapScene(p - e.xyy, time, includeGlass).x,
        mapScene(p + e.yxy, time, includeGlass).x - mapScene(p - e.yxy, time, includeGlass).x,
        mapScene(p + e.yyx, time, includeGlass).x - mapScene(p - e.yyx, time, includeGlass).x
    ));
}

// --- Shading & Environment ---

float3 getEnvColor(float3 rd)
{
    float sky = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
    float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.55, 0.72, 0.90), pow(sky, 1.5));

    // Studio softbox highlights for crisp glass reflections
    float3 lightDir1 = normalize(float3(0.7, 0.8, 0.5));
    float3 lightDir2 = normalize(float3(-0.8, 0.5, -0.4));
    col += float3(1.0, 0.95, 0.85) * pow(max(dot(rd, lightDir1), 0.0), 32.0) * 1.8;
    col += float3(0.6, 0.8, 1.0) * pow(max(dot(rd, lightDir2), 0.0), 16.0) * 0.9;
    return col;
}

float3 shadeSolid(float3 p, float3 rd, float matID, float time)
{
    float3 n = calcNormal(p, time, false);
    float3 lightDir = normalize(float3(0.7, 0.85, 0.5));
    float diff = max(dot(n, lightDir), 0.0);
    float3 halfVec = normalize(lightDir - rd);
    float spec = pow(max(dot(n, halfVec), 0.0), 48.0);
    float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

    if (matID == 1.0)
    {
        // Brushed dark bronze/gold knight inside the glass
        float3 baseCol = float3(0.72, 0.53, 0.24);
        return baseCol * (0.25 + 0.85 * diff) + float3(1.0, 0.9, 0.7) * spec * 0.8 + float3(0.3, 0.4, 0.5) * rim;
    }
    else
    {
        // Checkerboard studio floor
        float2 grid = floor(p.xz * 2.0);
        float checker = fmod(abs(grid.x + grid.y), 2.0);
        float3 floorCol = lerp(float3(0.18, 0.20, 0.24), float3(0.32, 0.35, 0.40), checker);
        float fade = exp(-length(p.xz) * 0.22);
        return lerp(getEnvColor(rd), floorCol * (0.4 + 0.6 * diff), fade);
    }
}

// Traces inside/through the glass volume to hit the knight or exit to the background
float3 traceInterior(float3 ro, float3 rd, float time)
{
    float t = 0.02;
    for (int i = 0; i < 80; i++)
    {
        float3 p = ro + rd * t;
        float2 hit = mapScene(p, time, false); // Trace against knight & floor
        if (hit.x < 0.002)
            return shadeSolid(p, rd, hit.y, time);
        t += hit.x;
        if (t > 8.0)
            break;
    }
    return getEnvColor(rd);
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
        vec2 uv = -p;

        // Camera setup
        float3 ro = float3(0.0, 0.25, 2.55);
        float3 target = float3(0.0, -0.05, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right - uv.y * up);

        // Primary raymarch
        float t = 0.0;
        float2 hit = float2(0.0);
        bool didHit = false;

        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            hit = mapScene(p, time, true);
            if (hit.x < 0.002)
            {
                didHit = true;
                break;
            }
            t += hit.x;
            if (t > 12.0)
                break;
        }

        float3 color = getEnvColor(rd);

        if (didHit)
        {
            float3 p = ro + rd * t;
            if (hit.y == 2.0)
            {
                // Hit the Glass Block: compute Fresnel reflection + chromatic refraction
                float3 n = calcNormal(p, time, true);
                float fresnel = 0.04 + 0.96 * pow(1.0 - max(dot(-rd, n), 0.0), 4.0);
                float3 reflDir = reflect(rd, n);
                float3 reflCol = getEnvColor(reflDir);

                // Slight RGB dispersion through glass (IOR ~1.50 - 1.54)
                float3 refrR = refract(rd, n, 1.0 / 1.50);
                float3 refrG = refract(rd, n, 1.0 / 1.52);
                float3 refrB = refract(rd, n, 1.0 / 1.54);

                float3 refrCol;
                refrCol.r = traceInterior(p - n * 0.01, refrR, time).r;
                refrCol.g = traceInterior(p - n * 0.01, refrG, time).g;
                refrCol.b = traceInterior(p - n * 0.01, refrB, time).b;

                // Subtle cyan glass absorption tint
                refrCol *= float3(0.92, 0.98, 0.99);
                color = lerp(refrCol, reflCol, fresnel);
            }
            else
            {
                color = shadeSolid(p, rd, hit.y, time);
            }
        }

        // Tone mapping & gamma correction
        color = color / (color + 1.0);
        color = pow(max(color, 0.0), 1.0 / 2.2);

        return float4(color, 1.0);
	});
}
