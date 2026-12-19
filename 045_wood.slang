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

// 3D Value Noise for organic wood grain distortion
float hash(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3D(float3 x)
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

// 3D Signed Distance Function: Rounded Box
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

// Rotate around Y axis
float3 rotateY(float3 p, float a)
{
    float s = sin(a);
    float c = cos(a);
    return float3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

// Scene SDF
float map(float3 p)
{
    p = rotateY(p, 0.55);
    return sdRoundBox(p, float3(0.85, 0.55, 0.85), 0.05);
}

// SDF Surface Normal
float3 calcNormal(float3 p)
{
    const float h = 0.001;
    const float2 k = float2(1.0, -1.0);
    return normalize(
        k.xyy * map(p + k.xyy * h) +
        k.yyx * map(p + k.yyx * h) +
        k.yxy * map(p + k.yxy * h) +
        k.xxx * map(p + k.xxx * h));
}

// Procedural 3D Wood Line Pattern
float3 woodColor(float3 p)
{
    // Align coordinates with the object's rotation
    float3 lp = rotateY(p, 0.55);

    // Stretch along the X axis to create longitudinal wood planks/lines
    float3 grainCoord = lp * float3(1.2, 6.0, 6.0);

    // Distort coordinates with 3D noise for natural wave/knots
    float n = noise3D(grainCoord * 1.5) * 2.5 + noise3D(grainCoord * 4.0) * 0.5;

    // Cylindrical distance from the log center creates growth rings & surface lines
    float radial = length(lp.yz + float2(0.15, -0.1)) * 14.0 + n;

    // Sharp sine/fract wave for distinct wood grain lines
    float ring = sin(radial * 3.14159) * 0.5 + 0.5;
    ring = smoothstep(0.15, 0.85, ring);

    // Fine fibrous streaks along the grain
    float fibers = noise3D(lp * float3(2.0, 45.0, 45.0));

    float3 lightWood = float3(0.76, 0.54, 0.32);
    float3 darkWood  = float3(0.36, 0.20, 0.09);

    float3 col = lerp(darkWood, lightWood, ring);
    col = lerp(col, darkWood * 0.8, fibers * 0.22);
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
        float3 ro = float3(0.0, 1.1, 2.6);
        float3 target = float3(0.0, 0.0, 0.0);
        float3 fwd = normalize(target - ro);
        float3 right = normalize(cross(fwd, float3(0.0, 1.0, 0.0)));
        float3 up = cross(right, fwd);
        float3 rd = normalize(fwd * 1.6 + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 80; i++)
        {
            float d = map(ro + rd * t);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }

        float3 color = float3(0.12, 0.13, 0.15); // Background

        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 nor = calcNormal(pos);

            // Lighting
            float3 lightDir = normalize(float3(1.5, 2.5, 2.0));
            float diff = max(dot(nor, lightDir), 0.0);
            float amb = 0.25;

            // Subtle wood sheen (specular)
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(nor, halfVec), 0.0), 24.0) * 0.18;

            float3 albedo = woodColor(pos);
            color = albedo * (diff + amb) + spec;
        }

        // Gamma correction
        color = pow(max(color, 0.0), 1.0 / 2.2);
        return float4(color, 1.0);
	});
}
