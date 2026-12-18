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

float sdHexPrism(float3 p, float2 h)
{
    const float3 k = float3(-0.8660254, 0.5, 0.57735);
    p = abs(p);
    p.xy -= 2.0 * min(dot(k.xy, p.xy), 0.0) * k.xy;
    float2 d = float2(
        length(p.xy - float2(clamp(p.x, -k.z * h.x, k.z * h.x), h.x)) * sign(p.y - h.x),
        p.z - h.y
    );
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// Rotate point around X and Y axes
float3 rotate3D(float3 p, float time)
{
    float cx = cos(time * 0.7), sx = sin(time * 0.7);
    float cy = cos(time * 1.1), sy = sin(time * 1.1);
    
    // Rotate Y
    float3 py = float3(cy * p.x + sy * p.z, p.y, -sy * p.x + cy * p.z);
    // Rotate X
    return float3(py.x, cx * py.y - sx * py.z, sx * py.y + cx * py.z);
}

// Scene distance evaluation
float mapScene(float3 p)
{
    float3 q = rotate3D(p, time);
    // Radius = 0.75, Half-height = 0.35
    return sdHexPrism(q, float2(0.75, 0.35));
}

// Surface normal via central differences
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    return normalize(float3(
        mapScene(p + float3(eps, 0.0, 0.0)) - mapScene(p - float3(eps, 0.0, 0.0)),
        mapScene(p + float3(0.0, eps, 0.0)) - mapScene(p - float3(0.0, eps, 0.0)),
        mapScene(p + float3(0.0, 0.0, eps)) - mapScene(p - float3(0.0, 0.0, eps))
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
        float3 ro = float3(0.0, 0.0, 2.5);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        for (int i = 0; i < 64; i++)
        {
            float d = mapScene(ro + rd * t);
            if (d < 0.001 || t > 10.0) break;
            t += d;
        }

        // Background color
        float3 col = float3(0.1, 0.12, 0.16);

        // Shading if hit
        if (t < 10.0)
        {
            float3 pos = ro + rd * t;
            float3 normal = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));

            float diff = max(dot(normal, lightDir), 0.0);
            float3 baseColor = float3(0.2, 0.75, 0.85);
            col = baseColor * (diff + 0.2);
        }

        return float4(col, 1.0);
	});
}
