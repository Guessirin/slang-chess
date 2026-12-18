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

struct HitInfo
{
    float dist;
    int matID; // 0 = light square, 1 = dark square, 2 = wooden border
};

// Standard 3D box SDF
float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Scene SDF: 8x8 playing surface + beveled outer frame
HitInfo mapScene(float3 p)
{
    // 1. Inner 8x8 playing grid (each square is 1x1 unit -> 4.0 half-extent)
    float dPlay = sdBox(p - float3(0.0, 0.02, 0.0), float3(4.0, 0.12, 4.0)) - 0.015;

    // 2. Outer wooden border frame (4.6 half-extent)
    float dFrame = sdBox(p - float3(0.0, -0.02, 0.0), float3(4.6, 0.15, 4.6)) - 0.03;

    HitInfo res;
    if (dPlay < dFrame)
    {
        res.dist = dPlay;
        // Shift by +4.0 so grid coordinates span [0, 8) cleanly
        int2 cell = int2(floor(p.xz + 4.0));
        res.matID = (cell.x + cell.y) & 1;
    }
    else
    {
        res.dist = dFrame;
        res.matID = 2;
    }
    return res;
}

// Finite-difference surface normal
float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, -0.001);
    return normalize(
        e.xyy * mapScene(p + e.xyy).dist +
        e.yyx * mapScene(p + e.yyx).dist +
        e.yxy * mapScene(p + e.yxy).dist +
        e.xxx * mapScene(p + e.xxx).dist
    );
}

// Raymarching loop
HitInfo raymarch(float3 ro, float3 rd)
{
    float t = 0.0;
    int matID = -1;

    for (int i = 0; i < 96; i++)
    {
        float3 p = ro + rd * t;
        HitInfo h = mapScene(p);
        if (h.dist < 0.001)
        {
            matID = h.matID;
            break;
        }
        t += h.dist;
        if (t > 40.0)
        {
            t = -1.0;
            break;
        }
    }

    HitInfo result;
    result.dist = t;
    result.matID = matID;
    return result;
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID: SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, (int2 screenSize) => {
        uint width, height;
        outputTexture.GetDimensions(width, height);
		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
		//float t = frame / 60.f;
        vec2 uv = p;

        //float2 ndc = uv * 2.0 - 1.0;
        //ndc.x *= float(width) / float(height);
        //ndc.y = -ndc.y;

        // Orbiting camera
        float angle = time * 0.4;
        float3 ro = float3(sin(angle) * 9.5, 6.5, cos(angle) * 9.5);
        float3 target = float3(0.0, 0.0, 0.0);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(forward, float3(0.0, 1.0, 0.0)));
        float3 up = cross(right, forward);
        float3 rd = normalize(forward * 1.6 + uv.x * right + uv.y * up);

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.22, 0.26, 0.34), uv.y);

        HitInfo hit = raymarch(ro, rd);
        if (hit.dist > 0.0)
        {
            float3 pos = ro + rd * hit.dist;
            float3 n = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.9, 0.4));

            // Base albedo per material
            float3 albedo = float3(0.92, 0.88, 0.80); // Light square (cream)
            if (hit.matID == 1)
                albedo = float3(0.22, 0.28, 0.24);    // Dark square (forest slate)
            else if (hit.matID == 2)
                albedo = float3(0.36, 0.20, 0.11);    // Outer frame (walnut)

            // Diffuse + Blinn-Phong specular
            float diff = max(dot(n, lightDir), 0.0);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0) * 0.25;

            col = albedo * (0.25 + 0.75 * diff) + float3(spec);
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
