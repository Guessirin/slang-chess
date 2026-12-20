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

// Exact 2D regular octagon SDF (Inigo Quilez formulation)
float sdOctagon2D(float2 p, float r)
{
    // Precomputed constants: cos(pi/8), sin(pi/8), tan(pi/8)
    const float3 k = float3(-0.9238795325, 0.3826834323, 0.4142135623);

    p = abs(p);
    p -= 2.0 * min(dot(float2( k.x, k.y), p), 0.0) * float2( k.x, k.y);
    p -= 2.0 * min(dot(float2(-k.x, k.y), p), 0.0) * float2(-k.x, k.y);
    p -= float2(clamp(p.x, -k.z * r, k.z * r), r);

    return length(p) * sign(p.y);
}

// 3D Octagonal Prism via exact axial extrusion
float sdOctagonPrism(float3 p, float radius, float halfHeight)
{
    float d2D = sdOctagon2D(p.xy, radius);
    float2 w = float2(d2D, abs(p.z) - halfHeight);
    return min(max(w.x, w.y), 0.0) + length(max(w, 0.0));
}

float3x3 rotateY(float a)
{
    float s = sin(a), c = cos(a);
    return float3x3(c, 0, s,  0, 1, 0,  -s, 0, c);
}

float3x3 rotateX(float a)
{
    float s = sin(a), c = cos(a);
    return float3x3(1, 0, 0,  0, c, -s,  0, s, c);
}

float mapScene(float3 p)
{
    // Slowly rotate the prism to show all 8 side faces and caps
    //p = mul(rotateX(0.45), p);
    //p = mul(rotateY(0.75), p);

    // Optional edge bevel: subtract a small rounding radius (e.g. - 0.03)
    return sdOctagonPrism(p, 0.75, 0.35) - 0.02;
}

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, -0.001);
    return normalize(
        e.xyy * mapScene(p + e.xyy) +
        e.yyx * mapScene(p + e.yyx) +
        e.yxy * mapScene(p + e.yxy) +
        e.xxx * mapScene(p + e.xxx)
    );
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
        float3 ro = float3(0.0, 0.0, 2.6);
        float3 rd = normalize(float3(uv, -1.6));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float d = mapScene(ro + rd * t);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        if (!hit)
        {
            float bg = 0.12 + 0.08 * uv.y;
            return float4(bg, bg * 1.1, bg * 1.3, 1.0);
        }

        float3 pos = ro + rd * t;
        float3 n = calcNormal(pos);

        // Simple directional + rim lighting
        float3 lightDir = normalize(float3(0.6, 0.8, 0.7));
        float diff = max(dot(n, lightDir), 0.0);
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

        float3 baseColor = float3(0.22, 0.68, 0.88);
        float3 color = baseColor * (0.2 + 0.8 * diff) + float3(0.35, 0.45, 0.55) * rim;

        return float4(pow(color, 1.0 / 2.2), 1.0);
	});
}
