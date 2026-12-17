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

// Signed Distance Function for a 3D Chess Pawn
float sdPawn(float3 p)
{
    // Base pedestal
    float base1 = length(float2(length(p.xz) - 0.55, p.y + 0.90)) - 0.12;
    float base2 = length(float2(length(p.xz) - 0.45, p.y + 0.72)) - 0.08;
    float d = smin(base1, base2, 0.04);

    // Tapered body stem (vertical cone-like curve)
    float bodyRadius = lerp(0.42, 0.18, clamp((p.y + 0.7) / 1.1, 0.0, 1.0));
    // Add slight inward curve to the body
    bodyRadius -= 0.06 * sin(clamp((p.y + 0.7) / 1.1, 0.0, 1.0) * 3.14159);
    float body = max(length(p.xz) - bodyRadius, abs(p.y + 0.15) - 0.55);
    d = smin(d, body, 0.06);

    // Collar ring below the head
    float collar = length(float2(length(p.xz) - 0.28, p.y - 0.42)) - 0.055;
    d = smin(d, collar, 0.03);

    // Spherical head
    float head = length(p - float3(0.0, 0.72, 0.0)) - 0.27;
    d = smin(d, head, 0.04);

    return d;
}

// Scene SDF (Pawn + Floor)
float2 map(float3 p)
{
    float pawn = sdPawn(p);
    float floor = p.y + 1.02;
    return (pawn < floor) ? float2(pawn, 1.0) : float2(floor, 2.0);
}

// Calculate surface normal via central differences
float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

// Soft shadow raymarch
float calcShadow(float3 ro, float3 rd)
{
    float res = 1.0;
    float t = 0.02;
    for (int i = 0; i < 32; i++)
    {
        float h = map(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.02, 0.2);
        if (res < 0.001 || t > 5.0) break;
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
        float angle = time * 0.8;
        float3 ro = float3(sin(angle) * 2.8, 0.4, cos(angle) * 2.8);
        float3 target = float3(0.0, -0.05, 0.0);

        float3 ww = normalize(target - ro);
        float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
        float3 vv = cross(uu, ww);
        float3 rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float2 res = map(ro + rd * t);
            if (res.x < 0.001)
            {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 12.0) break;
        }

        // Background sky gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.04, 0.05, 0.07), uv.y * 0.5 + 0.5);

        if (matID > 0.5)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));

            // Base material color (Ivory pawn vs. Checkered floor)
            float3 albedo;
            if (matID < 1.5)
            {
                albedo = float3(0.92, 0.88, 0.80); // Ivory pawn
            }
            else
            {
                float2 grid = floor(pos.xz * 1.2);
                float checker = fmod(abs(grid.x + grid.y), 2.0);
                albedo = lerp(float3(0.18, 0.20, 0.24), float3(0.55, 0.58, 0.62), checker);
            }

            // Lighting (Diffuse + Specular + Ambient + Shadows)
            float diff = max(dot(nor, lightDir), 0.0);
            float shadow = calcShadow(pos + nor * 0.002, lightDir);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);

            float3 ambient = float3(0.15, 0.18, 0.22);
            col = albedo * (ambient + diff * shadow * 1.1) + float3(0.35) * spec * shadow;

            // Distance fog
            col = lerp(col, float3(0.08, 0.09, 0.12), 1.0 - exp(-0.02 * t * t));
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
