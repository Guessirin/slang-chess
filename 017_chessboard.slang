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
		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
		//float t = frame / 60.f;

        vec2 uv = p;
        float aspect = float(screenSize.x) / float(screenSize.y);
        
        // Adjust X for aspect ratio and scale to an 8x8 grid with a margin
        float2 centered = (uv - 0.5) * float2(aspect, 1.0);
        float2 boardUV = (centered / 0.8 + 0.5) * 8.0;

        // Draw dark gray border outside the 8x8 board area
        if (boardUV.x < 0.0 || boardUV.x >= 8.0 || boardUV.y < 0.0 || boardUV.y >= 8.0)
        {
            return float4(0.15, 0.15, 0.18, 1.0);
        }

        // Determine square parity (even = light square, odd = dark square)
        int2 cell = int2(floor(boardUV));
        bool isLightSquare = ((cell.x + cell.y) % 2) == 0;

        // Classic cream and wood-green/brown square colors
        float3 lightColor = float3(0.93, 0.93, 0.82);
        float3 darkColor  = float3(0.46, 0.59, 0.34);

        float3 color = isLightSquare ? lightColor : darkColor;
        return float4(color, 1.0);
	});
}
