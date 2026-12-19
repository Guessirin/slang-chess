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

// Smooth minimum and maximum for organic carving transitions
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k)
{
    return -smin(-a, -b, k);
}

// 2D rotation helper
float2 rot2D(float2 p, float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// SDF for a single carved petal in 3D space
float sdPetal(float3 p, float length, float width, float depth)
{
    // Taper petal width along its length
    float t = clamp(p.y / length, 0.0, 1.0);
    float profile = sin(t * 3.14159265);
    float w = width * pow(profile, 0.75);

    // Subtle central vein ridge inside the carved petal
    float vein = exp(-abs(p.x) * 18.0) * 0.012 * profile;

    float2 d2 = float2(abs(p.x) - w, abs(p.y - length * 0.5) - length * 0.5); 
    //float dist2D = length(max(d2, 0.0)) + min(max(d2.x, d2.y), 0.0); 
    float dist2D =  0.11 + min(max(d2.x, d2.y), 0.0);

    // Bowl-shaped carving depth
    float bowl = depth * (1.0 - smoothstep(0.0, w + 0.02, abs(p.x))) * profile - vein;
    return max(dist2D, p.z + bowl);
}

// Full carved flower relief SDF (Z = 0 is the flat surface)
float map(float3 p)
{
    // Base slab surface at z = 0 (solid is z <= 0)
    float slab = p.z;

    // Rotate slowly over time or keep steady
    float2 uv = rot2D(p.xy, 0.25);

    // 1. Outer recessed circular medallion dish
    float r = length(uv);
    float dishDepth = 0.055 * (1.0 - smoothstep(0.55, 0.78, r));
    float surface = slab + dishDepth;

    // 2. Outer layer of 8 large carved petals
    float petalsOuter = 1e5;
    const int NUM_OUTER = 8;
    for (int i = 0; i < NUM_OUTER; i++)
    {
        float a = float(i) * (6.2831853 / float(NUM_OUTER));
        float2 rp = rot2D(uv, a);
        float d = sdPetal(float3(rp, p.z + 0.03), 0.62, 0.14, 0.065);
        petalsOuter = smin(petalsOuter, d, 0.02);
    }

    // 3. Inner layer of 8 offset smaller petals
    float petalsInner = 1e5;
    for (int i = 0; i < NUM_OUTER; i++)
    {
        float a = (float(i) + 0.5) * (6.2831853 / float(NUM_OUTER));
        float2 rp = rot2D(uv, a);
        float d = sdPetal(float3(rp, p.z + 0.045), 0.38, 0.10, 0.055);
        petalsInner = smin(petalsInner, d, 0.015);
    }

    // Carve both petal layers out of the slab using smooth subtraction (smax with -d)
    float allPetals = smin(petalsOuter, petalsInner, 0.015);
    surface = smax(surface, -allPetals, 0.015);

    // 4. Raised flower center (pistil) with seed dimples
    float centerDome = length(float3(uv, p.z + 0.035)) - 0.13;
    surface = smin(surface, centerDome, 0.02);

    // Carve a decorative ring groove around the whole flower
    float ringDist = abs(r - 0.82) - 0.018;
    float ringCarve = max(ringDist, p.z + 0.035);
    surface = smax(surface, -ringCarve, 0.01);

    return surface;
}

// Central-difference surface normal
float3 calcNormal(float3 p)
{
    const float e = 0.001;
    return normalize(float3(
        map(p + float3(e, 0, 0)) - map(p - float3(e, 0, 0)),
        map(p + float3(0, e, 0)) - map(p - float3(0, e, 0)),
        map(p + float3(0, 0, e)) - map(p - float3(0, 0, e))
    ));
}

// Simple ambient occlusion along the normal to accentuate carved crevices
float calcAO(float3 pos, float3 nor)
{
    float occ = 0.0;
    float sca = 1.0;
    for (int i = 0; i < 5; i++)
    {
        float h = 0.01 + 0.03 * float(i);
        float d = map(pos + h * nor);
        occ += (h - d) * sca;
        sca *= 0.75;
    }
    return clamp(1.0 - 3.5 * occ, 0.15, 1.0);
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

        // Camera setup looking at the carved relief slab
        float3 ro = float3(0.0, -0.35, 1.55);
        float3 target = float3(0.0, 0.0, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(forward, float3(0.0, 1.0, 0.0)));
        float3 up = cross(right, forward);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarch loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 p = ro + rd * t;
            float d = map(p);
            if (d < 0.0008)
            {
                hit = true;
                break;
            }
            t += d * 0.85;
            if (t > 4.0)
                break;
        }

        float3 col = float3(0.08, 0.08, 0.09);

        if (hit)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float ao = calcAO(p, n);

            // Warm raking directional light to highlight carved depth
            float3 lightDir = normalize(float3(0.65, 0.55, 0.75));
            float diff = max(dot(n, lightDir), 0.0);

            // Specular highlight
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);

            // Procedural carved limestone / wood-grain tint based on depth
            float grain = sin(p.x * 45.0 + sin(p.y * 12.0) * 2.0) * 0.03;
            float depthShade = smoothstep(-0.08, 0.01, p.z);
            float3 baseColor = lerp(float3(0.42, 0.31, 0.22), float3(0.76, 0.65, 0.52), depthShade) + grain;

            col = baseColor * (0.22 * ao + 0.85 * diff * ao) + float3(0.25, 0.22, 0.18) * spec * ao;
        }

        // Gamma correction
        col = pow(max(col, 0.0), float3(1.0 / 2.2));
        return float4(col, 1.0);
	});
}
