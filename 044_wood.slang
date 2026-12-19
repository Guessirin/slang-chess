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

// Simple 2D hash for pseudo-random noise
float hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

// Smooth 2D value noise
float valueNoise(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);

    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));

    return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
}

// 2D rotation matrix for distorting the grain domain
float2x2 rotate2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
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

        // Scale coordinates to control plank/grain density
        float2 pos = uv * float2(12.0, 3.0);

        // Twist the coordinate space slightly with noise to warp the lines
        float n = valueNoise(pos);
        pos = mul(rotate2D(n * 0.45), pos);

        // Generate sharp, repeating wood grain lines using fractional sawtooth waves
        float grain = frac(pos.x * 3.5 + n * 2.0);
        // Smooth the transition so lines look organic rather than harsh steps
        float linePattern = smoothstep(0.15, 0.5, grain) - smoothstep(0.5, 0.85, grain);

        // Add fine micro-streaks along the Y axis
        float fineStreaks = valueNoise(float2(uv.x * 120.0, uv.y * 8.0)) * 0.15;

        // Blend light and dark wood tones
        float3 lightWood = float3(0.76, 0.54, 0.32);
        float3 darkWood  = float3(0.38, 0.21, 0.10);
        float3 color = lerp(darkWood, lightWood, linePattern) - fineStreaks;

        return float4(saturate(color), 1.0);
	});
}
