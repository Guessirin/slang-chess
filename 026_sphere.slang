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

// 3D Signed Distance Function for a sphere centered at the origin
float sdSphere(float3 p, float radius)
{
    return length(p) - radius;
}

// Compute surface normal using finite differences
float3 calcNormal(float3 p, float radius)
{
    const float eps = 0.001;
    float2 e = float2(eps, 0.0);
    return normalize(float3(
        sdSphere(p + e.xyy, radius) - sdSphere(p - e.xyy, radius),
        sdSphere(p + e.yxy, radius) - sdSphere(p - e.yxy, radius),
        sdSphere(p + e.yyx, radius) - sdSphere(p - e.yyx, radius)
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
        float3 ro = float3(0.0, 0.0, 3.0);          // Ray origin
        float3 rd = normalize(float3(uv, -1.5));    // Ray direction

        // Raymarching loop
        float t = 0.0;
        const float maxDist = 20.0;
        const float hitEps = 0.001;
        const float sphereRadius = 1.0;
        bool hit = false;

        for (int i = 0; i < 64; i++)
        {
            float3 p = ro + rd * t;
            float d = sdSphere(p, sphereRadius);
            if (d < hitEps)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > maxDist) break;
        }

        // Background gradient
        float3 color = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.30), uv.y * 0.5 + 0.5);

        if (hit)
        {
            float3 hitPos = ro + rd * t;
            float3 normal = calcNormal(hitPos, sphereRadius);
            float3 lightDir = normalize(float3(0.6, 0.8, 1.0));

            // Basic Lambertian diffuse + ambient lighting
            float diff = max(dot(normal, lightDir), 0.0);
            float3 baseColor = float3(0.25, 0.65, 0.95);
            color = baseColor * (diff + 0.15);
        }

        return float4(color, 1.0);
	});
}
