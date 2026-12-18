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

// 3D Box / Cube Signed Distance Function
float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// 2D rotation helper
float2x2 rot2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
}

// Scene SDF with animation
float mapScene(float3 p)
{
    float t = time;
    
    // Rotate the cube around Y and X axes
    p.xz = mul(rot2D(t * 0.8), p.xz);
    p.xy = mul(rot2D(t * 0.5), p.xy);

    // Cube with half-extents of 0.75 (total width = 1.5)
    return sdBox(p, float3(0.75, 0.75, 0.75));
}

// Estimate surface normal using central differences
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    const float2 h = float2(eps, 0.0);
    return normalize(float3(
        mapScene(p + h.xyy) - mapScene(p - h.xyy),
        mapScene(p + h.yxy) - mapScene(p - h.yxy),
        mapScene(p + h.yyx) - mapScene(p - h.yyx)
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

        float3 ro = float3(0.0, 0.0, -3.2); // Ray origin
        float3 rd = normalize(float3(uv, 1.5)); // Ray direction

        // Raymarching loop
        float t = 0.0;
        const int MAX_STEPS = 80;
        const float MAX_DIST = 20.0;
        const float SURF_DIST = 0.001;

        bool hit = false;
        for (int i = 0; i < MAX_STEPS; i++)
        {
            float3 p = ro + rd * t;
            float d = mapScene(p);

            if (d < SURF_DIST)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > MAX_DIST) break;
        }

        // Background gradient
        float3 col = float3(0.08, 0.09, 0.12) * (1.0 - 0.3 * length(uv));

        // Simple directional lighting if the cube is hit
        if (hit)
        {
            float3 p = ro + rd * t;
            float3 normal = calcNormal(p);
            float3 lightDir = normalize(float3(1.0, 1.5, -1.5));

            float diff = max(dot(normal, lightDir), 0.0);
            float3 baseColor = float3(0.25, 0.65, 0.95);
            float3 ambient = float3(0.12, 0.15, 0.20);

            col = baseColor * diff + ambient;
        }

        // Gamma correction
        col = pow(col, float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
