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

float sdBox(float2 p, float2 b)
{
    float2 d = abs(p) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float sdCircle(float2 p, float r)
{
    return length(p) - r;
}

// Trapezoid / tapered body segment
float sdTrapezoid(float2 p, float r1, float r2, float he)
{
    float2 k1 = float2(r2, he);
    float2 k2 = float2(r2 - r1, 2.0 * he);
    p.x = abs(p.x);
    float2 ca = float2(p.x - min(p.x, (p.y < 0.0) ? r1 : r2), abs(p.y) - he);
    float2 cb = p - k1 + k2 * clamp(dot(k1 - p, k2) / dot(k2, k2), 0.0, 1.0);
    float s = (cb.x < 0.0 && ca.y < 0.0) ? -1.0 : 1.0;
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// --- Chess King Silhouette SDF ---

float sdChessKing(float2 p)
{
    // Base pedestal
    float baseBottom = sdBox(p - float2(0.0, -0.58), float2(0.28, 0.045)) - 0.015;
    float baseTier   = sdBox(p - float2(0.0, -0.49), float2(0.22, 0.035)) - 0.015;
    float d = opSmoothUnion(baseBottom, baseTier, 0.02);

    // Tapered central stem / body
    float body = sdTrapezoid(p - float2(0.0, -0.10), 0.17, 0.095, 0.34);
    d = opSmoothUnion(d, body, 0.04);

    // Upper collar rings
    float collar1 = sdBox(p - float2(0.0, 0.25), float2(0.16, 0.022)) - 0.012;
    float collar2 = sdBox(p - float2(0.0, 0.31), float2(0.13, 0.018)) - 0.010;
    d = opSmoothUnion(d, collar1, 0.015);
    d = opSmoothUnion(d, collar2, 0.015);

    // Crown (flared upper cup)
    float crown = sdTrapezoid(p - float2(0.0, 0.43), 0.11, 0.17, 0.095);
    d = opSmoothUnion(d, crown, 0.025);

    // Dome on top of crown
    float dome = sdCircle(p - float2(0.0, 0.51), 0.08);
    d = opSmoothUnion(d, dome, 0.02);

    // Finial cross at the apex
    float crossV = sdBox(p - float2(0.0, 0.67), float2(0.026, 0.085)) - 0.005;
    float crossH = sdBox(p - float2(0.0, 0.68), float2(0.075, 0.026)) - 0.005;
    float cross  = min(crossV, crossH);
    d = opSmoothUnion(d, cross, 0.015);

    return d;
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

        //float2 p = uv * 2.0 - 1.0;
        //p.x *= float(width) / float(height);
        //p.y = -p.y; // Flip Y so +Y points up

        // Subtle chessboard-style background grid
        float2 grid = floor(uv * 8.0);
        float checker = fmod(grid.x + grid.y, 2.0);
        float3 bgColor = lerp(float3(0.14, 0.16, 0.19), float3(0.20, 0.23, 0.27), checker);

        // Evaluate King SDF
        float d = sdChessKing(p);

        // Fake 2D bevel/lighting using gradient
        float eps = 0.002;
        float2 grad = normalize(float2(
            sdChessKing(p + float2(eps, 0.0)) - sdChessKing(p - float2(eps, 0.0)),
            sdChessKing(p + float2(0.0, eps)) - sdChessKing(p - float2(0.0, eps))
        ));
        float light = dot(grad, normalize(float2(-0.6, 0.8))) * 0.5 + 0.5;

        // Ivory piece shading with dark outline
        float3 pieceBase = lerp(float3(0.78, 0.72, 0.60), float3(0.98, 0.95, 0.88), light);
        float aa = 1.5 / float(height);
        float fillMask = 1.0 - smoothstep(-aa, aa, d);
        float outlineMask = 1.0 - smoothstep(-aa, aa, abs(d) - 0.006);

        float3 color = lerp(bgColor, pieceBase, fillMask);
        color = lerp(color, float3(0.08, 0.08, 0.10), outlineMask * 0.85);

        return float4(color, 1.0);
	});
}
