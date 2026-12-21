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

// 3D rotation helper
float3x3 rotY(float a)
{
    float s = sin(a), c = cos(a);
    return float3x3(
         c, 0.0,  s,
       0.0, 1.0, 0.0,
        -s, 0.0,  c
    );
}

// 3D Gyroid-based plasma field for organic veins
float plasmaField(float3 p)
{
    float3 q = p * 3.5;
    float g1 = dot(sin(q + time * 1.2), cos(q.yzx - time * 0.9));
    float g2 = dot(sin(q * 2.1 - time * 1.5), cos(q.zxy * 2.1 + time * 1.1));
    return (g1 + 0.5 * g2) / 1.5;
}

// 3D Signed Distance Function (Torus + subtle surface displacement)
float mapSD(float3 p)
{
    p = mul(rotY(time * 0.4), p);
    float2 t = float2(0.85, 0.32);
    float2 q = float2(length(p.xz) - t.x, p.y);
    float d = length(q) - t.y;
    
    // Subtle pulse along the veins
    float veins = abs(plasmaField(p));
    d -= 0.015 * smoothstep(0.25, 0.0, veins);
    return d;
}

// Central difference normal calculation
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    float2 e = float2(1.0, -1.0) * 0.5773 * eps;
    return normalize(
        e.xyy * mapSD(p + e.xyy) +
        e.yyx * mapSD(p + e.yyx) +
        e.yxy * mapSD(p + e.yxy) +
        e.xxx * mapSD(p + e.xxx)
    );
}

// Vein plasma coloring based on 3D hit position
float3 getVeinPlasmaColor(float3 p)
{
    float3 rotP = mul(rotY(time * 0.4), p);
    float field = plasmaField(rotP);
    
    // Sharp glowing core veins + softer secondary plasma filaments
    float mainVein = smoothstep(0.18, 0.01, abs(field));
    float subVein  = smoothstep(0.45, 0.05, abs(sin(field * 6.0 + time * 2.0)));

    float3 baseCol   = float3(0.04, 0.02, 0.09); // Deep obsidian base
    float3 plasmaCol = float3(0.15, 0.65, 1.00); // Electric cyan plasma
    float3 coreCol   = float3(1.00, 0.30, 0.85); // Hot magenta-white vein core

    float3 col = lerp(baseCol, plasmaCol, subVein * 0.6);
    col = lerp(col, coreCol, mainVein);
    return col + coreCol * pow(mainVein, 3.0) * 1.5;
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
        float3 ro = float3(0.0, 0.9, 2.2);
        float3 target = float3(0.0, 0.0, 0.0);
        float3 fwd = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), fwd));
        float3 up = cross(fwd, right);
        float3 rd = normalize(fwd * 1.5 + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float hit = -1.0;
        for (int i = 0; i < 80; i++)
        {
            float3 pos = ro + rd * t;
            float d = mapSD(pos);
            if (d < 0.001)
            {
                hit = t;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.02, 0.02, 0.05), float3(0.06, 0.03, 0.12), uv.y * 0.5 + 0.5);

        if (hit > 0.0)
        {
            float3 pos = ro + rd * hit;
            float3 n = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            
            float diff = max(dot(n, lightDir), 0.15);
            float fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
            
            float3 veinColor = getVeinPlasmaColor(pos);
            col = veinColor * diff + float3(0.3, 0.6, 1.0) * fresnel * 0.6;
        }

        // Simple tone mapping / gamma
        col = col / (1.0 + col);
        col = pow(max(col, 0.0), 1.0 / 2.2);

        return float4(col, 1.0);
	});
}
