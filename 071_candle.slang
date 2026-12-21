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

float sdCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdCapsule(float3 p, float3 a, float3 b, float r)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdSphere(float3 p, float s)
{
    return length(p) - s;
}

// Smooth minimum for melted wax & flame blending
float opSmoothUnion(float d1, float d2, float k)
{
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// Smooth subtraction for the melted wax pool at the top
float opSmoothSubtraction(float d1, float d2, float k)
{
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- Scene Definition ---

// Returns float2(signed_distance, material_id)
// Materials: 1.0 = Floor, 2.0 = Wax, 3.0 = Wick
float2 mapScene(float3 p)
{
    // 1. Floor plane
    float dFloor = p.y + 1.0;
    float2 res = float2(dFloor, 1.0);

    // 2. Candle Wax Body
    // Base cylinder with slight organic waviness
    float wobble = sin(p.y * 6.0 + p.x * 4.0) * 0.015 + cos(p.z * 5.0) * 0.01;
    float dWax = sdCylinder(p - float3(0.0, -0.1, 0.0), 0.9, 0.45 + wobble) - 0.03;
    
    // Carve out a melted wax dish at the top
    float dDish = sdSphere(p - float3(0.0, 0.92, 0.0), 0.36);
    dWax = opSmoothSubtraction(dDish, dWax, 0.08);

    // Add a couple of wax drips down the side
    float dDrip1 = sdCapsule(p, float3(0.45, 0.72, 0.1), float3(0.47, 0.25, 0.12), 0.035);
    float dDrip2 = sdCapsule(p, float3(-0.32, 0.75, 0.33), float3(-0.34, 0.45, 0.35), 0.025);
    dWax = opSmoothUnion(dWax, dDrip1, 0.05);
    dWax = opSmoothUnion(dWax, dDrip2, 0.04);

    if (dWax < res.x)
        res = float2(dWax, 2.0);

    // 3. Candle Wick (slightly curved)
    float3 wickBase = float3(0.0, 0.55, 0.0);
    float3 wickTip = float3(0.03, 0.76, 0.01);
    float dWick = sdCapsule(p, wickBase, wickTip, 0.018);

    if (dWick < res.x)
        res = float2(dWick, 3.0);

    return res;
}

// --- Volumetric-style Flame Evaluation ---

float evaluateFlame(float3 p, float time)
{
    // Center flame above the wick tip
    float3 fp = p - float3(0.03, 0.96, 0.01);
    
    // Flicker motion increasing toward the tip
    float heightFactor = clamp((fp.y + 0.15) * 2.5, 0.0, 1.5);
    fp.x += sin(time * 9.0 + fp.y * 12.0) * 0.025 * heightFactor;
    fp.z += cos(time * 7.5 + fp.y * 10.0) * 0.02 * heightFactor;

    // Teardrop deformation: pinch X and Z as Y increases
    float taper = clamp(1.0 - fp.y * 2.2, 0.15, 1.3);
    fp.xz /= taper;
    fp.y *= 0.55; // Stretch vertically

    return length(fp) - 0.12;
}

// --- Normals & Lighting ---

float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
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

        // Camera setup (slowly orbiting)
        float camAngle = time * 0.35;
        float3 ro = float3(sin(camAngle) * 2.8, 1.1, cos(camAngle) * 2.8);
        float3 ta = float3(0.0, 0.25, 0.0);

        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.6 * cw);

        // Animated flame light position & flickering intensity
        float flicker = 0.92 + 0.08 * sin(time * 17.0) * cos(time * 23.0);
        float3 lightPos = float3(0.03 + sin(time * 9.0) * 0.015, 0.98, 0.01);
        float3 lightColor = float3(1.0, 0.62, 0.22) * flicker;

        // Raymarching loop
        float t = 0.0;
        float mat = 0.0;
        float3 flameGlow = float3(0.0);

        for (int i = 0; i < 90; i++)
        {
            float3 p = ro + rd * t;
            float2 hit = mapScene(p);

            // Accumulate additive glow when ray passes near the flame
            float dFlame = evaluateFlame(p, time);
            if (dFlame < 0.35)
            {
                float core = smoothstep(0.06, -0.04, dFlame);
                float halo = exp(-max(dFlame, 0.0) * 14.0);
                float3 flameCol = lerp(float3(1.0, 0.35, 0.05), float3(1.0, 0.95, 0.7), core);
                flameGlow += flameCol * (halo * 0.045 + core * 0.18) * flicker;
            }

            if (hit.x < 0.001)
            {
                mat = hit.y;
                break;
            }

            // Step conservatively near the flame so we don't skip its glow
            float stepSize = min(hit.x, max(dFlame * 0.5, 0.02));
            t += stepSize;
            if (t > 12.0) break;
        }

        // Dark ambient background
        float3 col = float3(0.015, 0.018, 0.025);

        if (mat > 0.0)
        {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lDir = normalize(lightPos - p);
            float distToLight = length(lightPos - p);
            float atten = 1.0 / (1.0 + distToLight * distToLight * 1.4);

            float diff = max(dot(n, lDir), 0.0);
            float3 baseColor = float3(0.1);

            if (mat == 1.0) // Floor
            {
                baseColor = float3(0.14, 0.12, 0.11);
                col = baseColor * lightColor * diff * atten * 1.5;
            }
            else if (mat == 2.0) // Wax
            {
                baseColor = float3(0.95, 0.88, 0.76);
                
                // Fake subsurface scattering (wax glows warmly near the flame)
                float sss = exp(-distToLight * 3.2) * smoothstep(-0.2, 0.85, p.y);
                float3 sssColor = float3(1.0, 0.45, 0.1) * sss * 1.3 * flicker;
                
                col = baseColor * lightColor * (diff * 0.7 + 0.25) * atten + sssColor;
            }
            else if (mat == 3.0) // Wick
            {
                baseColor = float3(0.05, 0.04, 0.04);
                // Red-hot ember tip at the top of the wick
                float ember = smoothstep(0.68, 0.76, p.y);
                col = baseColor * diff + float3(1.0, 0.25, 0.02) * ember * 2.0;
            }
        }

        // Add accumulated flame emission
        col += flameGlow;

        // Simple ACES-like tone mapping & gamma correction
        col = col / (col + 1.0);
        col = pow(max(col, 0.0), float3(1.0 / 2.2));

        return float4(col, 1.0);
	});
}
