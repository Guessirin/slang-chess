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

struct HitInfo
{
    float dist;
    int matId; // 0 = background, 1 = glass shell, 2 = inner core, 3 = floor
};

// Smooth minimum for organic SDF blending
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// 3D Rotation helper
float2 rot2D(float2 p, float a)
{
    float s = sin(a), c = cos(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Signed Distance Functions
float sdSphere(float3 p, float r)
{
    return length(p) - r;
}

float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float sdOctahedron(float3 p, float s)
{
    p = abs(p);
    return (p.x + p.y + p.z - s) * 0.57735027;
}

// Scene SDF: Outer glass orb + inner glowing geometric core + floor
HitInfo mapScene(float3 p)
{
    HitInfo res;
    res.dist = 1e10;
    res.matId = 0;

    // 1. Floor plane at y = -1.35
    float floorDist = p.y + 1.35;
    if (floorDist < res.dist)
    {
        res.dist = floorDist;
        res.matId = 3;
    }

    // 2. Outer Glass Shell (smoothly morphed sphere + subtle wave)
    float3 glassPos = p - float3(0.0, 0.1, 0.0);
    float outerSphere = sdSphere(glassPos, 1.15);
    float bulge = sdSphere(glassPos - float3(sin(time * 1.3) * 0.35, cos(time * 1.1) * 0.25, 0.0), 0.45);
    float glassDist = smin(outerSphere, bulge, 0.25);

    if (glassDist < res.dist)
    {
        res.dist = glassDist;
        res.matId = 1;
    }

    // 3. Inner Solid Core suspended inside the glass
    float3 corePos = glassPos;
    corePos.xz = rot2D(corePos.xz, time * 0.9);
    corePos.xy = rot2D(corePos.xy, time * 0.6);
    float coreDist = min(
        sdOctahedron(corePos, 0.45),
        sdTorus(corePos, float2(0.42, 0.08))
    );

    if (coreDist < res.dist)
    {
        res.dist = coreDist;
        res.matId = 2;
    }

    return res;
}

// Tetrahedral SDF normal calculation
float3 calcNormal(float3 p)
{
    const float2 e = float2(1.0, -1.0) * 0.001;
    return normalize(
        e.xyy * mapScene(p + e.xyy).dist +
        e.yyx * mapScene(p + e.yyx).dist +
        e.yxy * mapScene(p + e.yxy).dist +
        e.xxx * mapScene(p + e.xxx).dist
    );
}

// Procedural studio environment & checkerboard floor color
float3 shadeBackgroundAndOpaque(float3 ro, float3 rd, float t, int matId, float3 p, float3 n)
{
    float3 lightDir = normalize(float3(0.6, 0.85, -0.5));

    if (matId == 2) // Inner glowing emerald/gold core
    {
        float diff = max(dot(n, lightDir), 0.15);
        float rim = pow(1.0 - max(dot(n, -rd), 0.0), 2.5);
        return float3(1.0, 0.45, 0.12) * diff * 1.4 + float3(1.0, 0.85, 0.4) * rim;
    }
    else if (matId == 3) // Checkerboard floor with soft fake shadow under glass
    {
        float2 checker = floor(p.xz * 1.5);
        float pattern = fmod(abs(checker.x + checker.y), 2.0);
        float3 baseCol = lerp(float3(0.14, 0.16, 0.20), float3(0.82, 0.85, 0.88), pattern);

        // Soft caustic-like glow + shadow beneath the glass object
        float r2 = dot(p.xz, p.xz);
        float shadow = smoothstep(0.2, 2.2, r2);
        float caustic = exp(-r2 * 2.5) * 0.45;
        float fog = exp(-t * 0.06);

        float3 floorCol = baseCol * (0.35 + 0.65 * shadow) + float3(0.2, 0.65, 0.85) * caustic;
        return lerp(float3(0.06, 0.08, 0.12), floorCol, fog);
    }

    // Sky / Studio gradient
    float skyGrad = clamp(rd.y * 0.5 + 0.5, 0.0, 1.0);
    float3 sky = lerp(float3(0.06, 0.08, 0.12), float3(0.22, 0.36, 0.52), skyGrad);
    float sun = pow(max(dot(rd, lightDir), 0.0), 64.0);
    return sky + float3(1.0, 0.95, 0.85) * sun * 1.5;
}

// Trace secondary rays (inside glass or after exiting glass)
float3 traceSecondary(float3 ro, float3 rd, float side)
{
    float t = 0.02;
    for (int i = 0; i < 80; i++)
    {
        float3 p = ro + rd * t;
        HitInfo h = mapScene(p);

        // If inside glass (side == -1), look for exit boundary or inner core
        float d = (h.matId == 1) ? h.dist * side : h.dist;

        if (abs(d) < 0.002)
        {
            if (h.matId == 1 && side < 0.0)
            {
                // Exiting the glass back into air
                float3 n = -calcNormal(p);
                float3 exitDir = refract(rd, n, 1.52); // IOR glass -> air
                if (length(exitDir) < 0.001)
                    exitDir = reflect(rd, n); // Total internal reflection

                // Trace into external environment
                float tOut = 0.02;
                for (int j = 0; j < 64; j++)
                {
                    float3 pOut = p + exitDir * tOut;
                    HitInfo hOut = mapScene(pOut);
                    if (hOut.matId != 1 && hOut.dist < 0.003)
                    {
                        return shadeBackgroundAndOpaque(p, exitDir, tOut, hOut.matId, pOut, calcNormal(pOut));
                    }
                    tOut += max(abs(hOut.dist), 0.005);
                    if (tOut > 25.0) break;
                }
                return shadeBackgroundAndOpaque(p, exitDir, 25.0, 0, p, float3(0, 1, 0));
            }
            else if (h.matId != 1)
            {
                return shadeBackgroundAndOpaque(ro, rd, t, h.matId, p, calcNormal(p));
            }
        }

        t += max(abs(d), 0.003);
        if (t > 20.0) break;
    }
    return shadeBackgroundAndOpaque(ro, rd, 20.0, 0, ro, float3(0, 1, 0));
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

        // Camera setup with optional mouse orbit
        float camAngle = (mouse.z > 0.0) ? (mouse.x / float(screenSize.x) - 0.5) * 6.28 : time * 0.25;
        float3 ro = float3(sin(camAngle) * 3.4, 0.65, -cos(camAngle) * 3.4);
        float3 target = float3(0.0, -0.05, 0.0);

        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward * 1.45 + right * uv.x + up * uv.y);

        // Primary Raymarch
        float t = 0.0;
        HitInfo hit;
        hit.matId = 0;

        for (int i = 0; i < 100; i++)
        {
            float3 p = ro + rd * t;
            HitInfo h = mapScene(p);
            if (h.dist < 0.0015)
            {
                hit = h;
                break;
            }
            t += h.dist;
            if (t > 25.0) break;
        }

        float3 col = float3(0.0);
        float3 hitPos = ro + rd * t;

        if (hit.matId == 1) // Hit Glass Surface
        {
            float3 n = calcNormal(hitPos);
            float3 lightDir = normalize(float3(0.6, 0.85, -0.5));

            // Schlick's Fresnel approximation (IOR ~ 1.52 -> F0 = 0.042)
            float cosTheta = clamp(dot(-rd, n), 0.0, 1.0);
            float fresnel = 0.042 + (1.0 - 0.042) * pow(1.0 - cosTheta, 5.0);

            // Reflection ray
            float3 reflDir = reflect(rd, n);
            float3 reflCol = traceSecondary(hitPos + n * 0.01, reflDir, 1.0);

            // Chromatic Dispersion (slight IOR offset per RGB channel)
            float3 refrR = refract(rd, n, 1.0 / 1.50);
            float3 refrG = refract(rd, n, 1.0 / 1.52);
            float3 refrB = refract(rd, n, 1.0 / 1.55);

            float3 refrCol;
            refrCol.r = traceSecondary(hitPos - n * 0.01, refrR, -1.0).r;
            refrCol.g = traceSecondary(hitPos - n * 0.01, refrG, -1.0).g;
            refrCol.b = traceSecondary(hitPos - n * 0.01, refrB, -1.0).b;

            // Subtle cyan-teal glass tint (Beer-Lambert absorption)
            refrCol *= float3(0.88, 0.97, 0.99);

            // Sharp specular highlight
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 180.0) * 2.2;

            col = lerp(refrCol, reflCol, fresnel) + float3(spec);
        }
        else
        {
            float3 n = (hit.matId > 0) ? calcNormal(hitPos) : float3(0, 1, 0);
            col = shadeBackgroundAndOpaque(ro, rd, t, hit.matId, hitPos, n);
        }

        // ACES-inspired tone mapping & gamma correction
        col = col / (1.0 + col);
        col = pow(max(col, 0.0), float3(1.0 / 2.2));

        return float4(col, 1.0);
	});
}
