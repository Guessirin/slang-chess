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
        uint2 texSize;
        outputTexture.GetDimensions(texSize.x, texSize.y);
		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
		//float t = frame / 60.f;
        vec2 uv = p;

        float aspect = float(texSize.x) / float(texSize.y);
        uv.x = (uv.x - 0.5) * aspect + 0.5;

        // Define board bounds (centered 8x8 grid)
        if (uv.x < 0.1 || uv.x > 0.9 || uv.y < 0.1 || uv.y > 0.9)
        {
            return float4(0.12, 0.12, 0.14, 1.0); // Outer background
        }

        // Map board area [0.1, 0.9] to [0.0, 8.0]
        float2 boardUV = (uv - 0.1) / 0.8 * 8.0;
        int2 cell = int2(floor(boardUV));

        // Alternate light and dark squares
        bool isLight = ((cell.x + cell.y) % 2) == 0;

        float3 lightSquare = float3(0.92, 0.88, 0.80);
        float3 darkSquare  = float3(0.32, 0.45, 0.34);

        return float4(isLight ? lightSquare : darkSquare, 1.0);
	});
}
