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

float sdCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Smooth union for organic transitions between piece segments
float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// --- 3D Chess Rook SDF ---

float sdRook(float3 p)
{
    // 1. Base Plinth
    float base1 = sdCylinder(p - float3(0.0, -0.85, 0.0), 0.10, 0.56) - 0.02;
    float base2 = sdCylinder(p - float3(0.0, -0.68, 0.0), 0.08, 0.46) - 0.02;
    float baseRim = sdTorus(p - float3(0.0, -0.58, 0.0), float2(0.42, 0.04));
    float d = opSmoothUnion(base1, base2, 0.03);
    d = opSmoothUnion(d, baseRim, 0.02);

    // 2. Tapered Central Tower
    float hTower = clamp((p.y + 0.55) / 1.05, 0.0, 1.0);
    float towerRadius = lerp(0.38, 0.27, hTower) + 0.02 * sin(hTower * 3.14159);
    float tower = sdCylinder(p - float3(0.0, -0.02, 0.0), 0.55, towerRadius);
    d = opSmoothUnion(d, tower, 0.04);

    // 3. Upper Collar Ring
    float collar = sdTorus(p - float3(0.0, 0.52, 0.0), float2(0.31, 0.045));
    d = opSmoothUnion(d, collar, 0.025);

    // 4. Crown / Turret Head
    float crown = sdCylinder(p - float3(0.0, 0.72, 0.0), 0.18, 0.37) - 0.015;
    d = opSmoothUnion(d, crown, 0.02);

    // Hollow out the top center of the crown
    float innerHollow = sdCylinder(p - float3(0.0, 0.84, 0.0), 0.14, 0.23);
    d = max(d, -innerHollow);

    // Carve 4 perpendicular crenellation slots (battlements)
    float slotX = sdBox(p - float3(0.0, 0.87, 0.0), float3(0.50, 0.09, 0.075));
    float slotZ = sdBox(p - float3(0.0, 0.87, 0.0), float3(0.075, 0.09, 0.50));
    d = max(d, -min(slotX, slotZ));

    return d;
}

// Scene map including ground plane
float2 mapScene(float3 p)
{
    float rookDist = sdRook(p);
    float floorDist = p.y + 0.97;
    
    if (rookDist < floorDist)
        return float2(rookDist, 1.0); // Material 1: Rook
    else
        return float2(floorDist, 2.0); // Material 2: Floor
}

// Tetrahedral normal calculation
float3 calcNormal(float3 p)
{
    const float2 e = float2(1.0, -1.0) * 0.0005;
    return normalize(
        e.xyy * mapScene(p + e.xyy).x +
        e.yyx * mapScene(p + e.yyx).x +
        e.yxy * mapScene(p + e.yxy).x +
        e.xxx * mapScene(p + e.xxx).x
    );
}

// Soft shadow raymarch
float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float k)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48 && t < maxt; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.01, 0.2);
        if (res < 0.001) break;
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
        float3 ro = float3(0.0, 0.45, 2.6);
        float3 target = float3(0.0, -0.05, 0.0);
        float3 fwd = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), fwd));
        float3 up = cross(fwd, right);
        float3 rd = normalize(fwd + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 100; i++)
        {
            float3 pos = ro + rd * t;
            float2 res = mapScene(pos);
            if (res.x < 0.001)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 12.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.22, 0.26, 0.34), uv.y + 0.5);

        if (matID > 0.5)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.85, 0.7));

            // Base material color
            float3 albedo = float3(0.88, 0.84, 0.76); // Ivory chess piece
            if (matID > 1.5)
            {
                // Checkerboard floor
                float2 grid = floor(pos.xz * 1.5);
                float checker = fmod(abs(grid.x + grid.y), 2.0);
                albedo = lerp(float3(0.18, 0.20, 0.24), float3(0.45, 0.48, 0.52), checker);
            }

            // Lighting (Diffuse + Soft Shadows + Rim + Specular)
            float diff = max(dot(nor, lightDir), 0.0);
            float shadow = calcSoftShadow(pos + nor * 0.002, lightDir, 0.02, 5.0, 16.0);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0) * (matID < 1.5 ? 0.35 : 0.05);
            float rim = pow(1.0 - max(dot(nor, -rd), 0.0), 3.0) * 0.15;

            col = albedo * (0.18 + 0.82 * diff * shadow) + float3(spec + rim);

            // Distance fog on floor
            col = lerp(col, float3(0.12, 0.14, 0.18), 1.0 - exp(-0.015 * t * t));
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
