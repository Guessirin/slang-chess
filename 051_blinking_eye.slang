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

// Signed Distance Functions (SDF) helpers
float sdCircle(float2 p, float r)
{
    return length(p) - r;
}

float sdSegment(float2 p, float2 a, float2 b)
{
    float2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h);
}

float sdBox(float2 p, float2 b)
{
    float2 d = abs(p) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Smooth union for organic blending
float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// Procedural Chess Knight Silhouette SDF
float sdChessKnight(float2 p)
{
    // Base pedestal
    float base1 = sdBox(p - float2(0.0, -0.58), float2(0.32, 0.045)) - 0.015;
    float base2 = sdBox(p - float2(0.0, -0.50), float2(0.25, 0.035)) - 0.015;
    float d = opSmoothUnion(base1, base2, 0.02);

    // Arched neck and chest
    float neck = sdSegment(p, float2(-0.04, -0.45), float2(-0.08, 0.15)) - 0.17;
    float chest = sdSegment(p, float2(0.06, -0.45), float2(0.08, -0.05)) - 0.13;
    d = opSmoothUnion(d, neck, 0.06);
    d = opSmoothUnion(d, chest, 0.06);

    // Head and muzzle (facing right)
    float head = sdCircle(p - float2(-0.02, 0.22), 0.16);
    float muzzle = sdSegment(p, float2(0.02, 0.22), float2(0.26, 0.08)) - 0.075;
    d = opSmoothUnion(d, head, 0.04);
    d = opSmoothUnion(d, muzzle, 0.05);

    // Pointed ear
    float ear = sdSegment(p, float2(-0.10, 0.32), float2(-0.14, 0.48)) - 0.035;
    d = opSmoothUnion(d, ear, 0.02);

    // Flowing mane ridge along the back
    float mane1 = sdSegment(p, float2(-0.14, 0.34), float2(-0.24, 0.05)) - 0.045;
    float mane2 = sdSegment(p, float2(-0.24, 0.05), float2(-0.20, -0.32)) - 0.04;
    d = opSmoothUnion(d, mane1, 0.03);
    d = opSmoothUnion(d, mane2, 0.03);

    return d;
}

// Blinking Eye SDF (returns sclera and pupil distances)
float2 sdBlinkingEye(float2 p, float time)
{
    // Periodic blink cycle every 3.0 seconds
    float cycle = fmod(time, 3.0);
    // Sharp close and open curve around t = 2.6s -> 2.85s
    float blink = smoothstep(2.55, 2.68, cycle) * (1.0 - smoothstep(2.72, 2.88, cycle));
    
    // Vertical scale squashes to 0.04 when closed
    float lidOpen = lerp(1.0, 0.04, blink);

    // Sclera (almond/oval shape)
    float2 eyePos = p * float2(1.0, 1.0 / lidOpen);
    float sclera = sdCircle(eyePos, 0.048);

    // Subtle look-around motion when open
    float lookX = sin(time * 1.5) * 0.012 * (1.0 - blink);
    float2 pupilPos = (p - float2(0.008 + lookX, 0.0)) * float2(1.0, 1.0 / max(lidOpen, 0.15));
    float pupil = sdCircle(pupilPos, 0.022);

    return float2(sclera, pupil);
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

        // Background gradient
        float3 bg = lerp(float3(0.11, 0.13, 0.17), float3(0.18, 0.22, 0.28), uv.y + 0.5);
        float3 col = bg;

        // Evaluate Knight body
        float dKnight = sdChessKnight(uv);
        float aa = 1.5 / float(height);

        // Subtle drop shadow
        float shadow = smoothstep(0.04, -0.02, sdChessKnight(uv - float2(0.02, -0.02)));
        col = lerp(col, float3(0.04, 0.05, 0.07), shadow * 0.45);

        // Knight fill with simple rim/gradient shading
        if (dKnight < aa)
        {
            float bodyMask = 1.0 - smoothstep(-aa, aa, dKnight);
            float rim = smoothstep(-0.03, 0.0, dKnight);
            float3 knightCol = lerp(float3(0.22, 0.25, 0.31), float3(0.45, 0.52, 0.62), rim);
            
            // Add subtle gold trim on base
            if (uv.y < -0.46)
                knightCol = lerp(knightCol, float3(0.85, 0.68, 0.30), 0.6);

            col = lerp(col, knightCol, bodyMask);
        }

        // Evaluate Blinking Eye positioned on the knight's head
        float2 eyeCenter = float2(0.03, 0.22);
        float2 dEye = sdBlinkingEye(uv - eyeCenter, time);

        // Eyelid crease / socket shadow
        float socketMask = 1.0 - smoothstep(-aa, aa, sdCircle((uv - eyeCenter) * float2(0.85, 1.3), 0.052));
        col = lerp(col, float3(0.10, 0.12, 0.15), socketMask * 0.7);

        // Sclera (white of the eye)
        float scleraMask = 1.0 - smoothstep(-aa, aa, dEye.x);
        col = lerp(col, float3(0.96, 0.97, 0.99), scleraMask);

        // Pupil (clipped inside sclera)
        float pupilMask = (1.0 - smoothstep(-aa, aa, dEye.y)) * scleraMask;
        col = lerp(col, float3(0.06, 0.08, 0.12), pupilMask);

        // Tiny specular catchlight in the eye
        float catchlight = (1.0 - smoothstep(-aa, aa, sdCircle(uv - (eyeCenter + float2(0.015, 0.012)), 0.007))) * scleraMask;
        col = lerp(col, float3(1.0, 1.0, 1.0), catchlight);

        return float4(col, 1.0);
	});
}
