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

// 2D Lathe profile (x = radius from Y axis, y = height)
float sdQueen(float3 p)
{
    // Rotate slowly around Y
    float angle = time * 0.001;
    float s = sin(angle);
    float c = cos(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);

    float r = length(p.xz);
    float y = p.y;

    // 1. Wide stepped base
    float dBase = length(max(abs(float2(r, y + 0.72)) - float2(0.38, 0.08), 0.0)) - 0.02;
    float dRim  = length(float2(r - 0.34, y + 0.60)) - 0.045;
    float d = smin(dBase, dRim, 0.03);

    // 2. Tapered main body column (hyperbolic curve)
    float bodyRadius = 0.14 + 0.18 * pow(clamp(0.45 - y, 0.0, 1.0), 1.6);
    float dBody = max(r - bodyRadius, abs(y + 0.05) - 0.55);
    d = smin(d, dBody, 0.04);

    // 3. Double collar rings below the crown
    float dCollar1 = length(float2(r - 0.23, y - 0.45)) - 0.035;
    float dCollar2 = length(float2(r - 0.20, y - 0.52)) - 0.028;
    d = smin(d, dCollar1, 0.02);
    d = smin(d, dCollar2, 0.02);

    // 4. Flared coronet cup
    float cupRadius = 0.16 + 0.11 * clamp((y - 0.52) / 0.22, 0.0, 1.0);
    float dCup = max(r - cupRadius, abs(y - 0.63) - 0.11);
    d = smin(d, dCup, 0.02);

    // 5. Scalloped crown points (8 ridges carved around the top rim)
    float theta = atan2(p.z, p.x);
    float scallops = 0.035 * cos(theta * 8.0);
    float dCrownCut = (y - (0.72 + scallops));
    d = max(d, dCrownCut);

    // 6. Central dome and top finial ball
    float dDome = length(float3(p.x, y - 0.68, p.z)) - 0.15;
    float dFinial = length(float3(p.x, y - 0.87, p.z)) - 0.045;
    d = min(d, dDome);
    d = smin(d, dFinial, 0.015);

    return d;
}

float mapScene(float3 p)
{
    float dFloor = p.y + 0.82;
    return min(sdQueen(p), dFloor);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy) - mapScene(p - e.xyy),
        mapScene(p + e.yxy) - mapScene(p - e.yxy),
        mapScene(p + e.yyx) - mapScene(p - e.yyx)
    ));
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID: SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, (int2 screenSize) => {
        uint width, height;
        outputTexture.GetDimensions(width, height);

        // Normalized screen coordinates (-1 to 1, aspect-corrected, Y-up)
        //float2 uv = (float2(screenSize) - 0.5 * float2(width, height)) / float(height);
        //uv.y = -uv.y;

        vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
        vec2 uv = p;

        // Camera setup
        float3 ro = float3(0.0, 0.25, 2.3);
        float3 rd = normalize(float3(uv, -1.4));

        // Raymarch loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float d = mapScene(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.28), uv.y + 0.5);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));

            // Checkered floor vs ivory queen material
            float3 baseColor = float3(0.92, 0.88, 0.80);
            if (p.y < -0.815)
            {
                float checker = fmod(floor(p.x * 2.0) + floor(p.z * 2.0), 2.0);
                baseColor = (checker == 0.0) ? float3(0.15, 0.16, 0.18) : float3(0.75, 0.76, 0.78);
            }

            // Diffuse + Blinn-Phong specular
            float diff = max(dot(n, lightDir), 0.0);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);

            col = baseColor * (0.2 + 0.8 * diff) + float3(0.35) * spec;
        }

        return float4(col, 1.0);
	});
}
