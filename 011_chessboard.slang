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

        // Fit the square board in the center of the viewport
        float aspect = float(width) / float(height);
        float2 boardUV = uv;
        if (aspect > 1.0)
            boardUV.x = (uv.x - 0.5) * aspect + 0.5;
        else
            boardUV.y = (uv.y - 0.5) / aspect + 0.5;

        // Draw a dark background outside the 8x8 board area
        if (boardUV.x < 0.0 || boardUV.x > 1.0 || boardUV.y < 0.0 || boardUV.y > 1.0)
        {
            return float4(0.12, 0.12, 0.14, 1.0);
        }

        // Divide the board into an 8x8 grid
        int2 square = int2(floor(boardUV * 8.0));

        // Alternate light and dark squares (a1 is dark when sum is even)
        bool isLightSquare = ((square.x + square.y) % 2) != 0;

        float3 lightColor = float3(0.93, 0.85, 0.71); // Cream
        float3 darkColor  = float3(0.46, 0.58, 0.34); // Classic tournament green

        return float4(isLightSquare ? lightColor : darkColor, 1.0);
	});
}
