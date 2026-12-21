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

// --- Math & Noise Utilities ---
float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float3 x)
{
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0, 0, 0)), hash(i + float3(1, 0, 0)), f.x),
             lerp(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x),
             lerp(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y),
        f.z);
}

float fbm(float3 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; ++i)
    {
        v += a * noise(p);
        p = p * 2.02 + float3(0.13, 0.27, 0.41);
        a *= 0.5;
    }
    return v;
}

float2x2 rot2D(float a)
{
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

// --- SDF Primitives & Operations ---
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float2 q = float2(length(p.xz), p.y);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

// --- Chess Knight SDF ---
float mapKnight(float3 p)
{
    // 1. Pedestal Base
    float baseBottom = sdCappedCylinder(p - float3(0.0, -0.88, 0.0), 0.07, 0.48) - 0.015;
    float baseStep   = sdCappedCylinder(p - float3(0.0, -0.76, 0.0), 0.05, 0.40) - 0.015;
    float collar     = sdRoundCone(p - float3(0.0, -0.68, 0.0), 0.36, 0.25, 0.16);
    float base       = smin(smin(baseBottom, baseStep, 0.02), collar, 0.03);

    // 2. Arched Neck & Chest
    float3 neckP = p;
    neckP.z -= 0.06 * sin((p.y + 0.5) * 3.2);
    float neck = sdRoundCone(neckP - float3(0.0, -0.52, -0.02), 0.25, 0.17, 0.65);

    // 3. Head & Snout
    float3 headP = p - float3(0.0, 0.24, 0.08);
    headP.yz = mul(rot2D(0.42), headP.yz);
    float cranium = sdEllipsoid(headP, float3(0.15, 0.19, 0.23));
    float snout   = sdCapsule(headP, float3(0.0, -0.02, 0.05), float3(0.0, -0.07, 0.32), 0.095);
    float jaw     = sdCapsule(headP, float3(0.0, -0.09, -0.02), float3(0.0, -0.10, 0.26), 0.065);
    float head    = smin(cranium, smin(snout, jaw, 0.04), 0.05);

    // 4. Carved Mane Ridge
    float3 maneP = p;
    float maneWave = sin(p.y * 28.0) * 0.012;
    float mane = sdCapsule(
        maneP,
        float3(0.0, -0.45, -0.22),
        float3(0.0,  0.34, -0.11),
        0.048 + maneWave
    );
    // Flatten mane slightly along X for a crisp wood-carved edge
    mane = max(mane, abs(p.x) - 0.035);

    // 5. Symmetrical Ears
    float3 earP = headP;
    earP.x = abs(earP.x);
    float ear = sdCapsule(earP, float3(0.065, 0.12, -0.06), float3(0.085, 0.28, -0.09), 0.032);

    // Combine body parts
    float knight = smin(base, neck, 0.05);
    knight = smin(knight, head, 0.06);
    knight = smin(knight, mane, 0.025);
    knight = smin(knight, ear, 0.025);

    // 6. Carve Eye Sockets & Nostrils
    float3 eyeP = headP;
    eyeP.x = abs(eyeP.x);
    float eyeCut = length(eyeP - float3(0.135, 0.04, 0.08)) - 0.032;
    float nostrilCut = length(eyeP - float3(0.055, -0.04, 0.36)) - 0.022;

    knight = max(knight, -eyeCut);
    knight = max(knight, -nostrilCut);

    return knight;
}

// Returns float2(distance, materialID): 1.0 = Wood Knight, 2.0 = Floor
float2 mapScene(float3 p)
{
    float dKnight = mapKnight(p);
    float dFloor  = p.y + 0.965;
    if (dKnight < dFloor)
        return float2(dKnight, 1.0);
    return float2(dFloor, 2.0);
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

// --- Procedural Carved Wood Material ---
float3 getWoodAlbedo(float3 p, out float roughness)
{
    // Stretch coordinates vertically so wood grain runs along the height of the piece
    float3 wp = p * float3(5.5, 1.4, 5.5);

    // Domain warp for organic knots and timber flow
    float warp = fbm(wp * 0.85);
    wp.xz += (warp - 0.5) * 1.15;

    // Concentric tree growth rings slightly offset from center
    float distFromCore = length(wp.xz - float2(0.35, -0.25));
    float ringWave = distFromCore * 8.5 + fbm(wp * 2.2) * 3.0;
    float rings = smoothstep(-0.3, 0.85, sin(ringWave));

    // Fine wood fiber streaks
    float fibers = fbm(float3(p.x * 45.0, p.y * 5.0, p.z * 45.0));

    // Warm walnut / honey-oak palette
    float3 lightTimber = float3(0.62, 0.38, 0.19);
    float3 darkGrain   = float3(0.24, 0.12, 0.05);

    float3 col = lerp(darkGrain, lightTimber, rings);
    col = lerp(col * 0.85, col * 1.12, fibers);

    // Subtle satin varnish variation (darker rings absorb more finish)
    roughness = lerp(0.38, 0.24, rings);
    return col;
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 40; ++i)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.015, 0.15);
        if (res < 0.005 || t > maxt) break;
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

        // Orbiting camera
        float angle = 0.55 + sin(time * 0.6) * 0.45;
        float3 ro = float3(sin(angle) * 2.35, 0.15, cos(angle) * 2.35);
        float3 ta = float3(0.0, -0.22, 0.03);

        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.55 * cw);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 120; ++i)
        {
            float2 hit = mapScene(ro + rd * t);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 12.0) break;
        }

        // Studio background gradient
        float3 col = lerp(float3(0.14, 0.15, 0.17), float3(0.06, 0.06, 0.07), length(uv));

        if (matID > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;

            float3 albedo;
            float roughness;

            if (matID < 1.5)
            {
                albedo = getWoodAlbedo(p, roughness);
            }
            else
            {
                // Subtle dark slate board surface
                float2 grid = floor(p.xz * 1.2);
                float checker = fmod(abs(grid.x + grid.y), 2.0);
                albedo = lerp(float3(0.12, 0.12, 0.13), float3(0.18, 0.18, 0.19), checker);
                roughness = 0.55;
            }

            // Key light & rim light
            float3 lightDir = normalize(float3(1.4, 2.2, 1.6));
            float3 rimDir   = normalize(float3(-1.5, 1.0, -1.2));
            float shadow    = calcSoftShadow(p + n * 0.003, lightDir, 0.02, 4.0);

            float diff = max(dot(n, lightDir), 0.0);
            float rim  = max(dot(n, rimDir), 0.0);

            // Blinn-Phong specular highlight for lacquered wood sheen
            float3 h = normalize(lightDir + v);
            float shininess = lerp(16.0, 96.0, 1.0 - roughness);
            float spec = pow(max(dot(n, h), 0.0), shininess) * lerp(0.15, 0.55, 1.0 - roughness);

            // Fresnel edge reflection
            float fresnel = pow(1.0 - max(dot(n, v), 0.0), 4.0) * 0.15;

            float3 ambient = float3(0.18, 0.17, 0.16) * albedo;
            col = ambient
                + albedo * float3(1.05, 0.98, 0.90) * diff * shadow
                + float3(1.0, 0.95, 0.88) * spec * shadow
                + albedo * float3(0.35, 0.42, 0.55) * rim * 0.45
                + fresnel;

            // Distance fog blend
            col = lerp(col, float3(0.08, 0.08, 0.09), smoothstep(4.0, 11.0, t));
        }

        // Gamma correction
        col = pow(saturate(col), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
