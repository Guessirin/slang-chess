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


[playground::MOUSE_POSITION]
uniform float4 mouse;

static const float PI = 3.14159265;

// 2D rotation helper
float2x2 rot2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
}

// Signed Distance Function for a rounded box
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

float map(float3 p, float2 rotAngles)
{
    // Rotate around X (vertical mouse movement) and Y (horizontal mouse movement)
    p.yz = mul(rot2D(rotAngles.y), p.yz);
    p.xz = mul(rot2D(rotAngles.x), p.xz);

    return sdRoundBox(p, float3(0.65, 0.65, 0.65), 0.08);
}

float3 calcNormal(float3 p, float2 rotAngles)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy, rotAngles) - map(p - e.xyy, rotAngles),
        map(p + e.yxy, rotAngles) - map(p - e.yxy, rotAngles),
        map(p + e.yyx, rotAngles) - map(p - e.yyx, rotAngles)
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
        float2 res = float2(width, height);

		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
		//float t = frame / 60.f;
        vec2 uv = -p;

        // Convert mouse pixel position to rotation angles
        // Note: mouse.xy updates while dragging; defaults to (0,0) before first click
        float2 rotAngles = float2(0.6, 0.4); // Default initial angle
        if (mouse.x > 0.0 || mouse.y > 0.0)
        {
            float2 normMouse = (mouse.xy / res) * 2.0 - 1.0;
            rotAngles = float2(-normMouse.x * PI, normMouse.y * PI * 0.5);
        }

        // Ray setup
        float3 ro = float3(0.0, 0.0, 2.5);
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        for (int i = 0; i < 64; i++)
        {
            float d = map(ro + rd * t, rotAngles);
            if (d < 0.001 || t > 10.0) break;
            t += d;
        }

        // Shading
        float3 col = float3(0.12, 0.14, 0.18);
        if (t < 10.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p, rotAngles);
            float3 lightDir = normalize(float3(1.0, 1.5, 2.0));
            float diff = max(dot(n, lightDir), 0.15);
            col = float3(0.95, 0.55, 0.25) * diff;
        }

        return float4(col, 1.0);
	});
}
