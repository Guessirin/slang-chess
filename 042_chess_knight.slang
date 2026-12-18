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

// Smooth union for organic blending between knight parts
float opSmoothUnion(float d1, float d2, float k) {
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

// Capsule SDF
float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

// Tapered round cone SDF for neck and snout
float sdRoundCone(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 ba = b - a;
    float l2 = dot(ba, ba);
    float rr = r1 - r2;
    float a2 = l2 - rr * rr;
    float il2 = 1.0 / l2;

    float3 pa = p - a;
    float y = dot(pa, ba);
    float z = y - l2;
    float3 d = pa * l2 - ba * y;
    float x2 = dot(d, d);
    float y2 = y * y * l2;
    float z2 = z * z * l2;

    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) return sqrt(x2 + z2) * il2 - r2;
    if (sign(y) * a2 * y2 < k) return sqrt(x2 + y2) * il2 - r1;
    return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1;
}

// Layered shell-crest mane along the back of the knight's neck
float sdShellMane(float3 p) {
    // Spine curve from neck base (-X, -Y) up to crown (-X, +Y)
    float3 a = float3(-0.22, -0.35, 0.0);
    float3 b = float3(-0.18,  0.58, 0.0);
    
    // Base crest fin
    float dBase = sdRoundCone(p, a, b, 0.14, 0.09);
    
    // Project point along the spine (0 = bottom of mane, 1 = top of head)
    float3 ba = b - a;
    float t = clamp(dot(p - a, ba) / dot(ba, ba), 0.0, 1.0);
    
    // Overlapping shell plates & radial flute grooves
    float shellLayers = sin(t * 38.0) * 0.016;
    float radialFlutes = cos(atan2(p.z, -(p.x + 0.15)) * 14.0) * 0.008;
    
    // Taper shell detail at the top and bottom tips
    float mask = sin(t * 3.14159265);
    return dBase - (shellLayers + radialFlutes) * mask;
}

// Full Chess Knight Scene SDF (returns float2(distance, materialID))
float2 mapScene(float3 p) {
    // 1. Pedestal Base
    float dBase1 = length(max(abs(float2(length(p.xz), p.y + 0.72)) - float2(0.52, 0.06), 0.0)) - 0.02;
    float dBase2 = length(max(abs(float2(length(p.xz), p.y + 0.60)) - float2(0.40, 0.05), 0.0)) - 0.02;
    float dPedestal = opSmoothUnion(dBase1, dBase2, 0.03);

    // 2. Arched Neck & Chest
    float dNeck = sdRoundCone(p, float3(-0.04, -0.52, 0.0), float3(-0.05, 0.42, 0.0), 0.34, 0.19);
    
    // 3. Head & Snout
    float dHead = sdRoundCone(p, float3(-0.04, 0.40, 0.0), float3(0.42, 0.18, 0.0), 0.21, 0.11);
    
    // 4. Ears (mirrored across Z)
    float3 pSym = float3(p.x, p.y, abs(p.z));
    float dEar = sdCapsule(pSym, float3(-0.08, 0.52, 0.09), float3(-0.12, 0.72, 0.12), 0.035);

    // Combine main body
    float dBody = opSmoothUnion(dPedestal, dNeck, 0.06);
    dBody = opSmoothUnion(dBody, dHead, 0.08);
    dBody = opSmoothUnion(dBody, dEar, 0.03);

    // 5. Shell-textured Mane
    float dMane = sdShellMane(p);
    
    // Smoothly join mane to body while keeping material ID distinct
    float dTotal = opSmoothUnion(dBody, dMane, 0.025);
    float matID = (dMane < dBody) ? 2.0 : 1.0;

    return float2(dTotal, matID);
}

// Central-difference surface normal
float3 calcNormal(float3 p) {
    float2 e = float2(0.001, 0.0);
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

        float angle = time * 0.65; 
        float3 ro = float3(sin(angle) * 2.2, 0.15, cos(angle) * 2.2);
        float3 target = float3(0.02, -0.05, 0.0);
        
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right * 0.85 + uv.y * up * 0.85);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++) {
            float2 res = mapScene(ro + rd * t);
            if (res.x < 0.001) {
                hit = true;
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 6.0) break;
        }

        // Background gradient
        float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.20, 0.24, 0.30), uv.y * 0.5 + 0.5);

        if (hit) {
            float3 pos = ro + rd * t;
            float3 n = calcNormal(pos);
            float3 lightDir = normalize(float3(0.6, 0.8, 0.5));
            float3 viewDir = -rd;

            // Diffuse + Specular + Rim lighting
            float diff = max(dot(n, lightDir), 0.0);
            float3 halfVec = normalize(lightDir + viewDir);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
            float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

            // Material colors: Ivory knight body vs. Pearlescent/Gold shell mane
            float3 baseColor = (matID > 1.5) 
                ? float3(0.88, 0.78, 0.62)  // Shell mane tint
                : float3(0.92, 0.90, 0.86); // Carved ivory body

            col = baseColor * (0.22 + 0.78 * diff) + float3(0.35) * spec + float3(0.15, 0.18, 0.22) * rim;
        }

        // Gamma correction
        col = pow(saturate(col), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
