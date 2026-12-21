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

// 3D Signed Distance Function primitives
float sdCylinder(float3 p, float r, float h)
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

// Hollow glass jar: outer cylinder minus inner cavity
float sdGlassJar(float3 p)
{
    float outer = sdCylinder(p - float3(0.0, 0.0, 0.0), 0.85, 1.1) - 0.03;
    float inner = sdCylinder(p - float3(0.0, 0.08, 0.0), 0.76, 1.12);
    return max(outer, -inner);
}

// Wax body with slight melted dip at the top
float sdWax(float3 p)
{
    float3 q = p - float3(0.0, -0.35, 0.0);
    float baseWax = sdCylinder(q, 0.74, 0.65) - 0.02;
    // Carve a shallow bowl on top of the wax
    float dip = length(p - float3(0.0, 0.45, 0.0)) - 0.55;
    return max(baseWax, -dip);
}

// Wick
float sdWick(float3 p)
{
    return sdCapsule(p, float3(0.0, 0.15, 0.0), float3(0.02, 0.36, 0.0), 0.018);
}

// Animated teardrop flame
float sdFlame(float3 p, float time)
{
    float3 q = p - float3(0.02, 0.54, 0.0);
    // Gentle flicker sway
    float sway = sin(time * 7.0 + q.y * 8.0) * 0.025 * smoothstep(0.0, 0.25, q.y + 0.15);
    q.x -= sway;
    // Taper radius along Y to form a teardrop
    float yNorm = clamp((q.y + 0.14) / 0.34, 0.0, 1.0);
    float profile = sin(yNorm * 3.14159265) * (1.0 - 0.45 * yNorm);
    float r = 0.095 * profile;
    return length(float2(length(q.xz), max(abs(q.y) - 0.16, 0.0))) - r;
}

// Combined opaque scene (1 = wax, 2 = wick)
float2 mapOpaque(float3 p)
{
    float dWax = sdWax(p);
    float dWick = sdWick(p);
    if (dWax < dWick) return float2(dWax, 1.0);
    return float2(dWick, 2.0);
}

float3 calcOpaqueNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapOpaque(p + e.xyy).x - mapOpaque(p - e.xyy).x,
        mapOpaque(p + e.yxy).x - mapOpaque(p - e.yxy).x,
        mapOpaque(p + e.yyx).x - mapOpaque(p - e.yyx).x
    ));
}

float3 calcGlassNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        sdGlassJar(p + e.xyy) - sdGlassJar(p - e.xyy),
        sdGlassJar(p + e.yxy) - sdGlassJar(p - e.yxy),
        sdGlassJar(p + e.yyx) - sdGlassJar(p - e.yyx)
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
        float3 ro = float3(0.0, 0.35, 3.2);
        float3 rd = normalize(float3(uv, -1.35));

        // Flickering warm light position at the flame
        float flicker = 0.92 + 0.08 * sin(time * 11.0) * cos(time * 17.0);
        float3 lightPos = float3(0.02, 0.54, 0.0);
        float3 flameColor = float3(1.0, 0.58, 0.16) * flicker;

        // Dark moody room background + floor plane
        float3 col = float3(0.02, 0.022, 0.03);
        if (rd.y < 0.0)
        {
            float tFloor = (-1.13 - ro.y) / rd.y;
            if (tFloor > 0.0)
            {
                float3 fp = ro + rd * tFloor;
                float distToLight = length(lightPos - fp);
                float floorGlow = 1.2 / (1.0 + distToLight * distToLight * 1.4);
                col += float3(0.14, 0.09, 0.05) * floorGlow * exp(-0.18 * tFloor);
            }
        }

        // 1. Raymarch opaque wax & wick
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float2 hit = mapOpaque(p);
            if (hit.x < 0.001)
            {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 10.0) break;
        }

        float maxT = (matID > 0.0) ? t : 10.0;

        if (matID > 0.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcOpaqueNormal(p);
            float3 lDir = normalize(lightPos - p);
            float distL = length(lightPos - p);
            float atten = 1.0 / (1.0 + distL * distL * 2.2);

            if (matID == 1.0) // Wax with warm subsurface scattering approximation
            {
                float diff = max(dot(n, lDir), 0.0);
                float wrapSSS = max(0.0, (dot(n, lDir) + 0.65) / 1.65);
                float topGlow = smoothstep(-0.2, 0.3, p.y);
                float3 waxAlbedo = float3(0.95, 0.86, 0.72);
                col = waxAlbedo * (diff * 0.6 + wrapSSS * topGlow * 1.1) * flameColor * atten;
                col += float3(0.04, 0.03, 0.025); // Soft ambient
            }
            else // Wick
            {
                float ember = smoothstep(0.28, 0.36, p.y);
                col = lerp(float3(0.04, 0.03, 0.03), float3(1.0, 0.35, 0.05) * 2.0, ember);
            }
        }

        // 2. Volumetric flame glow & core accumulation along the ray up to maxT
        float tFlame = 0.0;
        float3 flameAccum = float3(0.0);
        for (int i = 0; i < 64; i++)
        {
            if (tFlame >= maxT) break;
            float3 p = ro + rd * tFlame;
            float dF = sdFlame(p, time);
            if (dF < 0.35)
            {
                // Bright white-yellow core, orange outer halo
                float core = exp(-max(dF, 0.0) * 38.0);
                float halo = exp(-max(dF, 0.0) * 9.0);
                flameAccum += (float3(1.0, 0.95, 0.75) * core * 0.35 + flameColor * halo * 0.045);
            }
            tFlame += max(abs(dF) * 0.5, 0.02);
        }
        col += flameAccum;

        // 3. Raymarch transparent glass jar (front & back Fresnel highlights + tint)
        float tGlass = 0.0;
        for (int i = 0; i < 80; i++)
        {
            if (tGlass >= maxT) break;
            float3 p = ro + rd * tGlass;
            float dG = sdGlassJar(p);
            if (dG < 0.001)
            {
                float3 gn = calcGlassNormal(p);
                float fresnel = pow(1.0 - abs(dot(-rd, gn)), 3.2);
                float3 reflDir = reflect(rd, gn);
                // Specular highlight from the internal flame + cool room rim light
                float3 lDir = normalize(lightPos - p);
                float spec = pow(max(dot(reflDir, lDir), 0.0), 24.0);
                float rim = max(dot(gn, normalize(float3(0.6, 0.5, 0.6))), 0.0);

                col = lerp(col, col * float3(0.92, 0.97, 1.0), 0.25); // Slight glass tint
                col += float3(0.35, 0.45, 0.55) * fresnel * 0.65;      // Edge reflection
                col += flameColor * spec * 0.85;                      // Warm inner reflection
                col += float3(0.15, 0.2, 0.28) * pow(rim, 6.0) * 0.3; // Room specular
                break;
            }
            tGlass += max(dG, 0.005);
        }

        // Reinhard tone mapping & gamma correction
        col = col / (1.0 + col);
        col = pow(max(col, 0.0), float3(1.0 / 2.2));

        return float4(col, 1.0);
	});
}
