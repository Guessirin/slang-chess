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

// Rotation helper
float2x2 rot(float a)
{
    float s = sin(a), c = cos(a);
    return float2x2(c, -s, s, c);
}

// Smooth minimum for organic blending
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// 3D Leaf Signed Distance Function (SDF)
float sdLeaf(float3 p)
{
    // Gentle arch along the length (Y axis)
    p.z -= 0.18 * p.y * p.y;
    // Slight natural twist
    p.xz = mul(rot(p.y * 0.25), p.xz);

    // Leaf profile bounds: Y from -1.0 (stem base) to +1.0 (tip)
    float t = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
    
    // Tapered width profile: narrow at stem, wide in lower-middle, sharp at tip
    float halfWidth = sin(pow(t, 0.72) * 3.14159265) * 0.62;
    
    // Slight V-fold crease along the center midrib
    float fold = abs(p.x) * 0.18;
    float thickness = 0.025 * (1.0 - 0.6 * t);

    // Closest point on the leaf blade surface
    float2 q = float2(
        max(abs(p.x) - halfWidth, 0.0),
        max(abs(p.y) - 1.0, 0.0)
    );
    float bladeDist = length(float3(q.x, q.y, p.z - fold)) - thickness;

    // Central stem / midrib running from bottom (-1.25) to near tip (+0.85)
    float stemY = clamp(p.y, -1.25, 0.85);
    float stemRadius = lerp(0.038, 0.008, (stemY + 1.25) / 2.1);
    float stemDist = length(float3(p.x, p.y - stemY, p.z + 0.01)) - stemRadius;

    return smin(bladeDist, stemDist, 0.03);
}

// Scene SDF
float map(float3 p)
{
    // Slow turntable rotation
    p.xz = mul(rot(0.5), p.xz);
    p.yz = mul(rot(-0.35), p.yz);
    return sdLeaf(p);
}

// Numerical gradient for surface normals
float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    ));
}

// Procedural striped leaf albedo (venation + botanical bands)
float3 leafStripeColor(float3 p)
{
    // Undo scene rotation to sample in local leaf coordinates
    p.xz = mul(rot(0.5), p.xz);
    p.yz = mul(rot(-0.35), p.yz);
    p.z -= 0.18 * p.y * p.y;
    p.xz = mul(rot(p.y * 0.25), p.xz);

    // Chevron pattern following lateral leaf veins (angled upward from center)
    float veinCoord = abs(p.x) * 1.4 - p.y * 0.85;
    float stripeWave = sin(veinCoord * 24.0);
    float stripeMask = smoothstep(-0.2, 0.2, stripeWave);

    // Rich botanical greens (Calathea / zebra-plant style striping)
    float3 darkGreen  = float3(0.06, 0.24, 0.09);
    float3 lightGreen = float3(0.38, 0.68, 0.22);
    float3 col = lerp(darkGreen, lightGreen, stripeMask);

    // Highlight the central midrib
    float midrib = 1.0 - smoothstep(0.01, 0.04, abs(p.x));
    col = lerp(col, float3(0.55, 0.78, 0.30), midrib * 0.75);

    return col;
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

        // Camera setup
        float3 ro = float3(0.0, 0.0, 2.6);
        float3 rd = normalize(float3(uv, -1.6));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float d = map(ro + rd * t);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 6.0) break;
        }

        // Soft studio background gradient
        float3 bg = lerp(float3(0.90, 0.93, 0.91), float3(0.75, 0.82, 0.79), length(uv) * 0.5);
        float3 color = bg;

        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 n = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.9, 0.8));

            float3 albedo = leafStripeColor(pos);

            // Diffuse + wrap lighting (simulates light passing through a thin leaf)
            float diff = max(dot(n, lightDir), 0.0);
            float wrap = max(0.0, (dot(n, lightDir) + 0.5) / 1.5);
            float3 rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0) * float3(0.25, 0.40, 0.18);

            color = albedo * (diff * 0.65 + wrap * 0.35 + 0.15) + rim;
        }

        // Gamma correction
        color = pow(max(color, 0.0), 1.0 / 2.2);
        return float4(color, 1.0);
	});
}
