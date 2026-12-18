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

// Helper: 2D Trapezoid Signed Distance Function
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

// Combined SDF for a Chess Rook
float sdRook(float2 p)
{
    // 1. Base plinth (bottom wide tier + upper step)
    float dBase1 = sdBox(p - float2(0.0, -0.44), float2(0.28, 0.045));
    float dBase2 = sdBox(p - float2(0.0, -0.37), float2(0.22, 0.035));
    float d = min(dBase1, dBase2);

    // 2. Tapered tower body
    float dBody = sdTrapezoid(p - float2(0.0, -0.04), 0.17, 0.125, 0.30);
    d = min(d, dBody);

    // 3. Collar ring below the crown
    float dCollar = sdBox(p - float2(0.0, 0.28), float2(0.18, 0.025));
    d = min(d, dCollar);

    // 4. Crown / Parapet block
    float dCrown = sdBox(p - float2(0.0, 0.38), float2(0.21, 0.08));

    // 5. Cut out two notches (crenellations) from the top of the crown
    float2 notchPos = float2(abs(p.x) - 0.075, p.y - 0.43);
    float dNotches = sdBox(notchPos, float2(0.032, 0.045));
    dCrown = max(dCrown, -dNotches);

    return min(d, dCrown);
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

        // Subtle chessboard tile background
        float2 grid = floor((uv + 0.5) * 4.0);
        float checker = fmod(grid.x + grid.y, 2.0);
        float3 bgColor = lerp(float3(0.82, 0.80, 0.75), float3(0.46, 0.58, 0.42), checker);

        // Evaluate Rook SDF
        float dist = sdRook(uv * 1.3);

        // Soft drop shadow
        float shadowDist = sdRook((uv - float2(0.03, -0.03)) * 1.3);
        float shadow = 1.0 - smoothstep(0.0, 0.05, shadowDist) * 0.35;
        float3 color = bgColor * shadow;

        // Piece fill and dark outline
        float3 pieceColor = float3(0.96, 0.94, 0.90); // Ivory white
        float3 outlineColor = float3(0.12, 0.12, 0.14);

        float fillMask = 1.0 - smoothstep(-0.004, 0.004, dist);
        float borderMask = 1.0 - smoothstep(0.008, 0.014, abs(dist));

        color = lerp(color, pieceColor, fillMask);
        color = lerp(color, outlineColor, borderMask);

        return float4(color, 1.0);
	});
}
