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

// 2D rotation helper
float2x2 rot2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
}

// 3D Torus Signed Distance Function
// t.x = major radius (center to tube center)
// t.y = minor radius (tube thickness)
float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

// Scene SDF with animation
float map(float3 p)
{
    // Rotate the torus over time using playground's built-in time uniform
    p.xy = mul(rot2D(time * 0.7), p.xy);
    p.yz = mul(rot2D(time * 0.5), p.yz);
    
    return sdTorus(p, float2(0.85, 0.3));
}

// Estimate surface normal via central differences
float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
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
        float3 ro = float3(0.0, 0.0, 2.8); // Ray origin
        float3 rd = normalize(float3(uv, -1.5)); // Ray direction

        // Raymarching loop
        float t = 0.0;
        float d = 0.0;
        for (int i = 0; i < 80; i++)
        {
            float3 p = ro + rd * t;
            d = map(p);
            if (d < 0.001 || t > 10.0) break;
            t += d;
        }

        // Background color
        float3 col = float3(0.08, 0.09, 0.12);

        // Shading if the ray hit the torus
        if (d < 0.001)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(1.0, 1.5, 2.0));
            
            // Diffuse + simple rim/ambient lighting
            float diff = max(dot(n, lightDir), 0.0);
            float3 baseColor = float3(0.2, 0.75, 0.95);
            col = baseColor * diff + float3(0.05, 0.1, 0.15);
        }

        return float4(col, 1.0);
	});
}
