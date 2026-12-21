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

static const int MAX_STEPS = 110;
static const float MAX_DIST = 25.0;
static const float SURF_DIST = 0.0012;

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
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

float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

// Procedural 3D value noise for jade mineral veins & mottling
float hash31(float3 p)
{
    p = frac(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return frac((p.x + p.y) * p.z);
}

float noise3D(float3 p)
{
    float3 i = floor(p);
    float3 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(
            lerp(hash31(i + float3(0, 0, 0)), hash31(i + float3(1, 0, 0)), f.x),
            lerp(hash31(i + float3(0, 1, 0)), hash31(i + float3(1, 1, 0)), f.x),
            f.y
        ),
        lerp(
            lerp(hash31(i + float3(0, 0, 1)), hash31(i + float3(1, 0, 1)), f.x),
            lerp(hash31(i + float3(0, 1, 1)), hash31(i + float3(1, 1, 1)), f.x),
            f.y
        ),
        f.z
    );
}

float fbm(float3 p)
{
    float v = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 4; i++)
    {
        v += amp * noise3D(p);
        p = p * 2.05 + float3(1.7, 9.2, 3.4);
        amp *= 0.5;
    }
    return v;
}

// Chess Knight Signed Distance Function
float sdKnight(float3 p)
{
    // Pedestal base
    float base = sdRoundCone(p - float3(0.0, -1.25, 0.0), 0.72, 0.64, 0.22);
    float collar = sdRoundCone(p - float3(0.0, -1.03, 0.0), 0.60, 0.46, 0.18);
    float pedestal = smin(base, collar, 0.04);

    // Arched neck & chest
    float3 neckP = p;
    neckP.z -= 0.15 * sin((p.y + 0.8) * 2.2);
    float neck = sdCapsule(neckP, float3(0.0, -0.88, -0.05), float3(0.0, 0.35, 0.12), 0.36);
    float chest = sdEllipsoid(p - float3(0.0, -0.45, 0.14), float3(0.38, 0.45, 0.42));
    float body = smin(neck, chest, 0.14);

    // Head & tapered snout
    float head = sdEllipsoid(p - float3(0.0, 0.42, 0.18), float3(0.28, 0.30, 0.34));
    float snout = sdCapsule(p, float3(0.0, 0.44, 0.22), float3(0.0, 0.16, 0.66), 0.19);
    float muzzle = sdEllipsoid(p - float3(0.0, 0.14, 0.68), float3(0.16, 0.15, 0.18));
    float skull = smin(smin(head, snout, 0.12), muzzle, 0.08);

    // Carved brow & jaw definition
    float3 symP = float3(abs(p.x), p.y, p.z);
    float eyeSocket = length(symP - float3(0.23, 0.43, 0.34)) - 0.085;
    skull = max(skull, -eyeSocket * 0.75);

    // Ears
    float ear = sdCapsule(symP, float3(0.14, 0.64, 0.06), float3(0.18, 0.90, -0.02), 0.055);
    skull = smin(skull, ear, 0.05);

    // Sculpted jade mane ridges along back of neck
    float mane = 1e5;
    for (int i = 0; i < 6; i++)
    {
        float t = float(i) / 5.0;
        float y = lerp(0.58, -0.58, t);
        float z = -0.14 - 0.14 * sin(t * 3.14159);
        float r = lerp(0.13, 0.18, sin(t * 3.14159));
        float ridge = sdEllipsoid(p - float3(0.0, y, z), float3(0.11, 0.12, r));
        mane = min(mane, ridge);
    }

    float d = smin(pedestal, body, 0.08);
    d = smin(d, skull, 0.09);
    d = smin(d, mane, 0.045);
    return d;
}

float2 mapScene(float3 p)
{
    float knight = sdKnight(p);
    float floorPlane = p.y + 1.26;
    if (knight < floorPlane)
        return float2(knight, 1.0); // 1.0 = Jade Knight
    return float2(floorPlane, 2.0); // 2.0 = Dark Slate Board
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

// Approximates light transmission through thin jade edges (ears, mane, snout)
float calcSubsurface(float3 p, float3 n, float3 lightDir)
{
    float thickness = 0.0;
    float stepSize = 0.06;
    for (int i = 1; i <= 5; i++)
    {
        float dist = float(i) * stepSize;
        float d = sdKnight(p + lightDir * dist);
        thickness += max(0.0, -d);
    }
    return exp(-thickness * 4.5);
}

float calcSoftShadow(float3 ro, float3 rd)
{
    float res = 1.0;
    float t = 0.02;
    for (int i = 0; i < 32; i++)
    {
        float h = mapScene(ro + rd * t).x;
        res = min(res, 10.0 * h / t);
        t += clamp(h, 0.02, 0.25);
        if (res < 0.001 || t > 6.0) break;
    }
    return clamp(res, 0.0, 1.0);
}

float3 shadeJade(float3 p, float3 n, float3 v, float3 lightDir)
{
    // Mineral veining and cloudy imperial/nephrite jade coloration
    float warp = fbm(p * 2.8);
    float veins = smoothstep(0.45, 0.75, fbm(p * 4.5 + warp * 1.8));
    float flecks = smoothstep(0.68, 0.85, noise3D(p * 18.0));

    float3 deepJade = float3(0.04, 0.24, 0.14);
    float3 imperialGreen = float3(0.14, 0.56, 0.34);
    float3 milkyQuartz = float3(0.62, 0.84, 0.70);

    float3 albedo = lerp(deepJade, imperialGreen, warp);
    albedo = lerp(albedo, milkyQuartz, veins * 0.45 + flecks * 0.25);

    // Diffuse + soft wrap lighting
    float ndotl = dot(n, lightDir);
    float wrapDiff = max(0.0, (ndotl + 0.45) / 1.45);
    float shadow = calcSoftShadow(p + n * 0.005, lightDir);

    // Translucent subsurface scattering glow
    float sss = calcSubsurface(p, n, lightDir);
    float viewBack = pow(clamp(dot(v, -lightDir + n * 0.4), 0.0, 1.0), 3.0);
    float3 sssColor = float3(0.28, 0.85, 0.52) * (sss * 0.65 + viewBack * 0.45);

    // Glossy polished wax-like specular + Fresnel rim
    float3 h = normalize(lightDir + v);
    float spec = pow(max(dot(n, h), 0.0), 72.0) * shadow;
    float fresnel = pow(1.0 - max(dot(n, v), 0.0), 4.0);

    float3 skyAmbient = float3(0.12, 0.20, 0.18) * (0.5 + 0.5 * n.y);
    float3 color = albedo * (skyAmbient + wrapDiff * (0.45 + 0.55 * shadow));
    color += sssColor * (0.5 + 0.5 * wrapDiff);
    color += float3(0.95, 1.0, 0.96) * spec * 0.85;
    color += float3(0.35, 0.65, 0.50) * fresnel * 0.35;

    return color;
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

        // Orbit camera around knight
        float angle = time * 0.45 + 0.6;
        float3 ro = float3(sin(angle) * 3.1, 0.25, cos(angle) * 3.1);
        float3 target = float3(0.0, -0.15, 0.1);

        float3 fwd = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), fwd));
        float3 up = cross(fwd, right);
        float3 rd = normalize(fwd + uv.x * right + uv.y * up);

        // Raymarch loop
        float t = 0.0;
        float mat = 0.0;
        for (int i = 0; i < MAX_STEPS; i++)
        {
            float2 res = mapScene(ro + rd * t);
            if (res.x < SURF_DIST)
            {
                mat = res.y;
                break;
            }
            t += res.x;
            if (t > MAX_DIST) break;
        }

        // Studio background gradient
        float3 col = lerp(float3(0.05, 0.07, 0.08), float3(0.14, 0.18, 0.17), uv.y + 0.5);

        if (mat > 0.5)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 v = -rd;
            float3 lightDir = normalize(float3(-0.65, 0.75, -0.55));

            if (mat < 1.5)
            {
                col = shadeJade(p, n, v, lightDir);
            }
            else
            {
                // Subtle chessboard grid on ground plane
                float2 cell = floor(p.xz * 1.1);
                float checker = fmod(abs(cell.x + cell.y), 2.0);
                float3 boardCol = lerp(float3(0.07, 0.08, 0.09), float3(0.15, 0.17, 0.16), checker);
                float shadow = calcSoftShadow(p + n * 0.005, lightDir);
                float fade = exp(-length(p.xz) * 0.32);
                col = lerp(col, boardCol * (0.45 + 0.55 * shadow), fade);
            }
        }

        // ACES-style tone mapping & gamma correction
        col = (col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14);
        col = pow(saturate(col), 1.0 / 2.2);

        return float4(col, 1.0);
	});
}
