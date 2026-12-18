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

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// --- Knight + Mane Hair SDF ---

struct Hit
{
    float dist;
    int matID; // 1 = Piece Body, 2 = Mane Hair
};

Hit mapKnight(float3 p)
{
    // 1. Base & Pedestal
    float base = sdRoundCone(p - float3(0.0, -1.1, 0.0), 0.65, 0.52, 0.22);
    float collar = sdRoundCone(p - float3(0.0, -0.88, 0.0), 0.50, 0.42, 0.12);
    float dBody = smin(base, collar, 0.04);

    // 2. Arched Neck & Chest
    float neck = sdCapsule(p, float3(0.0, -0.78, -0.05), float3(0.0, 0.35, -0.18), 0.34);
    // Taper neck slightly as it goes up
    neck += (p.y + 0.78) * 0.08;
    dBody = smin(dBody, neck, 0.12);

    // 3. Head & Snout
    float head = sdCapsule(p, float3(0.0, 0.35, -0.15), float3(0.0, 0.15, 0.48), 0.23);
    head += max(0.0, p.z) * 0.12; // Taper snout
    dBody = smin(dBody, head, 0.08);

    // 4. Ears (Symmetric along X)
    float3 pSym = float3(abs(p.x), p.y, p.z);
    float ear = sdCapsule(pSym, float3(0.11, 0.48, -0.15), float3(0.15, 0.76, -0.22), 0.055);
    ear += (p.y - 0.48) * 0.12;
    dBody = smin(dBody, ear, 0.04);

    // 5. Sculpted Mane Hair (Layered flowing locks along the back of the neck)
    float dMane = 1e5;
    const int NUM_LOCKS = 8;
    for (int i = 0; i < NUM_LOCKS; i++)
    {
        float t = float(i) / float(NUM_LOCKS - 1); // 0.0 (top) -> 1.0 (bottom)
        
        // Spine anchor curve down the back of the neck
        float yTop = lerp(0.55, -0.55, t);
        float zTop = lerp(-0.26, -0.34, sin(t * 3.14159));
        
        // Flowing tip curve flaring slightly outward and downward
        float3 a = float3(0.0, yTop, zTop);
        float3 b = float3(0.0, yTop - 0.24, zTop - 0.16 - 0.05 * sin(t * 6.0));
        
        // Add subtle horizontal wave for individual hair strands
        float3 pHair = p;
        pHair.x += sin(p.y * 18.0 + float(i) * 1.5) * 0.015;
        
        // Taper thickness along each lock
        float lockDist = sdCapsule(pHair, a, b, 0.085);
        lockDist += clamp((a.y - p.y) * 0.25, 0.0, 0.06);
        
        // Finer hair-strand ridges carved into the mane
        float ridges = sin(p.x * 45.0) * sin(p.y * 25.0 + t * 4.0) * 0.008;
        lockDist += ridges;

        dMane = smin(dMane, lockDist, 0.045);
    }

    // Blend mane into the neck slightly, keeping a distinct material boundary
    float dTotal = smin(dBody, dMane, 0.03);
    int mat = (dMane < dBody + 0.005) ? 2 : 1;

    Hit res;
    res.dist = dTotal;
    res.matID = mat;
    return res;
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapKnight(p + e.xyy).dist - mapKnight(p - e.xyy).dist,
        mapKnight(p + e.yxy).dist - mapKnight(p - e.yxy).dist,
        mapKnight(p + e.yyx).dist - mapKnight(p - e.yyx).dist
    ));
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

        // Orbiting Camera
        float angle = time * 0.7 + 0.6;
        float3 ro = float3(sin(angle) * 2.6, 0.1, cos(angle) * 2.6);
        float3 ta = float3(0.0, -0.15, 0.0);

        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.5 * cw);

        // Raymarching
        float t = 0.0;
        int matID = 0;
        for (int i = 0; i < 100; i++)
        {
            float3 p = ro + rd * t;
            Hit h = mapKnight(p);
            if (h.dist < 0.001)
            {
                matID = h.matID;
                break;
            }
            t += h.dist;
            if (t > 10.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.16, 0.18, 0.24), uv.y + 0.5);

        if (matID > 0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(0.7, 0.9, 0.5));
            float3 viewDir = -rd;

            // Material colors: Ivory body vs. warm wood/gold-tinted sculpted mane
            float3 baseColor = (matID == 1)
                ? float3(0.88, 0.85, 0.78)  // Polished ivory
                : float3(0.72, 0.56, 0.36); // Contrasting carved mane

            float diff = max(dot(n, lightDir), 0.0);
            float backLight = max(dot(n, normalize(float3(-0.6, 0.3, -0.7))), 0.0) * 0.25;
            float3 halfVec = normalize(lightDir + viewDir);
            float spec = pow(max(dot(n, halfVec), 0.0), (matID == 1) ? 48.0 : 24.0);

            col = baseColor * (0.2 + diff * 0.8 + backLight) + float3(1.0, 0.96, 0.9) * spec * 0.35;
        }

        return float4(pow(col, 1.0 / 2.2), 1.0);
	});
}
