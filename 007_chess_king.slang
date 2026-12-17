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

// Capsule / vertical cylinder primitive
float sdVerticalCapsule(float3 p, float h, float r)
{
    p.y -= clamp(p.y, 0.0, h);
    return length(p) - r;
}

// Rounded cone primitive for tapered body and crown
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

// Box primitive for the cross finial
float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Torus primitive for decorative rings
float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

// Chess King SDF
float sdChessKing(float3 p)
{
    // Base pedestal
    float base1 = sdRoundCone(p - float3(0.0, 0.0, 0.0), 0.36, 0.33, 0.08);
    float base2 = sdTorus(p - float3(0.0, 0.10, 0.0), float2(0.30, 0.045));
    float base3 = sdRoundCone(p - float3(0.0, 0.12, 0.0), 0.30, 0.20, 0.12);
    float d = smin(base1, base2, 0.02);
    d = smin(d, base3, 0.02);

    // Tapered central shaft
    float stem = sdRoundCone(p - float3(0.0, 0.22, 0.0), 0.19, 0.11, 0.52);
    d = smin(d, stem, 0.04);

    // Collar rings
    float collar1 = sdTorus(p - float3(0.0, 0.72, 0.0), float2(0.16, 0.028));
    float collar2 = sdTorus(p - float3(0.0, 0.77, 0.0), float2(0.13, 0.022));
    d = smin(d, collar1, 0.015);
    d = smin(d, collar2, 0.015);

    // Flared crown
    float crown = sdRoundCone(p - float3(0.0, 0.78, 0.0), 0.12, 0.19, 0.18);
    float crownRim = sdTorus(p - float3(0.0, 0.96, 0.0), float2(0.175, 0.022));
    float dome = length(p - float3(0.0, 0.94, 0.0)) - 0.14;
    d = smin(d, crown, 0.02);
    d = smin(d, crownRim, 0.015);
    d = min(d, dome);

    // Cross finial
    float crossV = sdBox(p - float3(0.0, 1.15, 0.0), float3(0.026, 0.095, 0.026)) - 0.006;
    float crossH = sdBox(p - float3(0.0, 1.17, 0.0), float3(0.075, 0.024, 0.026)) - 0.006;
    float cross = min(crossV, crossH);
    d = smin(d, cross, 0.01);

    return d;
}

// Scene SDF (King + Ground Plane)
float2 mapScene(float3 p)
{
    float king = sdChessKing(p);
    float floorPlane = p.y;
    return (king < floorPlane) ? float2(king, 1.0) : float2(floorPlane, 2.0);
}

// Estimate surface normal via central differences
float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

// Soft shadow calculation
float calcShadow(float3 ro, float3 rd, float mint, float maxt)
{
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.01, 0.15);
        if (res < 0.001 || t > maxt) break;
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

        // Orbit camera driven by playground time uniform
        float angle = time * 0.6;
        float3 ro = float3(1.8 * sin(angle), 1.05, 1.8 * cos(angle));
        float3 target = float3(0.0, 0.62, 0.0);

        float3 ww = normalize(target - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.6 * ww);

        // Sphere tracing loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 100; i++)
        {
            float3 p = ro + rd * t;
            float2 res = mapScene(p);
            if (res.x < 0.001)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), uv.y + 0.5);

        if (matID > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.85, 0.5));

            // Material albedo (ivory king vs. checkered board)
            float3 albedo = float3(0.92, 0.88, 0.80);
            if (matID > 1.5)
            {
                float2 check = floor(p.xz * 1.5);
                float tile = fmod(abs(check.x + check.y), 2.0);
                albedo = lerp(float3(0.18, 0.20, 0.24), float3(0.75, 0.75, 0.78), tile);
            }

            // Lighting
            float diff = max(dot(n, lightDir), 0.0);
            float sh = calcShadow(p + n * 0.002, lightDir, 0.01, 4.0);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);

            float3 ambient = float3(0.16, 0.18, 0.22);
            col = albedo * (ambient + diff * sh * 0.9) + float3(0.35) * spec * sh;

            // Distance fog
            col = lerp(col, float3(0.08, 0.09, 0.12), 1.0 - exp(-0.04 * t * t));
        }

        // Gamma correction & output via playground rendering module
        col = pow(clamp(col, 0.0, 1.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
