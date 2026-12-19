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

// 2D rotation helper
float2x2 rot2D(float a)
{
    float s = sin(a);
    float c = cos(a);
    return float2x2(c, -s, s, c);
}

// Smooth minimum for organic wood-carving transitions
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// 3D noise helpers for procedural wood grain
float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3D(float3 x)
{
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0, 0, 0)), hash(i + float3(1, 0, 0)), f.x),
             lerp(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x),
             lerp(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y),
        f.z);
}

// Rounded box SDF (the wooden plaque)
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

// Flower carving heightfield on the XY plane
float flowerRelief(float2 uv)
{
    float r = length(uv);
    float a = atan2(uv.y, uv.x);

    // 6-petal outer bloom + 6-petal inner bloom
    float petalsOuter = cos(a * 6.0) * 0.12 + 0.58;
    float petalsInner = cos(a * 6.0 + 3.14159) * 0.07 + 0.32;

    float outerShape = smoothstep(petalsOuter + 0.06, petalsOuter - 0.04, r);
    float innerShape = smoothstep(petalsInner + 0.04, petalsInner - 0.03, r);
    float centerButton = smoothstep(0.14, 0.08, r);

    // Subtle gouge/chisel ridges along each petal
    float petalVein = abs(sin(a * 6.0)) * 0.015 * outerShape;

    // Circular recessed border carved around the flower
    float ringGroove = smoothstep(0.06, 0.0, abs(r - 0.82));

    // Combine: recessed background + raised relief petals
    float relief = 0.0;
    relief -= smoothstep(0.88, 0.78, r) * 0.055; // Carve pocket into the wood
    relief += outerShape * 0.045 - petalVein;    // Raised outer petals
    relief += innerShape * 0.030;                // Raised inner petals
    relief += centerButton * 0.025;              // Flower center
    relief -= ringGroove * 0.025;                // Decorative outer groove

    return relief;
}

// Combined scene Signed Distance Function
float mapScene(float3 p)
{
    // Base wooden block
    float block = sdRoundBox(p, float3(1.05, 1.05, 0.18), 0.04);

    // Apply flower carving on the front (+Z) face
    if (p.z > 0.0)
    {
        float carve = flowerRelief(p.xy);
        block -= carve;
    }

    return block;
}

// Surface normal via central differences
float3 calcNormal(float3 p)
{
    float2 e = float2(0.0015, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy) - mapScene(p - e.xyy),
        mapScene(p + e.yxy) - mapScene(p - e.yxy),
        mapScene(p + e.yyx) - mapScene(p - e.yyx)
    ));
}

// Procedural walnut/oak wood grain shader
float3 evalWoodColor(float3 p)
{
    // Warp coordinates to create organic growth rings
    float3 q = p * float3(2.5, 10.0, 2.5);
    float turb = noise3D(p * 3.5) * 2.2 + noise3D(p * 9.0) * 0.6;
    float rings = sin((length(q.xz + float2(0.3, 0.2)) * 14.0) + turb * 4.5);
    rings = smoothstep(-0.7, 0.8, rings);

    // Fine wood fiber streaks along the X axis
    float fibers = noise3D(float3(p.x * 45.0, p.y * 6.0, p.z * 6.0));

    float3 lightWood = float3(0.68, 0.44, 0.23);
    float3 darkWood  = float3(0.30, 0.16, 0.07);

    float3 col = lerp(darkWood, lightWood, rings);
    col = lerp(col, darkWood * 0.85, fibers * 0.25);

    // Darken deeper carved areas slightly for natural ambient occlusion
    float depthShade = clamp((p.z - 0.11) * 14.0, 0.0, 1.0);
    col *= lerp(0.62, 1.0, depthShade);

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

        // Camera setup with slight angled view to show 3D carving depth
        float3 ro = float3(0.35, -0.25, 2.35);
        float3 target = float3(0.0, 0.0, 0.05);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float d = mapScene(p);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d * 0.75; // Conservative step size for sharp relief edges
            if (t > 6.0) break;
        }

        // Soft studio background gradient
        float3 bg = lerp(float3(0.14, 0.13, 0.12), float3(0.06, 0.06, 0.06), length(uv));
        if (!hit)
        {
            return float4(pow(bg, 1.0 / 2.2), 1.0);
        }

        float3 pos = ro + rd * t;
        float3 nor = calcNormal(pos);

        // Lighting
        float3 lightDir = normalize(float3(-0.6, 0.8, 0.9));
        float diff = max(dot(nor, lightDir), 0.0);
        float3 halfVec = normalize(lightDir - rd);
        float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);
        float rim = pow(1.0 - max(dot(nor, -rd), 0.0), 3.0);

        float3 albedo = evalWoodColor(pos);
        float3 color = albedo * (0.22 + diff * 0.85) + float3(0.95, 0.85, 0.72) * spec * 0.22 + albedo * rim * 0.15;

        // Gamma correction
        color = pow(saturate(color), 1.0 / 2.2);
        return float4(color, 1.0);
	});
}
