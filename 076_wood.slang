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

// 2D/3D Hash and Value Noise for wood grain
float hash(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float3 x)
{
    float3 i = floor(x);
    float3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0, 0, 0)), hash(i + float3(1, 0, 0)), f.x),
             lerp(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x),
             lerp(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y),
        f.z);
}

// 3D Hexagonal Prism Signed Distance Function (Inigo Quilez)
float sdHexPrism(float3 p, float2 h)
{
    const float3 k = float3(-0.8660254, 0.5, 0.57735);
    p = abs(p);
    p.xy -= 2.0 * min(dot(k.xy, p.xy), 0.0) * k.xy;
    float2 d = float2(
        length(p.xy - float2(clamp(p.x, -k.z * h.x, k.z * h.x), h.x)) * sign(p.y - h.x),
        p.z - h.y
    );
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// Rotation helper
float2 rot(float2 p, float a)
{
    float s = sin(a);
    float c = cos(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Scene SDF
float map(float3 p)
{
    // Rotate the hexagon slightly to show both the face and extruded depth
    p.xz = rot(p.xz, 0.55);
    p.yz = rot(p.yz, 0.45);
    
    // h.x = radius, h.y = thickness/depth; subtract 0.03 for slightly beveled edges
    return sdHexPrism(p, float2(0.75, 0.25)) - 0.03;
}

// Calculate surface normal
float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    ));
}

// Procedural Wood Material
float3 getWoodColor(float3 p)
{
    // Align coordinates with the rotated hexagon so the grain stays locked to the object
    p.xz = rot(p.xz, 0.55);
    p.yz = rot(p.yz, 0.45);

    // Stretch along the Y axis to create elongated wood fibers
    float3 pos = p * float3(3.0, 0.8, 3.0);
    float n = noise(pos * 2.5);
    
    // Create concentric growth rings distorted by noise
    float ringDist = length(pos.xz + float2(0.4, -0.3)) * 10.0 + n * 4.5;
    float rings = fract(ringDist);
    
    // Sharpen ring transitions
    float grain = smoothstep(0.15, 0.85, rings);
    
    // Fine fiber detail
    float fibers = noise(p * float3(40.0, 4.0, 40.0)) * 0.15;

    float3 lightWood = float3(0.76, 0.52, 0.30);
    float3 darkWood  = float3(0.36, 0.19, 0.09);
    
    return lerp(darkWood, lightWood, grain) - fibers;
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
        float3 rd = normalize(float3(uv, -1.5));

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 80; i++)
        {
            float3 p = ro + rd * t;
            float d = map(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        // Background color
        float3 col = float3(0.12, 0.13, 0.15) * (1.0 - 0.3 * length(uv));

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(1.5, 2.0, 2.5));
            float3 viewDir = -rd;
            float3 halfDir = normalize(lightDir + viewDir);

            // Lighting terms
            float diff = max(dot(n, lightDir), 0.0);
            float spec = pow(max(dot(n, halfDir), 0.0), 24.0) * 0.25; // Subtle wood sheen
            float amb = 0.25;

            float3 albedo = getWoodColor(p);
            col = albedo * (diff + amb) + float3(1.0, 0.95, 0.9) * spec;
        }

        // Gamma correction
        col = pow(max(col, 0.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
