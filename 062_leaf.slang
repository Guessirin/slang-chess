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

// Signed distance to an equilateral triangle
float sdEquilateralTriangle(float2 p, float r)
{
    const float k = sqrt(3.0);
    p.x = abs(p.x) - r;
    p.y = p.y + r / k;
    if (p.x + k * p.y > 0.0)
        p = float2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
    p.x -= clamp(p.x, -2.0 * r, 0.0);
    return -length(p) * sign(p.y);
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
		float tau = float.getPi() * 2.0;
		float a = atan2(p.x,p.y);
		float r = length(p)*0.75;
		vec2 uv = vec2(a / tau, r);
		float t = frame / 60.f;

        // Evaluate triangle distance
        float d = sdEquilateralTriangle(uv, 0.55);

        // Anti-aliased edge mask
        float aa = 2.0 / float(height);
        float mask = 1.0 - smoothstep(-aa, aa, d);

        // RGB gradient across the triangle
        float3 triColor = float3(uv.x, 1.0 - uv.y, 1.0 - uv.x);
        float3 bgColor = float3(0.08, 0.09, 0.12);

        float3 finalColor = lerp(bgColor, triColor, mask);
        return float4(finalColor, 1.0);
	});
}
